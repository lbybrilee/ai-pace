import AppKit

@main
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        withExtendedLifetime(delegate) {
            app.run()
        }
    }

    private var statusItemController: StatusItemController?
    private var optionsWindowController: OptionsWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        NSApp.mainMenu = Self.makeMainMenu()
        let store = UsageStore()
        let openSettings: @MainActor @Sendable () -> Void = { [weak self] in
            guard let self else {
                return
            }
            self.showOptionsWindow(with: store)
        }
        statusItemController = StatusItemController(store: store, openSettings: openSettings)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    /// The SwiftUI App lifecycle used to provide this menu; without it Cmd+C/V/X/A/Z/W/Q do nothing.
    static func makeMainMenu() -> NSMenu {
        func submenu(_ title: String, _ items: [(String, Selector, String, NSEvent.ModifierFlags)]) -> NSMenuItem {
            let menu = NSMenu(title: title)
            for (itemTitle, action, key, modifiers) in items {
                let item = NSMenuItem(title: itemTitle, action: action, keyEquivalent: key)
                item.keyEquivalentModifierMask = modifiers
                menu.addItem(item)
            }
            let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            item.submenu = menu
            return item
        }
        let mainMenu = NSMenu()
        mainMenu.addItem(submenu("AIPace", [
            ("Quit AIPace", #selector(NSApplication.terminate(_:)), "q", .command),
        ]))
        mainMenu.addItem(submenu("File", [
            ("Close", #selector(NSWindow.performClose(_:)), "w", .command),
        ]))
        mainMenu.addItem(submenu("Edit", [
            ("Undo", Selector(("undo:")), "z", .command),
            ("Redo", Selector(("redo:")), "z", [.command, .shift]),
            ("Cut", #selector(NSText.cut(_:)), "x", .command),
            ("Copy", #selector(NSText.copy(_:)), "c", .command),
            ("Paste", #selector(NSText.paste(_:)), "v", .command),
            ("Select All", #selector(NSText.selectAll(_:)), "a", .command),
        ]))
        return mainMenu
    }

    private func showOptionsWindow(with store: UsageStore) {
        if optionsWindowController == nil {
            optionsWindowController = OptionsWindowController(store: store)
        }
        optionsWindowController?.show()
    }
}
