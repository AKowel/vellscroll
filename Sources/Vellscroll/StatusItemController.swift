import AppKit
import ServiceManagement
import VellscrollCore

/// The whole interface: one menu bar item. There are four settings, so a
/// preferences window would be more chrome than content.
@MainActor
final class StatusItemController: NSObject, NSMenuDelegate {

    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private var onboarding: OnboardingWindowController?

    override init() {
        super.init()
        statusItem.button?.image = NSImage(systemSymbolName: "arrow.up.arrow.down",
                                           accessibilityDescription: "Vellscroll")
        statusItem.button?.image?.isTemplate = true

        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
        rebuild()
    }

    func menuWillOpen(_ menu: NSMenu) { rebuild() }

    private func rebuild() {
        guard let menu = statusItem.menu else { return }
        menu.removeAllItems()

        guard AccessibilityPermission.isTrusted else {
            let warning = NSMenuItem(title: "Accessibility access needed",
                                     action: nil, keyEquivalent: "")
            warning.isEnabled = false
            menu.addItem(warning)

            let grant = NSMenuItem(title: "Grant Access…",
                                   action: #selector(showOnboarding), keyEquivalent: "")
            grant.target = self
            menu.addItem(grant)
            menu.addItem(.separator())
            addQuit(to: menu)
            return
        }

        let settings = SettingsStore.shared.settings
        let systemNatural = SystemScroll.isNaturalOn

        // Lead with what each device actually does. "Invert mouse wheel" is a
        // description of the mechanism; people care about the outcome, and the
        // outcome depends on a system switch Vellscroll does not control.
        let trackpadNow = EffectiveDirection.resolve(source: .trackpad,
                                                     systemNatural: systemNatural,
                                                     settings: settings)
        let mouseNow = EffectiveDirection.resolve(source: .mouse,
                                                  systemNatural: systemNatural,
                                                  settings: settings)

        addReadout(to: menu, "Trackpad scrolls \(trackpadNow.title)")
        addReadout(to: menu, "Mouse scrolls \(mouseNow.title)")

        if !EffectiveDirection.isConventional(systemNatural: systemNatural, settings: settings) {
            let fix = NSMenuItem(title: "Use natural trackpad, classic mouse",
                                 action: #selector(applyConventional), keyEquivalent: "")
            fix.target = self
            menu.addItem(fix)
        }

        menu.addItem(.separator())

        let heading = NSMenuItem(title: "Invert scrolling for", action: nil, keyEquivalent: "")
        heading.isEnabled = false
        menu.addItem(heading)

        add(to: menu, title: "Mouse wheel",
            on: settings.invertMouse, action: #selector(toggleMouse))
        add(to: menu, title: "Trackpad",
            on: settings.invertTrackpad, action: #selector(toggleTrackpad))

        menu.addItem(.separator())
        add(to: menu, title: "Also invert horizontal",
            on: settings.invertHorizontal, action: #selector(toggleHorizontal))

        menu.addItem(.separator())

        // Say plainly whether the app is currently doing anything. A silently
        // inactive input utility is baffling.
        let state = NSMenuItem(
            title: settings.isNoOp ? "Not changing anything"
                                   : (ScrollTap.shared.isRunning ? "Active" : "Starting…"),
            action: nil, keyEquivalent: "")
        state.isEnabled = false
        menu.addItem(state)

        add(to: menu, title: "Launch at login",
            on: SMAppService.mainApp.status == .enabled,
            action: #selector(toggleLaunchAtLogin))

        let donate = NSMenuItem(title: "Vellscroll is free — support it",
                                action: #selector(openDonate), keyEquivalent: "")
        donate.target = self
        menu.addItem(donate)

        menu.addItem(.separator())
        addQuit(to: menu)
    }

    /// A non-clickable informational row.
    private func addReadout(to menu: NSMenu, _ title: String) {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        menu.addItem(item)
    }

    private func add(to menu: NSMenu, title: String, on: Bool, action: Selector) {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        item.state = on ? .on : .off
        menu.addItem(item)
    }

    private func addQuit(to menu: NSMenu) {
        menu.addItem(NSMenuItem(title: "Quit Vellscroll",
                                action: #selector(NSApplication.terminate(_:)),
                                keyEquivalent: "q"))
    }

    // MARK: Actions

    /// One click back to the arrangement most people want, whichever way the
    /// system switch happens to be set.
    @objc private func applyConventional() {
        let horizontal = SettingsStore.shared.settings.invertHorizontal
        let fixed = EffectiveDirection.conventionalSettings(
            systemNatural: SystemScroll.isNaturalOn, keepingHorizontal: horizontal)
        SettingsStore.shared.update { $0 = fixed }
    }

    @objc private func toggleMouse() {
        SettingsStore.shared.update { $0.invertMouse.toggle() }
    }

    @objc private func toggleTrackpad() {
        SettingsStore.shared.update { $0.invertTrackpad.toggle() }
    }

    @objc private func toggleHorizontal() {
        SettingsStore.shared.update { $0.invertHorizontal.toggle() }
    }

    @objc private func toggleLaunchAtLogin() {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            // Fails while running from a build folder, which is the normal
            // development case. Say so rather than silently doing nothing.
            let alert = NSAlert()
            alert.messageText = "Couldn't change launch at login"
            alert.informativeText = error.localizedDescription
                + "\n\nMove Vellscroll to your Applications folder and try again."
            NSApp.activate(ignoringOtherApps: true)
            alert.runModal()
        }
    }

    @objc private func openDonate() {
        NSWorkspace.shared.open(Links.donate)
    }

    @objc func showOnboarding() {
        if onboarding == nil {
            onboarding = OnboardingWindowController { [weak self] in
                self?.onboarding?.close()
                self?.onboarding = nil
                self?.rebuild()
            }
        }
        onboarding?.showWindow(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}
