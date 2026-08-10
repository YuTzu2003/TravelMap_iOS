import SwiftUI // 匯入 SwiftUI，提供自適應全螢幕版面與狀態管理能力。
import CoreLocation // 匯入 CoreLocation，提供目前位置與地圖置中座標型別。
import MapKit
struct ContentView: View { // 建立上方目前位置資訊與下方互動地圖的主畫面。
    @StateObject private var viewModel = WeatherViewModel() // 建立並持有所有氣象與災害資料狀態。
    @StateObject private var locationManager = LocationManager() // 建立並持有一次性目前位置服務。
    @State private var showLayers = false // 控制地圖圖層面板是否展開。
    @State private var todayTripName: String?
    @State private var todayLocations: [TripLocation] = []
    @State private var showItineraryDetails = false
    @State private var selectedTripLocation: TripLocation?
    private let brandGreen = Color(red: 0.0, green: 0.39, blue: 0.25) // 定義 App 共用的深綠品牌色。
    var body: some View { // 定義不留下上下黑邊的完整主畫面。
        VStack(spacing: 0) { // 將目前位置摘要固定在上方並讓地圖填滿剩餘空間。
            currentLocationHeader // 顯示目前位置的 OpenWeather 即時資訊。
            mapArea // 顯示縣市濕度、氣象、地震與颱風互動地圖。
        } // 結束上下分區排列。
        .frame(maxWidth: .infinity, maxHeight: .infinity) // 讓主畫面完整使用裝置可用尺寸。
        .background(Color(uiColor: .systemBackground).ignoresSafeArea()) // 以系統背景延伸安全區避免上下出現黑邊。
        .tint(brandGreen) // 將可互動元件統一套用品牌綠色。
        .task { async let dashboard: Void = viewModel.loadDashboard(); async let itinerary: Void = loadTodayItinerary(); _ = await (dashboard, itinerary); locationManager.requestLocation() } // 平行載入天氣與今日行程。
        .onReceive(locationManager.$coordinate) { coordinate in // 監聽定位服務回傳的新座標。
            guard let coordinate else { return } // 尚未取得有效位置時不進行網路查詢。
            Task { await viewModel.loadCurrentLocation(coordinate: coordinate) } // 取得位置後查詢該地的 OpenWeather 即時天氣並置中地圖。
        } // 結束目前位置監聽。
        .onReceive(NotificationCenter.default.publisher(for: .homeItineraryChanged)) { _ in Task { await loadTodayItinerary() } }
        .onReceive(NotificationCenter.default.publisher(for: .appLanguageChanged)) { notification in
            guard let language = notification.object as? AppLanguage else { return }
            Task {
                await viewModel.switchLanguage(to: language)
                if let coordinate = locationManager.coordinate { await viewModel.loadCurrentLocation(coordinate: coordinate) }
            }
        }
        .sheet(item: $viewModel.selectedWeather) { detail in // 點擊地圖並查詢成功後顯示詳細天氣面板。
            WeatherDetailView(detail: detail, localizer: viewModel.localizer, brandGreen: brandGreen) // 地圖點擊面板僅顯示 OpenWeather 詳細資料而不呼叫 Gemini。
                .presentationDetents([.medium, .large]) // 允許詳細面板在半高與全高間切換。
                .presentationDragIndicator(.visible) // 顯示系統拖曳指示器。
        } // 結束詳細天氣面板。
        .sheet(item: $selectedTripLocation) { location in PlaceInformationView(location: location) }
        .alert(viewModel.localizer.text(.requestFailed), isPresented: Binding(get: { viewModel.errorMessage != nil }, set: { if !$0 { viewModel.errorMessage = nil } })) { // 網路查詢失敗時顯示可關閉的錯誤提示。
            Button(viewModel.localizer.text(.close), role: .cancel) { viewModel.errorMessage = nil } // 關閉錯誤提示並清除訊息。
        } message: { // 建立錯誤提示內容。
            Text(viewModel.errorMessage ?? "") // 顯示服務層傳回的實際錯誤原因。
        } // 結束錯誤提示。
    } // 結束主畫面內容。
    private var currentLocationHeader: some View { // 建立目前位置即時天氣的頂部摘要區。
        VStack(alignment: .leading, spacing: 12) { // 垂直排列工具列與即時天氣內容。
            Group { // 依目前位置天氣的載入狀態顯示對應內容。
                if let weather = viewModel.currentLocationWeather { // 已取得目前位置天氣時顯示完整摘要。
                    HStack(alignment: .center, spacing: 16) { // 水平排列溫度與氣象數值。
                        VStack(alignment: .leading, spacing: 4) { // 垂直排列定位標題、地名與天氣描述。
                            Label(viewModel.language == .traditionalChinese ? "目前位置" : "CURRENT LOCATION", systemImage: "location.fill").font(.caption.bold()).foregroundStyle(.white.opacity(0.78)) // 標示此區塊來自裝置定位。
                            Text(weather.response.name.isEmpty ? coordinateText(weather.coordinate) : weather.response.name).font(.title2.bold()).lineLimit(1).minimumScaleFactor(0.75) // 顯示地區名稱並在過長時自動縮小。
                            Text(weather.response.weather.first?.description.capitalized ?? "—").font(.subheadline).foregroundStyle(.white.opacity(0.86)) // 顯示目前天氣狀況。
                        } // 結束地點資訊排列。
                        Spacer() // 將大型溫度推至右側。
                        Text(String(format: "%.0f°", weather.response.main.temp)).font(.system(size: 52, weight: .black, design: .rounded)) // 以大字顯示目前攝氏溫度。
                    } // 結束目前天氣摘要列。
                    HStack(spacing: 0) { // 等寬排列體感、濕度與風速三項數值。
                        headerMetric(viewModel.language == .traditionalChinese ? "體感" : "Feels", String(format: "%.0f°", weather.response.main.feelsLike), "thermometer.medium") // 顯示目前體感溫度。
                        headerMetric(viewModel.language == .traditionalChinese ? "濕度" : "Humidity", "\(weather.response.main.humidity)%", "humidity.fill") // 顯示目前相對濕度。
                        headerMetric(viewModel.language == .traditionalChinese ? "風速" : "Wind", String(format: "%.1f m/s", weather.response.wind.speed), "wind") // 顯示目前風速。
                    } // 結束頂部氣象數值列。
                    HStack(spacing: 8) { // 水平排列 Gemini 圖示與目前位置天氣簡述。
                        Image(systemName: "sparkles").foregroundStyle(.yellow) // 使用星光圖示標示 Gemini 產生的內容。
                        HStack(alignment: .top, spacing: 7) { Text(viewModel.currentLocationExplanation).font(.caption).fixedSize(horizontal: false, vertical: true); if viewModel.isLoadingGemini { ProgressView().controlSize(.mini).tint(.white) } } // 先顯示本機建議，模型只在背景快速更新。
                        Spacer(minLength: 4)
                        Button { Task { await viewModel.loadDashboard(); if let coordinate = locationManager.coordinate { viewModel.currentLocationWeather = nil; await viewModel.loadCurrentLocation(coordinate: coordinate) } else { locationManager.requestLocation() } } } label: {
                            Image(systemName: "arrow.clockwise").font(.caption.bold()).frame(width: 28, height: 28).background(.white.opacity(0.14), in: Circle())
                        }.buttonStyle(.plain).accessibilityLabel(viewModel.language == .traditionalChinese ? "重新整理" : "Refresh")
                    } // 結束 Gemini 簡短天氣說明列。
                } else { // 尚未取得目前位置天氣時顯示定位狀態。
                    HStack(spacing: 12) { // 水平排列定位圖示、提示與重試按鈕。
                        Image(systemName: locationManager.authorizationDenied ? "location.slash.fill" : "location.fill").font(.title2) // 依授權狀態顯示定位或禁止定位圖示。
                        VStack(alignment: .leading, spacing: 3) { // 垂直排列狀態標題與說明。
                            Text(locationManager.authorizationDenied ? (viewModel.language == .traditionalChinese ? "尚未允許定位" : "Location access disabled") : (viewModel.language == .traditionalChinese ? "正在取得目前位置…" : "Finding your location…")).font(.headline) // 顯示定位中或尚未授權狀態。
                            Text(viewModel.language == .traditionalChinese ? "允許定位後會在此顯示所在地天氣" : "Allow location access to show local weather here").font(.caption).foregroundStyle(.white.opacity(0.78)) // 說明定位權限的用途。
                        } // 結束定位狀態文字。
                        Spacer() // 將定位重試按鈕推至右側。
                        Button { locationManager.requestLocation() } label: { Image(systemName: "location.circle.fill").font(.title2) } // 讓使用者重新請求目前位置。
                    } // 結束定位狀態排列。
                    .frame(minHeight: 78) // 保持載入前後頂部區域高度穩定。
                } // 結束目前位置天氣狀態判斷。
            } // 結束目前位置內容群組。
        } // 結束目前位置頂部排列。
        .foregroundStyle(.white) // 將頂部主要文字與圖示統一設為白色。
        .padding(.horizontal, 18) // 在頂部內容左右加入舒適留白。
        .padding(.top, 12) // 在狀態列安全區下方加入留白。
        .padding(.bottom, 16) // 在頂部資訊與地圖間加入留白。
        .background(LinearGradient(colors: [brandGreen, Color(red: 0.0, green: 0.55, blue: 0.55)], startPoint: .topLeading, endPoint: .bottomTrailing)) // 使用天氣感綠藍漸層建立明確資訊區。
    } // 結束目前位置即時天氣摘要區。
    private var mapArea: some View { // 建立填滿剩餘高度的互動地圖區。
        ZStack(alignment: .topTrailing) { // 將圖層控制與載入提示疊放在地圖上。
            WeatherMapView(samples: viewModel.humiditySamples, earthquakes: viewModel.earthquakes, typhoons: viewModel.typhoons, showHumidity: viewModel.showHumidity, showWeatherMap: viewModel.showWeatherMap, showEarthquakes: viewModel.showEarthquakes, showTyphoons: viewModel.showTyphoons, tripLocations: todayLocations, onTripLocationSelect: { selectedTripLocation = $0 }, onPlaceSelect: { selectedTripLocation = $0 }, focusCoordinate: viewModel.mapFocusCoordinate) { coordinate in // 顯示天氣圖層、Apple 地圖店家與今日行程。
                Task { await viewModel.select(coordinate: coordinate) } // 點擊任意地區時只查詢 OpenWeather 詳細資料。
            } // 結束互動地圖。
            VStack(alignment: .trailing, spacing: 10) { // 垂直排列地圖控制與圖層面板。
                HStack(spacing: 8) { // 水平排列定位與圖層按鈕。
                    mapButton("location.fill") { if let coordinate = locationManager.coordinate { viewModel.mapFocusCoordinate = nil; DispatchQueue.main.async { viewModel.mapFocusCoordinate = coordinate } } else { locationManager.requestLocation() } } // 將地圖重新置中目前位置或重新定位。
                    mapButton("square.3.layers.3d") { withAnimation(.spring(response: 0.3)) { showLayers.toggle() } } // 展開或收合地圖圖層面板。
                } // 結束地圖操作按鈕列。
                if showLayers { layerPanel.transition(.move(edge: .trailing).combined(with: .opacity)) } // 展開時顯示所有氣象與災害圖層開關。
            } // 結束地圖控制排列。
            .padding(12) // 讓控制按鈕與地圖邊緣保持距離。
            if let todayTripName, !todayLocations.isEmpty {
                VStack { HStack { todayTripCard(todayTripName); Spacer() }; Spacer() }.padding(12).padding(.top, 54)
            }
            if viewModel.isLoadingDetail { // 點擊位置詳細天氣正在載入時顯示進度。
                ProgressView(viewModel.language == .traditionalChinese ? "正在查詢 OpenWeather…" : "Loading OpenWeather…") // 明確表示此階段不會自動呼叫 Gemini。
                    .padding(16) // 在載入內容四周加入留白。
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16)) // 使用材質背景保持地圖可見。
            } // 結束詳細天氣載入提示。
            VStack { Spacer(); HStack { mapLegend; Spacer() } } // 將目前啟用圖層的圖例與資料狀態固定在地圖左下角。
                .padding(12) // 讓圖例與地圖邊緣及 Home Indicator 保持安全距離。
                .allowsHitTesting(false) // 讓圖例下方的地圖仍能接收縮放與點擊操作。
            VStack { Spacer(); Text("點選地圖上的店家可查看資訊與導航").font(.caption2.bold()).foregroundStyle(.primary).padding(.horizontal, 11).padding(.vertical, 7).background(.ultraThickMaterial, in: Capsule()).padding(.bottom, 12) }
                .allowsHitTesting(false)
        } // 結束互動地圖疊層。
        .frame(maxWidth: .infinity, maxHeight: .infinity) // 讓地圖填滿頂部摘要以外的所有空間。
    } // 結束互動地圖區。
    private func todayTripCard(_ name: String) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            Button { withAnimation(.spring(response: 0.3)) { showItineraryDetails.toggle() } } label: {
                HStack(spacing: 10) { Image(systemName: "point.topleft.down.to.point.bottomright.curvepath.fill").foregroundStyle(.blue); VStack(alignment: .leading, spacing: 2) { Text(name).font(.subheadline.bold()).foregroundStyle(.primary).lineLimit(1); Text("\(todayLocations.count) 站行程・點標記可導航").font(.caption2).foregroundStyle(.secondary) }; Image(systemName: showItineraryDetails ? "chevron.up" : "chevron.down").font(.caption.bold()).foregroundStyle(.secondary) }
            }.buttonStyle(.plain)
            if showItineraryDetails {
                ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: 8) { ForEach(todayLocations.sorted { $0.visitOrder < $1.visitOrder }) { location in Button { selectedTripLocation = location } label: { HStack(spacing: 5) { Text("\(location.visitOrder)").font(.caption2.bold()).foregroundStyle(.white).frame(width: 21, height: 21).background(.blue, in: Circle()); Text(location.placeName).font(.caption.bold()).lineLimit(1) }.padding(.horizontal, 8).padding(.vertical, 6).background(Color.blue.opacity(0.10), in: Capsule()) }.buttonStyle(.plain) } } }
            }
        }.frame(maxWidth: 310, alignment: .leading).padding(12).background(.ultraThickMaterial, in: RoundedRectangle(cornerRadius: 17)).overlay { RoundedRectangle(cornerRadius: 17).stroke(Color.blue.opacity(0.16)) }.shadow(color: .black.opacity(0.14), radius: 10, y: 4)
    }
    private func loadTodayItinerary() async {
        if let selectedDayID = HomeItinerarySelection.dayID {
            do {
                let selectedDay: TripDay = try await TravelAPI.shared.request("trip-days/\(selectedDayID)")
                let locations = (selectedDay.locations ?? []).sorted { $0.visitOrder < $1.visitOrder }
                if !locations.isEmpty { todayTripName = HomeItinerarySelection.tripName ?? selectedDay.title ?? "選擇的行程"; todayLocations = locations; return }
            } catch { /* 選擇的行程已不存在時自動回到今日行程 */ }
        }
        let formatter = DateFormatter(); formatter.locale = Locale(identifier: "en_US_POSIX"); formatter.dateFormat = "yyyy-MM-dd"
        let today = formatter.string(from: Date())
        do {
            let trips: [Trip] = try await TravelAPI.shared.request("trips")
            for trip in trips where trip.startDate <= today && trip.endDate >= today {
                let detail: Trip = try await TravelAPI.shared.request("trips/\(trip.id)")
                if let summary = detail.days?.first(where: { $0.tripDate == today }) {
                    let day: TripDay = try await TravelAPI.shared.request("trip-days/\(summary.id)")
                    let locations = (day.locations ?? []).sorted { $0.visitOrder < $1.visitOrder }
                    if !locations.isEmpty { todayTripName = trip.name; todayLocations = locations; return }
                }
            }
            todayTripName = nil; todayLocations = []
        } catch { todayTripName = nil; todayLocations = [] }
    }
    private func openNavigation(_ location: TripLocation) {
        let item = MKMapItem(placemark: MKPlacemark(coordinate: CLLocationCoordinate2D(latitude: location.latitude, longitude: location.longitude)))
        item.name = location.placeName
        item.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeDriving])
    }
    private var layerPanel: some View { // 建立精簡的地圖圖層切換面板。
        VStack(alignment: .leading, spacing: 10) { // 垂直排列四種圖層開關。
            layerToggle(viewModel.language == .traditionalChinese ? "縣市濕度" : "County humidity", "humidity.fill", .blue, $viewModel.showHumidity) // 控制縣市濕度填色。
            layerToggle(viewModel.language == .traditionalChinese ? "降雨氣象圖" : "Precipitation", "cloud.rain.fill", .cyan, $viewModel.showWeatherMap) // 控制 OpenWeather 降雨圖磚。
            layerToggle(viewModel.language == .traditionalChinese ? "地震" : "Earthquakes", "waveform.path.ecg", .red, $viewModel.showEarthquakes) // 控制中央氣象署地震標記。
            layerToggle(viewModel.language == .traditionalChinese ? "颱風路徑與雲層" : "Typhoon path & clouds", "hurricane", .purple, $viewModel.showTyphoons) // 控制熱帶雲系觀察、正式颱風路徑與方向箭頭。
        } // 結束圖層開關排列。
        .padding(14) // 在圖層內容四周加入留白。
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16)) // 使用材質圓角背景避免遮蔽過多地圖。
        .shadow(color: .black.opacity(0.16), radius: 12, y: 5) // 加入陰影提升圖層面板辨識度。
    } // 結束圖層切換面板。
    private var mapLegend: some View { // 建立濕度、降雨與颱風圖層的即時圖例。
        VStack(alignment: .leading, spacing: 8) { // 垂直排列目前啟用圖層的資訊。
            if viewModel.showHumidity { // 開啟縣市濕度時顯示顏色級距。
                HStack(spacing: 7) { // 水平排列水滴圖示、漸層與數值範圍。
                    Image(systemName: "humidity.fill").foregroundStyle(.blue) // 使用水滴圖示標示濕度圖層。
                    LinearGradient(colors: [.cyan.opacity(0.7), .blue, .indigo, .purple], startPoint: .leading, endPoint: .trailing).frame(width: 88, height: 10).clipShape(Capsule()) // 顯示由低至高濕度的高對比顏色。
                    Text(humidityRangeText).font(.caption2.bold()) // 顯示目前全台取樣的最低與最高濕度。
                } // 結束濕度圖例排列。
            } // 結束濕度圖例判斷。
            if viewModel.showWeatherMap { Label(viewModel.language == .traditionalChinese ? "降雨圖已開啟・無色代表無降雨" : "Rain layer on · clear means no rain", systemImage: "cloud.rain.fill").font(.caption2.bold()).foregroundStyle(.cyan) } // 明確說明降雨圖層已啟用以及透明區域的意義。
            if viewModel.showTyphoons { Label(typhoonStatusText, systemImage: "hurricane").font(.caption2.bold()).foregroundStyle(viewModel.typhoons.isEmpty ? Color.secondary : Color.orange) } // 顯示活動颱風名稱數量或目前無活動颱風狀態。
        } // 結束地圖圖例內容。
        .padding(.horizontal, 11) // 在圖例左右加入精簡留白。
        .padding(.vertical, 9) // 在圖例上下加入精簡留白。
        .background(.thickMaterial, in: RoundedRectangle(cornerRadius: 13)) // 使用高可讀性的材質背景承載地圖資訊。
        .shadow(color: .black.opacity(0.15), radius: 8, y: 3) // 加入輕微陰影讓圖例與地圖分離。
    } // 結束地圖即時圖例。
    private var humidityRangeText: String { // 計算目前濕度取樣的最低與最高數值文字。
        let values = viewModel.humiditySamples.map(\.humidity) // 取得所有成功載入的濕度數值。
        guard let minimum = values.min(), let maximum = values.max() else { return viewModel.language == .traditionalChinese ? "載入中" : "Loading" } // 尚無資料時顯示載入狀態。
        return "\(minimum)%–\(maximum)%" // 回傳目前全台濕度範圍。
    } // 結束濕度範圍文字。
    private var typhoonStatusText: String { // 建立目前颱風圖層的資料狀態文字。
        guard !viewModel.typhoons.isEmpty else { return viewModel.language == .traditionalChinese ? "雲層觀察中・目前無官方活動颱風" : "Clouds shown · no official active typhoon" } // 官方無活動颱風時仍說明地圖正在顯示雲層觀察資料。
        let names = viewModel.typhoons.map(\.name).joined(separator: "、") // 合併目前所有活動颱風名稱。
        return viewModel.language == .traditionalChinese ? "颱風：\(names)・雲層不代表颱風預測" : "Typhoon: \(names) · clouds are not a forecast" // 顯示官方颱風名稱並提醒雲層本身不等於颱風預測。
    } // 結束颱風狀態文字。
    private func headerMetric(_ title: String, _ value: String, _ icon: String) -> some View { // 建立頂部等寬氣象數值。
        HStack(spacing: 7) { // 水平排列圖示與兩行數值文字。
            Image(systemName: icon).foregroundStyle(.white.opacity(0.82)) // 顯示氣象欄位圖示。
            VStack(alignment: .leading, spacing: 1) { Text(title).font(.caption2).foregroundStyle(.white.opacity(0.72)); Text(value).font(.subheadline.bold()) } // 顯示欄位名稱與即時數值。
        } // 結束頂部氣象數值排列。
        .frame(maxWidth: .infinity, alignment: .leading) // 讓三項數值平均使用頂部寬度。
    } // 結束頂部氣象數值。
    private func mapButton(_ icon: String, action: @escaping () -> Void) -> some View { // 建立一致的圓形地圖控制按鈕。
        Button(action: action) { Image(systemName: icon).font(.headline).frame(width: 26, height: 26) } // 顯示具有足夠觸控面積的系統圖示。
            .buttonStyle(.borderedProminent) // 使用高辨識度的實心品牌按鈕。
            .buttonBorderShape(.circle) // 將地圖控制按鈕設為圓形。
            .shadow(color: .black.opacity(0.18), radius: 8, y: 4) // 加入陰影使按鈕浮於地圖上方。
    } // 結束地圖控制按鈕。
    private func layerToggle(_ title: String, _ icon: String, _ color: Color, _ binding: Binding<Bool>) -> some View { // 建立一致的地圖圖層切換列。
        Toggle(isOn: binding) { Label(title, systemImage: icon).font(.caption.bold()).foregroundStyle(color) } // 顯示帶有主題色圖示的圖層名稱與開關。
            .tint(brandGreen) // 將啟用狀態統一設為品牌綠色。
    } // 結束地圖圖層切換列。
    private func coordinateText(_ coordinate: CLLocationCoordinate2D) -> String { String(format: "%.3f, %.3f", coordinate.latitude, coordinate.longitude) } // 格式化目前位置座標作為無地名時的備援。
} // 結束上方資訊與下方地圖主畫面。
