import Foundation // 匯入 Foundation，提供可觀察物件與基礎功能。
import CoreLocation // 匯入 CoreLocation，提供目前位置權限與定位能力。
final class LocationManager: NSObject, ObservableObject, CLLocationManagerDelegate { // 管理使用者目前位置並將座標提供給 SwiftUI。
    @Published var coordinate: CLLocationCoordinate2D? // 儲存最近一次成功取得的目前座標。
    @Published var authorizationDenied = false // 表示使用者是否拒絕定位權限。
    private let manager = CLLocationManager() // 建立系統定位管理器。
    override init() { // 初始化定位管理器與委派關係。
        super.init() // 完成 NSObject 基礎初始化。
        manager.delegate = self // 指定此物件接收定位權限與位置更新。
        manager.desiredAccuracy = kCLLocationAccuracyKilometer // 使用適合天氣查詢且較省電的公里級定位精度。
    } // 結束定位管理器初始化。
    func requestLocation() { // 請求權限並取得一次目前位置。
        switch manager.authorizationStatus { // 依目前定位授權狀態決定下一步。
        case .notDetermined: manager.requestWhenInUseAuthorization() // 尚未詢問時請求 App 使用期間定位權限。
        case .authorizedAlways, .authorizedWhenInUse: manager.requestLocation() // 已授權時向系統取得一次位置。
        case .denied, .restricted: authorizationDenied = true // 被拒絕或受限制時更新畫面提示。
        @unknown default: authorizationDenied = true // 未知的新狀態以無法定位方式安全處理。
        } // 結束授權狀態判斷。
    } // 結束單次定位請求函式。
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) { // 在使用者回覆權限提示後接收通知。
        if manager.authorizationStatus == .authorizedAlways || manager.authorizationStatus == .authorizedWhenInUse { authorizationDenied = false; manager.requestLocation() } // 授權成功時立即取得目前位置。
        if manager.authorizationStatus == .denied || manager.authorizationStatus == .restricted { authorizationDenied = true } // 授權失敗時更新拒絕狀態。
    } // 結束定位權限變更處理。
    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) { // 接收系統回傳的位置結果。
        coordinate = locations.last?.coordinate // 使用最新位置更新目前座標。
    } // 結束位置更新處理。
    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) { // 接收單次定位失敗事件。
        if (error as? CLError)?.code == .denied { authorizationDenied = true } // 定位權限錯誤時更新拒絕狀態。
    } // 結束定位失敗處理。
} // 結束目前位置管理器。
