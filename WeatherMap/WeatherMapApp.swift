import SwiftUI // 匯入 SwiftUI，提供應用程式生命週期與畫面建構能力。
@main // 標記此型別為應用程式的進入點。
struct WeatherMapApp: App { // 宣告 WeatherMap 天氣地圖應用程式。
    @StateObject private var session = AuthSession()
    var body: some Scene { // 定義應用程式所包含的場景。
        WindowGroup { // 建立主要視窗群組。
            AppRootView().environmentObject(session) // 依登入狀態顯示帳號或主功能。
        } // 結束主要視窗群組。
    } // 結束場景內容。
} // 結束應用程式宣告。
