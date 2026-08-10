import SwiftUI // 提供店家資訊面板、外部連結與導航按鈕。
import MapKit

struct PlaceInformationView: View {
    let location: TripLocation
    @Environment(\.dismiss) private var dismiss
    @State private var details: PlaceSearchResult?
    @State private var isLoading = true
    @State private var loadFailed = false
    private let search = MapKitSearchService()

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 7) {
                        Text(details?.displayName.text ?? location.placeName).font(.title3.bold())
                        Label(details?.formattedAddress ?? location.address ?? "尚無地址資料", systemImage: "mappin.and.ellipse").font(.subheadline).foregroundStyle(.secondary)
                    }.padding(.vertical, 5)
                }

                Section("店家資訊") {
                    if isLoading { HStack { ProgressView(); Text("正在取得 Apple 地圖店家資訊…").foregroundStyle(.secondary) } }
                    if let type = details?.primaryType ?? location.placeType { LabeledContent("類型", value: typeName(type)) }
                    if let phone = details?.phoneNumber, let url = telephoneURL(phone) { Link(destination: url) { Label(phone, systemImage: "phone.fill") } }
                    if let website = details?.websiteURL, let url = URL(string: website) { Link(destination: url) { Label("查看店家網站", systemImage: "safari.fill") } }
                    if !isLoading, details?.phoneNumber == nil, details?.websiteURL == nil { Text(loadFailed ? "Apple 地圖暫時找不到更多店家資料。" : "此地點目前沒有公開電話或網站。").font(.footnote).foregroundStyle(.secondary) }
                }

                Section("地圖操作") {
                    Button { openMaps(directions: false) } label: { Label("在 Apple 地圖查看營業資訊與評論", systemImage: "map.fill") }
                    Button { openMaps(directions: true) } label: { Label("導航到這裡", systemImage: "arrow.triangle.turn.up.right.diamond.fill") }
                }

                Section { Text("Apple MapKit 不會將評分與評論文字直接提供給第三方 App；點擊上方按鈕可在 Apple 地圖查看最新公開資訊。").font(.footnote).foregroundStyle(.secondary) }
            }
            .navigationTitle("地點資訊")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } } }
            .task(id: location.id) { await loadDetails() }
        }
        .presentationDetents([.medium, .large])
    }

    private func loadDetails() async {
        isLoading = true; loadFailed = false
        let coordinate = CLLocationCoordinate2D(latitude: location.latitude, longitude: location.longitude)
        do {
            let results = try await search.search(location.placeName, near: coordinate)
            details = results.min { lhs, rhs in
                distance(lhs, coordinate) < distance(rhs, coordinate)
            }
            loadFailed = details == nil
        } catch { loadFailed = true }
        isLoading = false
    }

    private func distance(_ place: PlaceSearchResult, _ coordinate: CLLocationCoordinate2D) -> CLLocationDistance {
        CLLocation(latitude: place.location.latitude, longitude: place.location.longitude).distance(from: CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude))
    }

    private func telephoneURL(_ phone: String) -> URL? { URL(string: "tel:\(phone.filter { $0.isNumber || $0 == "+" })") }
    private func typeName(_ value: String) -> String { switch value.lowercased() { case "restaurant": return "餐廳"; case "cafe": return "咖啡店"; case "hotel": return "住宿"; case "museum": return "博物館"; case "park": return "公園"; case "store": return "商店"; case "nightlife": return "夜生活"; default: return value } }
    private func openMaps(directions: Bool) {
        let item = MKMapItem(placemark: MKPlacemark(coordinate: CLLocationCoordinate2D(latitude: location.latitude, longitude: location.longitude)))
        item.name = details?.displayName.text ?? location.placeName
        item.openInMaps(launchOptions: directions ? [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeDriving] : nil)
    }
}
