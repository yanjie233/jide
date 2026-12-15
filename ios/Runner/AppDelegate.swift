import Flutter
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
    guard let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "JideGlass") else { return }
    let messenger = registrar.messenger()
    let supported: Bool
    if #available(iOS 26.0, *) {
      registrar.register(GlassFactory(messenger: messenger), withId: "jide/glass/tabs")
      registrar.register(GlassFactory(messenger: messenger, pane: true), withId: "jide/glass/pane")
      supported = true
    } else {
      supported = false
    }
    FlutterMethodChannel(name: "jide/glass", binaryMessenger: messenger)
      .setMethodCallHandler { call, result in
        guard call.method == "supported" else { result(FlutterMethodNotImplemented); return }
        result(supported)
      }
  }
}
