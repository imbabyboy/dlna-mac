import SwiftUI

/// Телевизор в панели: оживает под курсором, по клику включает и выключает трансляцию.
/// В покое это обычный символ «tv», у включённого внутри «плей», эталон — docs/tv-icon-*.png. Всё движение возвращается ровно в исходный вид.
struct TVIcon: View {
    let isOn: Bool
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovering = false
    // Счётчики проигрываний: целое число — покой, дробная часть — момент анимации.
    @State private var wiggles = 0.0
    @State private var jumps = 0.0
    @State private var sighs = 0.0

    var body: some View {
        Button(action: action) {
            TwoToneTV(green: isOn ? 1 : 0)
                .animation(.easeInOut(duration: 0.5), value: isOn)
                .modifier(IconMotion(wiggle: wiggles, jump: jumps, sigh: sighs))
                .scaleEffect(hovering && !reduceMotion ? 1.07 : 1)
                .animation(.spring(response: 0.35, dampingFraction: 0.5), value: hovering)
                .contentShape(Rectangle())
        }
        .buttonStyle(SquishButtonStyle())
        .background(Burst(time: jumps).allowsHitTesting(false))
        .accessibilityLabel(isOn ? "Остановить трансляцию" : "Запустить трансляцию")
        .onHover { inside in
            hovering = inside
            if inside { play($wiggles, .linear(duration: 0.75)) }
        }
        .onChange(of: isOn) { on in
            if on { play($jumps, .linear(duration: 0.9)) } else { play($sighs, .linear(duration: 0.6)) }
        }
    }

    private func play(_ counter: Binding<Double>, _ animation: Animation) {
        guard !reduceMotion else { return }
        withAnimation(animation) { counter.wrappedValue += 1 }
    }
}

/// Серый и зелёный символы друг над другом. Сумма почти не проседает по яркости, поэтому цвет перетекает без мигания.
/// «Плей» в центре экрана проявляется и вырастает вместе с зелёным.
private struct TwoToneTV: View, Animatable {
    var green: Double
    var animatableData: Double {
        get { green }
        set { green = newValue }
    }

    var body: some View {
        ZStack {
            symbol.foregroundColor(.secondary).opacity(1 - green * green)
            symbol.foregroundColor(.green).opacity(1 - (1 - green) * (1 - green))
            PlayShape().fill(Color.green)
                .frame(width: 15, height: 17)
                .scaleEffect(0.4 + 0.6 * green)
                .opacity(green)
                .offset(x: 1, y: -4)
        }
    }

    private var symbol: some View {
        Image(systemName: "tv").font(.system(size: 44, weight: .light))
    }
}

/// Покачивание под курсором, прыжок при включении, «выдох» при выключении.
private struct IconMotion: GeometryEffect {
    var wiggle: Double
    var jump: Double
    var sigh: Double

    var animatableData: AnimatablePair<Double, AnimatablePair<Double, Double>> {
        get { .init(wiggle, .init(jump, sigh)) }
        set { (wiggle, jump, sigh) = (newValue.first, newValue.second.first, newValue.second.second) }
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        let (w, j, s) = (wiggle.fraction, jump.fraction, sigh.fraction)
        // Затухающие колебания: в начале и в конце ровно ноль.
        let angle = 9 * .pi / 180 * sin(w * 4 * .pi) * pow(1 - w, 1.3)
        let stretch = -0.2 * sin(j * 5 * .pi) * pow(1 - j, 1.8) - 0.14 * sin(s * 3 * .pi) * pow(1 - s, 1.5)
        let lift = -9 * max(0, sin((j - 0.12) / 0.4 * .pi)) * (j > 0.12 && j < 0.52 ? 1 : 0)

        // Тянется и сжимается относительно подставки, качается вокруг неё же.
        let (x, y) = (size.width / 2, size.height)
        return ProjectionTransform(CGAffineTransform(translationX: x, y: y + lift)
            .rotated(by: angle)
            .scaledBy(x: 1 - stretch * 0.7, y: 1 + stretch)
            .translatedBy(x: -x, y: -y))
    }
}

/// Зелёная волна и искры в момент включения.
private struct Burst: View, Animatable {
    var time: Double
    var animatableData: Double {
        get { time }
        set { time = newValue }
    }

    var body: some View {
        // Начинается, когда телевизор уже подпрыгнул.
        let t = max(0, (time.fraction - 0.12) / 0.88)
        let out = 1 - pow(1 - t, 3)
        ZStack {
            Circle()
                .stroke(Color.green, lineWidth: 3 * (1 - t))
                .frame(width: 30 + 50 * out, height: 30 + 50 * out)
                .opacity(0.55 * (1 - t))
            ForEach(0..<10, id: \.self) { index in
                let angle = Double(index) / 10 * 2 * .pi + 0.3
                let radius = 24 + (index.isMultiple(of: 2) ? 30 : 21) * out
                Circle()
                    .fill(Color.green)
                    .frame(width: 5, height: 5)
                    .scaleEffect(1 - t)
                    .offset(x: cos(angle) * radius * 1.15, y: sin(angle) * radius * 0.85)
                    .opacity(1 - t * t)
            }
        }
        .opacity(t > 0 ? 1 : 0)
    }
}

/// Под нажатием иконка упруго сжимается.
private struct SquishButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.86 : 1)
            .animation(.spring(response: 0.28, dampingFraction: 0.45), value: configuration.isPressed)
    }
}

private extension Double {
    var fraction: Double { self - rounded(.down) }
}
