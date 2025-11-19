import UIKit
import Flutter
import CoreLocation          // ★ 位置情報
import FirebaseCore
import FirebaseAuth          // ★ Firebase Auth (ネイティブSDK)

@UIApplicationMain
@objc class AppDelegate: FlutterAppDelegate, CLLocationManagerDelegate {

    var locationChannel: FlutterMethodChannel?
    let locationManager = CLLocationManager()

    let httpUrl = "https://sui.al.kansai-u.ac.jp/api/"

    // 距離判定用の座標
    struct Locations {
        static let center = CLLocation(latitude: 34.77513, longitude: 135.51208)
    }
    
    // Dart の _checkDistance() と同等
    func checkDistance(location: CLLocation) -> String {
        if location.distance(from: Locations.center) <= 600 { return "キャンパス内" }
        return "キャンパス外"
    }
    
    // Dart の SharedPreferences と同等
    let userDefaults = UserDefaults.standard
    let lastCategoryKey = "last_now_location_native" // ネイティブ側で専用のキーを持つ

    // Dart の postLocation() と同等
    func postLocationIfChanged(location: CLLocation) {
        let newCategory = self.checkDistance(location: location)
        
        // 直近送信カテゴリを参照
        let lastCategory = userDefaults.string(forKey: lastCategoryKey)
        
        // 同じカテゴリなら送信スキップ
        if lastCategory == newCategory {
            debugPrint("⏭ [Native BG] 位置カテゴリ変化なし → 送信スキップ（\(newCategory)）")
            return
        }
        
        // ユーザーID取得 (Dart の getUserData() と同等)
        guard let firebaseUserId = Auth.auth().currentUser?.uid else {
            debugPrint("⚠️ [Native BG] ユーザーID取得できず (未ログイン)")
            return
        }
        
        // API送信 (http.patch と同等)
        guard let url = URL(string: "\(httpUrl)update_user_location/\(firebaseUserId)") else {
            debugPrint("⚠️ [Native BG] URLが無効です")
            return
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "PATCH"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        
        let body: [String: String] = ["now_location": newCategory]
        request.httpBody = try? JSONSerialization.data(withJSONObject: body, options: [])
        
        let task = URLSession.shared.dataTask(with: request) { data, response, error in
            if let error = error {
                debugPrint("❌ [Native BG] Error: \(error.localizedDescription)")
                return
            }
            
            guard let httpResponse = response as? HTTPURLResponse else {
                debugPrint("⚠️ [Native BG] レスポンスが不正です")
                return
            }

            // 成功時 (200-299)
            if (200...299).contains(httpResponse.statusCode) {
                // 成功時のみ最新カテゴリを保存
                self.userDefaults.set(newCategory, forKey: self.lastCategoryKey)
                debugPrint("✅ [Native BG] last_now_location を更新 → \(newCategory)")
            } else {
                debugPrint("⚠️ [Native BG] サーバ更新に失敗（カテゴリ保存は見送り） Status: \(httpResponse.statusCode)")
            }
        }
        task.resume() // API送信実行
    }
    
    // ======== Flutter連携部 ========
    
    override func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
    ) -> Bool {
        
        // ★ ネイティブ Firebase の初期化
        FirebaseApp.configure()
        
        let controller : FlutterViewController = window?.rootViewController as! FlutterViewController
        
        let channelName = "com.yourcompany.app/location" // main.dart と一致させる
        locationChannel = FlutterMethodChannel(name: channelName,
                                               binaryMessenger: controller.binaryMessenger)
        
        locationChannel?.setMethodCallHandler({
            (call: FlutterMethodCall, result: @escaping FlutterResult) -> Void in
            
            if call.method == "startMonitoring" {
                self.startMonitoringSignificantLocationChanges()
                result(true)
            } else {
                result(FlutterMethodNotImplemented)
            }
        })
        
        // 【重要】タスクキル後に位置情報イベントでOSがアプリを起動した場合
        if launchOptions?[.location] != nil {
            debugPrint("✅ [Native BG] App relaunched by location event.")
            // この場合も監視を再開する
            startMonitoringSignificantLocationChanges()
        }
        
        GeneratedPluginRegistrant.register(with: self)
        return super.application(application, didFinishLaunchingWithOptions: launchOptions)
    }
    
    // 監視を開始する関数
    private func startMonitoringSignificantLocationChanges() {
        locationManager.delegate = self
        
        let status = locationManager.authorizationStatus
        if status == .notDetermined {
            locationManager.requestAlwaysAuthorization()
            return
        }
        
        if status != .authorizedAlways {
            debugPrint("⚠️ [Native BG] Error: 'authorizedAlways' (常に許可) が必要です。")
            return
        }
        
        // ★ 大幅変更位置情報サービスの監視を開始
        locationManager.startMonitoringSignificantLocationChanges()
        debugPrint("✅ [Native BG] Start Monitoring Significant Location Changes.")
    }
    
    // =========================================================
    // ★★★ 移動イベントのハンドリング (OSから呼ばれる) ★★★
    // =========================================================
    
    // ★ 位置情報が更新されるたびに呼ばれる (タスクキル時も)
    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        
        debugPrint("✅ [Native BG] didUpdateLocations: \(location.coordinate.latitude), \(location.coordinate.longitude)")
        
        // ★ 移植したロジックを実行
        self.postLocationIfChanged(location: location)
    }
    
    // ★ 失敗時
    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        debugPrint("❌ [Native BG] Error: \(error.localizedDescription)")
    }
}