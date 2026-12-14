
// ---- Kursim push notifications (appended by tool/setup_platforms.sh) ----

class KursimPushPlugin: NSObject, FlutterPlugin, UNUserNotificationCenterDelegate {
  static var channel: FlutterMethodChannel?
  static var instance: KursimPushPlugin?
  var pendingOpen: [String: Any]?

  static func register(with registrar: FlutterPluginRegistrar) {
    let ch = FlutterMethodChannel(name: "kursim/push", binaryMessenger: registrar.messenger())
    let inst = KursimPushPlugin()
    channel = ch
    instance = inst
    registrar.addMethodCallDelegate(inst, channel: ch)
    registrar.addApplicationDelegate(inst)
    UNUserNotificationCenter.current().delegate = inst
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "register":
      UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
        DispatchQueue.main.async {
          if granted { UIApplication.shared.registerForRemoteNotifications() }
          result(granted)
        }
      }
    case "status":
      UNUserNotificationCenter.current().getNotificationSettings { settings in
        DispatchQueue.main.async {
          switch settings.authorizationStatus {
          case .authorized, .provisional, .ephemeral: result("granted")
          case .denied: result("denied")
          default: result("unknown")
          }
        }
      }
    case "initialMessage":
      result(pendingOpen)
      pendingOpen = nil
    case "ack":
      pendingOpen = nil
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  func application(_ application: UIApplication,
                   didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
    let token = deviceToken.map { String(format: "%02x", $0) }.joined()
    KursimPushPlugin.channel?.invokeMethod("token", arguments: token)
  }

  func application(_ application: UIApplication,
                   didFailToRegisterForRemoteNotificationsWithError error: Error) {
    KursimPushPlugin.channel?.invokeMethod("error", arguments: error.localizedDescription)
  }

  func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                              withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
    completionHandler([.banner, .sound, .list])
  }

  func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                              withCompletionHandler completionHandler: @escaping () -> Void) {
    let info = response.notification.request.content.userInfo
    var data: [String: Any] = [:]
    if let p = info["product_id"] { data["product_id"] = "\(p)" }
    if let s = info["store"] { data["store"] = "\(s)" }
    pendingOpen = data  // read by the app at cold start ("initialMessage")
    KursimPushPlugin.channel?.invokeMethod("open", arguments: data)
    completionHandler()
  }
}
