import SwiftUI // 提供天氣詳細面板、導覽與卡片版面。

struct WeatherDetailView: View { // 顯示使用者在首頁地圖點選位置的 OpenWeather 詳細資料。
    let detail: DetailWeather // 保存地點座標與 OpenWeather 回應。
    let localizer: Localizer // 依帳號設定提供中英文介面文字。
    let brandGreen: Color // 沿用首頁品牌色，保持畫面一致。
    @Environment(\.dismiss) private var dismiss // 取得關閉目前 Sheet 的系統動作。

    var body: some View { // 建立可捲動的詳細天氣畫面。
        NavigationStack { // 提供頁面標題與完成按鈕。
            ScrollView { // 小螢幕仍可查看所有數值。
                VStack(alignment: .leading, spacing: 18) { // 依序排列摘要卡與詳細數值。
                    weatherHero // 顯示地點、溫度、描述與代表圖示。
                    Text(localizer.text(.openWeatherDetails)).font(.caption.bold()).tracking(1.3).foregroundStyle(.secondary) // 標示詳細資料來源。
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) { // 使用兩欄平均排列四個指標。
                        metric(localizer.text(.feelsLike), String(format: "%.1f °C", detail.response.main.feelsLike), "thermometer.medium") // 顯示體感溫度。
                        metric(localizer.text(.humidity), "\(detail.response.main.humidity)%", "humidity.fill") // 顯示相對濕度。
                        metric(localizer.text(.windSpeed), String(format: "%.1f m/s", detail.response.wind.speed), "wind") // 顯示風速。
                        metric(localizer.text(.location), coordinateText, "location.fill") // 顯示查詢座標。
                    } // 結束數值網格。
                } // 結束面板主要內容。
                .padding(20) // 保留內容與螢幕邊緣的間距。
            } // 結束捲動區域。
            .background(Color(uiColor: .systemGroupedBackground)) // 使用系統群組背景區分白色卡片。
            .navigationTitle(detail.response.name.isEmpty ? localizer.text(.location) : detail.response.name) // 優先使用 API 回傳地名作為標題。
            .navigationBarTitleDisplayMode(.inline) // 避免標題占用過多垂直空間。
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(localizer.text(.close)) { dismiss() } } } // 提供關閉面板按鈕。
        } // 結束導覽容器。
    } // 結束畫面內容。

    private var weatherHero: some View { // 建立最醒目的天氣摘要卡。
        HStack { // 左側放文字，右側放圖示。
            VStack(alignment: .leading, spacing: 8) { // 垂直排列地點、溫度與描述。
                Text(detail.response.name.isEmpty ? coordinateText : detail.response.name).font(.title.bold()) // 無地名時使用座標備援。
                Text(String(format: "%.1f °C", detail.response.main.temp)).font(.system(size: 42, weight: .black, design: .rounded)) // 顯示目前溫度。
                Text(detail.response.weather.first?.description.capitalized ?? "—").font(.headline).foregroundStyle(.white.opacity(0.88)) // 無描述時顯示破折號。
            } // 結束摘要文字。
            Spacer() // 把天氣圖示推到卡片右側。
            Image(systemName: "cloud.sun.fill").font(.system(size: 54)).symbolRenderingMode(.palette).foregroundStyle(.white, .yellow) // 顯示清楚的雙色天氣符號。
        } // 結束摘要水平排列。
        .foregroundStyle(.white) // 摘要主要文字使用白色。
        .padding(22) // 增加卡片內距。
        .background(brandGreen.gradient, in: RoundedRectangle(cornerRadius: 22)) // 使用品牌色圓角背景。
    } // 結束摘要卡。

    private var coordinateText: String { String(format: "%.4f, %.4f", detail.coordinate.latitude, detail.coordinate.longitude) } // 將經緯度統一顯示到小數第四位。

    private func metric(_ title: String, _ value: String, _ icon: String) -> some View { // 建立可重複使用的天氣數值卡。
        VStack(alignment: .leading, spacing: 10) { // 垂直排列圖示、欄位名與數值。
            Image(systemName: icon).font(.title3).foregroundStyle(brandGreen) // 顯示欄位代表圖示。
            Text(title).font(.caption).foregroundStyle(.secondary) // 顯示欄位名稱。
            Text(value).font(.headline).lineLimit(1).minimumScaleFactor(0.7) // 避免長座標超出卡片。
        } // 結束卡片內容。
        .frame(maxWidth: .infinity, minHeight: 105, alignment: .leading) // 統一所有數值卡片高度。
        .padding(16) // 增加卡片內距。
        .background(Color(uiColor: .systemBackground), in: RoundedRectangle(cornerRadius: 16)) // 使用系統背景支援深色模式。
    } // 結束數值卡片產生器。
} // 結束詳細天氣面板。
