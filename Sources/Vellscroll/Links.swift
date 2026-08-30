import Foundation

/// Outward links in one place, routed through vellscroll.com so the
/// destinations can change without shipping a new build.
enum Links {
    static let site   = URL(string: "https://vellscroll.com")!
    static let donate = URL(string: "https://vellscroll.com/donate")!
    static let source = URL(string: "https://github.com/AKowel/vellscroll")!
}
