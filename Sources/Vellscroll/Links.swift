import Foundation

/// Outward links in one place, routed through the site so destinations can
/// change without shipping a new build.
enum Links {
    static let site   = URL(string: "https://scroll.vellforge.com")!
    static let donate = URL(string: "https://scroll.vellforge.com/donate")!
    static let source = URL(string: "https://github.com/AKowel/vellscroll")!
}
