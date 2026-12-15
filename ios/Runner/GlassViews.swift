import Flutter
import UIKit

@available(iOS 26.0, *)
final class GlassFactory: NSObject, FlutterPlatformViewFactory {
  private let messenger: FlutterBinaryMessenger
  private let pane: Bool
  init(messenger: FlutterBinaryMessenger, pane: Bool = false) {
    self.messenger = messenger
    self.pane = pane
  }

  func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol {
    FlutterStandardMessageCodec.sharedInstance()
  }

  func create(withFrame frame: CGRect, viewIdentifier viewId: Int64, arguments args: Any?) -> FlutterPlatformView {
    let options = args as? [String: Any] ?? [:]
    if pane { return GlassPane(frame: frame, dark: options["dark"] as? Bool == true) }
    return GlassTabs(frame: frame, options: options, messenger: messenger)
  }
}

// A real UIKit material behind Flutter's editable text and action buttons.
// Keep its accessibility and hit testing entirely in the foreground controls.
@available(iOS 26.0, *)
private final class GlassPane: NSObject, FlutterPlatformView {
  private let surface = UIVisualEffectView(effect: UIGlassEffect(style: .regular))

  init(frame: CGRect, dark: Bool) {
    super.init()
    surface.frame = frame
    surface.cornerConfiguration = .capsule()
    surface.overrideUserInterfaceStyle = dark ? .dark : .light
    surface.isUserInteractionEnabled = false
    surface.accessibilityElementsHidden = true
    surface.accessibilityIdentifier = "jide-glass-pane"
  }

  func view() -> UIView { surface }
}

@available(iOS 26.0, *)
private final class GlassTabs: NSObject, FlutterPlatformView, UITabBarDelegate {
  private let bar: UITabBar
  private let events: FlutterMethodChannel

  init(frame: CGRect, options: [String: Any], messenger: FlutterBinaryMessenger) {
    bar = UITabBar(frame: frame)
    events = FlutterMethodChannel(name: "jide/glass/tabs/events", binaryMessenger: messenger)
    super.init()
    bar.overrideUserInterfaceStyle = options["dark"] as? Bool == true ? .dark : .light
    let entries = [("待办", "checklist"), ("复盘", "chart.bar"), ("设置", "gearshape")]
    let items = entries.enumerated().map { index, entry -> UITabBarItem in
      let item = UITabBarItem(title: entry.0, image: UIImage(systemName: entry.1), tag: index)
      item.accessibilityIdentifier = "jide-tab-\(index)"
      return item
    }
    bar.items = items
    let selected = options["index"] as? Int ?? 0
    bar.selectedItem = items[items.indices.contains(selected) ? selected : 0]
    bar.accessibilityIdentifier = "jide-native-tabs"
    bar.delegate = self
  }

  func view() -> UIView { bar }

  func tabBar(_ tabBar: UITabBar, didSelect item: UITabBarItem) {
    events.invokeMethod("select", arguments: item.tag)
  }
}
