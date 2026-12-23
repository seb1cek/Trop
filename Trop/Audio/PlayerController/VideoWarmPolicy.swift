//
//  VideoWarmPolicy.swift
//  Trop
//
// Created by 686udjie on 06/12/2026.
//

import Foundation
import Network

/// When a video warm-up may stream in the background: not in Low Power
/// Mode, Low Data Mode or on an expensive (cellular, hotspot) network, the
/// same line Canvas draws for its lookups.
final class VideoWarmPolicy: @unchecked Sendable {
    static let shared = VideoWarmPolicy()

    private let monitor = NWPathMonitor()
    private let lock = NSLock()
    private var hasPath = false
    private var isExpensive = false
    private var isConstrained = false
    private var policyChangeHandler: (@Sendable () -> Void)?

    var onPolicyChange: (@Sendable () -> Void)? {
        get { lock.withLock { policyChangeHandler } }
        set { lock.withLock { policyChangeHandler = newValue } }
    }

    private init() {
        monitor.pathUpdateHandler = { [weak self] path in
            guard let self else { return }
            let handler = self.lock.withLock { () -> (@Sendable () -> Void)? in
                let changed = !self.hasPath
                    || self.isExpensive != path.isExpensive
                    || self.isConstrained != path.isConstrained
                self.hasPath = true
                self.isExpensive = path.isExpensive
                self.isConstrained = path.isConstrained
                return changed ? self.policyChangeHandler : nil
            }
            handler?()
        }
        NotificationCenter.default.addObserver(
            forName: NSNotification.Name.NSProcessInfoPowerStateDidChange,
            object: nil,
            queue: nil
        ) { [weak self] _ in
            guard let self else { return }
            self.onPolicyChange?()
        }
        monitor.start(queue: DispatchQueue(label: "com.686udjie.Trop.videoWarmPolicy"))
    }

    var allowsWarmUp: Bool {
        guard !ProcessInfo.processInfo.isLowPowerModeEnabled else { return false }
        // No verdict yet: it could be cellular, so wait for one.
        return lock.withLock { hasPath && !isExpensive && !isConstrained }
    }

    /// True when active video should temporarily fall back to audio-only
    /// while preserving the user's preference (Low Data Mode, or cellular
    /// / hotspot combined with Low Power Mode).
    var shouldSuspendVideo: Bool {
        let lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        return lock.withLock {
            hasPath && (isConstrained || (isExpensive && lowPower))
        }
    }
}
