import Foundation // 匯入 Foundation，提供網路請求與 JSON 解碼能力。
import CoreLocation // 匯入 CoreLocation，提供地震與颱風路徑的經緯度型別。
enum ServiceError: LocalizedError { // 定義服務層可能發生的錯誤。
    case invalidURL // 表示無法建立網址。
    case invalidResponse // 表示伺服器回應無效。
    case serverMessage(String) // 表示伺服器回傳可讀錯誤訊息。
    case httpStatus(Int, String) // 表示包含狀態碼的 HTTP 服務錯誤。
    var errorDescription: String? { // 將錯誤轉換成可顯示文字。
        switch self { // 判斷目前錯誤種類。
        case .invalidURL: return "Invalid URL" // 回傳網址錯誤說明。
        case .invalidResponse: return "Invalid server response" // 回傳伺服器回應錯誤說明。
        case .serverMessage(let message): return message // 回傳伺服器提供的錯誤說明。
        case .httpStatus(let status, let message): return "HTTP \(status)：\(message)" // 回傳包含狀態碼與內容的服務錯誤說明。
        } // 結束錯誤種類判斷。
    } // 結束錯誤說明屬性。
} // 結束服務錯誤定義。
struct OpenWeatherService { // 封裝 OpenWeather API 呼叫流程。
    func weather(latitude: Double, longitude: Double, language: AppLanguage) async throws -> WeatherResponse { // 依座標取得目前天氣。
        var components = URLComponents(string: "https://api.openweathermap.org/data/2.5/weather") // 建立目前天氣 API 網址元件。
        components?.queryItems = [URLQueryItem(name: "lat", value: String(latitude)), URLQueryItem(name: "lon", value: String(longitude)), URLQueryItem(name: "appid", value: APIConfig.openWeatherAPIKey), URLQueryItem(name: "units", value: "metric"), URLQueryItem(name: "lang", value: language == .traditionalChinese ? "zh_tw" : "en")] // 加入座標、金鑰、公制單位與語言查詢參數。
        guard let url = components?.url else { throw ServiceError.invalidURL } // 確認網址可以安全建立。
        let (data, response) = try await URLSession.shared.data(from: url) // 非同步傳送請求並取得資料。
        guard let http = response as? HTTPURLResponse else { throw ServiceError.invalidResponse } // 確認回應為 HTTP 回應。
        guard (200...299).contains(http.statusCode) else { // 檢查伺服器是否成功處理請求。
            let message = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["message"] as? String ?? "HTTP \(http.statusCode)" // 嘗試擷取 OpenWeather 錯誤訊息。
            throw ServiceError.serverMessage(message) // 將伺服器錯誤交由畫面顯示。
        } // 結束狀態碼檢查。
        return try JSONDecoder().decode(WeatherResponse.self, from: data) // 解碼並回傳目前天氣資料。
    } // 結束目前天氣查詢函式。
} // 結束 OpenWeather 服務。
struct GeminiService { // 封裝 Gemini generateContent API 呼叫流程。
    func advice(for weather: WeatherResponse, language: AppLanguage) async throws -> String { // 將目前定位位置的天氣資料轉成一句簡短說明。
        let outputLanguage = language == .traditionalChinese ? "繁體中文" : "English" // 決定 Gemini 回覆所使用的語言。
        let prompt = "請使用\(outputLanguage)為使用者目前定位位置寫一句天氣說明並加入具體衣服穿搭建議。繁體中文總長30到40個字，英文20到28個單字，不要標題、條列或 Markdown。地點：\(weather.name)，天氣：\(weather.weather.first?.description ?? "")，溫度：\(weather.main.temp)°C，體感：\(weather.main.feelsLike)°C，濕度：\(weather.main.humidity)%，風速：\(weather.wind.speed)m/s。" // 建立同時包含天氣與穿搭且限制三十至四十字的提示詞。
        let body: [String: Any] = ["contents": [["parts": [["text": prompt]]]], "generationConfig": ["temperature": 0.35, "maxOutputTokens": 100]] // 保留足夠輸出上限讓完整穿搭建議不被截斷。
        let models = [APIConfig.geminiModelName, APIConfig.geminiFallbackModelName] // 建立主要模型與輕量備援模型的嘗試順序。
        var lastError: Error = ServiceError.invalidResponse // 保存所有重試完成後要回傳的最後錯誤。
        for model in models { // 依序嘗試主要與備援 Gemini 模型。
            for attempt in 0..<3 { // 每個模型最多執行三次有限重試。
                do { return try await generate(model: model, body: body) } // 成功時立即回傳 Gemini 建議。
                catch ServiceError.httpStatus(let status, _) where status == 503 || status == 429 { // 僅對容量不足或速率限制進行重試。
                    lastError = ServiceError.httpStatus(status, "Gemini 暫時忙碌") // 保存可供最後回報的簡短錯誤。
                    guard attempt < 2 else { break } // 最後一次失敗時改試下一個模型。
                    try? await Task.sleep(for: .seconds(pow(2.0, Double(attempt)))) // 以一秒與兩秒的指數退避降低連續請求壓力。
                } catch { // 捕捉不適合重試的金鑰、請求或解析錯誤。
                    throw error // 直接回傳明確錯誤避免無效重試。
                } // 結束單次 Gemini 錯誤處理。
            } // 結束單一模型重試迴圈。
        } // 結束模型備援迴圈。
        throw lastError // 所有模型皆暫時無法使用時回傳最後錯誤。
    } // 結束 Gemini 建議函式。
    private func generate(model: String, body: [String: Any]) async throws -> String { // 使用指定模型執行一次 Gemini generateContent 請求。
        guard let url = URL(string: "https://generativelanguage.googleapis.com/v1beta/models/\(model):generateContent") else { throw ServiceError.invalidURL } // 建立符合官方格式的 Gemini 模型網址。
        var request = URLRequest(url: url) // 建立 Gemini 網路請求。
        request.httpMethod = "POST" // 指定以 POST 傳送內容。
        request.setValue("application/json", forHTTPHeaderField: "Content-Type") // 告知伺服器請求內容為 JSON。
        request.setValue(APIConfig.geminiAPIKey, forHTTPHeaderField: "x-goog-api-key") // 依官方建議以標頭傳送 Gemini API 金鑰。
        request.timeoutInterval = 25 // 限制單次請求等待時間避免面板長時間停留在載入狀態。
        request.httpBody = try JSONSerialization.data(withJSONObject: body) // 將請求字典序列化為 JSON 資料。
        let (data, response) = try await URLSession.shared.data(for: request) // 非同步傳送請求並取得回應。
        guard let http = response as? HTTPURLResponse else { throw ServiceError.invalidResponse } // 確認回應為 HTTP 回應。
        guard (200...299).contains(http.statusCode) else { // 檢查 Gemini 是否成功處理請求。
            let message = String(data: data, encoding: .utf8) ?? "HTTP \(http.statusCode)" // 將 Gemini 錯誤內容轉成文字。
            throw ServiceError.httpStatus(http.statusCode, message) // 將狀態碼保留供重試策略判斷。
        } // 結束狀態碼檢查。
        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] // 將 Gemini 回應解析為字典。
        let candidates = json?["candidates"] as? [[String: Any]] // 取得候選回答陣列。
        let content = candidates?.first?["content"] as? [String: Any] // 取得第一個候選回答內容。
        let parts = content?["parts"] as? [[String: Any]] // 取得回答的文字片段。
        guard let text = parts?.compactMap({ $0["text"] as? String }).joined(separator: "\n"), !text.isEmpty else { throw ServiceError.invalidResponse } // 合併並確認 Gemini 回覆文字存在。
        return text // 回傳 Gemini 產生的天氣建議。
    } // 結束單次 Gemini 生成函式。
} // 結束 Gemini 服務。
struct CWAService { // 封裝中央氣象署地震與颱風開放資料 API。
    func earthquakes() async throws -> [EarthquakeEvent] { // 取得最近的顯著有感地震報告。
        let json = try await request(dataset: "E-A0015-001", limit: 12) // 向官方顯著有感地震資料集請求最近十二筆。
        let records = json["records"] as? [String: Any] // 取得中央氣象署回應的 records 節點。
        let rawEvents = records?["Earthquake"] as? [[String: Any]] ?? [] // 取得地震報告陣列並在無資料時使用空陣列。
        return rawEvents.compactMap { event in // 將官方動態 JSON 轉成地圖與通知使用的模型。
            let info = event["EarthquakeInfo"] as? [String: Any] ?? [:] // 取得地震時間、震央與規模資訊。
            let epicenter = info["Epicenter"] as? [String: Any] ?? [:] // 取得震央資訊節點。
            let magnitudeInfo = info["EarthquakeMagnitude"] as? [String: Any] ?? [:] // 取得地震規模資訊節點。
            guard let latitude = number(epicenter["EpicenterLatitude"]), let longitude = number(epicenter["EpicenterLongitude"]) else { return nil } // 確認震央經緯度存在且可轉成數值。
            let identifier = string(event["EarthquakeNo"]) ?? string(info["EarthquakeNo"]) ?? "\(string(info["OriginTime"]) ?? UUID().uuidString)" // 優先使用官方地震編號建立識別碼。
            return EarthquakeEvent(id: identifier, coordinate: CLLocationCoordinate2D(latitude: latitude, longitude: longitude), magnitude: number(magnitudeInfo["MagnitudeValue"]) ?? 0, originTime: string(info["OriginTime"]) ?? "", location: string(epicenter["Location"]) ?? "", reportContent: string(event["ReportContent"]) ?? "") // 建立完成解析的地震事件。
        } // 結束地震事件轉換。
    } // 結束地震查詢函式。
    func typhoons() async throws -> [TyphoonTrack] { // 取得目前中央氣象署熱帶氣旋分析與預報路徑。
        let json = try await request(dataset: "W-C0034-005", limit: nil) // 向官方熱帶氣旋分析與預報資料集請求資料。
        let cyclones = dictionaries(named: "tropicalCyclone", in: json) // 遞迴尋找不同版本格式中的熱帶氣旋陣列。
        return cyclones.enumerated().compactMap { index, cyclone in // 將每個熱帶氣旋轉成地圖路徑模型。
            let name = firstString(keys: ["cwaTyphoonName", "typhoonName", "englishName", "internationalName"], in: cyclone) ?? "Tropical Cyclone \(index + 1)" // 取得可顯示的颱風名稱。
            let coordinates = coordinatePairs(in: cyclone) // 遞迴收集分析與預報中的所有經緯度。
            guard !coordinates.isEmpty else { return nil } // 沒有有效位置時不在地圖加入空路徑。
            return TyphoonTrack(id: "\(name)-\(index)", name: name, coordinates: coordinates) // 建立可繪製的颱風路徑。
        } // 結束颱風路徑轉換。
    } // 結束颱風查詢函式。
    private func request(dataset: String, limit: Int?) async throws -> [String: Any] { // 執行中央氣象署共用資料集請求。
        var components = URLComponents(string: "https://opendata.cwa.gov.tw/api/v1/rest/datastore/\(dataset)") // 建立官方 Open Data API 網址。
        var items = [URLQueryItem(name: "Authorization", value: APIConfig.cwaAPIKey), URLQueryItem(name: "format", value: "JSON")] // 加入授權碼與 JSON 格式參數。
        if let limit { items.append(URLQueryItem(name: "limit", value: String(limit))) } // 有筆數需求時加入限制參數。
        components?.queryItems = items // 將完成的參數指定給 API 網址。
        guard let url = components?.url else { throw ServiceError.invalidURL } // 確認中央氣象署網址可以安全建立。
        let (data, response) = try await URLSession.shared.data(from: url) // 非同步取得官方開放資料。
        guard let http = response as? HTTPURLResponse else { throw ServiceError.invalidResponse } // 確認回應為 HTTP 回應。
        guard (200...299).contains(http.statusCode) else { throw ServiceError.httpStatus(http.statusCode, String(data: data, encoding: .utf8) ?? "CWA request failed") } // 將官方錯誤保留供畫面提示。
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw ServiceError.invalidResponse } // 將中央氣象署 JSON 解析成動態字典。
        return json // 回傳完成解析的官方資料。
    } // 結束中央氣象署共用請求函式。
    private func dictionaries(named key: String, in value: Any) -> [[String: Any]] { // 遞迴尋找指定鍵值所包含的物件陣列。
        if let dictionary = value as? [String: Any] { // 判斷目前節點是否為字典。
            if let array = dictionary[key] as? [[String: Any]] { return array } // 找到目標物件陣列時立即回傳。
            if let single = dictionary[key] as? [String: Any] { return [single] } // 目標只有一個物件時包裝成陣列回傳。
            for child in dictionary.values { let found = dictionaries(named: key, in: child); if !found.isEmpty { return found } } // 搜尋所有子節點直到找到目標。
        } // 結束字典節點處理。
        if let array = value as? [Any] { for child in array { let found = dictionaries(named: key, in: child); if !found.isEmpty { return found } } } // 搜尋陣列內所有子節點。
        return [] // 找不到目標時回傳空陣列。
    } // 結束目標字典搜尋函式。
    private func coordinatePairs(in value: Any) -> [CLLocationCoordinate2D] { // 遞迴收集颱風資料中的經緯度配對。
        var results: [CLLocationCoordinate2D] = [] // 建立本次節點找到的座標集合。
        if let dictionary = value as? [String: Any] { // 判斷目前節點是否為字典。
            let latitude = number(dictionary["latitude"] ?? dictionary["Latitude"] ?? dictionary["lat"]) // 嘗試讀取常見緯度欄位名稱。
            let longitude = number(dictionary["longitude"] ?? dictionary["Longitude"] ?? dictionary["lon"]) // 嘗試讀取常見經度欄位名稱。
            if let latitude, let longitude, (0...40).contains(latitude), (100...160).contains(longitude) { results.append(CLLocationCoordinate2D(latitude: latitude, longitude: longitude)) } // 僅加入西北太平洋合理範圍內的座標。
            for child in dictionary.values { results.append(contentsOf: coordinatePairs(in: child)) } // 繼續搜尋所有子節點的預報位置。
        } // 結束字典節點處理。
        if let array = value as? [Any] { for child in array { results.append(contentsOf: coordinatePairs(in: child)) } } // 搜尋陣列中的所有分析與預報節點。
        return results.reduce(into: []) { output, coordinate in if !output.contains(where: { abs($0.latitude - coordinate.latitude) < 0.0001 && abs($0.longitude - coordinate.longitude) < 0.0001 }) { output.append(coordinate) } } // 保留資料順序並移除重複座標。
    } // 結束颱風座標收集函式。
    private func firstString(keys: [String], in dictionary: [String: Any]) -> String? { // 依優先順序尋找第一個可用名稱。
        for key in keys { if let value = string(dictionary[key]), !value.isEmpty { return value } } // 找到非空名稱時立即回傳。
        for child in dictionary.values { if let child = child as? [String: Any], let value = firstString(keys: keys, in: child) { return value } } // 在巢狀節點繼續尋找名稱。
        return nil // 所有欄位都沒有名稱時回傳空值。
    } // 結束名稱搜尋函式。
    private func number(_ value: Any?) -> Double? { // 將官方 API 的數值或數字字串統一轉成 Double。
        if let value = value as? Double { return value } // 原本為 Double 時直接回傳。
        if let value = value as? NSNumber { return value.doubleValue } // 原本為 NSNumber 時轉成 Double。
        if let value = value as? String { return Double(value) } // 原本為字串時嘗試解析數值。
        return nil // 無法解析時回傳空值。
    } // 結束數值轉換函式。
    private func string(_ value: Any?) -> String? { // 將官方 API 的文字或數值統一轉成字串。
        if let value = value as? String { return value } // 原本為字串時直接回傳。
        if let value = value as? NSNumber { return value.stringValue } // 原本為數值時轉成文字。
        return nil // 無法解析時回傳空值。
    } // 結束字串轉換函式。
} // 結束中央氣象署服務。
