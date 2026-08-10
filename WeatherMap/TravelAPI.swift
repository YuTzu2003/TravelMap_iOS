import Foundation // 提供 FastAPI 請求、JSON 編解碼與錯誤處理。
import Security

enum APIError: LocalizedError {
    case invalidResponse, server(String)
    var errorDescription: String? { switch self { case .invalidResponse: return "伺服器回應格式錯誤"; case .server(let value): return value } }
}

final class TokenStore {
    private let service = "WeatherMap.Auth", account = "access-token"
    func save(_ token: String) {
        let data = Data(token.utf8)
        SecItemDelete([kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: account] as CFDictionary)
        SecItemAdd([kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: account, kSecValueData: data] as CFDictionary, nil)
    }
    func load() -> String? {
        var result: AnyObject?
        let status = SecItemCopyMatching([kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: account, kSecReturnData: true, kSecMatchLimit: kSecMatchLimitOne] as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }
    func clear() { SecItemDelete([kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: account] as CFDictionary) }
}

actor TravelAPI {
    static let shared = TravelAPI()
    private let decoder = JSONDecoder()
    private let encoder = JSONEncoder()
    private let tokenStore = TokenStore()

    func request<T: Decodable>(_ path: String, method: String = "GET", body: Encodable? = nil, authenticated: Bool = true) async throws -> T {
        var request = URLRequest(url: APIConfig.backendBaseURL.appending(path: path))
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if authenticated, let token = tokenStore.load() { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        if let body { request.httpBody = try body.encode(using: encoder) }
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw APIError.invalidResponse }
        guard 200..<300 ~= http.statusCode else {
            let detail = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["detail"] as? String
            throw APIError.server(detail ?? "HTTP \(http.statusCode)")
        }
        return try decoder.decode(T.self, from: data)
    }

    func delete(_ path: String) async throws {
        var request = URLRequest(url: APIConfig.backendBaseURL.appending(path: path))
        request.httpMethod = "DELETE"
        if let token = tokenStore.load() { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw APIError.invalidResponse }
        guard 200..<300 ~= http.statusCode else {
            let detail = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["detail"] as? String
            throw APIError.server(detail ?? "HTTP \(http.statusCode)")
        }
    }

    func send(_ path: String, method: String = "POST", body: Encodable) async throws {
        var request = URLRequest(url: APIConfig.backendBaseURL.appending(path: path))
        request.httpMethod = method; request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let token = tokenStore.load() { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        request.httpBody = try body.encode(using: encoder)
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw APIError.invalidResponse }
        guard 200..<300 ~= http.statusCode else { let detail = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["detail"] as? String; throw APIError.server(detail ?? "HTTP \(http.statusCode)") }
    }

    func saveToken(_ token: String) { tokenStore.save(token) }
    func hasToken() -> Bool { tokenStore.load() != nil }
    func clearToken() { tokenStore.clear() }
}

private extension Encodable {
    func encode(using encoder: JSONEncoder) throws -> Data { try encoder.encode(AnyEncodable(self)) }
}
private struct AnyEncodable: Encodable {
    let value: Encodable
    init(_ value: Encodable) { self.value = value }
    func encode(to encoder: Encoder) throws { try value.encode(to: encoder) }
}

@MainActor
final class AuthSession: ObservableObject {
    @Published var isAuthenticated = false
    @Published var displayName = ""
    @Published var username = ""
    @Published var userID: String?
    init() { Task { isAuthenticated = await TravelAPI.shared.hasToken(); if isAuthenticated { await refreshProfile() } } }
    func accept(_ response: AuthResponse) async { await TravelAPI.shared.saveToken(response.accessToken); displayName = response.displayName; userID = response.userID; isAuthenticated = true; await refreshProfile() }
    func refreshProfile() async { if let profile: UserProfile = try? await TravelAPI.shared.request("users/me") { userID = profile.userID; username = profile.username; displayName = profile.displayName } }
    func logout() async { await TravelAPI.shared.clearToken(); isAuthenticated = false; displayName = ""; username = ""; userID = nil }
}
