import AppKit

@MainActor
public final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    public var closeToTrayEnabled: () -> Bool = { true }
    private weak var mainWindow: NSWindow?

    public func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
    }

    public func registerMainWindow(_ window: NSWindow) {
        if mainWindow !== window {
            mainWindow = window
            window.delegate = self
        }
    }

    public func showMainWindow() {
        NSApp.activate(ignoringOtherApps: true)
        if let window = mainWindow ?? NSApp.windows.first(where: { $0.canBecomeMain && !($0 is NSPanel) }) {
            mainWindow = window
            window.delegate = self
            window.makeKeyAndOrderFront(nil)
            if window.isMiniaturized {
                window.deminiaturize(nil)
            }
        }
    }

    public func windowShouldClose(_ sender: NSWindow) -> Bool {
        if sender === mainWindow, closeToTrayEnabled() {
            sender.orderOut(nil)
            return false
        }
        return true
    }

    public func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        !closeToTrayEnabled()
    }

    public func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            showMainWindow()
        }
        return true
    }
}
