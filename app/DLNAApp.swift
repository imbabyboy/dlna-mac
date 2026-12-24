import AppKit
import Combine
import SwiftUI

/// Программа живёт в двух видах. Закреплена: значок в строке меню и панель под ним, в Dock её нет (LSUIElement).
/// Откреплена: обычное окно, которое можно двигать, и иконка в Dock. Значок в строке меню есть всегда.
@main
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let server = Server()
    private let pin = Pin()
    private let updater = Updater()
    private let popover = NSPopover()
    private lazy var window = makeWindow()
    private var item: NSStatusItem?
    private var statusIcon: StatusIcon?
    private var stateObserver: AnyCancellable?

    static func main() {
        let delegate = AppDelegate()
        NSApplication.shared.delegate = delegate
        withExtendedLifetime(delegate) { NSApp.run() }
    }

    func applicationWillFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = MainMenu.make()
        if !pin.isPinned { NSApp.setActivationPolicy(.regular) }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.target = self
        item.button?.action = #selector(statusItemClicked)
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        self.item = item

        popover.behavior = .transient
        popover.contentViewController = NSHostingController(rootView: content)

        let statusIcon = StatusIcon(button: item.button)
        self.statusIcon = statusIcon
        stateObserver = server.$isOnAir.sink { statusIcon.isOn = $0 }

        updater.start()
        // Обновились посреди трансляции — продолжаем её.
        if UserDefaults.standard.bool(forKey: "resumeAfterUpdate") {
            UserDefaults.standard.removeObject(forKey: "resumeAfterUpdate")
            server.start()
        }

        // Сразу показываем панель, иначе после запуска непонятно, где программа.
        // Чуть позже: до этого у значка ещё нет места в строке меню.
        DispatchQueue.main.asyncAfter(deadline: .now() + (pin.isPinned ? 0.4 : 0)) { self.show() }
    }

    /// Нажали на иконку в Dock или открыли программу ещё раз из «Программ».
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        show()
        return false
    }

    func applicationWillTerminate(_ notification: Notification) { server.stopAndWait() }

    // MARK: - Показать и спрятать

    private var content: ContentView {
        ContentView(server: server, pin: pin, updater: updater,
                    togglePin: { [weak self] in self?.togglePin() },
                    chooseFolder: { [weak self] in self?.chooseFolder() },
                    update: { [weak self] in self?.update() })
    }

    /// Левая и правая кнопка мыши работают одинаково.
    @objc private func statusItemClicked() {
        if popover.isShown {
            popover.performClose(nil)
        } else if !pin.isPinned, window.isKeyWindow {
            window.orderOut(nil)
        } else {
            show()
        }
    }

    private func show() {
        if pin.isPinned { showPopover() } else { showWindow() }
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

    private func showWindow() {
        if !window.isVisible, !window.isMiniaturized { placeWindow() }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil) // свёрнутое окно тоже разворачивает
    }

    private func togglePin() {
        pin.isPinned.toggle()
        if pin.isPinned { window.orderOut(nil) } else { popover.close() }
        NSApp.setActivationPolicy(pin.isPinned ? .accessory : .regular)
        // На следующем шаге: в этот момент macOS ещё переключает программу и сразу закрыла бы панель.
        DispatchQueue.main.async { self.show() }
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
        show()
    }

    private func update() {
        updater.install { [server] in
            if server.isOn { UserDefaults.standard.set(true, forKey: "resumeAfterUpdate") }
        }
    }

    // MARK: - Окно

    private func makeWindow() -> NSWindow {
        let window = NSWindow(contentRect: .zero, styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
                              backing: .buffered, defer: true)
        window.title = "DLNA"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.collectionBehavior = .moveToActiveSpace

        let host = FullHeightHostingView(rootView: content)
        let background = NSVisualEffectView() // тот же полупрозрачный фон, что у панели
        background.material = .popover
        host.translatesAutoresizingMaskIntoConstraints = false
        background.addSubview(host)
        NSLayoutConstraint.activate([
            host.topAnchor.constraint(equalTo: background.topAnchor),
            host.bottomAnchor.constraint(equalTo: background.bottomAnchor),
            host.leadingAnchor.constraint(equalTo: background.leadingAnchor),
            host.trailingAnchor.constraint(equalTo: background.trailingAnchor),
        ])
        window.contentView = background
        window.delegate = self
        return window
    }

    /// Туда, где окно стояло в прошлый раз. Не стояло нигде или того экрана больше нет — в центр.
    private func placeWindow() {
        window.layoutIfNeeded()
        let size = window.frame.size
        if let saved = UserDefaults.standard.string(forKey: "windowTopLeft") {
            let topLeft = NSPointFromString(saved)
            let titleBar = NSRect(x: topLeft.x, y: topLeft.y - 28, width: size.width, height: 28)
            if NSScreen.screens.contains(where: { $0.visibleFrame.intersection(titleBar).width >= 80 }) {
                window.setFrameTopLeftPoint(topLeft)
                return
            }
        }
        guard let screen = (item?.button?.window?.screen ?? NSScreen.main)?.visibleFrame else { return }
        window.setFrameOrigin(NSPoint(x: screen.midX - size.width / 2, y: screen.midY - size.height / 2))
    }

    func windowDidMove(_ notification: Notification) {
        guard window.isVisible else { return }
        let topLeft = NSPoint(x: window.frame.minX, y: window.frame.maxY)
        UserDefaults.standard.set(NSStringFromPoint(topLeft), forKey: "windowTopLeft")
    }
}

/// Содержимое заходит под прозрачный заголовок, поэтому места под него не нужно.
private final class FullHeightHostingView<Content: View>: NSHostingView<Content> {
    override var safeAreaInsets: NSEdgeInsets { NSEdgeInsets() }
}

/// Закреплена ли программа в строке меню. Помнится между запусками.
@MainActor
final class Pin: ObservableObject {
    @Published var isPinned = UserDefaults.standard.object(forKey: "pinned") as? Bool ?? true {
        didSet { UserDefaults.standard.set(isPinned, forKey: "pinned") }
    }
}

/// Меню вверху экрана, когда открыто окно. Из панели его не видно, но сочетания клавиш работают и там.
@MainActor
private enum MainMenu {
    static func make() -> NSMenu {
        let app = NSMenu()
        app.addItem(withTitle: "О программе DLNA", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        app.addItem(.separator())
        app.addItem(withTitle: "Скрыть DLNA", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        app.addItem(.separator())
        app.addItem(withTitle: "Завершить DLNA", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")

        let edit = NSMenu(title: "Правка")
        edit.addItem(withTitle: "Вырезать", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Скопировать", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Вставить", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Выбрать все", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")

        let window = NSMenu(title: "Окно")
        window.addItem(withTitle: "Свернуть", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        window.addItem(withTitle: "Закрыть", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")

        let main = NSMenu()
        for menu in [app, edit, window] {
            let item = NSMenuItem()
            item.submenu = menu
            main.addItem(item)
        }
        return main
    }
}
