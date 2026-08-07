import Foundation
import MapKit

actor MapKitSearchService {
    func search(_ query: String, near coordinate: CLLocationCoordinate2D? = nil) async throws -> [PlaceSearchResult] {
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = query
        request.resultTypes = [.pointOfInterest, .address]
        if let coordinate {
            request.region = MKCoordinateRegion(center: coordinate, latitudinalMeters: 80_000, longitudinalMeters: 80_000)
        } else {
            request.region = MKCoordinateRegion(
                center: CLLocationCoordinate2D(latitude: 23.75, longitude: 121.0),
                span: MKCoordinateSpan(latitudeDelta: 6.0, longitudeDelta: 4.0)
            )
        }
        let response = try await MKLocalSearch(request: request).start()
        return response.mapItems.prefix(30).map { item in
            let coordinate = item.placemark.coordinate
            let stableID = "mapkit:\(coordinate.latitude),\(coordinate.longitude):\(item.name ?? query)"
            return PlaceSearchResult(
                id: stableID,
                displayName: .init(text: item.name ?? "未命名地點"),
                formattedAddress: formattedAddress(item.placemark),
                location: .init(latitude: coordinate.latitude, longitude: coordinate.longitude),
                primaryType: category(item.pointOfInterestCategory)
            )
        }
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
