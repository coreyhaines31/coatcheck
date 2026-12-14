import XCTest
@testable import CoatCheckCore

final class MenuBarIconsTests: XCTestCase {
    private let host = Overflow.hostBundleIdentifier

    private func names(_ found: [MenuBarIcons.Found]) -> [String] {
        MenuBarIcons.merge(found).map { "\(found[$0.index].appName ?? "?"): \($0.label)" }
    }

    // macOS 27.2.1 (#24): Apple's extras under MenuBarAgent's extras menu bar, every other icon in its window.
    func testMacOS2721ListsHostedButtonsUnderTheirOwners() {
        let found: [MenuBarIcons.Found] = [
            .init(source: .extrasMenuBar, bundleIdentifier: host, appName: "MenuBarAgent", description: "Clock", x: 1600, width: 120),
            .init(source: .extrasMenuBar, bundleIdentifier: host, appName: "MenuBarAgent", description: "Wi‑Fi", x: 1560, width: 32),
            .init(source: .hostWindow, bundleIdentifier: "com.steipete.codexbar", appName: "CodexBar",
                  title: "Codex icon, Usage 0%", identifier: "CodexBar.StatusItem.codex", x: 1400, width: 30),
            .init(source: .hostWindow, bundleIdentifier: "com.granola.app", appName: "Granola", title: "", description: "Meeting Notes", x: 1300, width: 28),
            .init(source: .hostWindow, bundleIdentifier: "io.tailscale.ipn.macsys", appName: "Tailscale",
                  title: "", description: "", x: 1350, width: 28),
            .init(source: .hostWindow, bundleIdentifier: "com.example.aws", appName: "AWS Vault", title: "⚫ AWS", x: 1440, width: 60),
            .init(source: .hostWindow, bundleIdentifier: "cc.ffitch.shottr", appName: "Shottr", identifier: "Shottr.StatusItem", x: 1500, width: 28),
            // Apple's clock again, as MenuBarAgent's own entry in the window: listed once, from the extras menu bar.
            .init(source: .hostWindow, bundleIdentifier: host, appName: "MenuBarAgent", x: 1600, width: 120),
            // A button whose owner couldn't be found isn't guessed at.
            .init(source: .hostWindow, bundleIdentifier: nil, x: 1250, width: 28)
        ]
        XCTAssertEqual(names(found), [
            "Granola: Meeting Notes", "Tailscale: Tailscale", "CodexBar: Codex icon, Usage 0%", "AWS Vault: ⚫ AWS",
            "Shottr: Shottr.StatusItem", "MenuBarAgent: Wi‑Fi", "MenuBarAgent: Clock"
        ])
    }

    // macOS 27.2 as first reported: unnamed icons under MenuBarAgent. Once the window names one, it isn't listed twice.
    func testHostedIconTheWindowNamesIsListedOnce() {
        let found: [MenuBarIcons.Found] = [
            .init(source: .extrasMenuBar, bundleIdentifier: host, appName: "MenuBarAgent", x: 1300, width: 28),
            .init(source: .extrasMenuBar, bundleIdentifier: host, appName: "MenuBarAgent", x: 1340, width: 28),
            .init(source: .hostWindow, bundleIdentifier: "io.tailscale.ipn.macsys", appName: "Tailscale", x: 1302, width: 24)
        ]
        let merged = MenuBarIcons.merge(found)
        XCTAssertEqual(merged.map(\.index), [2, 1])
        // The icon no source names keeps its number, so it can still be opened.
        XCTAssertEqual(Overflow.hostedNames(bundleIdentifiers: merged.map { found[$0.index].bundleIdentifier }), [nil, "Icon 1"])
    }

    // macOS 27.0.1: each app's own extras menu bar. Labels and order stay as before, with no app-name fallback.
    func testMacOS2701IsUnchanged() {
        let found: [MenuBarIcons.Found] = [
            .init(source: .extrasMenuBar, bundleIdentifier: "com.spotify.client", appName: "Spotify", title: "", x: 1200, width: 30),
            .init(source: .extrasMenuBar, bundleIdentifier: "com.apple.controlcenter", appName: "Control Center",
                  description: "Wi‑Fi, connected, 3 bars", x: 1560, width: 32),
            .init(source: .extrasMenuBar, bundleIdentifier: "com.spareformac.Spare", appName: "Spare", help: "Spare", x: 1100, width: 30),
            .init(source: .extrasMenuBar, bundleIdentifier: "com.example.placeholder", appName: "Placeholder", x: 1150, width: 0)
        ]
        XCTAssertEqual(names(found), ["Spare: Spare", "Spotify: ", "Control Center: Wi‑Fi, connected, 3 bars"])
    }

    func testIconTheOldPathNamesIsNotListedAgainFromTheWindow() {
        let found: [MenuBarIcons.Found] = [
            .init(source: .hostWindow, bundleIdentifier: "com.spotify.client", appName: "Spotify", x: 1201, width: 28),
            .init(source: .extrasMenuBar, bundleIdentifier: "com.spotify.client", appName: "Spotify", title: "Now Playing", x: 1200, width: 30)
        ]
        XCTAssertEqual(names(found), ["Spotify: Now Playing"])
    }

    func testHostedLabelFallsBackInOrder() {
        func label(title: String? = nil, description: String? = nil, identifier: String? = nil) -> String {
            MenuBarIcons.label(.init(source: .hostWindow, bundleIdentifier: "a", appName: "App",
                                     title: title, description: description, identifier: identifier, x: 0, width: 1))
        }
        XCTAssertEqual(label(title: "T", description: "D", identifier: "I"), "T")
        XCTAssertEqual(label(title: "", description: "D", identifier: "I"), "D")
        XCTAssertEqual(label(title: "", description: "", identifier: "I"), "I")
        XCTAssertEqual(label(title: "", description: ""), "App")
    }
}
