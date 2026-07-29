import Foundation // 匯入 Foundation，提供 ObservableObject 所需基礎支援。
enum AppLanguage: String, CaseIterable { // 定義應用程式支援的語言。
    case traditionalChinese = "zh_tw" // 表示繁體中文。
    case english = "en" // 表示英文。
} // 結束語言列舉。
enum TextKey: String { // 定義畫面會使用的文字鍵值。
    case title, greeting, subtitle, instruction, humidityMap, humidityLegend, low, high, openWeatherDetails, loadingMap, loadingDetail, location, condition, temperature, feelsLike, humidity, windSpeed, advice, weatherExplanation, clothingAdvice, outingAdvice, missingWeatherKey, missingGeminiKey, geminiUnavailable, requestFailed, retry, close, chinese, english // 集中列出所有介面文字鍵值。
} // 結束文字鍵值列舉。
struct Localizer { // 提供不重新啟動 App 即可切換語言的文字查詢。
    let language: AppLanguage // 儲存目前選用的語言。
    func text(_ key: TextKey) -> String { // 依語言與鍵值回傳對應文字。
        Self.values[language]?[key] ?? key.rawValue // 找不到翻譯時以鍵值本身作為備援。
    } // 結束文字查詢函式。
    static let values: [AppLanguage: [TextKey: String]] = [ // 建立雙語文字表。
        .traditionalChinese: [.title: "WEATHERMAP", .greeting: "早安，今天想去哪裡？", .subtitle: "查看全台即時濕度與天氣", .instruction: "點擊地圖任意縣市，查看 OpenWeather 詳細資料", .humidityMap: "台灣縣市濕度地圖", .humidityLegend: "縣市濕度深淺", .low: "低", .high: "高", .openWeatherDetails: "OPENWEATHER 即時資料", .loadingMap: "正在載入各地濕度…", .loadingDetail: "正在查詢天氣與產生建議…", .location: "地區", .condition: "天氣狀況", .temperature: "目前溫度", .feelsLike: "體感溫度", .humidity: "濕度", .windSpeed: "風速", .advice: "Gemini 天氣建議", .weatherExplanation: "天氣說明", .clothingAdvice: "穿著建議", .outingAdvice: "外出建議", .missingWeatherKey: "請先在 APIConfig.swift 填入 OpenWeather API Key。", .missingGeminiKey: "請在 APIConfig.swift 填入 Gemini API Key 後取得智慧建議。", .geminiUnavailable: "OpenWeather 詳細資料已載入；Gemini 建議服務暫時無法使用，請稍後再試。", .requestFailed: "資料取得失敗", .retry: "重試", .close: "關閉", .chinese: "繁中", .english: "EN"], // 提供繁體中文翻譯。
        .english: [.title: "WEATHERMAP", .greeting: "Good morning, where to today?", .subtitle: "Live humidity and weather across Taiwan", .instruction: "Tap any county for OpenWeather details", .humidityMap: "Taiwan County Humidity Map", .humidityLegend: "County humidity intensity", .low: "Low", .high: "High", .openWeatherDetails: "LIVE OPENWEATHER DATA", .loadingMap: "Loading regional humidity…", .loadingDetail: "Fetching weather and generating advice…", .location: "Location", .condition: "Conditions", .temperature: "Temperature", .feelsLike: "Feels like", .humidity: "Humidity", .windSpeed: "Wind speed", .advice: "Gemini Weather Advice", .weatherExplanation: "Weather", .clothingAdvice: "What to wear", .outingAdvice: "Going out", .missingWeatherKey: "Add your OpenWeather API key in APIConfig.swift first.", .missingGeminiKey: "Add your Gemini API key in APIConfig.swift to receive smart advice.", .geminiUnavailable: "OpenWeather details are available; Gemini advice is temporarily unavailable. Please try again later.", .requestFailed: "Unable to load data", .retry: "Retry", .close: "Close", .chinese: "繁中", .english: "EN"], // 提供英文翻譯。
    ] // 結束雙語文字表。
} // 結束本地化工具。
