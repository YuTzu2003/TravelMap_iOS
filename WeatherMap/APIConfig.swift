import Foundation // 匯入 Foundation，提供字串等基礎型別。
enum APIConfig { // 集中管理外部服務的設定值。
    static let openWeatherAPIKey = "" // 儲存 OpenWeather API 金鑰以供天氣與濕度查詢使用。
    static let geminiAPIKey = "" // 儲存 Gemini API 金鑰以供智慧天氣建議使用。
    static let cwaAPIKey = "" // 預留中央氣象署地震與颱風資料所需的授權碼。
    static let geminiModelName = "gemini-2.5-flash" // 使用官方穩定且支援文字生成的 Gemini 模型名稱。
    static let geminiFallbackModelName = "gemini-2.5-flash-lite" // 指定主要模型持續忙碌時使用的輕量備援模型。
    static var hasOpenWeatherKey: Bool { !openWeatherAPIKey.isEmpty } // 判斷 OpenWeather 金鑰是否已設定且可供請求使用。
    static var hasGeminiKey: Bool { !geminiAPIKey.isEmpty } // 判斷 Gemini 金鑰是否已設定且可供請求使用。
    static var hasCWAKey: Bool { !cwaAPIKey.isEmpty } // 判斷中央氣象署授權碼是否已由使用者填入。
} // 結束 API 設定宣告。
