import SwiftUI
import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    let server = RemoteServer()
    private var window: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        server.start()
        // Clear any modifier an older build may have left "held" (it turned clicks into right clicks).
        server.input.releaseAllModifiers()

        // Show the window when started by the install script, on first run (nothing paired yet)
        // or when a permission is missing, so setup works even if the menu bar icon is hidden
        // behind the notch. Launching at login with everything set up stays silent.
        let askedToShow = CommandLine.arguments.contains("--show-window")
        if askedToShow || server.devices.isEmpty || !server.system.isAccessibilityGranted {
            showWindow()
        }

        if !server.system.isAccessibilityGranted {
            let system = server.system
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                system.requestAccessibility()
            }
        }
    }

    /// Opening the app again (Spotlight, Launchpad, Finder) shows the window.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showWindow()
        return true
    }

    func showWindow() {
        if window == nil {
            // Fixed-size window: letting the SwiftUI content drive the window size through
            // Auto Layout can throw an "Update Constraints in Window" exception on launch.
            let content = MenuView(server: server)
                .frame(maxHeight: .infinity, alignment: .top)
            let view = NSHostingView(rootView: content)
            view.sizingOptions = []
            let size = NSSize(width: 320, height: max(view.fittingSize.height, 680))
            let window = NSWindow(
                contentRect: NSRect(origin: .zero, size: size),
                styleMask: [.titled, .closable, .miniaturizable],
                backing: .buffered,
                defer: false
            )
            window.title = "MacRemote"
            window.contentView = view
            window.isReleasedWhenClosed = false
            window.center()
            self.window = window
        }
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }
}

@main
struct MacRemoteHelperApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        MenuBarExtra {
            MenuView(server: delegate.server)
        } label: {
            Image(systemName: "dot.radiowaves.left.and.right")
        }
        .menuBarExtraStyle(.window)
    }
}
