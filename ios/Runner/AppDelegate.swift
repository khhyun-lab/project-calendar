import Flutter
import UIKit
import UserNotifications
import SwiftUI
import WidgetKit
import AppIntents
import Vision
import PhotosUI

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    if #available(iOS 16.0, *) {
      AIOSPaymentShortcuts.updateAppShortcutParameters()
    }
    // flutter_local_notifications presents reminders while the app is open.
    UNUserNotificationCenter.current().delegate = self
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if #available(iOS 14.0, *), let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "ShiftPhotoPlugin") {
      ShiftPhotoPlugin.register(with: registrar)
    }
    // Re-render existing Home Screen widgets when launching a newly installed
    // app/extension build. Updating Flutter alone does not replace their view.
    if #available(iOS 14.0, *) {
      WidgetCenter.shared.reloadAllTimelines()
    }
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "NativeGlassTabsPlugin") {
      NativeGlassTabsPlugin.register(with: registrar)
    }
  }
}

// MARK: - Native iPhone glass chrome

@available(iOS 26.0, *)
private final class GlassTabSelection: ObservableObject {
  @Published var index = 0
  var onSelect: ((Int) -> Void)?
}

@available(iOS 26.0, *)
private struct NativeGlassTabBar: View {
  @ObservedObject var selection: GlassTabSelection
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  private let titles = ["캘린더", "하루", "근무표", "가계부"]
  private let symbols = ["calendar", "clock", "briefcase", "creditcard"]

  var body: some View {
    HStack(spacing: 0) {
      ForEach(0..<4) { index in
        Button {
          withAnimation(reduceMotion ? nil : .smooth(duration: 0.25)) {
            selection.index = index
          }
          selection.onSelect?(index)
        } label: {
          VStack(spacing: 3) {
            Image(systemName: symbols[index])
              .font(.system(size: 22, weight: .medium))
              .symbolVariant(selection.index == index ? .fill : .none)
            Text(titles[index])
              .font(.system(size: 10, weight: .semibold))
          }
          .foregroundStyle(selection.index == index ? Color.accentColor : .primary)
          .frame(maxWidth: .infinity, maxHeight: .infinity)
          .background {
            if selection.index == index {
              Capsule().fill(.primary.opacity(0.07))
            }
          }
          .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selection.index == index ? .isSelected : [])
      }
    }
    .padding(5)
    .glassEffect(.clear.interactive(), in: .capsule)
    .tint(.blue)
    .padding(2) // Leave room for the native optical edge.
  }
}

private final class NativeGlassTabsPlugin: NSObject, FlutterPlugin {
  private let registrar: FlutterPluginRegistrar
  private let channel: FlutterMethodChannel
  private var host: UIViewController?
  private var selection: AnyObject?
  private var darkStyle = false

  init(registrar: FlutterPluginRegistrar, channel: FlutterMethodChannel) {
    self.registrar = registrar
    self.channel = channel
    super.init()
  }

  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: "today_schedule/native_glass_tabs", binaryMessenger: registrar.messenger())
    let plugin = NativeGlassTabsPlugin(registrar: registrar, channel: channel)
    registrar.addMethodCallDelegate(plugin, channel: channel)
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "supportsPortraitWidget":
      if #available(iOS 27.0, *) { result(true) } else { result(false) }
    case "isAvailable":
      if #available(iOS 26.0, *) { result(true) } else { result(false) }
    case "show":
      guard #available(iOS 26.0, *), let parent = registrar.viewController else {
        result(false)
        return
      }
      if host == nil {
        let selection = GlassTabSelection()
        selection.onSelect = { [weak self] index in
          self?.channel.invokeMethod("tabSelected", arguments: index)
        }
        self.selection = selection
        let controller = UIHostingController(rootView: NativeGlassTabBar(selection: selection))
        // Follows the app's light/dark choice (sent from Flutter), not only
        // the system setting, so the bar never sits light-on-dark.
        controller.overrideUserInterfaceStyle = darkStyle ? .dark : .light
        controller.view.backgroundColor = .clear
        controller.view.isOpaque = false
        controller.view.translatesAutoresizingMaskIntoConstraints = false
        parent.addChild(controller)
        parent.view.addSubview(controller.view)
        NSLayoutConstraint.activate([
          controller.view.leadingAnchor.constraint(equalTo: parent.view.leadingAnchor, constant: 22),
          controller.view.trailingAnchor.constraint(equalTo: parent.view.trailingAnchor, constant: -22),
          controller.view.bottomAnchor.constraint(equalTo: parent.view.safeAreaLayoutGuide.bottomAnchor, constant: -6),
          controller.view.heightAnchor.constraint(equalToConstant: 68),
        ])
        controller.didMove(toParent: parent)
        host = controller
      }
      let arguments = call.arguments as? [String: Any]
      if let dark = arguments?["dark"] as? Bool {
        darkStyle = dark
        host?.overrideUserInterfaceStyle = dark ? .dark : .light
      }
      host?.view.isHidden = !(arguments?["visible"] as? Bool ?? true)
      result(true)
    #if DEBUG
    // Exercise the same durable inbox path used by the user-configured action.
    case "parseAutomaticPayment":
      guard let args = call.arguments as? [String: Any], let text = args["text"] as? String else {
        result(nil); return
      }
      let received = (args["receivedMs"] as? Double).map { Date(timeIntervalSince1970: $0 / 1000) } ?? Date()
      if let parsed = AutomaticPaymentParser.parse(text, receivedAt: received) {
        result(["amount": parsed.amount, "title": parsed.title,
          "dateMs": Int64(parsed.date.timeIntervalSince1970 * 1000), "paymentMethod": parsed.paymentMethod])
      } else { result(nil) }
    case "importPaymentNotification":
      guard #available(iOS 16.0, *), let args = call.arguments as? [String: Any],
            let text = args["text"] as? String else {
        result(FlutterError(code: "invalid_input", message: "알림 문구를 확인해 주세요.", details: nil))
        return
      }
      Task { @MainActor in
        do {
          var intent = ImportPaymentNotificationIntent()
          intent.notificationText = text
          intent.sourceApp = args["source"] as? String ?? "결제 알림"
          intent.notificationIdentifier = args["identifier"] as? String ?? ""
          if let ms = args["receivedMs"] as? Double { intent.receivedAt = Date(timeIntervalSince1970: ms / 1000) }
          _ = try await intent.perform()
          result(true)
        } catch {
          result(FlutterError(code: "notification_import_failed", message: error.localizedDescription, details: nil))
        }
      }
    #endif
    case "hasPaymentShortcut":
      let key = registrar.lookupKey(forAsset: "assets/shortcuts/AIOS-Payment-Auto.shortcut")
      result(Bundle.main.url(forResource: key, withExtension: nil) != nil)
    case "sharePaymentShortcut":
      let key = registrar.lookupKey(forAsset: "assets/shortcuts/AIOS-Payment-Auto.shortcut")
      guard let url = Bundle.main.url(forResource: key, withExtension: nil),
            let parent = registrar.viewController else {
        result(FlutterError(code: "shortcut_missing", message: "설치 파일을 열지 못했어요.", details: nil))
        return
      }
      let controller = UIActivityViewController(activityItems: [url], applicationActivities: nil)
      controller.popoverPresentationController?.sourceView = parent.view
      controller.popoverPresentationController?.sourceRect = CGRect(x: parent.view.bounds.midX, y: parent.view.bounds.midY, width: 1, height: 1)
      parent.present(controller, animated: true)
      result(true)
    case "select":
      if #available(iOS 26.0, *), let tabs = selection as? GlassTabSelection,
         let index = call.arguments as? Int, (0..<4).contains(index) {
        tabs.index = index
      }
      result(nil)
    case "setDark":
      darkStyle = call.arguments as? Bool ?? false
      host?.overrideUserInterfaceStyle = darkStyle ? .dark : .light
      result(nil)
    case "setVisible":
      host?.view.isHidden = !(call.arguments as? Bool ?? false)
      result(nil)
    case "remove":
      host?.willMove(toParent: nil)
      host?.view.removeFromSuperview()
      host?.removeFromParent()
      host = nil
      selection = nil
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }
}

// MARK: - Private, on-device roster photo recognition

@available(iOS 14.0, *)
private final class ShiftPhotoPlugin: NSObject, FlutterPlugin, PHPickerViewControllerDelegate {
  private let registrar: FlutterPluginRegistrar
  private var pending: FlutterResult?
  init(registrar: FlutterPluginRegistrar) { self.registrar = registrar; super.init() }
  static func register(with registrar: FlutterPluginRegistrar) {
    let plugin = ShiftPhotoPlugin(registrar: registrar)
    registrar.addMethodCallDelegate(plugin, channel: FlutterMethodChannel(
      name: "aios/shift_photo", binaryMessenger: registrar.messenger()))
  }
  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard pending == nil else {
      result(FlutterError(code: "busy", message: "사진을 처리하고 있어요.", details: nil)); return
    }
    if call.method == "pickAndRecognize" {
      guard let presenter = registrar.viewController else { result(nil); return }
      pending = result
      var config = PHPickerConfiguration()
      config.filter = .images
      config.selectionLimit = 1
      let picker = PHPickerViewController(configuration: config)
      picker.delegate = self
      presenter.present(picker, animated: true)
      return
    }
    if call.method == "recognizeCells" {
      guard let args = call.arguments as? [String: Any], let data = args["image"] as? FlutterStandardTypedData,
            let image = UIImage(data: data.data), let centerY = args["centerY"] as? Double,
            let rowHeight = args["rowHeight"] as? Double, let columns = args["columns"] as? [[String: Any]],
            columns.count <= 31 else {
        result(FlutterError(code: "input", message: "사진의 행을 확인해 주세요.", details: nil)); return
      }
      pending = result
      DispatchQueue.global(qos: .userInitiated).async { [self] in
        do {
          guard let cg = image.cgImage else { finish([]); return }
          var words: [[String: Any]] = []
          for column in columns {
            guard let left = column["left"] as? Double, let right = column["right"] as? Double, right > left else { continue }
            let rect = CGRect(x: left * Double(cg.width), y: (centerY - rowHeight / 2) * Double(cg.height),
                              width: (right - left) * Double(cg.width), height: rowHeight * Double(cg.height))
              .intersection(CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
            guard !rect.isEmpty, let crop = cg.cropping(to: rect) else { continue }
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.recognitionLanguages = ["en-US", "ko-KR"]
            request.usesLanguageCorrection = false
            request.customWords = ["D", "E", "N", "OFF", "휴무", "주간", "야간", "당직"] + (1...31).map { String($0) }
            let factor = max(1.0, 120.0 / Double(crop.height))
            let target = CGSize(width: Double(crop.width) * factor + 32, height: Double(crop.height) * factor + 32)
            let format = UIGraphicsImageRendererFormat(); format.scale = 1
            let padded = UIGraphicsImageRenderer(size: target, format: format).image { renderer in
              UIColor.white.setFill(); renderer.fill(CGRect(origin: .zero, size: target))
              UIImage(cgImage: crop).draw(in: CGRect(x: 16, y: 16, width: target.width - 32, height: target.height - 32))
            }
            try VNImageRequestHandler(cgImage: padded.cgImage!).perform([request])
            let recognized = (request.results ?? []).sorted { $0.boundingBox.minX < $1.boundingBox.minX }
              .compactMap { $0.topCandidates(1).first }
            guard !recognized.isEmpty else { continue }
            let text = recognized.map { $0.string }.joined().replacingOccurrences(of: " ", with: "")
            words.append(["text": text, "x": (left + right) / 2 - 0.001, "y": centerY - 0.001,
                          "width": 0.002, "height": 0.002, "confidence": recognized.map { $0.confidence }.min() ?? 0])
          }
          finish(words)
        } catch { finish(FlutterError(code: "recognition", message: "날짜별 칸을 읽지 못했어요.", details: nil)) }
      }
      return
    }
    #if DEBUG
    if call.method == "recognizeTestRoster" {
      pending = result
      let image = UIGraphicsImageRenderer(size: CGSize(width: 1000, height: 240)).image { renderer in
        UIColor.white.setFill(); renderer.fill(CGRect(x: 0, y: 0, width: 1000, height: 240))
        let style: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 30), .foregroundColor: UIColor.black]
        for (row, items) in [["이름", "1", "2", "3", "4", "5", "6", "7"],
                             ["김민지", "D", "D", "N", "OFF", "E", "D", "N"],
                             ["이서연", "N", "OFF", "D", "D", "E", "N", "OFF"]].enumerated() {
          for (column, text) in items.enumerated() {
            (text as NSString).draw(at: CGPoint(x: 24 + column * 120, y: 24 + row * 72), withAttributes: style)
          }
        }
      }
      recognize(image)
      return
    }
    #endif
    result(FlutterMethodNotImplemented)
  }
  func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
    picker.dismiss(animated: true)
    guard let provider = results.first?.itemProvider else { finish(nil); return }
    guard provider.canLoadObject(ofClass: UIImage.self) else {
      finish(FlutterError(code: "image", message: "다른 사진을 선택해 주세요.", details: nil)); return
    }
    provider.loadObject(ofClass: UIImage.self) { [weak self] value, _ in
      guard let image = value as? UIImage else {
        self?.finish(FlutterError(code: "image", message: "사진을 불러오지 못했어요.", details: nil)); return
      }
      self?.recognize(image)
    }
  }
  private func finish(_ value: Any?) {
    DispatchQueue.main.async { [weak self] in
      let callback = self?.pending
      self?.pending = nil
      callback?(value)
    }
  }
  private func recognize(_ source: UIImage) {
    DispatchQueue.global(qos: .userInitiated).async { [self] in
      do {
        let scale = min(1.0, 2800 / max(source.size.width, source.size.height))
        let size = CGSize(width: max(1, source.size.width * scale), height: max(1, source.size.height * scale))
        let format = UIGraphicsImageRendererFormat(); format.scale = 1
        let image = UIGraphicsImageRenderer(size: size, format: format).image { _ in
          source.draw(in: CGRect(origin: .zero, size: size))
        }
        guard let cg = image.cgImage, let bytes = image.jpegData(compressionQuality: 0.86) else {
          finish(FlutterError(code: "image", message: "사진을 읽지 못했어요.", details: nil)); return
        }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        let supported = try request.supportedRecognitionLanguages()
        request.recognitionLanguages = ["ko-KR", "en-US"].filter { supported.contains($0) }
        try VNImageRequestHandler(cgImage: cg).perform([request])
        var words: [[String: Any]] = []
        let regex = try NSRegularExpression(pattern: #"\S+"#)
        for observation in request.results ?? [] {
          guard let candidate = observation.topCandidates(1).first else { continue }
          let text = candidate.string
          for match in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            guard let range = Range(match.range, in: text), let rectangle = try? candidate.boundingBox(for: range) else { continue }
            let rect = rectangle.boundingBox
            words.append(["text": String(text[range]), "x": rect.minX, "y": 1 - rect.maxY,
                          "width": rect.width, "height": rect.height, "confidence": candidate.confidence])
          }
        }
        finish(["image": FlutterStandardTypedData(bytes: bytes), "width": size.width,
                "height": size.height, "words": Array(words.prefix(6000))])
      } catch {
        finish(FlutterError(code: "recognition", message: "문자를 읽지 못했어요. 더 선명한 사진을 선택해 주세요.", details: nil))
      }
    }
  }
}
