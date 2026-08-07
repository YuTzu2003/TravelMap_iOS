import SwiftUI

struct TripsView: View {
    @State private var trips: [Trip] = []
    @State private var showingNew = false
    @State private var error: String?
    var body: some View {
        Group { if trips.isEmpty { ContentUnavailableView("開始規劃第一趟旅程", systemImage: "suitcase.rolling.fill", description: Text("點右上角 ＋，設定日期後會自動建立 Day 1、Day 2…")) } else { List {
            Section { ForEach(trips) { trip in NavigationLink(value: trip.id) {
                HStack(spacing: 16) {
                    Image(systemName: statusIcon(trip)).font(.title2).frame(width: 52, height: 52).background(statusColor(trip).opacity(0.14), in: RoundedRectangle(cornerRadius: 15)).foregroundStyle(statusColor(trip))
                    VStack(alignment: .leading, spacing: 7) { Text(trip.name).font(.headline); Label("\(trip.startDate) ～ \(trip.endDate)", systemImage: "calendar").font(.caption).foregroundStyle(.secondary); if let description = trip.description, !description.isEmpty { Text(description).font(.caption).foregroundStyle(.secondary).lineLimit(1) } }
                }.padding(.vertical, 6)
            } }.onDelete { offsets in Task { await remove(offsets) } } } header: { Text("共 \(trips.count) 個旅程") }
        }.listStyle(.insetGrouped) } }
        .navigationTitle("我的旅程")
        .navigationDestination(for: Int.self) { TripDetailView(tripID: $0) }
        .toolbar { Button { showingNew = true } label: { Image(systemName: "plus") } }
        .sheet(isPresented: $showingNew) { NewTripView { showingNew = false; await load() } }
        .task { await load() }
        .refreshable { await load() }
        .alert("載入失敗", isPresented: .constant(error != nil)) { Button("關閉") { error = nil } } message: { Text(error ?? "") }
    }
    private func load() async { do { let summaries: [Trip] = try await TravelAPI.shared.request("trips"); trips = summaries; for trip in summaries { let detail: Trip = try await TravelAPI.shared.request("trips/\(trip.id)"); for day in detail.days ?? [] { await NotificationManager.shared.scheduleTravelFallback(tripDayID: day.id, tripName: trip.name, tripDate: day.tripDate) } } } catch { self.error = error.localizedDescription } }
    private func remove(_ offsets: IndexSet) async {
        for index in offsets { do { try await TravelAPI.shared.delete("trips/\(trips[index].id)") } catch { self.error = error.localizedDescription } }
        await load()
    }
    private func statusColor(_ trip: Trip) -> Color { guard let start = date(trip.startDate), let end = date(trip.endDate) else { return .blue }; if Date() < start { return .indigo }; if Date() > Calendar.current.date(byAdding: .day, value: 1, to: end)! { return .gray }; return .green }
    private func statusIcon(_ trip: Trip) -> String { let color = statusColor(trip); return color == .green ? "airplane.departure" : color == .gray ? "checkmark.circle.fill" : "map.fill" }
    private func date(_ value: String) -> Date? { let formatter = DateFormatter(); formatter.locale = Locale(identifier: "en_US_POSIX"); formatter.dateFormat = "yyyy-MM-dd"; return formatter.date(from: value) }
}

private struct NewTripView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var description = ""
    @State private var start = Date()
    @State private var end = Date()
    @State private var error: String?
    let completed: () async -> Void
    var body: some View {
        NavigationStack { Form { TextField("旅程名稱", text: $name); DatePicker("開始日期", selection: $start, displayedComponents: .date); DatePicker("結束日期", selection: $end, in: start..., displayedComponents: .date); TextField("說明", text: $description, axis: .vertical) }
            .navigationTitle("新增旅程").toolbar { ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }; ToolbarItem(placement: .confirmationAction) { Button("建立") { Task { await save() } }.disabled(name.isEmpty) } }
            .alert("建立失敗", isPresented: .constant(error != nil)) { Button("關閉") { error = nil } } message: { Text(error ?? "") }
        }
    }
    private func save() async {
        let formatter = DateFormatter(); formatter.dateFormat = "yyyy-MM-dd"
        let body: [String: String] = ["trip_name": name, "start_date": formatter.string(from: start), "end_date": formatter.string(from: end), "description": description]
        do { let _: Trip = try await TravelAPI.shared.request("trips", method: "POST", body: body); await completed(); dismiss() } catch { self.error = error.localizedDescription }
    }
}

struct TripDetailView: View {
    let tripID: Int
    @State private var trip: Trip?
    @State private var error: String?
    @State private var pdfURL: URL?
    @State private var isCreatingPDF = false
    var body: some View {
        Group {
            if let trip { List { Section { VStack(alignment: .leading, spacing: 8) { Label("\(trip.startDate) ～ \(trip.endDate)", systemImage: "calendar").font(.subheadline); if let description = trip.description, !description.isEmpty { Text(description).foregroundStyle(.secondary) } }.padding(.vertical, 6) }; Section("每日行程") { ForEach(trip.days ?? []) { day in NavigationLink { TripDayView(dayID: day.id, tripName: trip.name) } label: { HStack(spacing: 14) { Text("\(day.dayNumber)").font(.headline).frame(width: 38, height: 38).background(Color.blue.gradient, in: Circle()).foregroundStyle(.white); VStack(alignment: .leading) { Text(day.title ?? "Day \(day.dayNumber)").font(.headline); Text(day.tripDate).font(.caption).foregroundStyle(.secondary) }; Spacer() } } } } }.listStyle(.insetGrouped) }
            else { ProgressView() }
        }.navigationTitle(trip?.name ?? "旅程").toolbar { if let trip { Menu { Button("整趟加入行事曆", systemImage: "calendar.badge.plus") { Task { await addTripToCalendar(trip) } }; Button("分享 PDF 行程", systemImage: "square.and.arrow.up") { Task { await sharePDF(trip) } } } label: { if isCreatingPDF { ProgressView() } else { Image(systemName: "ellipsis.circle") } } } }.task { await load() }.sheet(item: $pdfURL) { url in ActivityShareSheet(items: [url]) }
    }
    private func load() async { do { trip = try await TravelAPI.shared.request("trips/\(tripID)") } catch { self.error = error.localizedDescription } }
    private func addTripToCalendar(_ trip: Trip) async {
        do {
            for day in trip.days ?? [] { let detail: TripDay = try await TravelAPI.shared.request("trip-days/\(day.id)"); try await CalendarService.shared.add(detail.locations ?? [], date: detail.tripDate, tripName: trip.name) }
        } catch { self.error = error.localizedDescription }
    }
    private func sharePDF(_ trip: Trip) async { isCreatingPDF = true; defer { isCreatingPDF = false }; do { var details: [TripDay] = []; for day in trip.days ?? [] { let detail: TripDay = try await TravelAPI.shared.request("trip-days/\(day.id)"); details.append(detail) }; pdfURL = try TripPDFExporter.create(trip: trip, days: details) } catch { self.error = error.localizedDescription } }
}

extension URL: @retroactive Identifiable { public var id: String { absoluteString } }
