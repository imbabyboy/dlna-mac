import SwiftUI

/// Телевизор: один чертёж на всю программу. Панель и строка меню рисуют его отсюда, иконка программы (icon.svg) —
/// по тем же числам и цветам. Меняете здесь — поменяйте и там.
/// Сетка 54×42: при ширине 18 в строке меню все линии ровно в один пиксель.
enum TVShape {
    static let size = CGSize(width: 54, height: 42)

    static let frame = Path(roundedRect: CGRect(x: 1.5, y: 1.5, width: 51, height: 33), cornerRadius: 4.5)
        .strokedPath(StrokeStyle(lineWidth: 3))
    static let screen = Path(roundedRect: CGRect(x: 3, y: 3, width: 48, height: 30), cornerRadius: 3)
    static let stand = Path(roundedRect: CGRect(x: 15, y: 39, width: 24, height: 3), cornerRadius: 1.5)

    /// Скруглённый треугольник. Он чуть ниже и правее середины экрана: снизу подставка, а «вес» треугольника слева,
    /// поэтому точно по центру он казался бы сдвинутым вверх и влево.
    static let play: Path = {
        let corners = [CGPoint(x: 21, y: 10.5), CGPoint(x: 36, y: 19), CGPoint(x: 21, y: 27.5)]
        var path = Path()
        path.move(to: CGPoint(x: 21, y: 19))
        for index in 0..<3 {
            path.addArc(tangent1End: corners[index], tangent2End: corners[(index + 1) % 3], radius: 1.5)
        }
        path.closeSubpath()
        return path
    }()

    /// Серый у выключенного (on = 0), зелёный у включённого (on = 1).
    static func line(_ on: Double) -> Color { mix((0x98, 0x98, 0x9D), (0x30, 0xD1, 0x58), on) }
    /// Экран — та же краска, разведённая тёмно-серым. Непрозрачный, поэтому одинаковый на любом фоне.
    static func fill(_ on: Double) -> Color { mix((0x45, 0x47, 0x4A), (0x2B, 0x55, 0x39), on) }

    private static func mix(_ a: (Double, Double, Double), _ b: (Double, Double, Double), _ t: Double) -> Color {
        rgb(a.0 + (b.0 - a.0) * t, a.1 + (b.1 - a.1) * t, a.2 + (b.2 - a.2) * t)
    }

    private static func rgb(_ red: Double, _ green: Double, _ blue: Double) -> Color {
        Color(.sRGB, red: red / 255, green: green / 255, blue: blue / 255, opacity: 1)
    }

    /// Что и чем закрашивать, снизу вверх. `on` от 0 до 1: цвет перетекает, «плей» проявляется и вырастает.
    static func layers(on: Double) -> [(path: Path, color: Color)] {
        [(screen, fill(on)), (frame, line(on)), (stand, line(on)), (play.applying(growth(on)), line(1).opacity(on))]
    }

    /// Для строки меню: телевизор одного цвета, меняется только «плей». На тёмной строке светло-серый,
    /// на светлой тёмно-серый, иначе его не видно; зелёный подобран под каждый.
    static func menuBarLayers(on: Double, isDarkBar: Bool) -> [(path: Path, color: Color)] {
        let gray = isDarkBar ? rgb(0xC8, 0xC9, 0xCC) : rgb(0x28, 0x29, 0x29)
        let green = isDarkBar ? rgb(0x14, 0x8A, 0x35) : line(1)
        return [(screen, gray), (frame, gray), (stand, gray), (play.applying(growth(on)), green.opacity(on))]
    }

    private static func growth(_ on: Double) -> CGAffineTransform {
        let scale = 0.4 + 0.6 * on
        return CGAffineTransform(translationX: 27, y: 19).scaledBy(x: scale, y: scale).translatedBy(x: -27, y: -19)
    }
}
