import AppKit
import SwiftUI

/// Значок в строке меню: серый телевизор, а когда трансляция включена, внутри зелёный «плей».
/// Цвета те же, что у панели: её тёмный фон и её зелёный.
@MainActor
final class StatusIcon {
    private static let panelGray = NSColor(srgbRed: 0x29 / 255, green: 0x2C / 255, blue: 0x2F / 255, alpha: 1)
    private static let panelGreen = NSColor(srgbRed: 0x6F / 255, green: 0xC8 / 255, blue: 0x56 / 255, alpha: 1)

    private weak var button: NSStatusBarButton?
    private var timer: Timer?
    /// 0 — «плея» нет, 1 — виден целиком.
    private var play = 0.0

    var isOn = false {
        didSet {
            if isOn != oldValue { animate() }
            describe()
        }
    }

    init(button: NSStatusBarButton?) {
        self.button = button
        button?.image = Self.image(play: play)
        describe()
    }

    private func describe() {
        button?.toolTip = isOn ? "DLNA: трансляция включена" : "DLNA: трансляция выключена"
        button?.setAccessibilityLabel(isOn ? "DLNA включена" : "DLNA выключена")
    }

    private func animate() {
        timer?.invalidate()
        let (from, to, start) = (play, isOn ? 1.0 : 0.0, Date())
        let duration = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0.01 : 0.5
        let timer = Timer(timeInterval: 1 / 60, repeats: true) { [weak self] timer in
            MainActor.assumeIsolated {
                guard let self else { return timer.invalidate() }
                let t = min(1, Date().timeIntervalSince(start) / duration)
                self.play = from + (to - from) * t * t * (3 - 2 * t)
                self.button?.image = Self.image(play: self.play)
                if t == 1 { timer.invalidate() }
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    static func image(play: Double) -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { _ in
            // На тёмной строке меню тёмный телевизор не виден, там он светлее.
            let isDarkBar = NSAppearance.currentDrawing().bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            (isDarkBar ? NSColor.systemGray : panelGray).setFill()
            NSBezierPath(roundedRect: NSRect(x: 0.5, y: 2, width: 17, height: 11.5), xRadius: 2.5, yRadius: 2.5).fill()
            NSBezierPath(roundedRect: NSRect(x: 5, y: 14.5, width: 8, height: 1.5), xRadius: 0.75, yRadius: 0.75).fill()
            guard play > 0, let context = NSGraphicsContext.current?.cgContext else { return true }
            let scale = 0.5 + 0.5 * play
            context.translateBy(x: 9, y: 7.75)
            context.scaleBy(x: scale, y: scale)
            context.addPath(PlayShape().path(in: CGRect(x: -3.25, y: -4.25, width: 7.5, height: 8.5)).cgPath)
            context.setFillColor(panelGreen.withAlphaComponent(play).cgColor)
            context.fillPath()
            return true
        }
        image.isTemplate = false // иначе macOS перекрасит всё в один цвет
        return image
    }
}

/// Треугольник «плей» со скруглёнными углами: один и тот же в строке меню и в панели.
struct PlayShape: Shape {
    func path(in rect: CGRect) -> Path {
        let corners = [CGPoint(x: rect.minX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.midY), CGPoint(x: rect.minX, y: rect.maxY)]
        let radius = rect.height * 0.09
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.midY))
        for index in 0..<3 {
            path.addArc(tangent1End: corners[index], tangent2End: corners[(index + 1) % 3], radius: radius)
        }
        path.closeSubpath()
        return path
    }
}
