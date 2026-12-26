import SwiftUI

/// Значок папки в панели: под курсором плавно приоткрывается. Закрытый выглядит как системный folder.fill.
struct FolderIcon: View {
    let isOpen: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        FolderPicture(open: isOpen ? 1 : 0)
            .animation(reduceMotion ? nil : .spring(response: 0.45, dampingFraction: 0.7), value: isOpen)
            .accessibilityHidden(true)
    }
}

private struct FolderPicture: View, Animatable {
    var open: Double
    var animatableData: Double {
        get { open }
        set { open = newValue }
    }

    var body: some View {
        ZStack {
            FolderBack().fill(TVShape.line(0)).opacity(1 - 0.4 * min(max(open, 0), 1))
                .mask(FolderGap(open: open).fill(style: FillStyle(eoFill: true)))
            FolderFront(open: open).fill(TVShape.line(0))
        }
        .frame(width: 19, height: 16)
        .frame(width: 22)
    }
}

/// Задняя стенка с язычком.
private struct FolderBack: Shape {
    func path(in rect: CGRect) -> Path {
        let (w, h) = (rect.width, rect.height)
        return .rounded([
            (CGPoint(x: 0, y: 0), 2), (CGPoint(x: 6.6, y: 0), 1.2), (CGPoint(x: 8.4, y: 1.8), 1),
            (CGPoint(x: w, y: 1.8), 2), (CGPoint(x: w, y: h), 2.2), (CGPoint(x: 0, y: h), 2.2),
        ])
    }
}

/// Всё, кроме передней стенки с запасом в 1 пункт: так между стенками остаётся щель.
private struct FolderGap: Shape {
    var open: Double
    var animatableData: Double {
        get { open }
        set { open = newValue }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path(rect.insetBy(dx: -8, dy: -8))
        path.addPath(FolderFront(open: open, margin: 1).path(in: rect))
        return path
    }
}

/// Передняя стенка: низ на месте, верх опускается и уходит вправо.
private struct FolderFront: Shape {
    var open: Double
    var margin = 0.0
    var animatableData: Double {
        get { open }
        set { open = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let (w, h) = (rect.width, rect.height)
        let (top, shift, corner) = (5.8 + 2 * open, 3.2 * open, 0.4 + 1.1 * min(max(open, 0), 1))
        return .rounded([
            (CGPoint(x: shift - margin, y: top - margin), corner), (CGPoint(x: w + shift + margin, y: top - margin), corner),
            (CGPoint(x: w + margin, y: h + margin), 2.2), (CGPoint(x: -margin, y: h + margin), 2.2),
        ])
    }
}

private extension Path {
    /// Многоугольник, у каждого угла своё скругление.
    static func rounded(_ corners: [(point: CGPoint, radius: CGFloat)]) -> Path {
        var path = Path()
        let (last, first) = (corners[corners.count - 1].point, corners[0].point)
        path.move(to: CGPoint(x: (last.x + first.x) / 2, y: (last.y + first.y) / 2))
        for (index, corner) in corners.enumerated() {
            path.addArc(tangent1End: corner.point, tangent2End: corners[(index + 1) % corners.count].point, radius: corner.radius)
        }
        path.closeSubpath()
        return path
    }
}
