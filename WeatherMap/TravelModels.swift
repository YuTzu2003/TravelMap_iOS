import Foundation

struct AuthResponse: Decodable {
    let accessToken: String
    let userID: Int
    let displayName: String
    enum CodingKeys: String, CodingKey { case accessToken = "access_token"; case userID = "user_id"; case displayName = "display_name" }
}

struct Trip: Codable, Identifiable {
    let id: Int
    var name: String
    var startDate: String
    var endDate: String
    var description: String?
    var days: [TripDay]?
    enum CodingKeys: String, CodingKey { case id = "TripID"; case name = "TripName"; case startDate = "StartDate"; case endDate = "EndDate"; case description = "Description"; case days }
}

struct TripDay: Codable, Identifiable {
    let id: Int
    let tripID: Int
    var dayNumber: Int
    var tripDate: String
    var title: String?
    var note: String?
    var locations: [TripLocation]?
    var advice: DailyTravelAdvice?
    enum CodingKeys: String, CodingKey { case id = "TripDayID"; case tripID = "TripID"; case dayNumber = "DayNumber"; case tripDate = "TripDate"; case title = "Title"; case note = "Note"; case locations; case advice }
}

struct TripLocation: Codable, Identifiable, Hashable {
    let id: Int
    let tripDayID: Int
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
    let id: Int64?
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

struct PlaceSearchResult: Decodable, Identifiable {
    struct DisplayName: Decodable { let text: String }
    struct Coordinate: Decodable { let latitude: Double; let longitude: Double }
    let id: String
    let displayName: DisplayName
    let formattedAddress: String?
    let location: Coordinate
    let primaryType: String?
}
