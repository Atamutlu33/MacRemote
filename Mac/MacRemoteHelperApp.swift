import SwiftUI
import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    let server = RemoteServer()

    func applicationDidFinishLaunching(_ notification: Notification) {
        server.start()
        if !server.system.isAccessibilityGranted {
            // Ask once on first launch; the menu keeps a button for later.
            let system = server.system
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                system.requestAccessibility()
            }
        }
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
