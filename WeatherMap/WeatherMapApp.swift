import SwiftUI // 匯入 SwiftUI，提供應用程式生命週期與畫面建構能力。
@main // 標記此型別為應用程式的進入點。
struct WeatherMapApp: App { // 宣告 WeatherMap 天氣地圖應用程式。
    var body: some Scene { // 定義應用程式所包含的場景。
        WindowGroup { // 建立主要視窗群組。
            ContentView() // 顯示根畫面。
        } // 結束主要視窗群組。
    } // 結束場景內容。
} // 結束應用程式宣告。
