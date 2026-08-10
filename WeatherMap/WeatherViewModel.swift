import Foundation // 匯入 Foundation，提供可觀察狀態與非同步工具。
import CoreLocation // 匯入 CoreLocation，提供座標型別。
@MainActor // 確保所有畫面狀態都在主執行緒更新。
final class WeatherViewModel: ObservableObject { // 管理天氣地圖所需的資料與操作。
    @Published var language: AppLanguage = AppLanguage(rawValue: UserDefaults.standard.string(forKey: "app_language") ?? "") ?? .traditionalChinese // 從帳號設定讀取語言。
    @Published var humiditySamples: [HumiditySample] = [] // 儲存台灣各地濕度取樣結果。
    @Published var earthquakes: [EarthquakeEvent] = [] // 儲存中央氣象署近期顯著有感地震。
    @Published var typhoons: [TyphoonTrack] = [] // 儲存中央氣象署目前颱風分析與預報路徑。
    @Published var showHumidity = true // 控制地圖是否顯示縣市濕度著色。
    @Published var showWeatherMap = false // 控制地圖是否顯示 OpenWeather 降雨氣象圖磚。
    @Published var showEarthquakes = true // 控制地圖是否顯示地震震央標記。
    @Published var showTyphoons = true // 控制地圖是否顯示颱風位置與路徑。
    @Published var selectedWeather: DetailWeather? // 儲存使用者長按位置的天氣。
    @Published var currentLocationWeather: DetailWeather? // 儲存使用者目前定位位置的 OpenWeather 資訊。
    @Published var mapFocusCoordinate: CLLocationCoordinate2D? // 儲存地圖需要重新置中的目前位置。
    @Published var currentLocationExplanation = "" // 儲存 Gemini 對目前定位位置天氣產生的簡短說明。
    @Published var isLoadingMap = false // 表示是否正在載入地圖濕度。
    @Published var isLoadingDetail = false // 表示是否正在載入詳細資料。
    @Published var isLoadingGemini = false // 表示是否正在依使用者要求產生 Gemini 建議。
    @Published var errorMessage: String? // 儲存可顯示給使用者的錯誤訊息。
    @Published var cwaStatusMessage: String? // 儲存中央氣象署授權碼或資料載入狀態。
    private let weatherService = OpenWeatherService() // 建立 OpenWeather 服務。
    private let geminiService = TravelAIService()
    private let cwaService = CWAService() // 建立中央氣象署地震與颱風服務。
    private var geminiCache: [String: String] = [:] // 快取已產生的 Gemini 建議避免同一天氣重複呼叫。
    var localizer: Localizer { Localizer(language: language) } // 依目前語言建立文字查詢工具。
    func loadDashboard() async { // 平行載入滿版地圖所需的所有資料。
        await NotificationManager.shared.requestAuthorization() // 首次開啟時請求地震本機通知權限。
        async let humidityTask: Void = loadHumidityMap() // 平行載入二十二縣市即時濕度。
        async let cwaTask: Void = loadCWAData() // 平行載入中央氣象署地震與颱風資料。
        _ = await (humidityTask, cwaTask) // 等待兩組互不依賴的地圖資料完成。
    } // 結束儀表板載入函式。
    func loadCWAData() async { // 載入中央氣象署地震與颱風資料。
        guard APIConfig.hasCWAKey else { cwaStatusMessage = "請在 APIConfig.swift 填入中央氣象署 Open Data 授權碼"; return } // 尚未設定授權碼時顯示非阻斷提示。
        cwaStatusMessage = nil // 清除先前中央氣象署狀態提示。
        async let earthquakeResult = try? cwaService.earthquakes() // 平行查詢最近顯著有感地震。
        async let typhoonResult = try? cwaService.typhoons() // 平行查詢目前熱帶氣旋路徑。
        let loadedEarthquakes = await earthquakeResult ?? [] // 取得成功解析的地震資料或空陣列。
        let loadedTyphoons = await typhoonResult ?? [] // 取得成功解析的颱風資料或空陣列。
        earthquakes = loadedEarthquakes // 將地震事件更新到滿版地圖。
        typhoons = loadedTyphoons // 將颱風路徑更新到滿版地圖。
        if let latest = loadedEarthquakes.first { await NotificationManager.shared.notifyIfNew(latest) } // 讓最新且不同於上次的地震觸發本機通知。
        if loadedEarthquakes.isEmpty && loadedTyphoons.isEmpty { cwaStatusMessage = "中央氣象署目前無可顯示資料，或授權碼尚未生效" } // 無任何資料時提供可理解的狀態提示。
    } // 結束中央氣象署資料載入函式。
    func loadHumidityMap() async { // 載入所有台灣取樣點的濕度。
        guard APIConfig.hasOpenWeatherKey else { errorMessage = localizer.text(.missingWeatherKey); return } // 未填金鑰時停止請求並顯示提示。
        isLoadingMap = true // 將地圖設為載入狀態。
        errorMessage = nil // 清除先前錯誤。
        let currentLanguage = language // 保存本次請求使用的語言。
        let service = weatherService // 建立可傳入工作群組的服務副本。
        let results = await withTaskGroup(of: HumiditySample?.self) { group in // 平行查詢各取樣點並收集可用結果。
            for location in TaiwanLocation.samples { // 逐一處理所有台灣取樣點。
                group.addTask { // 為每個取樣點加入獨立非同步工作。
                    guard let weather = try? await service.weather(latitude: location.latitude, longitude: location.longitude, language: currentLanguage) else { return nil } // 查詢單點天氣並略過失敗點。
                    return HumiditySample(coordinate: CLLocationCoordinate2D(latitude: location.latitude, longitude: location.longitude), humidity: weather.main.humidity) // 將回應轉成地圖濕度取樣。
                } // 結束單點查詢工作。
            } // 結束取樣點迴圈。
            var samples: [HumiditySample] = [] // 建立本次成功結果集合。
            for await sample in group { if let sample { samples.append(sample) } } // 逐一收集成功完成的濕度取樣。
            return samples // 回傳所有成功結果。
        } // 結束平行工作群組。
        humiditySamples = results // 將完成的濕度結果更新至地圖。
        isLoadingMap = false // 結束地圖載入狀態。
        if results.isEmpty { errorMessage = localizer.text(.requestFailed) } // 全部請求失敗時顯示錯誤。
    } // 結束濕度地圖載入函式。
    func select(coordinate: CLLocationCoordinate2D) async { // 查詢使用者長按座標的完整天氣。
        guard APIConfig.hasOpenWeatherKey else { errorMessage = localizer.text(.missingWeatherKey); return } // 未填金鑰時停止查詢並顯示提示。
        isLoadingDetail = true // 將詳細資訊設為載入狀態。
        selectedWeather = nil // 清除先前選取的天氣。
        errorMessage = nil // 清除先前錯誤。
        do { // 開始執行可能失敗的 OpenWeather 網路請求。
            let weather = try await weatherService.weather(latitude: coordinate.latitude, longitude: coordinate.longitude, language: language) // 查詢點擊座標的 OpenWeather 資料。
            selectedWeather = DetailWeather(coordinate: coordinate, response: weather) // 先顯示已成功取得的詳細天氣，避免 Gemini 失敗阻擋面板。
            isLoadingDetail = false // 在 OpenWeather 詳細資料完成後立即結束載入狀態且不自動呼叫 Gemini。
        } catch { // 僅捕捉 OpenWeather 詳細資料查詢錯誤。
            isLoadingDetail = false // 在顯示 OpenWeather 錯誤前結束載入狀態。
            errorMessage = "\(localizer.text(.requestFailed))：\(error.localizedDescription)" // 將 OpenWeather 錯誤轉成目前語言可理解的訊息。
        } // 結束 OpenWeather 錯誤處理。
    } // 結束座標查詢函式。
    func loadCurrentLocation(coordinate: CLLocationCoordinate2D) async { // 查詢並顯示使用者目前定位位置的天氣。
        if let previous = currentLocationWeather?.coordinate, abs(previous.latitude - coordinate.latitude) < 0.001, abs(previous.longitude - coordinate.longitude) < 0.001 { return } // 相同定位結果不重複呼叫 OpenWeather。
        mapFocusCoordinate = coordinate // 將地圖重新置中到目前位置。
        guard APIConfig.hasOpenWeatherKey else { return } // 未設定 OpenWeather 金鑰時只保留定位座標。
        do { // 執行目前位置天氣查詢。
            let weather = try await weatherService.weather(latitude: coordinate.latitude, longitude: coordinate.longitude, language: language) // 取得定位位置的即時天氣。
            let detail = DetailWeather(coordinate: coordinate, response: weather) // 將回應與定位座標組合成目前位置詳細資料。
            currentLocationWeather = detail // 將目前位置天氣更新到上方資訊區。
            currentLocationExplanation = localWeatherFallback(for: weather) // 先立即顯示可靠的本機摘要，不讓伺服器模型阻擋天氣畫面。
            Task { await requestCurrentLocationExplanation(for: detail) } // 模型回覆改為背景更新，使用者不需等待生成。
        } catch { // 捕捉定位位置的天氣查詢錯誤。
            errorMessage = "\(localizer.text(.requestFailed))：\(error.localizedDescription)" // 顯示目前位置天氣載入失敗原因。
        } // 結束目前位置天氣錯誤處理。
    } // 結束目前位置天氣查詢函式。
    func requestCurrentLocationExplanation(for detail: DetailWeather) async { // 為目前定位位置的天氣產生簡短 Gemini 說明。
        let cacheKey = "\(String(format: "%.3f", detail.coordinate.latitude)),\(String(format: "%.3f", detail.coordinate.longitude))-\(detail.response.main.temp)-\(detail.response.main.humidity)-\(language.rawValue)" // 以位置、天氣與語言建立快取鍵值。
        if let cached = geminiCache[cacheKey] { currentLocationExplanation = cached; return } // 已有相同定位天氣說明時直接使用快取且不發送 API 請求。
        isLoadingGemini = true // 顯示目前位置天氣說明正在產生。
        currentLocationExplanation = localWeatherFallback(for: detail.response) // 背景生成期間持續顯示即時本機建議。
        do { // 執行具有重試與備援模型的 Gemini 請求。
            let result = try await geminiService.advice(for: detail.response, language: language).trimmingCharacters(in: .whitespacesAndNewlines) // 將目前定位天氣送給 Gemini 並移除回覆多餘換行。
            let completeResult = result.count >= 10 ? result : localWeatherFallback(for: detail.response) // 回覆異常過短時改用完整的本機天氣摘要避免只顯示地名。
            geminiCache[cacheKey] = completeResult // 保存成功且完整的簡短說明供相同天氣重複查看。
            currentLocationExplanation = completeResult // 將約三十字簡短說明更新到目前位置資訊區。
        } catch { // 捕捉 Gemini 503、額度或金鑰錯誤。
            currentLocationExplanation = localWeatherFallback(for: detail.response) // 模型逾時或失敗時保留完整的本機天氣與穿搭建議。
        } // 結束 Gemini 錯誤處理。
        isLoadingGemini = false // 結束 Gemini 建議載入狀態。
    } // 結束目前位置 Gemini 天氣說明函式。
    private func localWeatherFallback(for weather: WeatherResponse) -> String { // 建立 Gemini 回覆異常時可完整顯示的本機天氣摘要。
        let place = weather.name.isEmpty ? (language == .traditionalChinese ? "目前位置" : "Your location") : weather.name // 取得 OpenWeather 地名或目前位置備援名稱。
        let description = weather.weather.first?.description ?? (language == .traditionalChinese ? "天氣穩定" : "stable weather") // 取得天氣狀況或使用安全備援文字。
        if language == .traditionalChinese { return "\(place)目前\(description)，約\(Int(weather.main.temp.rounded()))°C、濕度\(weather.main.humidity)%，建議穿透氣上衣並備薄外套。" } // 回傳約三十至四十字且包含穿搭建議的繁體中文摘要。
        return "\(place) is \(description) at \(Int(weather.main.temp.rounded()))°C with \(weather.main.humidity)% humidity; wear breathable layers and bring a light jacket." // 回傳包含穿搭建議的精簡英文摘要。
    } // 結束本機天氣摘要函式。
    func switchLanguage(to newLanguage: AppLanguage) async { // 切換語言並重新取得本地化資料。
        guard language != newLanguage else { return } // 語言相同時不重複載入。
        language = newLanguage // 更新目前語言。
        currentLocationWeather = nil // 清除舊語言的定位天氣讓相同座標可以重新查詢。
        currentLocationExplanation = "" // 清除舊語言的 Gemini 簡短說明。
        await loadHumidityMap() // 以新語言重新載入濕度資料。
    } // 結束語言切換函式。
} // 結束畫面模型。
