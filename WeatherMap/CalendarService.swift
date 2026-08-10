import EventKit // 提供行事曆權限、事件建立與儲存功能。
import Foundation

enum CalendarError: LocalizedError {
    case denied, invalidTime
    var errorDescription: String? { self == .denied ? "未取得行事曆權限" : "景點日期或時間格式錯誤" }
}

@MainActor
final class CalendarService {
    static let shared = CalendarService()
    private let store = EKEventStore()
    private init() {}

    func add(_ locations: [TripLocation], date: String, tripName: String) async throws {
        guard try await store.requestFullAccessToEvents() else { throw CalendarError.denied }
        guard let calendar = store.defaultCalendarForNewEvents else { throw CalendarError.denied }
        for location in locations {
            guard let start = combined(date, location.arrivalTime), let end = combined(date, location.departureTime), end > start else { throw CalendarError.invalidTime }
            let url = URL(string: "weathermap://trip-location/\(location.id)")!
            let existing = store.events(matching: store.predicateForEvents(withStart: start.addingTimeInterval(-1), end: end.addingTimeInterval(1), calendars: [calendar])).contains { $0.url == url && $0.startDate == start && $0.endDate == end }
            guard !existing else { continue }
            let event = EKEvent(eventStore: store)
            event.calendar = calendar; event.title = location.placeName; event.startDate = start; event.endDate = end
            event.location = location.address
            event.notes = [tripName, location.transportType.map { "交通：\($0)" }, location.note].compactMap { $0 }.joined(separator: "\n")
            event.url = url
            try store.save(event, span: .thisEvent)
        }
    }

    private func combined(_ date: String, _ time: String?) -> Date? {
        guard let time else { return nil }
        let formatter = DateFormatter(); formatter.locale = Locale(identifier: "en_US_POSIX"); formatter.timeZone = .current; formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return formatter.date(from: "\(date) \(String(time.prefix(8)))")
    }
}
