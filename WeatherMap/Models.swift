import Foundation // 匯入 Foundation，提供 Codable 與基礎資料型別。
import CoreLocation // 匯入 CoreLocation，提供經緯度座標型別。
struct WeatherResponse: Decodable { // 對應 OpenWeather 目前天氣 API 回應。
    let name: String // 儲存 API 回傳的地區名稱。
    let weather: [WeatherCondition] // 儲存天氣狀況陣列。
    let main: WeatherMain // 儲存溫度與濕度資料。
    let wind: WeatherWind // 儲存風速資料。
} // 結束天氣回應模型。
struct WeatherCondition: Decodable { // 對應單一天氣狀況。
    let description: String // 儲存本地化後的天氣描述。
} // 結束天氣狀況模型。
struct WeatherMain: Decodable { // 對應 OpenWeather main 欄位。
    let temp: Double // 儲存目前攝氏溫度。
    let feelsLike: Double // 儲存攝氏體感溫度。
    let humidity: Int // 儲存相對濕度百分比。
    enum CodingKeys: String, CodingKey { // 對應 JSON 欄位名稱。
        case temp // 對應 temp 欄位。
        case feelsLike = "feels_like" // 將 feels_like 對應至 feelsLike。
        case humidity // 對應 humidity 欄位。
    } // 結束欄位對應宣告。
} // 結束主要天氣資料模型。
struct WeatherWind: Decodable { // 對應 OpenWeather wind 欄位。
    let speed: Double // 儲存每秒公尺風速。
} // 結束風速模型。
struct HumiditySample: Identifiable { // 表示地圖上的一個濕度取樣點。
    let id = UUID() // 產生供 SwiftUI 辨識的唯一識別碼。
    let coordinate: CLLocationCoordinate2D // 儲存取樣點座標。
    let humidity: Int // 儲存取樣點的濕度百分比。
} // 結束濕度取樣模型。
struct DetailWeather: Identifiable { // 表示長按位置的完整天氣資料。
    let id = UUID() // 產生供彈出資訊使用的唯一識別碼。
    let coordinate: CLLocationCoordinate2D // 儲存使用者長按的座標。
    let response: WeatherResponse // 儲存 OpenWeather 回應。
} // 結束詳細天氣模型。
struct EarthquakeEvent: Identifiable { // 表示中央氣象署發布的一筆顯著有感地震。
    let id: String // 儲存地震編號作為穩定識別碼。
    let coordinate: CLLocationCoordinate2D // 儲存震央經緯度供地圖標記。
    let magnitude: Double // 儲存芮氏規模。
    let originTime: String // 儲存地震發生時間。
    let location: String // 儲存震央位置描述。
    let reportContent: String // 儲存中央氣象署完整報告摘要。
} // 結束地震事件模型。
struct TyphoonTrack: Identifiable { // 表示中央氣象署發布的一個颱風路徑。
    let id: String // 儲存颱風名稱或編號作為識別碼。
    let name: String // 儲存颱風中英文名稱。
    let coordinates: [CLLocationCoordinate2D] // 儲存分析與預報路徑座標。
} // 結束颱風路徑模型。
struct TaiwanLocation { // 表示用來建立濕度分布的台灣取樣位置。
    let latitude: Double // 儲存緯度。
    let longitude: Double // 儲存經度。
    static let samples: [TaiwanLocation] = [ // 建立涵蓋台灣北中南東與離島的取樣點。
        TaiwanLocation(latitude: 25.0330, longitude: 121.5654), // 台北取樣點。
        TaiwanLocation(latitude: 25.0169, longitude: 121.4628), // 新北取樣點。
        TaiwanLocation(latitude: 25.1276, longitude: 121.7392), // 基隆取樣點。
        TaiwanLocation(latitude: 24.9937, longitude: 121.3010), // 桃園取樣點。
        TaiwanLocation(latitude: 24.8138, longitude: 120.9675), // 新竹取樣點。
        TaiwanLocation(latitude: 24.8387, longitude: 121.0177), // 新竹縣取樣點。
        TaiwanLocation(latitude: 24.5602, longitude: 120.8214), // 苗栗取樣點。
        TaiwanLocation(latitude: 24.1477, longitude: 120.6736), // 台中取樣點。
        TaiwanLocation(latitude: 24.0756, longitude: 120.5440), // 彰化取樣點。
        TaiwanLocation(latitude: 23.9609, longitude: 120.9719), // 南投取樣點。
        TaiwanLocation(latitude: 23.7092, longitude: 120.4313), // 雲林取樣點。
        TaiwanLocation(latitude: 23.4801, longitude: 120.4491), // 嘉義取樣點。
        TaiwanLocation(latitude: 23.4518, longitude: 120.2555), // 嘉義縣取樣點。
        TaiwanLocation(latitude: 23.0000, longitude: 120.2269), // 台南取樣點。
        TaiwanLocation(latitude: 22.6273, longitude: 120.3014), // 高雄取樣點。
        TaiwanLocation(latitude: 22.5519, longitude: 120.5488), // 屏東取樣點。
        TaiwanLocation(latitude: 24.7021, longitude: 121.7378), // 宜蘭取樣點。
        TaiwanLocation(latitude: 23.9911, longitude: 121.6112), // 花蓮取樣點。
        TaiwanLocation(latitude: 22.7554, longitude: 121.1500), // 台東取樣點。
        TaiwanLocation(latitude: 23.5711, longitude: 119.5793), // 澎湖取樣點。
        TaiwanLocation(latitude: 24.4321, longitude: 118.3171), // 金門取樣點。
        TaiwanLocation(latitude: 26.1602, longitude: 119.9517), // 連江取樣點。
    ] // 結束台灣取樣點陣列。
} // 結束台灣位置模型。
