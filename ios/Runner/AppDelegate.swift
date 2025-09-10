// ios/Runner/AppDelegate.swift
import UIKit
import Flutter
import background_task   // 👈 追加

@main
@objc class AppDelegate: FlutterAppDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {

    GeneratedPluginRegistrant.register(with: self)

    // 👇 これを追加（BG 用の FlutterEngine に各プラグインを登録させる）
    BackgroundTaskPlugin.onRegisterDispatchEngine = {
      GeneratedPluginRegistrant.register(with: BackgroundTaskPlugin.dispatchEngine)
    }

    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }
}
