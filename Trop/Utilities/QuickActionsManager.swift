//
//  QuickActionsManager.swift
//  Trop
//
//  Home Screen Quick Actions, Shake Gesture Detection, and Image Share Sheet.
//

import SwiftUI
import UIKit

enum TropQuickAction: String {
    case search = "com.trop.quickaction.search"
    case liked = "com.trop.quickaction.liked"
    case downloads = "com.trop.quickaction.downloads"
    case recognize = "com.trop.quickaction.recognize"
}

@MainActor
final class QuickActionsManager {
    static let shared = QuickActionsManager()
    private var pendingAction: TropQuickAction?

    private init() {}

    @discardableResult
    func handle(_ shortcutItem: UIApplicationShortcutItem) -> Bool {
        guard let action = TropQuickAction(rawValue: shortcutItem.type) else { return false }
        perform(action)
        return true
    }

    func consumePendingIfNeeded() {
        guard let action = pendingAction else { return }
        pendingAction = nil
        execute(action)
    }

    private func perform(_ action: TropQuickAction) {
        pendingAction = action
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            self?.consumePendingIfNeeded()
        }
    }

    private func execute(_ action: TropQuickAction) {
        let router = AppRouter.shared
        switch action {
        case .search:
            router.selectedTabIndex = 3
        case .liked:
            router.selectedTabIndex = 1
            router.open(.autoPlaylist(.likedSongs))
        case .downloads:
            router.selectedTabIndex = 1
            router.open(.downloads)
        case .recognize:
            router.openSongRecognizer()
        }
    }
}

final class TropSceneDelegate: NSObject, UIWindowSceneDelegate {
    func scene(
        _ scene: UIScene,
        willConnectTo session: UISceneSession,
        options connectionOptions: UIScene.ConnectionOptions
    ) {
        if let shortcutItem = connectionOptions.shortcutItem {
            Task { @MainActor in
                QuickActionsManager.shared.handle(shortcutItem)
            }
        }
    }

    func windowScene(
        _ windowScene: UIWindowScene,
        performActionFor shortcutItem: UIApplicationShortcutItem,
        completionHandler: @escaping (Bool) -> Void
    ) {
        Task { @MainActor in
            let handled = QuickActionsManager.shared.handle(shortcutItem)
            completionHandler(handled)
        }
    }
}

final class TropAppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        configurationForConnecting connectingSceneSession: UISceneSession,
        options: UIScene.ConnectionOptions
    ) -> UISceneConfiguration {
        let config = UISceneConfiguration(name: nil, sessionRole: connectingSceneSession.role)
        config.delegateClass = TropSceneDelegate.self
        return config
    }

    func applicationWillTerminate(_ application: UIApplication) {
        LiveActivityManager.shared.endAllActivitiesOnTerminate()
    }
}

extension Notification.Name {
    static let tropDeviceDidShake = Notification.Name("tropDeviceDidShake")
}

extension UIWindow {
    open override func motionEnded(_ motion: UIEvent.EventSubtype, with event: UIEvent?) {
        super.motionEnded(motion, with: event)
        if motion == .motionShake {
            NotificationCenter.default.post(name: .tropDeviceDidShake, object: nil)
        }
    }
}

struct ActivityShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
