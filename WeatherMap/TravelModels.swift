import Foundation // 提供旅行資料的 Codable、日期與通知基礎型別。

extension Notification.Name { static let homeItineraryChanged = Notification.Name("homeItineraryChanged") }
enum HomeItinerarySelection {
    private static let dayIDKey = "homeItinerary.dayID", tripNameKey = "homeItinerary.tripName"
    static var dayID: String? { UserDefaults.standard.string(forKey: dayIDKey) }
    static var tripName: String? { UserDefaults.standard.string(forKey: tripNameKey) }
    static func save(dayID: String, tripName: String) {
        UserDefaults.standard.set(dayID, forKey: dayIDKey)
        UserDefaults.standard.set(tripName, forKey: tripNameKey)
        NotificationCenter.default.post(name: .homeItineraryChanged, object: nil)
    }
}

struct AuthResponse: Decodable {
    let accessToken: String
    let userID: String
    let displayName: String
    enum CodingKeys: String, CodingKey { case accessToken = "access_token"; case userID = "user_id"; case displayName = "display_name" }
}

struct UserProfile: Decodable {
    let userID: String
    let username: String
    let displayName: String
    let createdAt: String
    enum CodingKeys: String, CodingKey { case userID = "user_id", username, displayName = "display_name", createdAt = "created_at" }
}

struct Trip: Codable, Identifiable {
    let id: String
    var name: String
    var startDate: String
    var endDate: String
    var description: String?
    var days: [TripDay]?
    enum CodingKeys: String, CodingKey { case id = "TripID"; case name = "TripName"; case startDate = "StartDate"; case endDate = "EndDate"; case description = "Description"; case days }
}

struct TripDay: Codable, Identifiable {
    let id: String
    let tripID: String
    var dayNumber: Int
    var tripDate: String
    var title: String?
    var note: String?
    var locations: [TripLocation]?
    var advice: DailyTravelAdvice?
    enum CodingKeys: String, CodingKey { case id = "TripDayID"; case tripID = "TripID"; case dayNumber = "DayNumber"; case tripDate = "TripDate"; case title = "Title"; case note = "Note"; case locations; case advice }
}

struct TripLocation: Codable, Identifiable, Hashable {
    let id: String
    let tripDayID: String
    var googlePlaceID: String?
    var placeName: String
    var address: String?
    var latitude: Double
    var longitude: Double
    var placeType: String?
    var arrivalTime: String?
    var departureTime: String?
    var visitOrder: Int
    var transportType: String?
    var note: String?
    enum CodingKeys: String, CodingKey {
        case id = "TripLocationID", tripDayID = "TripDayID", googlePlaceID = "GooglePlaceID", placeName = "PlaceName", address = "Address", latitude = "Latitude", longitude = "Longitude", placeType = "PlaceType", arrivalTime = "ArrivalTime", departureTime = "DepartureTime", visitOrder = "VisitOrder", transportType = "TransportType", note = "Note"
    }
}

struct DailyTravelAdvice: Codable {
    let weatherSummary: String?
    let outfitAdvice: String?
    let packingAdvice: String?
    let warningAdvice: String?
    let scheduleAdvice: String?
    let transportAdvice: String?
    enum CodingKeys: String, CodingKey { case weatherSummary = "WeatherSummary", outfitAdvice = "OutfitAdvice", packingAdvice = "PackingAdvice", warningAdvice = "WarningAdvice", scheduleAdvice = "ScheduleAdvice", transportAdvice = "TransportAdvice" }
}

struct WeatherSnapshot: Codable {
    let id: String?
    let forecastTargetTime: String
    let temperature: Double?
    let feelsLike: Double?
    let humidity: Int?
    let rainProbability: Double?
    let windSpeed: Double?
    let weatherDescription: String?
    let weatherCode: Int?
    enum CodingKeys: String, CodingKey {
        case id = "WeatherSnapshotID", forecastTargetTime = "ForecastTargetTime", temperature = "Temperature", feelsLike = "FeelsLike", humidity = "Humidity", rainProbability = "RainProbability", windSpeed = "WindSpeed", weatherDescription = "WeatherDescription", weatherCode = "WeatherCode"
    }
}

struct WeatherSnapshotPayload: Encodable {
    let forecastTargetTime: String
    let temperature: Double?, feelsLike: Double?, humidity: Int?, rainProbability: Double?, windSpeed: Double?, weatherDescription: String?, weatherCode: Int?
    enum CodingKeys: String, CodingKey { case forecastTargetTime = "forecast_target_time", temperature, feelsLike = "feels_like", humidity, rainProbability = "rain_probability", windSpeed = "wind_speed", weatherDescription = "weather_description", weatherCode = "weather_code" }
}

struct AdvicePayload: Codable {
    let weatherSummary, outfitAdvice, packingAdvice, warningAdvice: String
    enum CodingKeys: String, CodingKey { case weatherSummary = "weather_summary", outfitAdvice = "outfit_advice", packingAdvice = "packing_advice", warningAdvice = "warning_advice" }
}

struct TravelAssistantIntent: Codable {
    let relevant: Bool
    let searchQuery: String
    let targetLocation: String?
    let placeCount: Int
    let title: String
    let summary: String
    enum CodingKeys: String, CodingKey { case relevant, searchQuery = "search_query", targetLocation = "target_location", placeCount = "place_count", title, summary }
}

struct PlaceSearchResult: Decodable, Identifiable {
    struct DisplayName: Decodable { let text: String }
    struct Coordinate: Decodable { let latitude: Double; let longitude: Double }
    let id: String
    let displayName: DisplayName
    let formattedAddress: String?
    let location: Coordinate
    let primaryType: String?
    let phoneNumber: String?
    let websiteURL: String?
}
