import SwiftUI // 提供單日行程時間軸、景點搜尋與天氣建議介面。
import CoreLocation

struct TripDayView: View {
    let dayID: String
    let tripName: String
    @State private var day: TripDay?
    @State private var showingSearch = false
    @State private var error: String?
    @State private var isPreparingReminder = false
    @State private var selectedLocation: TripLocation?
    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                if let day {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(day.title ?? "Day \(day.dayNumber)").font(.title.bold())
                        HStack { Label(day.tripDate, systemImage: "calendar"); Spacer(); Label("\(day.locations?.count ?? 0) 個景點", systemImage: "mappin.and.ellipse") }.font(.subheadline).foregroundStyle(.secondary)
                    }.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 20)
                    RouteMapView(locations: day.locations ?? []) { selectedLocation = $0 }.frame(height: 270).clipShape(RoundedRectangle(cornerRadius: 22)).overlay { RoundedRectangle(cornerRadius: 22).stroke(Color.blue.opacity(0.18)) }.shadow(color: .blue.opacity(0.12), radius: 14, y: 7).padding(.horizontal)
                    HStack {
                        Button("搜尋並加入景點", systemImage: "plus.circle.fill") { showingSearch = true }
                        Spacer()
                        Menu("行程操作", systemImage: "ellipsis.circle") {
                            Button("顯示在首頁地圖", systemImage: "map.fill") { HomeItinerarySelection.save(dayID: day.id, tripName: tripName) }
                            Button("當天加入行事曆", systemImage: "calendar.badge.plus") { Task { await addCalendar(day) } }
                        }
                    }.padding(.horizontal)
                    VStack(alignment: .leading, spacing: 0) {
                        Text("當日時間軸").font(.title3.bold()).padding(.bottom, 12)
                        ForEach(Array((day.locations ?? []).sorted { $0.visitOrder < $1.visitOrder }.enumerated()), id: \.element.id) { index, location in
                            timelineCard(location, day: day, isLast: index == (day.locations?.count ?? 0) - 1)
                        }
                    }.padding(18).background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 24)).padding(.horizontal)
                    adviceView(day.advice)
                    if isPreparingReminder { Label("正在自動準備當天穿搭與天氣通知…", systemImage: "bell.badge").font(.footnote).foregroundStyle(.secondary).padding(.horizontal) }
                } else { ProgressView() }
            }.padding(.vertical)
        }
        .navigationTitle("當日行程").navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showingSearch) { PlaceSearchView(dayID: dayID, nextOrder: (day?.locations?.count ?? 0) + 1, previousLocation: day?.locations?.max(by: { $0.visitOrder < $1.visitOrder })) { showingSearch = false; await load() } }
        .sheet(item: $selectedLocation) { location in PlaceInformationView(location: location) }
        .task { await load(); await prepareDailyReminderIfNeeded() }
        .alert("操作失敗", isPresented: .constant(error != nil)) { Button("關閉") { error = nil } } message: { Text(error ?? "") }
    }
    private func shortTime(_ value: String?) -> String { value.map { String($0.prefix(5)) } ?? "--:--" }
    @ViewBuilder private func adviceView(_ advice: DailyTravelAdvice?) -> some View {
        if let advice {
            VStack(alignment: .leading, spacing: 14) {
                HStack { Image(systemName: "bell.badge.fill").foregroundStyle(.orange); Text("當天行程提醒").font(.title3.bold()); Spacer(); Text("天氣自動整理").font(.caption).foregroundStyle(.secondary) }
                HStack(alignment: .top, spacing: 12) { Image(systemName: "cloud.sun.fill").font(.title2).symbolRenderingMode(.palette).foregroundStyle(.white, .yellow); VStack(alignment: .leading, spacing: 4) { Text("天氣重點").font(.caption.bold()).foregroundStyle(.white.opacity(0.8)); Text(advice.weatherSummary ?? "尚無天氣摘要").font(.headline).fixedSize(horizontal: false, vertical: true) } }.frame(maxWidth: .infinity, alignment: .leading).padding(16).foregroundStyle(.white).background(LinearGradient(colors: [.blue, .cyan], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 16))
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) { adviceCard("穿搭", advice.outfitAdvice, "tshirt.fill", .orange); adviceCard("攜帶物品", advice.packingAdvice, "backpack.fill", .green); adviceCard("注意事項", advice.warningAdvice, "exclamationmark.triangle.fill", .red).gridCellColumns(2) }
            }.padding(16).background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 22)).padding(.horizontal)
        }
    }
    private func adviceCard(_ title: String, _ text: String?, _ icon: String, _ color: Color) -> some View { VStack(alignment: .leading, spacing: 8) { Image(systemName: icon).foregroundStyle(color); Text(title).font(.caption.bold()).foregroundStyle(.secondary); Text(text ?? "—").font(.subheadline).fixedSize(horizontal: false, vertical: true) }.frame(maxWidth: .infinity, minHeight: 100, alignment: .topLeading).padding(13).background(Color(uiColor: .systemBackground), in: RoundedRectangle(cornerRadius: 15)) }
    private func timelineCard(_ location: TripLocation, day: TripDay, isLast: Bool) -> some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(spacing: 0) { Text("\(location.visitOrder)").font(.caption.bold()).foregroundStyle(.white).frame(width: 34, height: 34).background(Color.blue.gradient, in: Circle()); if !isLast { Rectangle().fill(Color.blue.opacity(0.35)).frame(width: 3, height: 92) } }
            VStack(alignment: .leading, spacing: 9) {
                HStack(alignment: .top) { VStack(alignment: .leading, spacing: 4) { Text(location.placeName).font(.headline); Label("\(shortTime(location.arrivalTime)) – \(shortTime(location.departureTime))", systemImage: "clock.fill").font(.caption.bold()).foregroundStyle(.blue) }; Spacer(); Menu { Button("查看店家資訊", systemImage: "info.circle") { selectedLocation = location }; Button("加入 iPhone 行事曆", systemImage: "calendar.badge.plus") { Task { await addLocation(location, day: day) } }; Button("往上移", systemImage: "arrow.up") { Task { await move(location, offset: -1) } }; Button("往下移", systemImage: "arrow.down") { Task { await move(location, offset: 1) } }; Button("刪除景點", systemImage: "trash", role: .destructive) { Task { await remove(location) } } } label: { Image(systemName: "ellipsis.circle.fill").font(.title3).foregroundStyle(.secondary) } }
                if let address = location.address, !address.isEmpty { Label(address, systemImage: "mappin").font(.caption).foregroundStyle(.secondary).lineLimit(2) }
                if let transport = location.transportType, !transport.isEmpty { Label(transportText(transport), systemImage: transportIcon(transport)).font(.caption).foregroundStyle(.secondary) }
            }.padding(14).background(Color(uiColor: .systemBackground), in: RoundedRectangle(cornerRadius: 17)).overlay { RoundedRectangle(cornerRadius: 17).stroke(Color.blue.opacity(0.10)) }.padding(.bottom, isLast ? 0 : 10)
        }
    }
    private func transportIcon(_ value: String) -> String { switch value.lowercased() { case "driving", "car": return "car.fill"; case "transit": return "tram.fill"; default: return "figure.walk" } }
    private func transportText(_ value: String) -> String { switch value.lowercased() { case "driving", "car": return "開車"; case "transit": return "大眾運輸"; default: return "步行" } }
    private func load() async { do { day = try await TravelAPI.shared.request("trip-days/\(dayID)") } catch { self.error = error.localizedDescription } }
    private func reorder(_ from: IndexSet, _ to: Int) async {
        guard var locations = day?.locations else { return }; locations.move(fromOffsets: from, toOffset: to)
        let items = locations.enumerated().map { ReorderLocationPayload(tripLocationID: $0.element.id, visitOrder: $0.offset + 1) }
        do { let reordered: [TripLocation] = try await TravelAPI.shared.request("trip-days/\(dayID)/locations/reorder", method: "PUT", body: ReorderPayload(items: items)); day?.locations = reordered } catch { self.error = error.localizedDescription; await load() }
    }
    private func remove(_ offsets: IndexSet) async { guard let locations = day?.locations else { return }; for index in offsets { do { try await TravelAPI.shared.delete("locations/\(locations[index].id)") } catch { self.error = error.localizedDescription } }; await load() }
    private func remove(_ location: TripLocation) async { do { try await TravelAPI.shared.delete("locations/\(location.id)"); await load() } catch { self.error = error.localizedDescription } }
    private func move(_ location: TripLocation, offset: Int) async {
        guard var locations = day?.locations?.sorted(by: { $0.visitOrder < $1.visitOrder }), let index = locations.firstIndex(where: { $0.id == location.id }) else { return }
        let destination = index + offset; guard locations.indices.contains(destination) else { return }
        locations.swapAt(index, destination)
        let items = locations.enumerated().map { ReorderLocationPayload(tripLocationID: $0.element.id, visitOrder: $0.offset + 1) }
        do { let reordered: [TripLocation] = try await TravelAPI.shared.request("trip-days/\(dayID)/locations/reorder", method: "PUT", body: ReorderPayload(items: items)); day?.locations = reordered } catch { self.error = error.localizedDescription }
    }
    private func prepareDailyReminderIfNeeded() async {
        guard let day else { return }
        let locations = (day.locations ?? []).sorted { $0.visitOrder < $1.visitOrder }
        guard !locations.isEmpty else { return }
        if let advice = day.advice, let summary = advice.weatherSummary, let outfit = advice.outfitAdvice, let packing = advice.packingAdvice, let warning = advice.warningAdvice {
            try? await NotificationManager.shared.scheduleTravelAdvice(tripDayID: dayID, tripName: tripName, tripDate: day.tripDate, advice: AdvicePayload(weatherSummary: summary, outfitAdvice: outfit, packingAdvice: packing, warningAdvice: warning))
            return
        }
        guard let date = tripDate(day.tripDate, time: "12:00:00") else { return }
        let days = Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: Date()), to: Calendar.current.startOfDay(for: date)).day ?? 999
        guard (0...4).contains(days) else { await NotificationManager.shared.scheduleTravelFallback(tripDayID: dayID, tripName: tripName, tripDate: day.tripDate); return }
        isPreparingReminder = true; defer { isPreparingReminder = false }
        do {
            let weatherService = OpenWeatherService()
            let forecasts = try await withThrowingTaskGroup(of: (Int, WeatherSnapshotPayload).self) { group in
                for (index, location) in locations.enumerated() { group.addTask {
                    guard let target = tripDate(day.tripDate, time: location.arrivalTime) else { throw ServiceError.serverMessage("\(location.placeName) 的抵達時間格式錯誤") }
                    return (index, try await weatherService.forecast(latitude: location.latitude, longitude: location.longitude, target: target, language: .traditionalChinese))
                } }
                var values: [(Int, WeatherSnapshotPayload)] = []
                for try await value in group { values.append(value) }
                return values.sorted { $0.0 < $1.0 }.map(\.1)
            }
            for (location, forecast) in zip(locations, forecasts) { try? await TravelAPI.shared.send("locations/\(location.id)/weather-snapshots", body: forecast) }
            let payload = TravelAIService.dailyReminderAdvice(weather: forecasts)
            try await TravelAPI.shared.send("trip-days/\(dayID)/advice", body: payload)
            try await NotificationManager.shared.scheduleTravelAdvice(tripDayID: dayID, tripName: tripName, tripDate: day.tripDate, advice: payload)
            await load()
        } catch { await NotificationManager.shared.scheduleTravelFallback(tripDayID: dayID, tripName: tripName, tripDate: day.tripDate) }
    }
    nonisolated private func tripDate(_ date: String, time: String?) -> Date? { let formatter = DateFormatter(); formatter.locale = Locale(identifier: "en_US_POSIX"); formatter.timeZone = .current; formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"; return formatter.date(from: "\(date) \(String((time ?? "09:00:00").prefix(8)))") }
    private func addLocation(_ location: TripLocation, day: TripDay) async { do { try await CalendarService.shared.add([location], date: day.tripDate, tripName: tripName) } catch { self.error = error.localizedDescription } }
    private func addCalendar(_ day: TripDay) async { do { try await CalendarService.shared.add(day.locations ?? [], date: day.tripDate, tripName: tripName) } catch { self.error = error.localizedDescription } }
}

private struct PlaceSearchView: View {
    @Environment(\.dismiss) private var dismiss
    let dayID: String, nextOrder: Int
    let previousLocation: TripLocation?
    let completed: () async -> Void
    @State private var query = ""
    @State private var results: [PlaceSearchResult] = []
    @State private var recommendations: [PlaceSearchResult] = []
    @State private var error: String?
    @State private var isSearching = false
    private let searchService = MapKitSearchService()
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("搜尋景點、餐廳或地址", text: $query).textInputAutocapitalization(.never).submitLabel(.search).onSubmit { Task { await search() } }
                    if !query.isEmpty { Button { query = ""; results = [] } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) } }
                }.padding(13).background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14)).padding()
                if isSearching && recommendations.isEmpty { ProgressView("正在搜尋 Apple 地圖…").frame(maxHeight: .infinity) }
                else if results.isEmpty && recommendations.isEmpty {
                    ContentUnavailableView("搜尋 Apple 地圖", systemImage: "mappin.and.ellipse", description: Text("輸入景點、餐廳、住宿或完整地址後按搜尋。"))
                } else {
                    List {
                        if !results.isEmpty { Section("搜尋結果") { ForEach(results) { place in placeRow(place, tint: .blue) } } }
                        if !recommendations.isEmpty { Section { ForEach(recommendations.prefix(5)) { place in placeRow(place, tint: .orange) } } header: { Label(previousLocation.map { "\($0.placeName) 附近推薦" } ?? "附近推薦", systemImage: "sparkles") } }
                    }.listStyle(.plain)
                }
            }
            .navigationTitle("地點搜尋").navigationBarTitleDisplayMode(.inline).toolbar { ToolbarItem(placement: .cancellationAction) { Button("關閉") { dismiss() } } }
            .task { await loadRecommendations() }
            .alert("搜尋失敗", isPresented: .constant(error != nil)) { Button("關閉") { error = nil } } message: { Text(error ?? "") }
        }
    }
    private func placeRow(_ place: PlaceSearchResult, tint: Color) -> some View {
        Button { Task { await add(place) } } label: {
            HStack(spacing: 14) {
                Image(systemName: icon(for: place.primaryType)).font(.title3).frame(width: 42, height: 42).background(tint.opacity(0.12), in: Circle()).foregroundStyle(tint)
                VStack(alignment: .leading, spacing: 5) { Text(place.displayName.text).font(.headline).foregroundStyle(.primary); Text(place.formattedAddress ?? "無地址資料").font(.caption).foregroundStyle(.secondary).lineLimit(2); if let type = place.primaryType { Text(type.replacingOccurrences(of: "_", with: " ")).font(.caption2).foregroundStyle(tint) } }
                Spacer(); Image(systemName: "plus.circle.fill").font(.title2).foregroundStyle(tint)
            }.padding(.vertical, 5)
        }.buttonStyle(.plain)
    }
    private func loadRecommendations() async {
        guard let previousLocation else { return }
        isSearching = true; defer { isSearching = false }
        let coordinate = CLLocationCoordinate2D(latitude: previousLocation.latitude, longitude: previousLocation.longitude)
        recommendations = (try? await searchService.nearbyRecommendations(near: coordinate)) ?? []
    }
    private func search() async {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines); guard trimmed.count >= 2 else { return }
        isSearching = true; defer { isSearching = false }
        let near = previousLocation.map { CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude) }
        do { results = try await searchService.search(trimmed, near: near); if results.isEmpty { error = "找不到符合的地點，請嘗試加入城市或完整名稱。" } } catch { self.error = "Apple 地圖搜尋失敗：\(error.localizedDescription)" }
    }
    private func icon(for type: String?) -> String { switch type { case "restaurant", "cafe": return "fork.knife"; case "lodging", "hotel": return "bed.double.fill"; case "museum": return "building.columns.fill"; case "park", "tourist_attraction": return "leaf.fill"; case "shopping_mall", "store": return "bag.fill"; default: return "mappin.circle.fill" } }
    private func add(_ place: PlaceSearchResult) async {
        let body = LocationPayload(googlePlaceID: nil, placeName: place.displayName.text, address: place.formattedAddress, latitude: place.location.latitude, longitude: place.location.longitude, placeType: place.primaryType, arrivalTime: "09:00:00", departureTime: "10:00:00", visitOrder: nextOrder, transportType: "walking", note: nil)
        do { let _: TripLocation = try await TravelAPI.shared.request("trip-days/\(dayID)/locations", method: "POST", body: body); await completed(); dismiss() } catch { self.error = error.localizedDescription }
    }
}

private struct LocationPayload: Encodable {
    let googlePlaceID: String?, placeName: String, address: String?
    let latitude: Double, longitude: Double
    let placeType: String?, arrivalTime: String?, departureTime: String?
    let visitOrder: Int
    let transportType: String?, note: String?
    enum CodingKeys: String, CodingKey { case googlePlaceID = "google_place_id", placeName = "place_name", address, latitude, longitude, placeType = "place_type", arrivalTime = "arrival_time", departureTime = "departure_time", visitOrder = "visit_order", transportType = "transport_type", note }
}
private struct ReorderLocationPayload: Encodable { let tripLocationID: String, visitOrder: Int; enum CodingKeys: String, CodingKey { case tripLocationID = "trip_location_id", visitOrder = "visit_order" } }
private struct ReorderPayload: Encodable { let items: [ReorderLocationPayload] }
