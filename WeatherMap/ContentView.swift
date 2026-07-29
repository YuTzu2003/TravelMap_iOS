import SwiftUI // 匯入 SwiftUI，提供畫面與狀態管理能力。
struct LegacyContentView: View { // 保留舊版卡片介面供設計比較但不再作為 App 主畫面。
    @StateObject private var viewModel = WeatherViewModel() // 建立並持有畫面模型。
    private let brandGreen = Color(red: 0.0, green: 0.39, blue: 0.25) // 定義參考介面的深綠品牌色。
    var body: some View { // 定義主畫面的視覺階層。
        ZStack { // 疊合主要內容與全畫面載入提示。
            Color(uiColor: .systemGroupedBackground).ignoresSafeArea() // 使用淡灰白背景區分各張內容卡片。
            ScrollView { // 允許較小裝置垂直捲動完整內容。
                VStack(spacing: 0) { // 無縫排列品牌頂欄、歡迎區與地圖內容。
                    brandHeader // 顯示深綠品牌頂欄。
                    greetingSection // 顯示大字歡迎與語言選擇區。
                    mapSection // 顯示濕度地圖與圖例卡片。
                } // 結束主內容排列。
            } // 結束垂直捲動畫面。
            if viewModel.isLoadingMap || viewModel.isLoadingDetail { // 判斷是否有資料正在載入。
                loadingOverlay // 顯示置中的品牌風格載入卡片。
            } // 結束載入狀態判斷。
        } // 結束根疊層。
        .tint(brandGreen) // 將系統互動元件統一套用品牌綠色。
        .task { await viewModel.loadHumidityMap() } // 畫面首次出現時載入台灣濕度資料。
        .sheet(item: $viewModel.selectedWeather) { detail in // 取得點擊位置天氣後顯示詳細面板。
            WeatherDetailView(detail: detail, localizer: viewModel.localizer, brandGreen: brandGreen) // 傳入地圖點擊位置的 OpenWeather 詳細資料。
        } // 結束詳細天氣面板。
        .alert(viewModel.localizer.text(.requestFailed), isPresented: Binding(get: { viewModel.errorMessage != nil }, set: { if !$0 { viewModel.errorMessage = nil } })) { // 發生錯誤時顯示提示視窗。
            Button(viewModel.localizer.text(.close), role: .cancel) { viewModel.errorMessage = nil } // 提供關閉錯誤視窗的按鈕。
        } message: { // 建立錯誤訊息內容。
            Text(viewModel.errorMessage ?? "") // 顯示服務層傳回的錯誤說明。
        } // 結束錯誤提示視窗。
    } // 結束主畫面內容。
    private var brandHeader: some View { // 建立參考介面的深綠品牌頂欄。
        HStack(spacing: 12) { // 水平排列天氣圖示、品牌名稱與語言按鈕。
            Image(systemName: "cloud.sun.fill").font(.title2).foregroundStyle(.white) // 使用雲朵太陽圖示呼應白底純天氣 App Icon。
            Text(viewModel.localizer.text(.title)).font(.system(size: 14, weight: .black, design: .rounded)).tracking(1.4).foregroundStyle(.white) // 以英文名稱顯示 App 品牌。
            Spacer() // 將語言選擇器推至畫面右側。
            languageButton(.traditionalChinese, title: viewModel.localizer.text(.chinese)) // 顯示繁體中文切換按鈕。
            languageButton(.english, title: viewModel.localizer.text(.english)) // 顯示英文切換按鈕。
        } // 結束品牌頂欄排列。
        .padding(.horizontal, 20) // 在頂欄左右加入舒適留白。
        .padding(.vertical, 14) // 在頂欄上下加入舒適留白。
        .background(brandGreen) // 使用深綠色建立鮮明品牌區塊。
    } // 結束品牌頂欄。
    private var greetingSection: some View { // 建立參考介面的大字歡迎區。
        VStack(alignment: .leading, spacing: 8) { // 垂直排列歡迎標題與功能說明。
            HStack(alignment: .firstTextBaseline) { // 水平排列歡迎文字與裝飾圖示。
                Text(viewModel.localizer.text(.greeting)).font(.system(size: 28, weight: .bold, design: .rounded)) // 顯示醒目的問候標題。
                Image(systemName: "drop.fill").foregroundStyle(.blue) // 使用水滴圖示呼應濕度主題。
            } // 結束歡迎標題排列。
            Text(viewModel.localizer.text(.subtitle)).font(.subheadline).foregroundStyle(.secondary) // 說明 App 提供全台濕度與天氣資訊。
        } // 結束歡迎區內容排列。
        .frame(maxWidth: .infinity, alignment: .leading) // 讓歡迎內容靠左並填滿寬度。
        .padding(.horizontal, 22) // 在歡迎內容左右加入留白。
        .padding(.vertical, 24) // 在歡迎內容上下加入較大留白。
        .background(Color(uiColor: .systemBackground)) // 使用白色建立乾淨內容層次。
        .overlay(alignment: .bottom) { Divider() } // 在歡迎區底部加入細分隔線。
    } // 結束歡迎區。
    private var mapSection: some View { // 建立濕度地圖主要內容區。
        VStack(alignment: .leading, spacing: 16) { // 垂直排列區段標題、地圖與圖例。
            Text(viewModel.localizer.text(.humidityMap).uppercased()).font(.system(size: 14, weight: .black)).tracking(1.5) // 使用粗體大寫呈現區段標題。
            VStack(spacing: 0) { // 將地圖與下方操作提示結合成單一卡片。
                WeatherMapView(samples: viewModel.humiditySamples, earthquakes: viewModel.earthquakes, typhoons: viewModel.typhoons, showHumidity: viewModel.showHumidity, showWeatherMap: viewModel.showWeatherMap, showEarthquakes: viewModel.showEarthquakes, showTyphoons: viewModel.showTyphoons, focusCoordinate: viewModel.mapFocusCoordinate) { coordinate in // 顯示所有可切換地圖圖層並接收使用者點擊座標。
                    Task { await viewModel.select(coordinate: coordinate) } // 非同步查詢點擊位置的 OpenWeather 詳細資料。
                } // 結束濕度地圖。
                .frame(height: 430) // 提供足夠高度清楚檢視台灣各地濕度。
                HStack(spacing: 10) { // 水平排列點擊圖示與操作提示。
                    Image(systemName: "hand.tap.fill").foregroundStyle(brandGreen) // 顯示可直接點擊的操作圖示。
                    Text(viewModel.localizer.text(.instruction)).font(.subheadline).fontWeight(.semibold) // 顯示點擊地區查看詳細資料的提示。
                    Spacer() // 讓操作提示自然靠左排列。
                } // 結束操作提示排列。
                .padding(16) // 在提示內容四周加入留白。
                .background(Color(uiColor: .secondarySystemBackground)) // 使用淡色背景區分地圖與提示。
            } // 結束地圖卡片內容。
            .clipShape(RoundedRectangle(cornerRadius: 18)) // 將地圖卡片裁切成大圓角。
            .overlay { RoundedRectangle(cornerRadius: 18).stroke(Color.black.opacity(0.08), lineWidth: 1) } // 加入淡邊框強化卡片輪廓。
            humidityLegend // 顯示低到高的濕度顏色深淺圖例。
        } // 結束地圖內容排列。
        .padding(22) // 在主要內容四周加入一致留白。
        .background(Color(uiColor: .systemBackground)) // 使用白色作為主要地圖內容背景。
    } // 結束地圖主要內容區。
    private var humidityLegend: some View { // 建立濕度深淺圖例。
        VStack(alignment: .leading, spacing: 8) { // 垂直排列圖例標題與漸層刻度。
            Text(viewModel.localizer.text(.humidityLegend)).font(.caption).fontWeight(.bold).foregroundStyle(.secondary) // 顯示圖例用途。
            HStack(spacing: 10) { // 水平排列低標示、漸層與高標示。
                Text(viewModel.localizer.text(.low)).font(.caption2).foregroundStyle(.secondary) // 顯示低濕度端文字。
                LinearGradient(colors: [Color.blue.opacity(0.16), Color.blue.opacity(0.45), Color(red: 0.0, green: 0.22, blue: 0.48)], startPoint: .leading, endPoint: .trailing).frame(height: 12).clipShape(Capsule()) // 以由淺至深的藍色表示濕度增加。
                Text(viewModel.localizer.text(.high)).font(.caption2).foregroundStyle(.secondary) // 顯示高濕度端文字。
            } // 結束圖例刻度排列。
        } // 結束圖例內容。
        .padding(16) // 在圖例四周加入留白。
        .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14)) // 使用淡色圓角卡片承載圖例。
    } // 結束濕度深淺圖例。
    private var loadingOverlay: some View { // 建立全畫面載入提示。
        ProgressView(viewModel.localizer.text(viewModel.isLoadingDetail ? .loadingDetail : .loadingMap)) // 顯示目前載入工作的本地化說明。
            .font(.subheadline) // 使用清楚但不搶眼的文字大小。
            .padding(20) // 在載入內容周圍加入留白。
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16)) // 使用半透明圓角材質建立浮動卡片。
            .shadow(color: .black.opacity(0.12), radius: 18, y: 8) // 加入柔和陰影凸顯載入狀態。
    } // 結束載入提示。
    private func languageButton(_ language: AppLanguage, title: String) -> some View { // 建立一致的語言切換按鈕。
        Button(title) { Task { await viewModel.switchLanguage(to: language) } } // 點擊後切換語言並重新載入地圖資料。
            .font(.caption.bold()) // 使用精簡粗體文字。
            .foregroundStyle(viewModel.language == language ? brandGreen : .white) // 目前語言使用綠字，其餘使用白字。
            .padding(.horizontal, 10) // 在按鈕左右加入觸控留白。
            .padding(.vertical, 7) // 在按鈕上下加入觸控留白。
            .background(viewModel.language == language ? Color.white : Color.white.opacity(0.16), in: Capsule()) // 以膠囊背景標示目前語言。
    } // 結束語言切換按鈕。
} // 結束主畫面。
struct WeatherDetailView: View { // 建立點擊位置的 OpenWeather 詳細資料面板。
    let detail: DetailWeather // 接收詳細天氣資料。
    let localizer: Localizer // 接收目前語言的文字工具。
    let brandGreen: Color // 接收主畫面使用的品牌綠色。
    @Environment(\.dismiss) private var dismiss // 取得關閉面板的系統動作。
    var body: some View { // 定義詳細天氣面板內容。
        NavigationStack { // 使用導覽容器提供標題與關閉按鈕。
            ScrollView { // 允許較小裝置捲動查看全部詳細資料。
                VStack(alignment: .leading, spacing: 18) { // 垂直排列地點摘要與 OpenWeather 天氣數值網格。
                    weatherHero // 顯示地區名稱、天氣狀況與目前溫度。
                    Text(localizer.text(.openWeatherDetails)).font(.caption.bold()).tracking(1.3).foregroundStyle(.secondary) // 標示資料來源為 OpenWeather。
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) { // 使用雙欄卡片排列詳細氣象數值。
                        metric(localizer.text(.feelsLike), String(format: "%.1f °C", detail.response.main.feelsLike), "thermometer.medium") // 顯示攝氏體感溫度。
                        metric(localizer.text(.humidity), "\(detail.response.main.humidity)%", "humidity.fill") // 顯示相對濕度。
                        metric(localizer.text(.windSpeed), String(format: "%.1f m/s", detail.response.wind.speed), "wind") // 顯示每秒公尺風速。
                        metric(localizer.text(.location), coordinateText, "location.fill") // 顯示使用者點擊的經緯度。
                    } // 結束詳細氣象數值網格。
                } // 結束詳細資料排列。
                .padding(20) // 在面板內容四周加入一致留白。
            } // 結束詳細資料捲動區。
            .background(Color(uiColor: .systemGroupedBackground)) // 使用淡色背景凸顯各張資訊卡片。
            .navigationTitle(detail.response.name.isEmpty ? localizer.text(.location) : detail.response.name) // 以地區名稱作為面板標題。
            .navigationBarTitleDisplayMode(.inline) // 使用精簡的行內標題樣式。
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(localizer.text(.close)) { dismiss() } } } // 在導覽列提供關閉按鈕。
        } // 結束導覽容器。
    } // 結束詳細面板內容。
    private var weatherHero: some View { // 建立醒目的地點與溫度摘要卡片。
        HStack { // 水平排列天氣文字與大型天氣圖示。
            VStack(alignment: .leading, spacing: 8) { // 垂直排列地點、溫度與天氣狀況。
                Text(detail.response.name.isEmpty ? coordinateText : detail.response.name).font(.title.bold()) // 顯示 OpenWeather 回傳的地區名稱。
                Text(String(format: "%.1f °C", detail.response.main.temp)).font(.system(size: 42, weight: .black, design: .rounded)) // 以大字顯示目前攝氏溫度。
                Text(detail.response.weather.first?.description.capitalized ?? "—").font(.headline).foregroundStyle(.white.opacity(0.88)) // 顯示目前天氣狀況。
            } // 結束天氣文字排列。
            Spacer() // 將天氣圖示推至卡片右側。
            Image(systemName: "cloud.sun.fill").font(.system(size: 54)).symbolRenderingMode(.palette).foregroundStyle(.white, .yellow) // 使用雙色系統圖示呈現天氣主題。
        } // 結束摘要卡片排列。
        .foregroundStyle(.white) // 將摘要卡片主要文字設為白色。
        .padding(22) // 在摘要內容四周加入留白。
        .background(brandGreen.gradient, in: RoundedRectangle(cornerRadius: 22)) // 使用深綠漸層圓角卡片呼應參考介面。
    } // 結束地點與溫度摘要卡片。
    private var coordinateText: String { String(format: "%.4f, %.4f", detail.coordinate.latitude, detail.coordinate.longitude) } // 格式化點擊位置的經緯度。
    private func metric(_ title: String, _ value: String, _ icon: String) -> some View { // 建立一致的 OpenWeather 數值卡片。
        VStack(alignment: .leading, spacing: 10) { // 垂直排列數值圖示、標題與內容。
            Image(systemName: icon).font(.title3).foregroundStyle(brandGreen) // 顯示代表該氣象數值的系統圖示。
            Text(title).font(.caption).foregroundStyle(.secondary) // 顯示氣象欄位名稱。
            Text(value).font(.headline).lineLimit(1).minimumScaleFactor(0.7) // 顯示氣象欄位數值並在需要時縮小文字。
        } // 結束氣象數值排列。
        .frame(maxWidth: .infinity, minHeight: 105, alignment: .leading) // 統一數值卡片尺寸與靠左排列。
        .padding(16) // 在數值內容四周加入留白。
        .background(Color(uiColor: .systemBackground), in: RoundedRectangle(cornerRadius: 16)) // 使用白色圓角背景建立資訊卡片。
    } // 結束 OpenWeather 數值卡片。
} // 結束詳細天氣面板。
