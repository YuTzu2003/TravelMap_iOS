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
    private struct ForecastResponse: Decodable {
        struct Item: Decodable {
            let dt: TimeInterval; let main: WeatherMain; let weather: [ForecastCondition]; let wind: WeatherWind; let pop: Double?
        }
        struct ForecastCondition: Decodable { let id: Int; let description: String }
        let list: [Item]
    }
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
    func forecast(latitude: Double, longitude: Double, target: Date, language: AppLanguage) async throws -> WeatherSnapshotPayload {
        var components = URLComponents(string: "https://api.openweathermap.org/data/2.5/forecast")
        components?.queryItems = [URLQueryItem(name: "lat", value: String(latitude)), URLQueryItem(name: "lon", value: String(longitude)), URLQueryItem(name: "appid", value: APIConfig.openWeatherAPIKey), URLQueryItem(name: "units", value: "metric"), URLQueryItem(name: "lang", value: language == .traditionalChinese ? "zh_tw" : "en")]
        guard let url = components?.url else { throw ServiceError.invalidURL }
        let (data, response) = try await URLSession.shared.data(from: url)
        guard let http = response as? HTTPURLResponse, 200...299 ~= http.statusCode else { throw ServiceError.invalidResponse }
        let forecast = try JSONDecoder().decode(ForecastResponse.self, from: data)
        guard let item = forecast.list.min(by: { abs($0.dt - target.timeIntervalSince1970) < abs($1.dt - target.timeIntervalSince1970) }) else { throw ServiceError.serverMessage("該日期超出 OpenWeather 可預報範圍") }
        let formatter = ISO8601DateFormatter(); formatter.formatOptions = [.withInternetDateTime]
        return WeatherSnapshotPayload(forecastTargetTime: formatter.string(from: target), temperature: item.main.temp, feelsLike: item.main.feelsLike, humidity: item.main.humidity, rainProbability: (item.pop ?? 0) * 100, windSpeed: item.wind.speed, weatherDescription: item.weather.first?.description, weatherCode: item.weather.first?.id)
    }
} // 結束 OpenWeather 服務。
struct TravelAIService {
    func assistantIntent(for question: String) async throws -> TravelAssistantIntent {
        let fields = ["relevant", "search_query", "target_location", "place_count", "title", "summary"]
        let schema: [String: Any] = ["type": "object", "properties": ["relevant": ["type": "boolean"], "search_query": ["type": "string"], "target_location": ["type": "string"], "place_count": ["type": "integer", "minimum": 2, "maximum": 6], "title": ["type": "string"], "summary": ["type": "string"]], "required": fields]
        let prompt = """
        你是旅行行程意圖分類器，只回傳 JSON。判斷使用者是否要求安排附近景點、美食、散步、親子、文化或旅遊行程。
        若與旅行安排無關，relevant=false，search_query與target_location留空。
        若相關，relevant=true。search_query必須忠實保留指定類型：「百貨公司」輸出「百貨公司 購物中心」、「夜市」輸出「夜市」，也要保留書店、親子、室內、咖啡店等要求，不得擅自改成一般觀光景點，且不可把地區混入。使用者有指定縣市、行政區、車站或景點周邊時，完整寫入target_location，沒有指定則留空並使用目前定位。place_count介於2到6。title需包含指定地區與類型，summary需保留時間、同行者、室內外、購物與飲食要求。不可編造景點名稱。
        使用者問題：\(question)
        """
        if let text = try? await generate(prompt: prompt, format: schema, timeoutInterval: 8, numPredict: 160) {
            var cleaned = text.replacingOccurrences(of: "```json", with: "").replacingOccurrences(of: "```", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
            if let start = cleaned.firstIndex(of: "{"), let end = cleaned.lastIndex(of: "}") { cleaned = String(cleaned[start...end]) }
            if let data = cleaned.data(using: .utf8), let intent = try? JSONDecoder().decode(TravelAssistantIntent.self, from: data) { return normalized(intent) }
        }
        return fallbackAssistantIntent(for: question)
    }
    private func normalized(_ intent: TravelAssistantIntent) -> TravelAssistantIntent { TravelAssistantIntent(relevant: intent.relevant, searchQuery: String(intent.searchQuery.prefix(40)), targetLocation: intent.targetLocation.map { String($0.prefix(40)) }, placeCount: max(2, min(6, intent.placeCount)), title: String(intent.title.prefix(20)), summary: String(intent.summary.prefix(40))) }
    private func fallbackAssistantIntent(for question: String) -> TravelAssistantIntent {
        let value = question.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        let travelWords = ["旅行", "旅遊", "行程", "安排", "想去", "景點", "附近", "一日遊", "半日", "散步", "美食", "餐廳", "咖啡", "親子", "室內", "戶外", "公園", "博物館", "百貨", "購物中心", "夜市", "書店", "想吃", "好吃", "逛", "trip", "travel", "nearby", "restaurant", "cafe"]
        guard travelWords.contains(where: value.contains) else { return TravelAssistantIntent(relevant: false, searchQuery: "", targetLocation: nil, placeCount: 3, title: "", summary: "這個問題與附近旅行安排無關，我不會幫你安排。") }
        let query: String
        if value.contains("百貨") || value.contains("購物中心") { query = "百貨公司 購物中心" }
        else if value.contains("夜市") { query = "夜市" }
        else if value.contains("書店") { query = "書店" }
        else if value.contains("親子") { query = "親子景點 公園" }
        else if value.contains("雨天") || value.contains("室內") { query = "室內景點 博物館" }
        else if value.contains("咖啡") || value.contains("cafe") { query = "咖啡店" }
        else if value.contains("美食") || value.contains("餐廳") || value.contains("想吃") || value.contains("好吃") { query = "餐廳 美食" }
        else if value.contains("公園") || value.contains("戶外") || value.contains("散步") { query = "公園 景點" }
        else { query = "觀光景點" }
        let count = value.contains("六") || value.contains("6") ? 6 : value.contains("五") || value.contains("5") ? 5 : value.contains("四") || value.contains("4") ? 4 : 3
        let title = query.contains("親子") ? "親子歡樂小旅行" : query.contains("室內") ? "雨天室內探索之旅" : query.contains("咖啡") ? "咖啡香漫遊時光" : query.contains("美食") ? "附近美食巡禮之旅" : "附近景點輕旅行"
        let regions = ["台北", "臺北", "新北", "桃園", "新竹", "苗栗", "台中", "臺中", "彰化", "南投", "雲林", "嘉義", "台南", "臺南", "高雄", "屏東", "宜蘭", "花蓮", "台東", "臺東", "基隆", "澎湖", "金門", "馬祖"]
        let target = regions.first(where: value.contains)
        return TravelAssistantIntent(relevant: true, searchQuery: query, targetLocation: target, placeCount: count, title: target.map { "\($0)\(title)" } ?? title, summary: target.map { "依你的需求安排\($0)地區行程" } ?? "依你的需求安排的附近行程")
    }
    static func dailyReminderAdvice(weather: [WeatherSnapshotPayload]) -> AdvicePayload {
        let temperatures = weather.compactMap(\.temperature)
        let low = temperatures.min() ?? 22, high = temperatures.max() ?? 26
        let rain = weather.compactMap(\.rainProbability).max() ?? 0
        let codes = weather.compactMap(\.weatherCode)
        let hasStrongSun = high >= 29 || codes.contains(where: { (800...802).contains($0) })
        let outfit: String
        if low < 15 { outfit = "保暖外套搭配長褲，早晚可再加一層。" }
        else if high >= 30 { outfit = "穿透氣短袖與輕薄下著，避免厚重衣物。" }
        else if rain >= 40 { outfit = "採快乾穿搭，外層選擇輕便防潑水材質。" }
        else { outfit = "透氣上衣搭配薄外套，方便依體感增減。" }
        let weatherSummary = String(format: "%.0f–%.0f°C，降雨最高%.0f%%。", low, high, rain)
        let packing = rain >= 30 ? "記得攜帶折疊傘或輕便雨衣。" : (hasStrongSun ? "記得攜帶防曬、帽子與飲用水。" : "建議攜帶飲用水與薄外套。")
        let warning: String
        if rain >= 50 && hasStrongSun { warning = "可能有陣雨且紫外線強，備雨具並注意防曬。" }
        else if rain >= 50 { warning = "降雨機率高，戶外行程留意路面濕滑。" }
        else if hasStrongSun { warning = "大太陽時段注意防曬與補水。" }
        else { warning = "天氣變化不大，出發前再確認即時預報。" }
        return AdvicePayload(weatherSummary: weatherSummary, outfitAdvice: outfit, packingAdvice: packing, warningAdvice: warning)
    }
    func travelAdvice(tripName: String, date: String, locations: [TripLocation], weather: [WeatherSnapshotPayload]) async throws -> AdvicePayload {
        let locationText = locations.map { "#\($0.visitOrder) \($0.placeName) \($0.arrivalTime ?? "")-\($0.departureTime ?? "")，交通：\($0.transportType ?? "未指定")，地址：\($0.address ?? "")" }.joined(separator: "\n")
        let weatherText = zip(locations, weather).map { place, item in "\(place.placeName)：\(item.weatherDescription ?? "未知")，\(item.temperature.map { String(format: "%.1f°C", $0) } ?? "--")，體感\(item.feelsLike.map { String(format: "%.1f°C", $0) } ?? "--")，濕度\(item.humidity.map(String.init) ?? "--")%，降雨\(item.rainProbability.map { String(format: "%.0f%%", $0) } ?? "--")，風速\(item.windSpeed.map { String(format: "%.1fm/s", $0) } ?? "--")" }.joined(separator: "\n")
        let prompt = "你是台灣智慧旅遊助理。只回傳JSON。weather_summary只整理溫度範圍、最高降雨機率與明顯強風，不寫景點、不寒暄、不加標題，最多32個中文字且必須是完整句。outfit_advice、packing_advice、warning_advice依景點時間與天氣各給一個完整建議，每項最多40個中文字。必須包含 weather_summary、outfit_advice、packing_advice、warning_advice。旅程：\(tripName)，日期：\(date)\n行程：\n\(locationText)\n天氣：\n\(weatherText)"
        let fields = ["weather_summary", "outfit_advice", "packing_advice", "warning_advice"]
        let properties = Dictionary(uniqueKeysWithValues: fields.map { ($0, ["type": "string"]) })
        let schema: [String: Any] = ["type": "object", "properties": properties, "required": fields]
        if let text = try? await generate(prompt: prompt, format: schema), let decoded = decodeAdvice(text) { return limited(decoded) }
        return limited(fallbackTravelAdvice(locations: locations, weather: weather))
    }
    private func decodeAdvice(_ text: String) -> AdvicePayload? {
        var cleaned = text.replacingOccurrences(of: "```json", with: "").replacingOccurrences(of: "```JSON", with: "").replacingOccurrences(of: "```", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
        if let start = cleaned.firstIndex(of: "{"), let end = cleaned.lastIndex(of: "}"), start <= end { cleaned = String(cleaned[start...end]) }
        guard let data = cleaned.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(AdvicePayload.self, from: data)
    }
    private func fallbackTravelAdvice(locations: [TripLocation], weather: [WeatherSnapshotPayload]) -> AdvicePayload {
        let temperatures = weather.compactMap(\.temperature), rain = weather.compactMap(\.rainProbability).max() ?? 0, humidity = weather.compactMap(\.humidity).max() ?? 0, wind = weather.compactMap(\.windSpeed).max() ?? 0
        let low = temperatures.min() ?? 22, high = temperatures.max() ?? 26
        let descriptions = Array(Set(weather.compactMap(\.weatherDescription))).joined(separator: "、")
        let names = locations.map(\.placeName).joined(separator: "、")
        let outfit: String
        if low < 15 { outfit = "建議穿保暖外套與長褲，早晚可加圍巾。" } else if high >= 30 { outfit = "建議穿透氣短袖與輕薄下著，並做好防曬。" } else if rain >= 40 { outfit = "建議洋蔥式穿搭並選擇快乾、防潑水外層。" } else { outfit = "建議穿透氣上衣搭配薄外套，方便依體感增減。" }
        let packing = [rain >= 30 ? "折傘或輕便雨衣" : "防曬用品", high >= 28 ? "水壺" : "薄外套", "行動電源"].joined(separator: "、") + "。"
        let warning = [rain >= 50 ? "降雨機率偏高，戶外景點留意濕滑。" : "出發前再次確認即時天氣。", humidity >= 80 ? "濕度偏高，注意補水與休息。" : nil, wind >= 8 ? "風勢較強，避免攜帶不穩固物品。" : nil].compactMap { $0 }.joined(separator: "")
        _ = names; _ = descriptions
        let windText = wind >= 8 ? "，風勢偏強" : ""
        return AdvicePayload(weatherSummary: "\(Int(low.rounded()))至\(Int(high.rounded()))°C，降雨最高\(Int(rain.rounded()))%\(windText)。", outfitAdvice: outfit, packingAdvice: packing, warningAdvice: warning)
    }
    func advice(for weather: WeatherResponse, language: AppLanguage) async throws -> String { // 將目前定位位置的天氣資料轉成一句簡短說明。
        let outputLanguage = language == .traditionalChinese ? "繁體中文" : "English" // 決定 Gemini 回覆所使用的語言。
        let prompt = "請使用\(outputLanguage)為使用者目前定位位置寫一句天氣說明並加入具體衣服穿搭建議。繁體中文總長30到40個字，英文20到28個單字，不要標題、條列或 Markdown。地點：\(weather.name)，天氣：\(weather.weather.first?.description ?? "")，溫度：\(weather.main.temp)°C，體感：\(weather.main.feelsLike)°C，濕度：\(weather.main.humidity)%，風速：\(weather.wind.speed)m/s。" // 建立同時包含天氣與穿搭且限制三十至四十字的提示詞。
        return String(try await generate(prompt: prompt, format: nil).trimmingCharacters(in: .whitespacesAndNewlines).prefix(40))
    } // 結束 Gemini 建議函式。
    private func generate(prompt: String, format: [String: Any]?, timeoutInterval: TimeInterval = 12, numPredict: Int = 100) async throws -> String {
        var request = URLRequest(url: APIConfig.travelAIBaseURL.appending(path: "api/generate"))
        request.httpMethod = "POST" // 指定以 POST 傳送內容。
        request.setValue("application/json", forHTTPHeaderField: "Content-Type") // 告知伺服器請求內容為 JSON。
        request.timeoutInterval = timeoutInterval
        var body: [String: Any] = ["model": APIConfig.travelAIModelName, "prompt": prompt, "stream": false, "keep_alive": "10m", "options": ["temperature": 0.2, "num_predict": numPredict]]
        if let format { body["format"] = format }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, response) = try await URLSession.shared.data(for: request) // 非同步傳送請求並取得回應。
        guard let http = response as? HTTPURLResponse else { throw ServiceError.invalidResponse } // 確認回應為 HTTP 回應。
        guard (200...299).contains(http.statusCode) else { // 檢查 Gemini 是否成功處理請求。
            let message = String(data: data, encoding: .utf8) ?? "HTTP \(http.statusCode)" // 將 Gemini 錯誤內容轉成文字。
            throw ServiceError.httpStatus(http.statusCode, message) // 將狀態碼保留供重試策略判斷。
        } // 結束狀態碼檢查。
        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        guard let text = json?["response"] as? String, !text.isEmpty else { throw ServiceError.invalidResponse }
        return text // 回傳 Gemini 產生的天氣建議。
    } // 結束單次 Gemini 生成函式。
    private func limited(_ value: AdvicePayload) -> AdvicePayload { AdvicePayload(weatherSummary: String(value.weatherSummary.prefix(32)), outfitAdvice: String(value.outfitAdvice.prefix(40)), packingAdvice: String(value.packingAdvice.prefix(40)), warningAdvice: String(value.warningAdvice.prefix(40))) }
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
