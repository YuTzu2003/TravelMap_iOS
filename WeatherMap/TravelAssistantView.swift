import SwiftUI // 提供旅行小助手的需求輸入與產生結果介面。
import CoreLocation
import MapKit

struct TravelAssistantView: View {
    @StateObject private var locationManager = LocationManager()
    @State private var question = ""
    @State private var planTitle = ""
    @State private var message: String?
    @State private var places: [PlaceSearchResult] = []
    @State private var isLoading = false
    @State private var isSaving = false
    @State private var showingPlan = false
    @State private var saveStatus: String?
    @State private var didSave = false
    @State private var selectedPlace: PlaceSearchResult?
    @FocusState private var isQuestionFocused: Bool
    private let ai = TravelAIService()
    private let search = MapKitSearchService()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    hero
                    locationStatus
                    requestBox
                    if let message { messageBox(message) }
                }.padding(18)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("旅行小助手")
            .navigationBarTitleDisplayMode(.inline)
            .task { locationManager.requestLocation() }
            .safeAreaInset(edge: .bottom) {
                if !showingPlan { generateButton.padding(.horizontal, 18).padding(.vertical, 10).background(.bar) }
            }
            .navigationDestination(isPresented: $showingPlan) {
                ScrollView { itinerary.padding(18).padding(.bottom, 76) }
                    .background(Color(uiColor: .systemGroupedBackground))
                    .navigationTitle("小助手行程表")
                    .navigationBarTitleDisplayMode(.inline)
                    .safeAreaInset(edge: .bottom) { resultActions.padding(.horizontal, 18).padding(.vertical, 10).background(.bar) }
                    .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("重新提問") { showingPlan = false; isQuestionFocused = true } } }
            }
            .sheet(item: $selectedPlace) { place in placeDetails(place) }
        }
    }

    private var hero: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "info.circle.fill").foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 3) { Text("使用說明").font(.caption.bold()); Text("可輸入地區、時間與景點偏好；未指定地區時會安排目前位置附近行程。").font(.caption).foregroundStyle(.secondary) }
        }.frame(maxWidth: .infinity, alignment: .leading).padding(13).background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 15))
    }

    private var locationStatus: some View {
        HStack(spacing: 11) {
            Image(systemName: locationManager.coordinate == nil ? "location.circle" : "location.circle.fill").font(.title2).foregroundStyle(locationManager.coordinate == nil ? .orange : .primary)
            VStack(alignment: .leading, spacing: 2) { Text(locationManager.coordinate == nil ? "正在取得你的位置" : "已取得目前位置").font(.subheadline.bold()); Text("位置只用來搜尋附近真實景點").font(.caption).foregroundStyle(.secondary) }
            Spacer()
            if locationManager.coordinate == nil { Button("重試") { locationManager.requestLocation() }.font(.caption.bold()).buttonStyle(.bordered) }
        }.padding(14).background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 17))
    }

    private var requestBox: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack { Text("描述你的行程需求").font(.headline); Spacer(); if !question.isEmpty { Button { question = "" } label: { Label("清除", systemImage: "xmark.circle.fill") }.font(.caption) } }
            TextField("例如：今天下午想去 3 個適合親子的室內景點", text: $question, axis: .vertical).focused($isQuestionFocused).lineLimit(4...7).padding(14).background(Color(uiColor: .systemBackground), in: RoundedRectangle(cornerRadius: 15)).overlay(alignment: .bottomTrailing) { Text("\(question.count)/200").font(.caption2).foregroundStyle(.tertiary).padding(9) }.onChange(of: question) { _, value in if value.count > 200 { question = String(value.prefix(200)) } }
            Text("快速選擇").font(.caption.bold()).foregroundStyle(.secondary)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 9) { example("美食半日遊", icon: "fork.knife"); example("雨天室內", icon: "cloud.rain.fill"); example("親子一日遊", icon: "figure.2.and.child.holdinghands"); example("咖啡散步", icon: "cup.and.saucer.fill") }
        }.padding(18).background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 24))
    }

    private var generateButton: some View {
        Button { Task { await generate() } } label: {
            HStack { if isLoading { ProgressView().tint(.white) }; Text(isLoading ? "正在建立行程…" : "產生行程").fontWeight(.bold); Spacer(); Image(systemName: "arrow.right").font(.headline) }
                .padding(.horizontal, 17).frame(maxWidth: .infinity, minHeight: 52).foregroundStyle(.white).background(Color.black, in: RoundedRectangle(cornerRadius: 15)).contentShape(RoundedRectangle(cornerRadius: 15))
        }.buttonStyle(.plain).frame(maxWidth: .infinity).contentShape(Rectangle()).disabled(isLoading || question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty).opacity(question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0.45 : 1)
    }

    private var itinerary: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) { Text(planTitle).font(.title2.bold()); Label("小助手用 Apple 地圖真實地點建立", systemImage: "checkmark.seal.fill").font(.caption).foregroundStyle(.blue) }
            RouteMapView(locations: generatedLocations) { location in selectedPlace = places.first { abs($0.location.latitude - location.latitude) < 0.00001 && abs($0.location.longitude - location.longitude) < 0.00001 } }.frame(height: 240).clipShape(RoundedRectangle(cornerRadius: 20))
            ForEach(Array(places.enumerated()), id: \.element.id) { index, place in
                HStack(alignment: .top, spacing: 13) {
                    VStack(spacing: 3) { Text(timeText(index)).font(.caption2.bold()).foregroundStyle(.blue); Text("\(index + 1)").font(.caption.bold()).foregroundStyle(.white).frame(width: 31, height: 31).background(.blue, in: Circle()) }
                    VStack(alignment: .leading, spacing: 5) { Text(place.displayName.text).font(.headline); Text(place.formattedAddress ?? "無地址資料").font(.caption).foregroundStyle(.secondary).lineLimit(2); Text(index == places.count - 1 ? "行程終點" : "建議停留 90 分鐘").font(.caption2).foregroundStyle(.secondary) }
                    Spacer()
                }.padding(14).background(Color(uiColor: .systemBackground), in: RoundedRectangle(cornerRadius: 16))
            }
            if let saveStatus { Label(saveStatus, systemImage: didSave ? "checkmark.circle.fill" : "exclamationmark.triangle.fill").font(.subheadline).foregroundStyle(didSave ? .green : .orange).padding(12).frame(maxWidth: .infinity, alignment: .leading).background((didSave ? Color.green : Color.orange).opacity(0.10), in: RoundedRectangle(cornerRadius: 13)) }
        }.padding(18).background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 24))
    }

    private var resultActions: some View {
        HStack(spacing: 10) {
            Button { showingPlan = false; isQuestionFocused = true } label: { Image(systemName: "slider.horizontal.3").frame(width: 44, height: 44) }.buttonStyle(.bordered)
            Button { Task { await saveTrip() } } label: { HStack { if isSaving { ProgressView().tint(.white) }; Text(didSave ? "已儲存到我的旅程" : "儲存這份行程").fontWeight(.bold); Spacer(); Image(systemName: didSave ? "checkmark.circle.fill" : "square.and.arrow.down") }.padding(.horizontal, 15).frame(maxWidth: .infinity, minHeight: 46) }.buttonStyle(.plain).foregroundStyle(.white).background(didSave ? Color.green : Color.black, in: RoundedRectangle(cornerRadius: 14)).disabled(isSaving || didSave)
        }
    }

    private var generatedLocations: [TripLocation] {
        places.enumerated().map { index, place in TripLocation(id: String(format: "00000000-0000-0000-0000-%012d", index + 1), tripDayID: "00000000-0000-0000-0000-000000000000", googlePlaceID: nil, placeName: place.displayName.text, address: place.formattedAddress, latitude: place.location.latitude, longitude: place.location.longitude, placeType: place.primaryType, arrivalTime: clock(index, extraMinutes: 0), departureTime: clock(index, extraMinutes: 90), visitOrder: index + 1, transportType: "walking", note: "旅行小助手建議") }
    }
    private func messageBox(_ text: String) -> some View { Label(text, systemImage: places.isEmpty ? "exclamationmark.bubble.fill" : "checkmark.circle.fill").font(.subheadline).foregroundStyle(places.isEmpty ? .orange : .blue).padding(15).frame(maxWidth: .infinity, alignment: .leading).background((places.isEmpty ? Color.orange : Color.blue).opacity(0.09), in: RoundedRectangle(cornerRadius: 15)) }
    private func placeDetails(_ place: PlaceSearchResult) -> some View {
        NavigationStack {
            List {
                Section { LabeledContent("名稱", value: place.displayName.text); if let type = place.primaryType { LabeledContent("類型", value: type) }; if let address = place.formattedAddress { LabeledContent("地址", value: address) } }
                if place.phoneNumber != nil || place.websiteURL != nil { Section("店家資訊") { if let phone = place.phoneNumber, let url = URL(string: "tel:\(phone.filter { $0.isNumber || $0 == "+" })") { Link(phone, destination: url) }; if let website = place.websiteURL, let url = URL(string: website) { Link("查看店家網站", destination: url) } } }
                Section { Button { openInMaps(place) } label: { Label("在 Apple 地圖查看、導航與評論", systemImage: "map.fill") } }
                Section { Text("Apple MapKit 不會直接提供評論內容；可前往 Apple 地圖查看該店家的評分、評論與營業資訊。").font(.footnote).foregroundStyle(.secondary) }
            }.navigationTitle("地點資訊").navigationBarTitleDisplayMode(.inline).toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { selectedPlace = nil } } }
        }.presentationDetents([.medium, .large])
    }
    private func openInMaps(_ place: PlaceSearchResult) { let item = MKMapItem(placemark: MKPlacemark(coordinate: .init(latitude: place.location.latitude, longitude: place.location.longitude))); item.name = place.displayName.text; item.openInMaps() }
    private func example(_ text: String, icon: String) -> some View { Button { question = text; isQuestionFocused = false } label: { HStack { Image(systemName: icon).foregroundStyle(.primary); Text(text).font(.caption.bold()).foregroundStyle(.primary); Spacer() }.padding(11).background(Color(uiColor: .systemBackground), in: RoundedRectangle(cornerRadius: 13)).overlay { RoundedRectangle(cornerRadius: 13).stroke(Color.primary.opacity(0.08)) } }.buttonStyle(.plain) }
    private func generate() async {
        isQuestionFocused = false
        let value = question.trimmingCharacters(in: .whitespacesAndNewlines); guard !value.isEmpty else { return }
        isLoading = true; places = []; message = nil; saveStatus = nil; didSave = false; defer { isLoading = false }
        do {
            let intent = try await ai.assistantIntent(for: value)
            guard intent.relevant, !intent.searchQuery.isEmpty else { message = "這個問題與附近旅行安排無關，我不會幫你安排。"; return }
            let searchCenter: CLLocationCoordinate2D
            if let target = intent.targetLocation?.trimmingCharacters(in: .whitespacesAndNewlines), !target.isEmpty {
                let targetResults = try await search.search(target, near: nil)
                guard let destination = targetResults.first else { message = "找不到「\(target)」，請輸入更完整的縣市、行政區或地標名稱。"; return }
                searchCenter = CLLocationCoordinate2D(latitude: destination.location.latitude, longitude: destination.location.longitude)
            } else if let coordinate = locationManager.coordinate {
                searchCenter = coordinate
            } else {
                message = "未指定地區且尚未取得定位，請輸入想去的縣市或允許定位。"; locationManager.requestLocation(); return
            }
            let results: [PlaceSearchResult]
            do { results = try await search.search(intent.searchQuery, near: searchCenter) }
            catch { results = try await search.nearbyRecommendations(near: searchCenter) }
            places = Array(results.prefix(max(2, min(6, intent.placeCount))))
            planTitle = intent.title.isEmpty ? "小助手建議行程" : intent.title
            message = places.isEmpty ? "附近找不到符合條件的地點，請換一種需求。" : "已完成 \(places.count) 站行程表，可儲存到我的旅程。"
            if !places.isEmpty { showingPlan = true }
        } catch { message = "旅行小助手暫時無法回應，請稍後再試。" }
    }
    private func saveTrip() async {
        guard !places.isEmpty else { return }; isSaving = true; defer { isSaving = false }
        let date = DateFormatter(); date.locale = Locale(identifier: "en_US_POSIX"); date.dateFormat = "yyyy-MM-dd"; let today = date.string(from: Date())
        do {
            let body = ["trip_name": String(planTitle.prefix(80)), "start_date": today, "end_date": today, "description": "由旅行小助手依需求建立：\(question)"]
            let created: Trip = try await TravelAPI.shared.request("trips", method: "POST", body: body)
            let detail: Trip = try await TravelAPI.shared.request("trips/\(created.id)")
            guard let day = detail.days?.first else { throw ServiceError.invalidResponse }
            for location in generatedLocations {
                let payload = AssistantLocationPayload(placeName: location.placeName, address: location.address, latitude: location.latitude, longitude: location.longitude, placeType: location.placeType, arrivalTime: location.arrivalTime, departureTime: location.departureTime, visitOrder: location.visitOrder, transportType: location.transportType, note: location.note)
                let _: TripLocation = try await TravelAPI.shared.request("trip-days/\(day.id)/locations", method: "POST", body: payload)
            }
            didSave = true; saveStatus = "已儲存，可到「我的旅程」查看與編輯。"
        } catch { didSave = false; saveStatus = "儲存失敗：\(error.localizedDescription)" }
    }
    private func timeText(_ index: Int) -> String { String(clock(index, extraMinutes: 0).prefix(5)) }
    private func clock(_ index: Int, extraMinutes: Int) -> String { let minutes = 9 * 60 + index * 120 + extraMinutes; return String(format: "%02d:%02d:00", (minutes / 60) % 24, minutes % 60) }
}

private struct AssistantLocationPayload: Encodable {
    let placeName: String, address: String?, latitude: Double, longitude: Double, placeType: String?, arrivalTime: String?, departureTime: String?, visitOrder: Int, transportType: String?, note: String?
    enum CodingKeys: String, CodingKey { case placeName = "place_name", address, latitude, longitude, placeType = "place_type", arrivalTime = "arrival_time", departureTime = "departure_time", visitOrder = "visit_order", transportType = "transport_type", note }
}
