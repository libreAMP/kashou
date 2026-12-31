import Flutter
import Intents
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    Siri.attach(engineBridge.applicationRegistrar.messenger())
    Waveform.attach(engineBridge.applicationRegistrar.messenger())
    PlayerWidget.attach(engineBridge.applicationRegistrar.messenger())
    UsbDac.attach(engineBridge.applicationRegistrar.messenger())
  }

  override func applicationWillTerminate(_ application: UIApplication) {
    PlayerWidget.stop()
    super.applicationWillTerminate(application)
  }

  override func application(_ application: UIApplication, handlerFor intent: INIntent) -> Any? {
    intent is INPlayMediaIntent ? PlayMediaHandler() : nil
  }
}
