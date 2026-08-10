import SwiftUI // 匯入 SwiftUI，提供 UIViewRepresentable 橋接能力。
import MapKit // 匯入 MapKit，提供地圖、行政區覆蓋層與座標轉換。
struct WeatherMapView: UIViewRepresentable { // 將具有縣市濕度著色的 MKMapView 包裝成 SwiftUI 畫面。
    let samples: [HumiditySample] // 接收用來決定縣市顏色深淺的濕度取樣。
    let earthquakes: [EarthquakeEvent] // 接收要顯示在地圖上的中央氣象署地震事件。
    let typhoons: [TyphoonTrack] // 接收要顯示在地圖上的中央氣象署颱風路徑。
    let showHumidity: Bool // 控制縣市濕度行政區著色是否顯示。
    let showWeatherMap: Bool // 控制 OpenWeather 降雨氣象圖磚是否顯示。
    let showEarthquakes: Bool // 控制地震震央標記是否顯示。
    let showTyphoons: Bool // 控制颱風標記與預報路徑是否顯示。
    var tripLocations: [TripLocation] = [] // 接收首頁要顯示的今日行程景點。
    var onTripLocationSelect: ((TripLocation) -> Void)? = nil // 將行程標記的導航操作傳回 SwiftUI。
    var onPlaceSelect: ((TripLocation) -> Void)? = nil // 將 Apple 地圖原生店家轉成可共用的地點資訊模型。
    let focusCoordinate: CLLocationCoordinate2D? // 接收需要重新置中的目前位置座標。
    let onSelect: (CLLocationCoordinate2D) -> Void // 接收使用者點擊的地圖座標回呼。
    func makeCoordinator() -> Coordinator { Coordinator(parent: self) } // 建立負責 MapKit 委派、GeoJSON 與點擊事件的協調器。
    func makeUIView(context: Context) -> MKMapView { // 建立並設定原生地圖。
        let mapView = MKMapView(frame: .zero) // 建立填滿可用空間的地圖。
        mapView.delegate = context.coordinator // 指定協調器處理縣市覆蓋層繪製。
        mapView.mapType = .standard // 使用標準地圖樣式保留縣市與道路資訊。
        mapView.pointOfInterestFilter = .includingAll // 顯示 Apple 地圖餐廳、商店與景點，讓使用者可直接點選查看資訊。
        mapView.showsUserLocation = true // 顯示系統藍點讓使用者辨識目前位置。
        let center = CLLocationCoordinate2D(latitude: 23.75, longitude: 121.0) // 設定台灣中央附近座標。
        let region = MKCoordinateRegion(center: center, span: MKCoordinateSpan(latitudeDelta: 5.3, longitudeDelta: 4.1)) // 建立可完整顯示台灣的預設範圍。
        mapView.setRegion(region, animated: false) // 首次顯示時將地圖定位至台灣。
        let recognizer = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleTap(_:))) // 建立單點手勢辨識器。
        recognizer.cancelsTouchesInView = false // 保留地圖原本的縮放與移動互動。
        recognizer.delegate = context.coordinator // 由協調器排除災害標記與地圖控制項避免誤觸查詢。
        mapView.addGestureRecognizer(recognizer) // 將單點手勢加入地圖。
        context.coordinator.mapView = mapView // 保存地圖參考供座標轉換與重新繪製使用。
        context.coordinator.loadCountyBoundaries(into: mapView) // 從 App 內建 GeoJSON 載入台灣縣市行政區塊。
        context.coordinator.updateDynamicLayers(in: mapView) // 加入首次顯示所需的氣象、地震與颱風圖層。
        return mapView // 回傳完成設定的地圖。
    } // 結束地圖建立函式。
    func updateUIView(_ mapView: MKMapView, context: Context) { // 在濕度資料或語言狀態變更時更新地圖。
        context.coordinator.parent = self // 更新協調器所持有的最新回呼與濕度資料。
        context.coordinator.updateDynamicLayers(in: mapView) // 依最新切換狀態更新氣象、地震與颱風圖層。
        context.coordinator.focusIfNeeded(in: mapView) // 當目前位置更新時將地圖平順移至該座標。
        for overlay in mapView.overlays { mapView.renderer(for: overlay)?.setNeedsDisplay() } // 要求所有縣市區塊依最新濕度重新著色。
    } // 結束地圖更新函式。
    final class Coordinator: NSObject, MKMapViewDelegate, UIGestureRecognizerDelegate { // 協調 SwiftUI、MapKit、GeoJSON 與點擊事件。
        var parent: WeatherMapView // 保存最新的父畫面設定。
        weak var mapView: MKMapView? // 弱參考地圖以避免循環持有。
        private var centers: [ObjectIdentifier: CLLocationCoordinate2D] = [:] // 保存每個縣市覆蓋層的代表中心座標。
        private var weatherTileOverlay: MKTileOverlay? // 保存目前使用的降雨氣象圖磚以便切換。
        private var typhoonCloudOverlay: MKTileOverlay? // 保存用來觀察熱帶雲系組織的 OpenWeather 雲層圖磚。
        private var lastFocusedCoordinate: CLLocationCoordinate2D? // 保存上次置中的座標避免每次畫面更新都重設地圖。
        private var lastTripSignature = "" // 記錄已顯示的今日行程，避免地圖重複縮放。
        init(parent: WeatherMapView) { self.parent = parent } // 接收並保存父畫面設定。
        func loadCountyBoundaries(into mapView: MKMapView) { // 解析並加入台灣縣市行政區 GeoJSON。
            guard let url = Bundle.main.url(forResource: "TaiwanCounties", withExtension: "geojson"), let data = try? Data(contentsOf: url) else { return } // 確認 App 內建行政區檔案存在且可讀取。
            guard let features = try? MKGeoJSONDecoder().decode(data).compactMap({ $0 as? MKGeoJSONFeature }) else { return } // 將 GeoJSON 解碼為 MapKit 地理特徵。
            for feature in features { // 逐一處理二十二個縣市地理特徵。
                for geometry in feature.geometry { // 處理單一或多重島嶼所形成的行政區幾何。
                    guard let overlay = geometry as? MKOverlay else { continue } // 僅將可繪製的多邊形幾何加入地圖。
                    centers[ObjectIdentifier(overlay as AnyObject)] = overlay.coordinate // 保存行政區中心供濕度取樣配對。
                    mapView.addOverlay(overlay, level: .aboveRoads) // 將縣市顏色置於道路上方以清楚顯示區塊。
                } // 結束行政區幾何迴圈。
            } // 結束縣市特徵迴圈。
        } // 結束行政區載入函式。
        func updateDynamicLayers(in mapView: MKMapView) { // 依畫面狀態更新可切換的動態地圖圖層。
            if parent.showWeatherMap && weatherTileOverlay == nil { // 判斷是否需要首次加入降雨氣象圖磚。
                let template = "https://tile.openweathermap.org/map/precipitation_new/{z}/{x}/{y}.png?appid=\(APIConfig.openWeatherAPIKey)" // 建立 OpenWeather 降雨圖層網址模板。
                let overlay = MKTileOverlay(urlTemplate: template) // 建立可隨地圖縮放下載的氣象圖磚覆蓋層。
                overlay.canReplaceMapContent = false // 保留 Apple 地圖作為氣象圖層底圖。
                overlay.minimumZ = 1 // 限制圖磚請求在 OpenWeather 支援的最低縮放層級內。
                overlay.maximumZ = 19 // 限制圖磚請求在 OpenWeather 支援的最高縮放層級內。
                weatherTileOverlay = overlay // 保存圖磚參考供之後移除。
                mapView.addOverlay(overlay, level: .aboveLabels) // 將半透明降雨圖層放在地圖標籤上方。
            } else if !parent.showWeatherMap, let overlay = weatherTileOverlay { // 判斷是否需要移除目前降雨圖層。
                mapView.removeOverlay(overlay) // 從地圖移除降雨氣象圖磚。
                weatherTileOverlay = nil // 清除已移除的圖磚參考。
            } // 結束氣象圖磚切換判斷。
            if parent.showTyphoons && typhoonCloudOverlay == nil { // 開啟颱風資訊時判斷是否需要加入雲層觀察圖。
                let template = "https://tile.openweathermap.org/map/clouds_new/{z}/{x}/{y}.png?appid=\(APIConfig.openWeatherAPIKey)" // 建立 OpenWeather 即時雲量圖層網址模板。
                let overlay = MKTileOverlay(urlTemplate: template) // 建立隨地圖縮放下載的雲層圖磚。
                overlay.canReplaceMapContent = false // 保留 Apple 地圖、濕度行政區與災害資訊。
                overlay.minimumZ = 1 // 限制圖磚請求在服務支援的最低縮放層級內。
                overlay.maximumZ = 19 // 限制圖磚請求在服務支援的最高縮放層級內。
                typhoonCloudOverlay = overlay // 保存雲層圖磚供關閉圖層時移除。
                mapView.addOverlay(overlay, level: .aboveLabels) // 將半透明雲層放到地圖標籤上方以便觀察雲系。
            } else if !parent.showTyphoons, let overlay = typhoonCloudOverlay { // 關閉颱風資訊時判斷是否需要移除雲層。
                mapView.removeOverlay(overlay) // 從地圖移除熱帶雲系觀察圖層。
                typhoonCloudOverlay = nil // 清除已移除的雲層圖磚參考。
            } // 結束雲層觀察圖切換判斷。
            let oldDynamicAnnotations = mapView.annotations.filter { $0 is EarthquakeAnnotation || $0 is TyphoonAnnotation || $0 is TyphoonDirectionAnnotation } // 找出先前加入的地震、颱風與方向標記。
            mapView.removeAnnotations(oldDynamicAnnotations) // 移除舊動態標記避免資料更新後重複。
            let oldTyphoonLines = mapView.overlays.compactMap { $0 as? TyphoonPolyline } // 找出先前加入的颱風路徑。
            mapView.removeOverlays(oldTyphoonLines) // 移除舊颱風路徑避免重複。
            let orderedTripLocations = parent.tripLocations.sorted { $0.visitOrder < $1.visitOrder }
            let signature = orderedTripLocations.map { String($0.id) }.joined(separator: "-")
            if signature != lastTripSignature {
                lastTripSignature = signature
                mapView.removeAnnotations(mapView.annotations.filter { $0 is TripLocationAnnotation })
                mapView.removeOverlays(mapView.overlays.compactMap { $0 as? TripRoutePolyline })
                mapView.addAnnotations(orderedTripLocations.map(TripLocationAnnotation.init))
                if orderedTripLocations.count > 1 {
                    var coordinates = orderedTripLocations.map { CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude) }
                    mapView.addOverlay(TripRoutePolyline(coordinates: &coordinates, count: coordinates.count), level: .aboveLabels)
                }
                if !orderedTripLocations.isEmpty {
                    let points = orderedTripLocations.map { MKMapPoint(CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude)) }
                    let rect = points.reduce(MKMapRect.null) { $0.union(MKMapRect(origin: $1, size: MKMapSize(width: 1, height: 1))) }
                    mapView.setVisibleMapRect(rect, edgePadding: UIEdgeInsets(top: 90, left: 55, bottom: 130, right: 55), animated: true)
                }
            }
            if parent.showEarthquakes { // 判斷是否顯示中央氣象署地震圖層。
                let annotations = parent.earthquakes.map { EarthquakeAnnotation(event: $0) } // 將地震事件轉成帶有規模與報告的地圖標記。
                mapView.addAnnotations(annotations) // 將所有近期震央加入地圖。
            } // 結束地震圖層更新。
            if parent.showTyphoons { // 判斷是否顯示中央氣象署颱風圖層。
                for track in parent.typhoons { // 逐一處理目前所有熱帶氣旋。
                    if let latest = track.coordinates.last { mapView.addAnnotation(TyphoonAnnotation(name: track.name, coordinate: latest)) } // 在最新位置加入颱風標記。
                    guard track.coordinates.count > 1 else { continue } // 至少兩個位置才建立路徑線。
                    let polyline = TyphoonPolyline(coordinates: track.coordinates, count: track.coordinates.count) // 以分析與預報位置建立颱風路徑線。
                    mapView.addOverlay(polyline, level: .aboveLabels) // 將颱風路徑顯示在地圖標籤上方。
                    for index in 0..<(track.coordinates.count - 1) { // 逐段建立可直接辨認移動方向的箭頭。
                        let start = track.coordinates[index] // 取得目前路徑段的起點。
                        let end = track.coordinates[index + 1] // 取得目前路徑段的終點。
                        let midpoint = CLLocationCoordinate2D(latitude: (start.latitude + end.latitude) / 2, longitude: (start.longitude + end.longitude) / 2) // 計算箭頭要顯示的路徑中點。
                        mapView.addAnnotation(TyphoonDirectionAnnotation(coordinate: midpoint, bearing: bearing(from: start, to: end))) // 將旋轉至移動方向的箭頭加入地圖。
                    } // 結束颱風方向箭頭建立迴圈。
                } // 結束颱風路徑迴圈。
            } // 結束颱風圖層更新。
        } // 結束動態圖層更新函式。
        func focusIfNeeded(in mapView: MKMapView) { // 僅在目標位置真正改變時重新置中地圖。
            guard let coordinate = parent.focusCoordinate else { return } // 沒有目前位置時保留使用者正在瀏覽的地圖範圍。
            if let previous = lastFocusedCoordinate, abs(previous.latitude - coordinate.latitude) < 0.0001, abs(previous.longitude - coordinate.longitude) < 0.0001 { return } // 避免 SwiftUI 更新造成地圖反覆跳回目前位置。
            lastFocusedCoordinate = coordinate // 記錄本次已處理的置中座標。
            let region = MKCoordinateRegion(center: coordinate, span: MKCoordinateSpan(latitudeDelta: 1.2, longitudeDelta: 1.0)) // 建立兼顧目前位置與周邊縣市的地圖範圍。
            mapView.setRegion(region, animated: true) // 以動畫將地圖移至使用者目前位置。
        } // 結束目前位置置中函式。
        @objc func handleTap(_ recognizer: UITapGestureRecognizer) { // 處理使用者在縣市區塊上的單點操作。
            guard recognizer.state == .ended, let mapView else { return } // 僅在點擊成功結束時執行一次。
            let point = recognizer.location(in: mapView) // 取得點擊在地圖視圖中的位置。
            let coordinate = mapView.convert(point, toCoordinateFrom: mapView) // 將畫面位置轉成地理座標。
            let oldSelections = mapView.annotations.filter { !($0 is MKUserLocation) && !($0 is EarthquakeAnnotation) && !($0 is TyphoonAnnotation) && !($0 is TyphoonDirectionAnnotation) && !($0 is TripLocationAnnotation) } // 僅找出前一次使用者點擊標記並保留災害與行程圖層。
            mapView.removeAnnotations(oldSelections) // 移除前一次點擊留下的選取標記。
            let annotation = MKPointAnnotation() // 建立新的地圖選取標記。
            annotation.coordinate = coordinate // 將點擊座標指定給選取標記。
            mapView.addAnnotation(annotation) // 在地圖上顯示使用者選取的位置。
            parent.onSelect(coordinate) // 將經緯度傳回 SwiftUI 畫面查詢 OpenWeather 詳細資料。
        } // 結束單點處理函式。
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool { // 判斷本次觸控是否應轉成地區天氣查詢。
            var touchedView: UIView? = touch.view // 從實際接收觸控的最內層視圖開始檢查。
            while let view = touchedView { // 沿父視圖階層檢查是否點到地圖標記或控制項。
                if view is MKAnnotationView || view is UIControl { return false } // 點擊地震、颱風、定位標記或控制項時不額外查詢 OpenWeather。
                touchedView = view.superview // 繼續檢查上一層視圖。
            } // 結束觸控視圖階層檢查。
            return true // 點擊一般地圖區域時允許查詢該位置天氣。
        } // 結束地圖點擊過濾函式。
        func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer { // 為每個縣市行政區建立多邊形繪製器。
            if let tileOverlay = overlay as? MKTileOverlay { let renderer = MKTileOverlayRenderer(tileOverlay: tileOverlay); renderer.alpha = tileOverlay === typhoonCloudOverlay ? 0.42 : 0.68; return renderer } // 雲層使用較低透明度，降雨使用較高透明度並共同保留底圖可讀性。
            if let polyline = overlay as? TyphoonPolyline { // 判斷目前覆蓋層是否為颱風路徑。
                let renderer = MKPolylineRenderer(polyline: polyline) // 建立颱風路徑線繪製器。
                renderer.strokeColor = UIColor.systemYellow.withAlphaComponent(1.0) // 使用亮黃色讓颱風路徑在藍色濕度與降雨圖層上保持高對比。
                renderer.lineWidth = 8 // 進一步加粗路徑線讓它在手機地圖上清楚可見。
                renderer.lineCap = .round // 將每段線端改成圓角以提升路徑連續感。
                renderer.lineJoin = .round // 將路徑轉折處改成圓角避免尖銳斷裂。
                return renderer // 回傳完成設定的颱風路徑繪製器。
            } // 結束颱風路徑判斷。
            if let polyline = overlay as? TripRoutePolyline {
                let renderer = MKPolylineRenderer(polyline: polyline)
                renderer.strokeColor = .systemBlue
                renderer.lineWidth = 7
                renderer.lineCap = .round
                renderer.lineJoin = .round
                return renderer
            }
            let renderer: MKOverlayPathRenderer // 宣告可共用填色與邊界設定的路徑繪製器。
            if let polygon = overlay as? MKPolygon { renderer = MKPolygonRenderer(polygon: polygon) } // 為單一陸地縣市建立多邊形繪製器。
            else if let multiPolygon = overlay as? MKMultiPolygon { renderer = MKMultiPolygonRenderer(multiPolygon: multiPolygon) } // 為包含離島的縣市建立多重多邊形繪製器。
            else { return MKOverlayRenderer(overlay: overlay) } // 非多邊形資料使用不著色的預設繪製器。
            let humidity = humidityNearest(to: centers[ObjectIdentifier(overlay as AnyObject)] ?? overlay.coordinate) // 取得最接近此縣市中心的即時濕度。
            renderer.fillColor = parent.showHumidity ? humidityColor(for: humidity) : UIColor.clear // 依濕度級距使用淺青至深藍的高對比實色填滿縣市。
            renderer.strokeColor = parent.showHumidity ? UIColor.white : UIColor.clear // 只有濕度圖層開啟時使用純白縣市分隔線。
            renderer.lineWidth = 2.2 // 加粗縣市行政邊界使各濕度區塊更容易辨認。
            return renderer // 回傳完成設定的縣市繪製器。
        } // 結束行政區繪製器函式。
        func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? { // 建立地震、颱風與一般選取位置的標記外觀。
            if let trip = annotation as? TripLocationAnnotation {
                let identifier = "TripLocation"
                let view = (mapView.dequeueReusableAnnotationView(withIdentifier: identifier) as? MKMarkerAnnotationView) ?? MKMarkerAnnotationView(annotation: trip, reuseIdentifier: identifier)
                view.annotation = trip
                view.markerTintColor = .systemBlue
                view.glyphText = String(trip.location.visitOrder)
                view.canShowCallout = true
                view.rightCalloutAccessoryView = UIButton(type: .detailDisclosure)
                return view
            }
            if let earthquake = annotation as? EarthquakeAnnotation { // 判斷標記是否為地震事件。
                let identifier = "Earthquake" // 定義可重複使用的地震標記識別碼。
                let view = (mapView.dequeueReusableAnnotationView(withIdentifier: identifier) as? MKMarkerAnnotationView) ?? MKMarkerAnnotationView(annotation: earthquake, reuseIdentifier: identifier) // 取得或建立地震標記視圖。
                view.annotation = earthquake // 指定目前地震事件給重複使用的標記。
                view.markerTintColor = .systemRed // 使用紅色表示震央。
                view.glyphImage = UIImage(systemName: "waveform.path.ecg") // 使用震動波形圖示辨識地震。
                view.canShowCallout = true // 允許點擊標記查看規模與報告摘要。
                return view // 回傳地震標記視圖。
            } // 結束地震標記判斷。
            if let typhoon = annotation as? TyphoonAnnotation { // 判斷標記是否為颱風位置。
                let identifier = "Typhoon" // 定義可重複使用的颱風標記識別碼。
                let view = (mapView.dequeueReusableAnnotationView(withIdentifier: identifier) as? MKMarkerAnnotationView) ?? MKMarkerAnnotationView(annotation: typhoon, reuseIdentifier: identifier) // 取得或建立颱風標記視圖。
                view.annotation = typhoon // 指定目前颱風資料給重複使用的標記。
                view.markerTintColor = .systemOrange // 使用橘色凸顯熱帶氣旋並與藍色氣象圖層形成對比。
                view.glyphImage = UIImage(systemName: "hurricane") // 使用颶風系統圖示辨識颱風。
                view.canShowCallout = true // 允許點擊標記查看颱風名稱。
                return view // 回傳颱風標記視圖。
            } // 結束颱風標記判斷。
            if let direction = annotation as? TyphoonDirectionAnnotation { // 判斷標記是否為颱風移動方向箭頭。
                let identifier = "TyphoonDirection" // 定義可重複使用的方向箭頭識別碼。
                let view = mapView.dequeueReusableAnnotationView(withIdentifier: identifier) ?? MKAnnotationView(annotation: direction, reuseIdentifier: identifier) // 取得或建立方向箭頭視圖。
                view.annotation = direction // 指定目前方向資料給重複使用的標記。
                view.image = UIImage(systemName: "arrow.up.circle.fill")?.withTintColor(.systemOrange, renderingMode: .alwaysOriginal) // 使用具有圓形底座的橘色指向箭頭提高辨識度。
                view.bounds.size = CGSize(width: 36, height: 36) // 放大箭頭使方向在手機畫面上容易辨識。
                view.transform = CGAffineTransform(rotationAngle: direction.bearing) // 依颱風移動方位旋轉箭頭。
                view.canShowCallout = false // 方向箭頭僅用於視覺提示不顯示資訊泡泡。
                return view // 回傳完成旋轉的颱風方向箭頭。
            } // 結束颱風方向箭頭判斷。
            return nil // 一般使用者選取位置交由 MapKit 使用預設標記。
        } // 結束標記視圖函式。
        func mapView(_ mapView: MKMapView, annotationView view: MKAnnotationView, calloutAccessoryControlTapped control: UIControl) {
            guard let annotation = view.annotation as? TripLocationAnnotation else { return }
            parent.onTripLocationSelect?(annotation.location)
        }
        func mapView(_ mapView: MKMapView, didSelect annotation: MKAnnotation) {
            guard let feature = annotation as? MKMapFeatureAnnotation else { return }
            Task {
                guard let mapItem = try? await MKMapItemRequest(mapFeatureAnnotation: feature).mapItem else { return }
                let placemark = mapItem.placemark
                let location = TripLocation(
                    id: "mapkit-\(UUID().uuidString)",
                    tripDayID: "map-selection",
                    googlePlaceID: nil,
                    placeName: mapItem.name ?? feature.title ?? "地圖地點",
                    address: placemark.title,
                    latitude: placemark.coordinate.latitude,
                    longitude: placemark.coordinate.longitude,
                    placeType: mapItem.pointOfInterestCategory?.rawValue,
                    arrivalTime: nil,
                    departureTime: nil,
                    visitOrder: 0,
                    transportType: nil,
                    note: nil
                )
                await MainActor.run { self.parent.onPlaceSelect?(location) }
            }
        }
        private func bearing(from start: CLLocationCoordinate2D, to end: CLLocationCoordinate2D) -> CGFloat { // 計算起點朝向終點的球面方位角。
            let latitude1 = start.latitude * .pi / 180 // 將起點緯度由角度轉成弧度。
            let latitude2 = end.latitude * .pi / 180 // 將終點緯度由角度轉成弧度。
            let longitudeDelta = (end.longitude - start.longitude) * .pi / 180 // 計算兩點經度差並轉成弧度。
            let y = sin(longitudeDelta) * cos(latitude2) // 計算方位角公式的垂直分量。
            let x = cos(latitude1) * sin(latitude2) - sin(latitude1) * cos(latitude2) * cos(longitudeDelta) // 計算方位角公式的水平分量。
            return CGFloat(atan2(y, x)) // 回傳可直接套用至箭頭旋轉變形的弧度。
        } // 結束颱風方位角計算函式。
        private func humidityNearest(to coordinate: CLLocationCoordinate2D) -> Int { // 尋找最接近縣市中心的濕度取樣。
            parent.samples.min { lhs, rhs in distanceSquared(lhs.coordinate, coordinate) < distanceSquared(rhs.coordinate, coordinate) }?.humidity ?? 45 // 找不到即時資料時以中低透明度備援。
        } // 結束最近濕度查詢函式。
        private func humidityColor(for humidity: Int) -> UIColor { // 將濕度數值轉換成差異明顯的分級顏色。
            if humidity < 55 { return UIColor(red: 0.20, green: 0.82, blue: 0.95, alpha: 0.52) } // 低濕度使用明亮淺青色。
            if humidity < 65 { return UIColor(red: 0.05, green: 0.62, blue: 0.93, alpha: 0.58) } // 中低濕度使用清楚天藍色。
            if humidity < 75 { return UIColor(red: 0.00, green: 0.38, blue: 0.88, alpha: 0.66) } // 中高濕度使用飽和藍色。
            if humidity < 85 { return UIColor(red: 0.05, green: 0.18, blue: 0.68, alpha: 0.74) } // 高濕度使用深藍色。
            return UIColor(red: 0.18, green: 0.03, blue: 0.48, alpha: 0.80) // 極高濕度使用深紫藍色。
        } // 結束濕度分級顏色函式。
        private func distanceSquared(_ lhs: CLLocationCoordinate2D, _ rhs: CLLocationCoordinate2D) -> Double { // 計算兩座標的快速平方距離。
            let latitude = lhs.latitude - rhs.latitude // 計算緯度差。
            let longitude = lhs.longitude - rhs.longitude // 計算經度差。
            return latitude * latitude + longitude * longitude // 回傳可供近距離比較的平方距離。
        } // 結束平方距離函式。
    } // 結束地圖協調器。
} // 結束 SwiftUI 地圖包裝。
final class EarthquakeAnnotation: NSObject, MKAnnotation { // 將地震模型轉成可顯示的 MapKit 標記。
    let coordinate: CLLocationCoordinate2D // 儲存震央座標。
    let title: String? // 儲存地震規模與位置作為標記標題。
    let subtitle: String? // 儲存發生時間與報告摘要作為標記副標題。
    init(event: EarthquakeEvent) { coordinate = event.coordinate; title = "M\(String(format: "%.1f", event.magnitude)) \(event.location)"; subtitle = "\(event.originTime) \(event.reportContent)"; super.init() } // 由中央氣象署地震事件建立完整標記。
} // 結束地震標記模型。
final class TyphoonAnnotation: NSObject, MKAnnotation { // 將颱風最新位置轉成可顯示的 MapKit 標記。
    let coordinate: CLLocationCoordinate2D // 儲存颱風最新中心座標。
    let title: String? // 儲存颱風名稱作為標記標題。
    init(name: String, coordinate: CLLocationCoordinate2D) { self.title = name; self.coordinate = coordinate; super.init() } // 由颱風名稱與位置建立標記。
} // 結束颱風標記模型。
final class TyphoonPolyline: MKPolyline { // 建立可與一般覆蓋層區分的颱風路徑型別。
} // 結束颱風路徑型別。
final class TripRoutePolyline: MKPolyline {}
final class TripLocationAnnotation: NSObject, MKAnnotation {
    let location: TripLocation
    let coordinate: CLLocationCoordinate2D
    let title: String?
    let subtitle: String?
    init(location: TripLocation) {
        self.location = location
        coordinate = CLLocationCoordinate2D(latitude: location.latitude, longitude: location.longitude)
        title = "\(location.visitOrder). \(location.placeName)"
        subtitle = "\(String((location.arrivalTime ?? "--:--").prefix(5)))・點右側按鈕開始導航"
        super.init()
    }
}
final class TyphoonDirectionAnnotation: NSObject, MKAnnotation { // 建立可在颱風路徑中顯示移動方向的箭頭標記。
    let coordinate: CLLocationCoordinate2D // 儲存方向箭頭所在的路徑中點。
    let bearing: CGFloat // 儲存由起點朝向終點的旋轉弧度。
    init(coordinate: CLLocationCoordinate2D, bearing: CGFloat) { self.coordinate = coordinate; self.bearing = bearing; super.init() } // 接收中點與方位角建立方向標記。
} // 結束颱風方向箭頭模型。
