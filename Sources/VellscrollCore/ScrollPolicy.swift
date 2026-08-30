import Foundation

/// Where a scroll event came from.
///
/// macOS does not label events "trackpad" or "mouse". What it exposes is
/// whether the scroll is *continuous* — a smooth stream of small deltas from a
/// gesture surface — or *discrete*, the notched clicks of a traditional wheel.
/// That distinction is the whole basis for treating the two differently.
public enum ScrollSource: String, Sendable, Equatable, CaseIterable {
    /// Continuous: trackpads, and Magic Mouse, which scrolls by gesture.
    case trackpad
    /// Discrete: ordinary wheel mice.
    case mouse

    public var title: String {
        switch self {
        case .trackpad: return "Trackpad"
        case .mouse:    return "Mouse wheel"
        }
    }

    public static func classify(isContinuous: Bool) -> ScrollSource {
        isContinuous ? .trackpad : .mouse
    }
}

/// What the user has asked for.
///
/// The entire reason this app exists: macOS has exactly one "Natural scrolling"
/// checkbox, and it applies to every pointing device at once. Anyone who wants
/// natural scrolling on a trackpad and traditional scrolling on an external
/// mouse cannot express that in System Settings.
public struct ScrollSettings: Codable, Sendable, Equatable {
    public var invertMouse: Bool
    public var invertTrackpad: Bool
    /// Whether inversion also applies to left/right scrolling.
    public var invertHorizontal: Bool

    public init(invertMouse: Bool = true,
                invertTrackpad: Bool = false,
                invertHorizontal: Bool = false) {
        self.invertMouse = invertMouse
        self.invertTrackpad = invertTrackpad
        self.invertHorizontal = invertHorizontal
    }

    /// The default that matches why people install this: leave the trackpad
    /// alone, flip the mouse.
    public static let standard = ScrollSettings()

    /// Nothing to do — lets the tap skip work entirely.
    public var isNoOp: Bool { !invertMouse && !invertTrackpad }
}

public enum ScrollPolicy {

    public static func shouldInvertVertical(source: ScrollSource,
                                            settings: ScrollSettings) -> Bool {
        switch source {
        case .mouse:    return settings.invertMouse
        case .trackpad: return settings.invertTrackpad
        }
    }

    public static func shouldInvertHorizontal(source: ScrollSource,
                                              settings: ScrollSettings) -> Bool {
        settings.invertHorizontal && shouldInvertVertical(source: source, settings: settings)
    }

    /// Convenience for the tap: what to do with one event, in one call.
    public struct Decision: Equatable, Sendable {
        public let invertVertical: Bool
        public let invertHorizontal: Bool

        public var isIdentity: Bool { !invertVertical && !invertHorizontal }
    }

    public static func decide(isContinuous: Bool, settings: ScrollSettings) -> Decision {
        let source = ScrollSource.classify(isContinuous: isContinuous)
        return Decision(
            invertVertical: shouldInvertVertical(source: source, settings: settings),
            invertHorizontal: shouldInvertHorizontal(source: source, settings: settings))
    }
}
