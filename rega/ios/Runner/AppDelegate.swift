import Flutter
import UIKit
import FirebaseCore
import FirebaseMessaging

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  /// Firebase is optional at runtime. `FirebaseApp.configure()` raises an
  /// Objective-C exception (and iOS kills the process) when the bundle has no
  /// GoogleService-Info.plist, or when the bundled one is still a placeholder.
  private var firebaseReady = false

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    firebaseReady = Self.configureFirebaseIfUsable()
    UNUserNotificationCenter.current().delegate = self
    if firebaseReady {
      application.registerForRemoteNotifications()
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  private static func configureFirebaseIfUsable() -> Bool {
    if FirebaseApp.app() != nil { return true }
    guard
      let path = Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist"),
      let plist = NSDictionary(contentsOfFile: path),
      let appId = plist["GOOGLE_APP_ID"] as? String,
      !appId.isEmpty,
      !appId.contains("000000000000")
    else {
      NSLog("REGA: Firebase disabled (no usable GoogleService-Info.plist)")
      return false
    }
    FirebaseApp.configure()
    return FirebaseApp.app() != nil
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
  }

  override func application(
    _ application: UIApplication,
    didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data
  ) {
    if firebaseReady {
      Messaging.messaging().apnsToken = deviceToken
    }
    super.application(application, didRegisterForRemoteNotificationsWithDeviceToken: deviceToken)
  }
}
