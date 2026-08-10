import SwiftUI // 提供行程 PDF 產生與分享所需的畫面型別。
import UIKit

enum TripPDFExporter {
    @MainActor static func create(trip: Trip, days: [TripDay]) throws -> URL {
        let page = CGRect(x: 0, y: 0, width: 595, height: 842), margin: CGFloat = 44
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(safe(trip.name))-行程.pdf")
        let renderer = UIGraphicsPDFRenderer(bounds: page)
        try renderer.writePDF(to: url) { context in
            var y: CGFloat = margin
            func newPage() { context.beginPage(); y = margin }
            func text(_ value: String, font: UIFont, color: UIColor = .label, gap: CGFloat = 8) {
                let style = NSMutableParagraphStyle(); style.lineBreakMode = .byWordWrapping; style.lineSpacing = 3
                let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color, .paragraphStyle: style]
                let size = (value as NSString).boundingRect(with: CGSize(width: page.width - margin * 2, height: .greatestFiniteMagnitude), options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: attributes, context: nil).integral
                if y + size.height > page.height - margin { newPage() }
                (value as NSString).draw(in: CGRect(x: margin, y: y, width: page.width - margin * 2, height: size.height), withAttributes: attributes); y += size.height + gap
            }
            newPage(); text("TravelMap 旅遊行程", font: .boldSystemFont(ofSize: 15), color: .systemGreen, gap: 18); text(trip.name, font: .boldSystemFont(ofSize: 30)); text("\(trip.startDate) - \(trip.endDate)", font: .systemFont(ofSize: 14), color: .secondaryLabel, gap: 16)
            if let description = trip.description, !description.isEmpty { text(description, font: .systemFont(ofSize: 14), gap: 22) }
            for day in days.sorted(by: { $0.dayNumber < $1.dayNumber }) {
                if y > page.height - 180 { newPage() }
                text("Day \(day.dayNumber)  \(day.title ?? "")", font: .boldSystemFont(ofSize: 21), color: .systemBlue, gap: 3); text(day.tripDate, font: .systemFont(ofSize: 12), color: .secondaryLabel, gap: 12)
                for location in (day.locations ?? []).sorted(by: { $0.visitOrder < $1.visitOrder }) {
                    text("\(location.visitOrder). \(time(location.arrivalTime))-\(time(location.departureTime))  \(location.placeName)", font: .boldSystemFont(ofSize: 14), gap: 3)
                    let detail = [location.address, location.transportType.map { "交通：\($0)" }, location.note].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: "\n")
                    if !detail.isEmpty { text(detail, font: .systemFont(ofSize: 11), color: .darkGray, gap: 10) }
                }
                if let advice = day.advice { text("當天行程提醒", font: .boldSystemFont(ofSize: 15), color: .systemIndigo, gap: 5); text([advice.weatherSummary.map { "天氣重點：\($0)" }, advice.outfitAdvice.map { "穿搭：\($0)" }, advice.packingAdvice.map { "攜帶：\($0)" }, advice.warningAdvice.map { "注意：\($0)" }].compactMap { $0 }.joined(separator: "\n"), font: .systemFont(ofSize: 11), gap: 18) }
            }
            text("由 TravelMap 產生", font: .systemFont(ofSize: 10), color: .tertiaryLabel)
        }
        return url
    }
    private static func time(_ value: String?) -> String { value.map { String($0.prefix(5)) } ?? "--:--" }
    private static func safe(_ value: String) -> String { value.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-") }
}

struct ActivityShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController { UIActivityViewController(activityItems: items, applicationActivities: nil) }
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
