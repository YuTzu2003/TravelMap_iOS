import Foundation // 匯入 Foundation，提供字串等基礎型別。
enum APIConfig { // 集中管理外部服務的設定值。
    static let backendBaseURL = URL(string: "http://YOUR_BACKEND_IP:8000")! // 所有帳號與旅程資料只透過 FastAPI 存取。
    static let openWeatherAPIKey = "" // 儲存 OpenWeather API 金鑰以供天氣與濕度查詢使用。
    static let cwaAPIKey = "" // 預留中央氣象署地震與颱風資料所需的授權碼。
    static let travelAIBaseURL = URL(string: "http://YOUR_TRAVEL_AI_IP:11434")!
    static let travelAIModelName = "gemma4:26b"
    static var hasOpenWeatherKey: Bool { !openWeatherAPIKey.isEmpty } // 判斷 OpenWeather 金鑰是否已設定且可供請求使用。
    static var hasCWAKey: Bool { !cwaAPIKey.isEmpty } // 判斷中央氣象署授權碼是否已由使用者填入。
} // 結束 API 設定宣告。
