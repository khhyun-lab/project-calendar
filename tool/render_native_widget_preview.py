"""Render the production SwiftUI widget views in an isolated simulator QA app.

Does not modify AIOS data. Outputs build/visual_qc/native-portrait*.png.
"""
from pathlib import Path
import os
import plistlib
import shutil
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1]
device = os.environ.get('AIOS_QA_SIMULATOR', '24A76CCC-6250-40F7-83DB-C5E643A64994')
output = root / 'build/visual_qc'
output.mkdir(parents=True, exist_ok=True)
source = (root / 'ios/TodayScheduleWidget/TodayScheduleWidget.swift').read_text()
harness = r'''
import UIKit

@main
class WidgetPreviewDelegate: UIResponder, UIApplicationDelegate {
    func application(_ application: UIApplication, configurationForConnecting session: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(name: "QA", sessionRole: session.role)
        configuration.delegateClass = WidgetPreviewScene.self
        return configuration
    }
}
class WidgetPreviewScene: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        guard let scene = scene as? UIWindowScene else { return }
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIViewController()
        window.makeKeyAndVisible()
        self.window = window
        Task { @MainActor in
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = TimeZone.current
            let day = calendar.startOfDay(for: Date())
            let events = [("진료", 9, 12, 0xFF247C83), ("오후 근무", 14, 18, 0xFF5383CF),
                          ("저녁 약속", 19, 21, 0xFFE6A264), ("독서", 22, 23, 0xFF9D80BD)].enumerated().map { index, item in
                StoredWidgetEvent(id: "qa-\(index)", title: item.0, displayText: item.0,
                    startEpoch: day.addingTimeInterval(Double(item.1) * 3600).timeIntervalSince1970,
                    endEpoch: day.addingTimeInterval(Double(item.2) * 3600).timeIntervalSince1970,
                    color: item.3, isShift: false)
            }
            let entry = WidgetSnapshotBuilder(calendar: calendar).entry(at: day.addingTimeInterval(10.5 * 3600), events: events)
            for (name, width, height) in [("native-portrait", 360.0, 570.0), ("native-portrait-compact", 320.0, 480.0)] {
                let view = NativeDayAgendaView(entry: entry)
                    .frame(width: width, height: height)
                    .background(Color(uiColor: .secondarySystemGroupedBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 28))
                    .environment(\.colorScheme, .light)
                    .environment(\.locale, Locale(identifier: "ko_KR"))
                let renderer = ImageRenderer(content: view)
                renderer.scale = 3
                if let data = renderer.uiImage?.pngData() {
                    try! data.write(to: URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Documents/\(name).png"))
                }
            }
        }
    }
}
'''
with tempfile.TemporaryDirectory(prefix='aios-native-preview-') as temporary:
    directory = Path(temporary)
    app = directory / 'AIOSWidgetQA.app'
    app.mkdir()
    code = directory / 'Preview.swift'
    code.write_text(source + harness)
    sdk = subprocess.check_output(['xcrun', '--sdk', 'iphonesimulator', '--show-sdk-path'], text=True).strip()
    subprocess.run(['xcrun', '--sdk', 'iphonesimulator', 'swiftc', '-parse-as-library',
                    '-target', 'arm64-apple-ios27.0-simulator', '-sdk', sdk,
                    '-module-cache-path', str(directory / 'modules'),
                    str(code), '-o', str(app / 'AIOSWidgetQA')], check=True)
    (app / 'Info.plist').write_bytes(plistlib.dumps({
        'CFBundleIdentifier': 'com.aios.widgetqa', 'CFBundleExecutable': 'AIOSWidgetQA',
        'CFBundleName': 'AIOSWidgetQA', 'CFBundleVersion': '1', 'CFBundlePackageType': 'APPL',
        'LSRequiresIPhoneOS': True, 'MinimumOSVersion': '27.0',
        'UIDeviceFamily': [1, 2], 'UILaunchScreen': {},
        'UIApplicationSceneManifest': {'UIApplicationSupportsMultipleScenes': False},
    }))
    subprocess.run(['xcrun', 'simctl', 'install', device, str(app)], check=True)
    subprocess.run(['xcrun', 'simctl', 'launch', device, 'com.aios.widgetqa'], check=True)
    container = Path(subprocess.check_output(['xcrun', 'simctl', 'get_app_container', device, 'com.aios.widgetqa', 'data'], text=True).strip())
    import time
    for _ in range(30):
        if (container / 'Documents/native-portrait-compact.png').exists():
            break
        time.sleep(0.5)
    for name in ['native-portrait', 'native-portrait-compact']:
        shutil.copyfile(container / f'Documents/{name}.png', output / f'{name}.png')
    subprocess.run(['xcrun', 'simctl', 'terminate', device, 'com.aios.widgetqa'], check=False)
    subprocess.run(['xcrun', 'simctl', 'uninstall', device, 'com.aios.widgetqa'], check=True)
    print(f'SwiftUI previews saved to {output}')
