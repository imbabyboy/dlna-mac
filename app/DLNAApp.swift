import AppKit
import Combine
import SwiftUI

@main
struct DLNAApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    // Программа живёт в строке меню (LSUIElement в Info.plist): ни окна, ни иконки в Dock. Панель создаёт AppDelegate.
    var body: some Scene {
        Settings { EmptyView() }
            .commands { CommandGroup(replacing: .appSettings) {} }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let server = Server()
    private let popover = NSPopover()
    private var item: NSStatusItem?
    private var stateObserver: AnyCancellable?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.target = self
        item.button?.action = #selector(togglePopover)
        self.item = item

        popover.behavior = .transient
        popover.contentViewController = NSHostingController(
            rootView: ContentView(server: server, chooseFolder: { [weak self] in self?.chooseFolder() }))

        stateObserver = server.$state.sink { [weak self] state in
            let isOn = state == .running
            self?.item?.button?.image = StatusIcon.image(isOn: isOn)
            self?.item?.button?.toolTip = isOn ? "DLNA: трансляция включена" : "DLNA: трансляция выключена"
        }

        // Сразу показываем панель, иначе после запуска непонятно, где программа.
        // Чуть позже: до этого у значка ещё нет места в строке меню.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { self.showPopover() }
    }

    /// Программу открыли ещё раз из «Программ».
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        showPopover()
        return false
    }

    func applicationWillTerminate(_ notification: Notification) { server.stopAndWait() }

    @objc private func togglePopover() {
        if popover.isShown { popover.performClose(nil) } else { showPopover() }
    }

    private func showPopover() {
        guard let button = item?.button, !popover.isShown else { return }
        // Размер — до показа: иначе macOS центрирует панель по ширине 320, и стрелка уезжает влево.
        if let view = popover.contentViewController?.view {
            view.layoutSubtreeIfNeeded()
            popover.contentSize = view.fittingSize
        }
        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
    }

    private func chooseFolder() {
        popover.performClose(nil)
        NSApp.activate(ignoringOtherApps: true)
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.prompt = "Выбрать"
        panel.message = "Какую папку показывать на телевизоре?"
        panel.directoryURL = server.folder
        if panel.runModal() == .OK, let url = panel.url { server.choose(url) }
        showPopover()
    }
}

/// Значок в строке меню: серый кружок, а когда трансляция включена, в центре зелёная точка.
/// Цвета те же, что у панели: её тёмный фон и её зелёный.
enum StatusIcon {
    private static let panelGray = NSColor(srgbRed: 0x29 / 255, green: 0x2C / 255, blue: 0x2F / 255, alpha: 1)
    private static let panelGreen = NSColor(srgbRed: 0x6F / 255, green: 0xC8 / 255, blue: 0x56 / 255, alpha: 1)

    static func image(isOn: Bool) -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { rect in
            // На тёмной строке меню тёмный кружок не виден, там он светлее.
            let isDarkBar = NSAppearance.currentDrawing().bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            (isDarkBar ? NSColor.systemGray : panelGray).setFill()
            NSBezierPath(ovalIn: rect.insetBy(dx: 1.5, dy: 1.5)).fill()
            if isOn {
                panelGreen.setFill()
                NSBezierPath(ovalIn: rect.insetBy(dx: 5.5, dy: 5.5)).fill()
            }
            return true
        }
        image.isTemplate = false // иначе macOS перекрасит всё в один цвет
        image.accessibilityDescription = isOn ? "DLNA включена" : "DLNA выключена"
        return image
    }
}
