import Foundation
import VellscrollCore

@MainActor
final class SettingsStore {

    static let shared = SettingsStore()

    private let key = "vellscroll.settings"

    private(set) var settings: ScrollSettings {
        didSet { save(); onChange?(settings) }
    }

    /// Called whenever settings change, so the tap can be started or stopped
    /// rather than sitting in the event stream doing nothing.
    var onChange: ((ScrollSettings) -> Void)?

    private init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let stored = try? JSONDecoder().decode(ScrollSettings.self, from: data) {
            settings = stored
        } else {
            settings = .standard
        }
    }

    func update(_ transform: (inout ScrollSettings) -> Void) {
        var copy = settings
        transform(&copy)
        settings = copy
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(settings) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }
}
