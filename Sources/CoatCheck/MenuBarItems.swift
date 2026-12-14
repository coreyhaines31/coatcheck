import AppKit
import ApplicationServices
import CoatCheckCore

/// Another app's menu bar icon, read through Accessibility.
struct MenuBarItem {
    let app: NSRunningApplication
    let element: AXUIElement
    /// In Accessibility coordinates: origin at the top left of the main screen.
    let frame: CGRect
    let label: String
    /// Set when macOS hides which app owns the icon (27.2 and later): "Icon 1", "Icon 2"…
    var hostedName: String?

    var appName: String { hostedName ?? app.localizedName ?? app.bundleIdentifier ?? "Unknown app" }

    /// False when macOS had no room to show it.
    let isVisible: Bool

    var summary: Command.Item {
        Command.Item(app: appName, bundleIdentifier: app.bundleIdentifier, label: label, visible: isVisible,
                     x: frame.minX, width: frame.width, ownerUnknown: hostedName == nil ? nil : true)
    }

    /// Opens the icon's menu or panel, as a click would.
    @discardableResult
    func press() -> Bool {
        // Apps showing a menu are busy until it closes, so the press times out even though it worked.
        [.success, .cannotComplete].contains(AXUIElementPerformAction(element, kAXPressAction as CFString))
    }
}

enum MenuBarItems {
    static var isTrusted: Bool { AXIsProcessTrusted() }

    /// Shows the system prompt that sends people to Privacy & Security → Accessibility.
    static func requestAccess() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        AXIsProcessTrustedWithOptions(options)
    }

    /// Every app's menu bar icons. Apps that don't answer within a quarter second are skipped.
    static func all() -> [MenuBarItem] {
        let me = ProcessInfo.processInfo.processIdentifier
        let clear = clearArea()
        let running = NSWorkspace.shared.runningApplications
        var found = running
            .filter { ($0.processIdentifier != me && $0.activationPolicy != .prohibited) || isSystemOwner($0) }
            .flatMap(extras(of:))
        let agent = running.first { $0.bundleIdentifier == Overflow.hostBundleIdentifier }
        found += hostedButtons(in: agent, skipping: me)
        var all = MenuBarIcons.merge(found.map(\.icon)).map { kept in
            let icon = found[kept.index]
            return MenuBarItem(app: icon.app, element: icon.element, frame: icon.frame, label: kept.label,
                               isVisible: Overflow.isVisible(icon.frame, clearFrom: clear.from, screenMaxX: clear.maxX))
        }
        for (index, name) in Overflow.hostedNames(bundleIdentifiers: all.map(\.app.bundleIdentifier)).enumerated() {
            all[index].hostedName = name
        }
        return all
    }

    /// Whether macOS hides which app owns some icons, as macOS 27.2 does.
    static func hidesOwners(_ items: [MenuBarItem]) -> Bool { items.contains { $0.hostedName != nil } }

    static let ownersHiddenNote = "macOS 27.2 doesn’t say which app owns each menu bar icon, "
        + "so Coat Check numbers them left to right (Icon 1 is the leftmost)."
    static let ownersHiddenURL = URL(string: "https://github.com/coreyhaines31/coatcheck/issues/24")

    /// macOS's own icons (Wi-Fi, battery, clock) live in background processes.
    private static func isSystemOwner(_ app: NSRunningApplication) -> Bool {
        ["com.apple.controlcenter", "com.apple.systemuiserver", "com.apple.Spotlight", "com.apple.TextInputMenuAgent"]
            .contains(app.bundleIdentifier ?? "")
    }

    /// Where icons can start showing on the main screen: right of the notch, or right of the frontmost app's menus.
    static func clearArea() -> (from: CGFloat, maxX: CGFloat) {
        guard let screen = NSScreen.screens.first else { return (0, 0) }
        var from = screen.auxiliaryTopRightArea?.minX ?? 0
        if let app = NSWorkspace.shared.frontmostApplication {
            let element = AXUIElementCreateApplication(app.processIdentifier)
            AXUIElementSetMessagingTimeout(element, 0.25)
            if let bar: AXUIElement = attribute(element, kAXMenuBarAttribute),
               let menus: [AXUIElement] = attribute(bar, kAXChildrenAttribute) {
                from = max(from, menus.compactMap(frame(of:)).map(\.maxX).max() ?? 0)
            }
        }
        return (from, screen.frame.maxX)
    }

    private typealias Found = (app: NSRunningApplication, element: AXUIElement, frame: CGRect, icon: MenuBarIcons.Found)

    /// An app's icons under its extras menu bar: every app's on macOS 27.0.1, only Apple's own on 27.2.1.
    private static func extras(of app: NSRunningApplication) -> [Found] {
        let element = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(element, 0.25)
        guard let bar: AXUIElement = attribute(element, kAXExtrasMenuBarAttribute) else { return [] }
        return children(of: bar).compactMap { describe($0, owner: app, source: .extrasMenuBar) }
    }

    /// macOS 27.2.1 puts other apps' icons in MenuBarAgent's window, one group per icon. The groups belong to
    /// MenuBarAgent and answer AXPress too, so look inside them: each button there belongs to the app that owns
    /// the icon. MenuBarAgent's own entries are Apple's extras, which `MenuBarIcons.merge` leaves out.
    private static func hostedButtons(in agent: NSRunningApplication?, skipping me: pid_t) -> [Found] {
        guard let agent else { return [] }
        let element = AXUIElementCreateApplication(agent.processIdentifier)
        AXUIElementSetMessagingTimeout(element, 0.25)
        let windows: [AXUIElement] = attribute(element, kAXWindowsAttribute) ?? []
        return windows.flatMap(children(of:)).flatMap(children(of:)).compactMap { button in
            var pid: pid_t = 0
            guard AXUIElementGetPid(button, &pid) == .success, pid != me,
                  let owner = NSRunningApplication(processIdentifier: pid) else { return nil }
            AXUIElementSetMessagingTimeout(button, 0.25)
            return describe(button, owner: owner, source: .hostWindow)
        }
    }

    private static func describe(_ element: AXUIElement, owner: NSRunningApplication, source: MenuBarIcons.Source) -> Found? {
        guard let frame = frame(of: element) else { return nil }
        let icon = MenuBarIcons.Found(source: source, bundleIdentifier: owner.bundleIdentifier, appName: owner.localizedName,
                                      title: attribute(element, kAXTitleAttribute),
                                      description: attribute(element, kAXDescriptionAttribute),
                                      help: attribute(element, kAXHelpAttribute),
                                      identifier: attribute(element, kAXIdentifierAttribute),
                                      x: frame.minX, width: frame.width)
        return (owner, element, frame, icon)
    }

    private static func frame(of element: AXUIElement) -> CGRect? {
        guard let position: AXValue = attribute(element, kAXPositionAttribute),
              let size: AXValue = attribute(element, kAXSizeAttribute) else { return nil }
        var origin = CGPoint.zero
        var extent = CGSize.zero
        AXValueGetValue(position, .cgPoint, &origin)
        AXValueGetValue(size, .cgSize, &extent)
        return CGRect(origin: origin, size: extent)
    }

    static func children(of element: AXUIElement) -> [AXUIElement] {
        attribute(element, kAXChildrenAttribute) ?? []
    }

    /// An element's menu, when its app exposes one. macOS's own icons don't.
    static func menu(of element: AXUIElement) -> AXUIElement? {
        children(of: element).first { (attribute($0, kAXRoleAttribute) as String?) == kAXMenuRole }
    }

    static func attribute<T>(_ element: AXUIElement, _ name: String) -> T? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
        return value as? T
    }
}
