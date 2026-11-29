//
//  NotificationMonitor.swift
//  DynamicNotch
//
//  Watches the badge counts of apps in the Dock (via Accessibility) and turns new, unseen
//  badges into the bell dot. Nothing is stored: only counts and app names are kept in memory.
//

import Foundation
internal import AppKit
import ApplicationServices

struct DockBadge: Equatable {
    let key: String
    let name: String
    let bundleURL: URL?
    let count: Int
}

enum DockBadgeReader {
    /// Returns nil when the Dock can't be read (no Accessibility permission, Dock not running).
    static func read() -> [DockBadge]? {
        guard AXIsProcessTrusted(),
              let dock = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first else {
            return nil
        }

        let root = AXUIElementCreateApplication(dock.processIdentifier)

        guard let list = children(of: root).first(where: { string(of: $0, "AXRole") == "AXList" }) else {
            return nil
        }

        var badges: [DockBadge] = []

        for item in children(of: list) {
            guard let label = string(of: item, "AXStatusLabel"), !label.isEmpty else { continue }

            let name = string(of: item, "AXTitle") ?? "App"
            let bundleURL = url(of: item, "AXURL")
            let count = Int(label) ?? 1

            guard count > 0 else { continue }

            badges.append(
                DockBadge(
                    key: bundleURL?.path ?? name,
                    name: name,
                    bundleURL: bundleURL,
                    count: count
                )
            )
        }

        return badges
    }

    private static func value(of element: AXUIElement, _ attribute: String) -> CFTypeRef? {
        var result: CFTypeRef?

        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &result) == .success else {
            return nil
        }

        return result
    }

    private static func children(of element: AXUIElement) -> [AXUIElement] {
        (value(of: element, "AXChildren") as? [AXUIElement]) ?? []
    }

    private static func string(of element: AXUIElement, _ attribute: String) -> String? {
        value(of: element, attribute) as? String
    }

    private static func url(of element: AXUIElement, _ attribute: String) -> URL? {
        value(of: element, attribute) as? URL
    }
}

@MainActor
final class NotificationMonitor {
    private weak var notchViewModel: NotchViewModel?
    private var timer: Timer?
    private var hasBaseline = false
    private var seenCounts: [String: Int] = [:]
    private var latestCounts: [String: Int] = [:]

    /// Apps with badges the user has not looked at yet, with the number of new items.
    private(set) var unseen: [NotificationApp] = []

    func start(notchViewModel: NotchViewModel) {
        self.notchViewModel = notchViewModel

        guard timer == nil else { return }

        poll()

        let newTimer = Timer(timeInterval: 2.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.poll()
            }
        }

        RunLoop.main.add(newTimer, forMode: .common)
        timer = newTimer
    }

    /// Call when the user has seen the notifications. The dot goes away until something new arrives.
    func acknowledge() {
        seenCounts = latestCounts
        publish([])
    }

    func makeContent() -> NotificationContent {
        NotificationContent(apps: unseen, monitor: self, notchViewModel: notchViewModel)
    }

    private func poll() {
        guard let badges = DockBadgeReader.read() else { return }

        var counts: [String: Int] = [:]
        for badge in badges {
            counts[badge.key] = badge.count
        }
        latestCounts = counts

        // Whatever was already badged when the app started counts as seen.
        guard hasBaseline else {
            seenCounts = counts
            hasBaseline = true
            return
        }

        // If a badge went down (you read something), a later increase counts as new again.
        for (key, seen) in seenCounts {
            let current = counts[key] ?? 0
            if current < seen {
                seenCounts[key] = current
            }
        }

        let newUnseen = badges
            .compactMap { badge -> NotificationApp? in
                let delta = badge.count - (seenCounts[badge.key] ?? 0)
                guard delta > 0 else { return nil }

                return NotificationApp(
                    key: badge.key,
                    name: badge.name,
                    bundleURL: badge.bundleURL,
                    count: delta
                )
            }
            .sorted { lhs, rhs in
                lhs.count == rhs.count ? lhs.name < rhs.name : lhs.count > rhs.count
            }

        publish(newUnseen)
    }

    private func publish(_ apps: [NotificationApp]) {
        guard apps != unseen else { return }

        unseen = apps

        guard let notchViewModel else { return }

        let id = NotchContentRegistry.Notifications.system.id

        if apps.isEmpty {
            notchViewModel.send(.hideLiveActivity(id: id))
        } else {
            notchViewModel.send(.showLiveActivity(makeContent()))
        }
    }
}
