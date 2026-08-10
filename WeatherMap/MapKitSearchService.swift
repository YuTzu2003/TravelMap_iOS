import Foundation // 提供 Apple 地圖搜尋結果的資料模型與錯誤處理。
import MapKit

actor MapKitSearchService {
    func nearbyRecommendations(near coordinate: CLLocationCoordinate2D) async throws -> [PlaceSearchResult] {
        let request = MKLocalPointsOfInterestRequest(center: coordinate, radius: 4_000)
        request.pointOfInterestFilter = MKPointOfInterestFilter(including: [.restaurant, .cafe, .museum, .park, .nationalPark, .store, .hotel, .theater, .beach])
        let response = try await MKLocalSearch(request: request).start()
        return response.mapItems
            .sorted { $0.placemark.location?.distance(from: CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)) ?? .greatestFiniteMagnitude < $1.placemark.location?.distance(from: CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)) ?? .greatestFiniteMagnitude }
            .prefix(5).map { result($0, fallbackName: "附近景點") }
    }
    func search(_ query: String, near coordinate: CLLocationCoordinate2D? = nil) async throws -> [PlaceSearchResult] {
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = query
        request.resultTypes = [.pointOfInterest, .address]
        if let coordinate {
            request.region = MKCoordinateRegion(center: coordinate, latitudinalMeters: 20_000, longitudinalMeters: 20_000)
        } else {
            request.region = MKCoordinateRegion(
                center: CLLocationCoordinate2D(latitude: 23.75, longitude: 121.0),
                span: MKCoordinateSpan(latitudeDelta: 6.0, longitudeDelta: 4.0)
            )
        }
        let response = try await MKLocalSearch(request: request).start()
        let items: [MKMapItem]
        if let coordinate {
            let origin = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
            items = response.mapItems.sorted { ($0.placemark.location?.distance(from: origin) ?? .greatestFiniteMagnitude) < ($1.placemark.location?.distance(from: origin) ?? .greatestFiniteMagnitude) }
        } else { items = response.mapItems }
        return items.prefix(30).map { result($0, fallbackName: query) }
    }

    private func result(_ item: MKMapItem, fallbackName: String) -> PlaceSearchResult {
        let coordinate = item.placemark.coordinate
        return PlaceSearchResult(id: "mapkit:\(coordinate.latitude),\(coordinate.longitude):\(item.name ?? fallbackName)", displayName: .init(text: item.name ?? "未命名地點"), formattedAddress: formattedAddress(item.placemark), location: .init(latitude: coordinate.latitude, longitude: coordinate.longitude), primaryType: category(item.pointOfInterestCategory), phoneNumber: item.phoneNumber, websiteURL: item.url?.absoluteString)
    }

    private func formattedAddress(_ placemark: MKPlacemark) -> String? {
        let parts = [placemark.country, placemark.administrativeArea, placemark.locality, placemark.subLocality, placemark.thoroughfare, placemark.subThoroughfare]
        let value = parts.compactMap { $0 }.joined(separator: " ")
        return value.isEmpty ? placemark.title : value
    }

    private func category(_ value: MKPointOfInterestCategory?) -> String? {
        switch value {
        case .restaurant: return "restaurant"
        case .cafe: return "cafe"
        case .hotel: return "hotel"
        case .museum: return "museum"
        case .park, .nationalPark: return "park"
        case .store: return "store"
        default: return value?.rawValue
        }
    }
}
