import SwiftUI

struct TripDayView: View {
    let dayID: Int
    let tripName: String
    @State private var day: TripDay?
    @State private var showingSearch = false
    @State private var error: String?
    @State private var isGeneratingAdvice = false
    @State private var generationStatus = ""
    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                if let day {
                    RouteMapView(locations: day.locations ?? []).frame(height: 300).clipShape(RoundedRectangle(cornerRadius: 16)).padding(.horizontal)
                    HStack {
                        Button("搜尋並加入景點") { showingSearch = true }
                        Spacer()
                        Button("當天加入行事曆") { Task { await addCalendar(day) } }
                    }.padding(.horizontal)
                    List {
                        ForEach(day.locations ?? []) { location in
                            VStack(alignment: .leading, spacing: 5) {
                                HStack { Text("\(location.visitOrder)").font(.headline).frame(width: 28, height: 28).background(.blue, in: Circle()).foregroundStyle(.white); Text(location.placeName).font(.headline) }
                                Text("\(shortTime(location.arrivalTime))–\(shortTime(location.departureTime))  \(location.address ?? "")").font(.caption).foregroundStyle(.secondary)
                                HStack { Text(location.transportType ?? ""); Spacer(); Button("加入 iPhone 行事曆") { Task { await addLocation(location, day: day) } }.buttonStyle(.borderless) }
                            }
                        }.onMove { from, to in Task { await reorder(from, to) } }.onDelete { offsets in Task { await remove(offsets) } }
                    }.frame(minHeight: CGFloat(max(1, day.locations?.count ?? 0)) * 105)
                    adviceView(day.advice)
                    Button { Task { await generateAdvice(day) } } label: { HStack { if isGeneratingAdvice { ProgressView().tint(.white) }; VStack(alignment: .leading) { Text(isGeneratingAdvice ? generationStatus : "更新天氣並產生智慧建議").fontWeight(.bold); if !isGeneratingAdvice { Text("依景點、時間與預報建立當日提醒").font(.caption) } }; Spacer(); Image(systemName: "sparkles") }.frame(maxWidth: .infinity).padding() }.buttonStyle(.plain).foregroundStyle(.white).background(Color.indigo.gradient, in: RoundedRectangle(cornerRadius: 16)).padding(.horizontal).disabled(isGeneratingAdvice || (day.locations?.isEmpty ?? true))
                } else { ProgressView() }
            }.padding(.vertical)
        }
        .navigationTitle(day?.title ?? "當日行程").toolbar { EditButton() }
        .sheet(isPresented: $showingSearch) { PlaceSearchView(dayID: dayID, nextOrder: (day?.locations?.count ?? 0) + 1) { showingSearch = false; await load() } }
        .task { await load() }
        .alert("操作失敗", isPresented: .constant(error != nil)) { Button("關閉") { error = nil } } message: { Text(error ?? "") }
    }
    private func shortTime(_ value: String?) -> String { value.map { String($0.prefix(5)) } ?? "--:--" }
    @ViewBuilder private func adviceView(_ advice: DailyTravelAdvice?) -> some View {
        if let advice {
            VStack(alignment: .leading, spacing: 14) {
                HStack { Image(systemName: "sparkles").foregroundStyle(.indigo); Text("AI 旅行建議").font(.title3.bold()); Spacer(); Text("依天氣與景點").font(.caption).foregroundStyle(.secondary) }
                HStack(alignment: .top, spacing: 12) { Image(systemName: "cloud.sun.fill").font(.title2).symbolRenderingMode(.palette).foregroundStyle(.white, .yellow); VStack(alignment: .leading, spacing: 4) { Text("天氣重點").font(.caption.bold()).foregroundStyle(.white.opacity(0.8)); Text(advice.weatherSummary ?? "尚無天氣摘要").font(.headline).fixedSize(horizontal: false, vertical: true) } }.frame(maxWidth: .infinity, alignment: .leading).padding(16).foregroundStyle(.white).background(LinearGradient(colors: [.blue, .indigo], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 16))
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) { adviceCard("穿搭", advice.outfitAdvice, "tshirt.fill", .orange); adviceCard("攜帶物品", advice.packingAdvice, "backpack.fill", .green); adviceCard("注意事項", advice.warningAdvice, "exclamationmark.triangle.fill", .red).gridCellColumns(2) }
            }.padding(16).background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 22)).padding(.horizontal)
        }
    }
    private func adviceCard(_ title: String, _ text: String?, _ icon: String, _ color: Color) -> some View { VStack(alignment: .leading, spacing: 8) { Image(systemName: icon).foregroundStyle(color); Text(title).font(.caption.bold()).foregroundStyle(.secondary); Text(text ?? "—").font(.subheadline).fixedSize(horizontal: false, vertical: true) }.frame(maxWidth: .infinity, minHeight: 100, alignment: .topLeading).padding(13).background(Color(uiColor: .systemBackground), in: RoundedRectangle(cornerRadius: 15)) }
    private func load() async { do { day = try await TravelAPI.shared.request("trip-days/\(dayID)") } catch { self.error = error.localizedDescription } }
    private func reorder(_ from: IndexSet, _ to: Int) async {
        guard var locations = day?.locations else { return }; locations.move(fromOffsets: from, toOffset: to)
        let items = locations.enumerated().map { ["trip_location_id": $0.element.id, "visit_order": $0.offset + 1] }
        do { let reordered: [TripLocation] = try await TravelAPI.shared.request("trip-days/\(dayID)/locations/reorder", method: "PUT", body: ["items": items]); day?.locations = reordered } catch { self.error = error.localizedDescription; await load() }
    }
    private func remove(_ offsets: IndexSet) async { guard let locations = day?.locations else { return }; for index in offsets { do { try await TravelAPI.shared.delete("locations/\(locations[index].id)") } catch { self.error = error.localizedDescription } }; await load() }
    private func generateAdvice(_ day: TripDay) async {
        let locations = (day.locations ?? []).sorted { $0.visitOrder < $1.visitOrder }
        guard !locations.isEmpty else { error = "請先加入至少一個景點"; return }
        guard let date = tripDate(day.tripDate, time: "12:00:00") else { error = "旅行日期格式錯誤"; return }
        let days = Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: Date()), to: Calendar.current.startOfDay(for: date)).day ?? 999
        guard (0...2).contains(days) else { error = "天氣與穿搭建議會在旅行日前三天開放；目前已先保留旅行當日提醒。"; await NotificationManager.shared.scheduleTravelFallback(tripDayID: dayID, tripName: tripName, tripDate: day.tripDate); return }
        isGeneratingAdvice = true; defer { isGeneratingAdvice = false }
        do {
            let weatherService = OpenWeatherService(); var forecasts: [WeatherSnapshotPayload] = []
            for (index, location) in locations.enumerated() {
                generationStatus = "取得第 \(index + 1)/\(locations.count) 個景點天氣"
                guard let target = tripDate(day.tripDate, time: location.arrivalTime) else { throw ServiceError.serverMessage("\(location.placeName) 的抵達時間格式錯誤") }
                let payload = try await weatherService.forecast(latitude: location.latitude, longitude: location.longitude, target: target, language: .traditionalChinese)
                try await TravelAPI.shared.send("locations/\(location.id)/weather-snapshots", body: payload)
                forecasts.append(payload)
            }
            generationStatus = "Gemma 正在整理穿搭與行程"
            let payload = try await TravelAIService().travelAdvice(tripName: tripName, date: day.tripDate, locations: locations, weather: forecasts)
            try await TravelAPI.shared.send("trip-days/\(dayID)/advice", body: payload)
            generationStatus = "排程旅行當日通知"
            try await NotificationManager.shared.scheduleTravelAdvice(tripDayID: dayID, tripName: tripName, tripDate: day.tripDate, advice: payload)
            await load()
        } catch { self.error = error.localizedDescription }
    }
    private func tripDate(_ date: String, time: String?) -> Date? { let formatter = DateFormatter(); formatter.locale = Locale(identifier: "en_US_POSIX"); formatter.timeZone = .current; formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"; return formatter.date(from: "\(date) \(String((time ?? "09:00:00").prefix(8)))") }
    private func addLocation(_ location: TripLocation, day: TripDay) async { do { try await CalendarService.shared.add([location], date: day.tripDate, tripName: tripName) } catch { self.error = error.localizedDescription } }
    private func addCalendar(_ day: TripDay) async { do { try await CalendarService.shared.add(day.locations ?? [], date: day.tripDate, tripName: tripName) } catch { self.error = error.localizedDescription } }
}

private struct PlaceSearchView: View {
    @Environment(\.dismiss) private var dismiss
    let dayID: Int, nextOrder: Int
    let completed: () async -> Void
    @State private var query = ""
    @State private var results: [PlaceSearchResult] = []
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
                if isSearching { ProgressView("正在搜尋 Apple 地圖…").frame(maxHeight: .infinity) }
                else if results.isEmpty {
                    ContentUnavailableView("搜尋 Apple 地圖", systemImage: "mappin.and.ellipse", description: Text("輸入景點、餐廳、住宿或完整地址後按搜尋。"))
                } else {
                    List(results) { place in
                        Button { Task { await add(place) } } label: {
                            HStack(spacing: 14) {
                                Image(systemName: icon(for: place.primaryType)).font(.title3).frame(width: 42, height: 42).background(Color.blue.opacity(0.12), in: Circle()).foregroundStyle(.blue)
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(place.displayName.text).font(.headline).foregroundStyle(.primary)
                                    Text(place.formattedAddress ?? "無地址資料").font(.caption).foregroundStyle(.secondary).lineLimit(2)
                                    if let type = place.primaryType { Text(type.replacingOccurrences(of: "_", with: " ")).font(.caption2).foregroundStyle(.blue) }
                                }
                                Spacer(); Image(systemName: "plus.circle.fill").font(.title2).foregroundStyle(.blue)
                            }.padding(.vertical, 5)
                        }.buttonStyle(.plain)
                    }.listStyle(.plain)
                }
            }
            .navigationTitle("地點搜尋").navigationBarTitleDisplayMode(.inline).toolbar { ToolbarItem(placement: .cancellationAction) { Button("關閉") { dismiss() } } }
            .alert("搜尋失敗", isPresented: .constant(error != nil)) { Button("關閉") { error = nil } } message: { Text(error ?? "") }
        }
    }
    private func search() async {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines); guard trimmed.count >= 2 else { return }
        isSearching = true; defer { isSearching = false }
        do { results = try await searchService.search(trimmed); if results.isEmpty { error = "找不到符合的地點，請嘗試加入城市或完整名稱。" } } catch { self.error = "Apple 地圖搜尋失敗：\(error.localizedDescription)" }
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
