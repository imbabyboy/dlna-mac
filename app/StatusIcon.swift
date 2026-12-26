import AppKit
import SwiftUI

/// Значок в строке меню: тот же телевизор, что в панели, втрое меньше и серый. Включение и выключение — плавные.
@MainActor
final class StatusIcon {
    private weak var button: NSStatusBarButton?
    private var timer: Timer?
    /// 0 — выключен, 1 — включён, между ними — момент анимации.
    private var on = 0.0

    var isOn = false {
        didSet {
            if isOn != oldValue { animate() }
            describe()
        }
    }

    init(button: NSStatusBarButton?) {
        self.button = button
        button?.image = Self.image(on: on)
        describe()
    }

    private func describe() {
        button?.toolTip = isOn ? "lanCast: трансляция включена" : "lanCast: трансляция выключена"
        button?.setAccessibilityLabel(isOn ? "lanCast: трансляция включена" : "lanCast: трансляция выключена")
    }

    private func animate() {
        timer?.invalidate()
        let (from, to, start) = (on, isOn ? 1.0 : 0.0, Date())
        let duration = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0.01 : 0.5
        let timer = Timer(timeInterval: 1 / 60, repeats: true) { [weak self] timer in
            MainActor.assumeIsolated {
                guard let self else { return timer.invalidate() }
                let t = min(1, Date().timeIntervalSince(start) / duration)
                self.on = from + (to - from) * t * t * (3 - 2 * t)
                self.button?.image = Self.image(on: self.on)
                if t == 1 { timer.invalidate() }
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    static func image(on: Double) -> NSImage {
        let scale = 1 / 3.0
        let image = NSImage(size: NSSize(width: TVShape.size.width * scale, height: TVShape.size.height * scale), flipped: true) { _ in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            let isDarkBar = NSAppearance.currentDrawing().bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            context.scaleBy(x: scale, y: scale)
            for layer in TVShape.menuBarLayers(on: on, isDarkBar: isDarkBar) {
                context.addPath(layer.path.cgPath)
                context.setFillColor(NSColor(layer.color).cgColor)
                context.fillPath()
            }
            return true
        }
        image.isTemplate = false // иначе macOS перекрасит всё в один цвет
        return image
    }
}
