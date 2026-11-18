import Flutter
import UIKit
import workmanager_apple

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var localSpeech: LocalSpeech?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    WorkmanagerPlugin.setPluginRegistrantCallback { registry in
      GeneratedPluginRegistrant.register(with: registry)
    }
    WorkmanagerPlugin.registerPeriodicTask(
      withIdentifier: "com.quolivra.app.sync",
      earliestBeginInSeconds: NSNumber(value: 15 * 60)
    )
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "LocalSpeech") {
      localSpeech = LocalSpeech(messenger: registrar.messenger())
      let channel = FlutterMethodChannel(name: "com.quolivra.app/share_inbox", binaryMessenger: registrar.messenger())
      SceneDelegate.documentChannel = channel
      channel.setMethodCallHandler { call, result in
        do {
          switch call.method {
          case "pending": result(try SceneDelegate.pendingDocuments())
          case "acknowledge":
            guard let args = call.arguments as? [String: String], let id = args["id"] else {
              throw CocoaError(.fileReadInvalidFileName)
            }
            try SceneDelegate.acknowledgeDocument(id)
            result(nil)
          default: result(FlutterMethodNotImplemented)
          }
        } catch { result(FlutterError(code: "open_document", message: error.localizedDescription, details: nil)) }
      }
    }
  }
}
