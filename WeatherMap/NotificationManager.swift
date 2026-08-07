import Foundation // 匯入 Foundation，提供偏好設定與字串功能。
import UserNotifications // 匯入 UserNotifications，提供地震本機通知能力。
@MainActor // 確保通知權限與狀態操作在主執行緒執行。
final class NotificationManager: NSObject, UNUserNotificationCenterDelegate { // 管理地震通知權限、新事件判斷與前景通知顯示。
    static let shared = NotificationManager() // 建立供整個 App 共用的通知管理器。
    private let latestKey = "latestNotifiedEarthquakeID" // 定義保存最近地震識別碼的偏好設定鍵值。
    private override init() { super.init(); UNUserNotificationCenter.current().delegate = self } // 限制外部建立實例並讓 App 開啟時也能顯示地震橫幅。
    func requestAuthorization() async { // 向使用者請求顯示通知的權限。
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) // 請求提示、聲音與角標通知權限。
    } // 結束通知權限請求函式。
    func notifyIfNew(_ earthquake: EarthquakeEvent) async { // 在偵測到新的最新地震時排程通知。
        let previousID = UserDefaults.standard.string(forKey: latestKey) // 讀取上次已處理的最新地震識別碼。
        UserDefaults.standard.set(earthquake.id, forKey: latestKey) // 保存本次最新地震識別碼供下次比較。
        guard let previousID, previousID != earthquake.id else { return } // 首次同步只建立基準且相同地震不重複通知。
        let content = UNMutableNotificationContent() // 建立可變更的地震通知內容。
        content.title = "中央氣象署地震資訊 M\(String(format: "%.1f", earthquake.magnitude))" // 以地震規模建立通知標題。
        content.body = earthquake.reportContent.isEmpty ? "\(earthquake.originTime) \(earthquake.location)" : earthquake.reportContent // 使用完整報告或時間地點作為通知內容。
        content.sound = .default // 使用系統預設通知聲音提醒使用者。
        content.badge = 1 // 在 App 圖示顯示角標提醒使用者尚有新地震資訊。
        let request = UNNotificationRequest(identifier: "earthquake-\(earthquake.id)", content: content, trigger: nil) // 建立立即顯示且可避免重複的通知請求。
        try? await UNUserNotificationCenter.current().add(request) // 將地震通知交給系統排程顯示。
    } // 結束新地震通知函式。
    func scheduleTravelAdvice(tripDayID: Int, tripName: String, tripDate: String, advice: AdvicePayload) async throws {
        await requestAuthorization()
        let identifier = "travel-advice-\(tripDayID)"
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [identifier])
        let content = UNMutableNotificationContent()
        content.title = "\(tripName)・今日穿搭與行程提醒"
        content.subtitle = advice.weatherSummary
        content.body = "穿搭：\(advice.outfitAdvice)\n攜帶：\(advice.packingAdvice)\n注意：\(advice.warningAdvice)"
        content.sound = .default
        content.userInfo = ["tripDayID": tripDayID]
        let dateFormatter = DateFormatter(); dateFormatter.locale = Locale(identifier: "en_US_POSIX"); dateFormatter.timeZone = .current; dateFormatter.dateFormat = "yyyy-MM-dd"
        guard let date = dateFormatter.date(from: tripDate) else { throw ServiceError.serverMessage("旅遊日期格式錯誤") }
        let calendar = Calendar.current
        let todayStart = calendar.startOfDay(for: Date()), targetStart = calendar.startOfDay(for: date)
        let trigger: UNNotificationTrigger?
        if targetStart <= todayStart {
            trigger = UNTimeIntervalNotificationTrigger(timeInterval: 2, repeats: false)
        } else {
            var components = calendar.dateComponents([.year, .month, .day], from: date); components.hour = 7; components.minute = 0
            trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        }
        try await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: identifier, content: content, trigger: trigger))
    }
    func scheduleTravelFallback(tripDayID: Int, tripName: String, tripDate: String) async {
        let identifier = "travel-advice-\(tripDayID)"
        let pending = await UNUserNotificationCenter.current().pendingNotificationRequests()
        guard !pending.contains(where: { $0.identifier == identifier }) else { return }
        let formatter = DateFormatter(); formatter.locale = Locale(identifier: "en_US_POSIX"); formatter.dateFormat = "yyyy-MM-dd"
        guard let date = formatter.date(from: tripDate), Calendar.current.startOfDay(for: date) >= Calendar.current.startOfDay(for: Date()) else { return }
        let content = UNMutableNotificationContent(); content.title = "今天是\(tripName)"; content.body = "出發前查看今日景點天氣與穿搭建議，記得攜帶行程需要的物品。"; content.sound = .default
        var components = Calendar.current.dateComponents([.year,.month,.day], from: date); components.hour = 7
        try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: identifier, content: content, trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false)))
    }
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions { // 決定 App 正在前景時如何呈現新地震通知。
        return [.banner, .sound, .badge, .list] // 在前景同樣顯示橫幅、聲音、通知中心項目與角標。
    } // 結束前景地震通知呈現設定。
} // 結束通知管理器。
