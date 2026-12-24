import AppKit
import SwiftUI

@main
struct DLNAApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    // Окно создаёт AppDelegate: WindowGroup на macOS 12 не умеет размер «по содержимому» и плодит копии окна.
    var body: some Scene {
        Settings { EmptyView() }
            .commands { CommandGroup(replacing: .appSettings) {} }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let server = Server()
    private var window: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let window = NSWindow(contentViewController: NSHostingController(rootView: ContentView(server: server)))
        window.title = "DLNA"
        window.styleMask = [.titled, .closable, .miniaturizable, .fullSizeContentView]
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isReleasedWhenClosed = false
        window.center()
        self.window = window
        show()
    }

    // Окно можно закрыть, сервер продолжит работать; клик по иконке в Dock вернёт окно.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        show()
        return false
    }

    func applicationWillTerminate(_ notification: Notification) { server.stopAndWait() }

    private func show() {
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}
