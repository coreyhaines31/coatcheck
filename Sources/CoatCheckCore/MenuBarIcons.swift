import Foundation

/// Combines the two places Accessibility shows menu bar icons into one list.
///
/// macOS 27.0.1 lists each app's icons under that app's extras menu bar. macOS 27.2.1 lists only Apple's own
/// extras there, under MenuBarAgent, and puts every other icon in MenuBarAgent's window: one group per icon,
/// holding a button that belongs to the app that owns the icon (#24).
public enum MenuBarIcons {
    public enum Source: Equatable {
        /// An app's extras menu bar (`kAXExtrasMenuBarAttribute`).
        case extrasMenuBar
        /// A button inside MenuBarAgent's window.
        case hostWindow
    }

    /// An icon as Accessibility describes it. `bundleIdentifier` and `appName` belong to the process that owns it.
    public struct Found: Equatable {
        public var source: Source
        public var bundleIdentifier: String?
        public var appName: String?
        public var title: String?
        public var description: String?
        public var help: String?
        public var identifier: String?
        public var x: Double
        public var width: Double

        public init(source: Source, bundleIdentifier: String?, appName: String? = nil, title: String? = nil,
                    description: String? = nil, help: String? = nil, identifier: String? = nil, x: Double, width: Double) {
            self.source = source
            self.bundleIdentifier = bundleIdentifier
            self.appName = appName
            self.title = title
            self.description = description
            self.help = help
            self.identifier = identifier
            self.x = x
            self.width = width
        }

        var ownerKnown: Bool { bundleIdentifier != nil && bundleIdentifier != Overflow.hostBundleIdentifier }

        func overlaps(_ other: Found) -> Bool {
            let middle = x + width / 2
            return middle >= other.x && middle <= other.x + other.width
        }
    }

    /// The icons to list, left to right, with their labels. `index` points into `found`.
    ///
    /// - Icons without width are placeholders, not icons.
    /// - In MenuBarAgent's window, only buttons owned by another app count. MenuBarAgent's own entries there are
    ///   Apple's extras, which the extras menu bar already lists.
    /// - An icon both paths report is listed once: under its real owner, and the old way when the old way names it.
    public static func merge(_ found: [Found]) -> [(index: Int, label: String)] {
        let candidates = found.indices.filter {
            found[$0].width > 0 && (found[$0].source == .extrasMenuBar || found[$0].ownerKnown)
        }
        let hosted = candidates.filter { found[$0].source == .hostWindow }
        let named = candidates.filter { found[$0].source == .extrasMenuBar && found[$0].ownerKnown }
        let kept = candidates.filter { index in
            let icon = found[index]
            switch icon.source {
            case .extrasMenuBar: return icon.ownerKnown || !hosted.contains { found[$0].overlaps(icon) }
            case .hostWindow: return !named.contains { found[$0].overlaps(icon) }
            }
        }
        return kept
            .sorted { found[$0].x != found[$1].x ? found[$0].x < found[$1].x : $0 < $1 }
            .map { (index: $0, label: label(found[$0])) }
    }

    /// The first text Accessibility gives. Buttons in MenuBarAgent's window often have none,
    /// so they fall back to their identifier and then their app's name.
    public static func label(_ icon: Found) -> String {
        var texts = [icon.title, icon.description, icon.help]
        if icon.source == .hostWindow { texts += [icon.identifier, icon.appName] }
        return texts.lazy.compactMap { $0 }.first { !$0.isEmpty } ?? ""
    }
}
