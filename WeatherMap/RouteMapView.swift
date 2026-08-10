import SwiftUI // 將 UIKit 路線地圖橋接到 SwiftUI 行程頁。
import MapKit

struct RouteMapView: UIViewRepresentable {
    let locations: [TripLocation]
    var onLocationSelect: ((TripLocation) -> Void)? = nil
    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }
    func makeUIView(context: Context) -> MKMapView { let map = MKMapView(); map.delegate = context.coordinator; return map }
    func updateUIView(_ map: MKMapView, context: Context) {
        context.coordinator.parent = self
        let ordered = locations.sorted { $0.visitOrder < $1.visitOrder }
        map.removeAnnotations(map.annotations); map.removeOverlays(map.overlays)
        for location in ordered {
            let marker = NumberedPoint(location: location)
            map.addAnnotation(marker)
        }
        if !ordered.isEmpty { map.showAnnotations(map.annotations, animated: true) }
        context.coordinator.generation += 1; let generation = context.coordinator.generation
        Task {
            for pair in zip(ordered, ordered.dropFirst()) {
                let request = MKDirections.Request()
                request.source = MKMapItem(placemark: MKPlacemark(coordinate: .init(latitude: pair.0.latitude, longitude: pair.0.longitude)))
                request.destination = MKMapItem(placemark: MKPlacemark(coordinate: .init(latitude: pair.1.latitude, longitude: pair.1.longitude)))
                request.transportType = transport(pair.1.transportType)
                if let route = try? await MKDirections(request: request).calculate().routes.first, generation == context.coordinator.generation { await MainActor.run { map.addOverlay(route.polyline); map.setVisibleMapRect(map.mapRectThatFits(route.polyline.boundingMapRect), edgePadding: .init(top: 55, left: 35, bottom: 55, right: 35), animated: true) } }
            }
        }
    }
    private func transport(_ value: String?) -> MKDirectionsTransportType { switch value?.lowercased() { case "driving", "car": return .automobile; case "transit": return .transit; default: return .walking } }
    final class Coordinator: NSObject, MKMapViewDelegate {
        var parent: RouteMapView
        var generation = 0
        init(parent: RouteMapView) { self.parent = parent }
        func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
            guard let point = annotation as? NumberedPoint else { return nil }
            let view = mapView.dequeueReusableAnnotationView(withIdentifier: "number") as? MKMarkerAnnotationView ?? MKMarkerAnnotationView(annotation: point, reuseIdentifier: "number")
            view.annotation = point; view.markerTintColor = .systemBlue; view.glyphText = "\(point.number)"; view.canShowCallout = true; view.rightCalloutAccessoryView = UIButton(type: .detailDisclosure)
            return view
        }
        func mapView(_ mapView: MKMapView, annotationView view: MKAnnotationView, calloutAccessoryControlTapped control: UIControl) { guard let point = view.annotation as? NumberedPoint else { return }; parent.onLocationSelect?(point.location) }
        func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer { let renderer = MKPolylineRenderer(overlay: overlay); renderer.strokeColor = .systemBlue; renderer.lineWidth = 6; renderer.alpha = 0.92; return renderer }
    }
}

private final class NumberedPoint: NSObject, MKAnnotation {
    let coordinate: CLLocationCoordinate2D
    let title: String?
    let subtitle: String?
    let number: Int
    let location: TripLocation
    init(location: TripLocation) { self.location = location; coordinate = .init(latitude: location.latitude, longitude: location.longitude); title = location.placeName; subtitle = [location.placeType, location.address].compactMap { $0 }.joined(separator: "・"); number = location.visitOrder }
}
