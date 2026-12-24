import SwiftUI

struct ContentView: View {
    @ObservedObject var server: Server
    @ObservedObject var pin: Pin
    let togglePin: () -> Void
    let chooseFolder: () -> Void

    var body: some View {
        VStack(spacing: 18) {
            VStack(spacing: 6) {
                TVIcon(isOn: server.isOnAir, action: toggle)
                    .disabled(!canToggle)
                HStack(spacing: 7) {
                    Circle().fill(statusColor).frame(width: 9, height: 9)
                    Text(statusText).font(.title3.weight(.semibold))
                }
            }

            folderRow

            Button(action: toggle) {
                Text(server.folder == nil ? "Выбрать папку" : isOn ? "Остановить" : "Запустить").frame(maxWidth: .infinity)
            }
            .controlSize(.large)
            .buttonStyle(.borderedProminent)
            .tint(isOn ? .red : .accentColor)
            .keyboardShortcut(.defaultAction)
            .hoverBrighten()
            .disabled(!canToggle)

            footer
                .font(.callout)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: 54, alignment: .top)

            // Отступ над «Завершить» такой же, как под ней до края панели.
            VStack(spacing: 8) {
                Divider()
                Button("Завершить") { NSApp.terminate(nil) }
                    .buttonStyle(RowButtonStyle())
                    .keyboardShortcut("q")
            }
        }
        .padding(EdgeInsets(top: 20, leading: 24, bottom: 8, trailing: 24))
        .frame(width: 380)
        .overlay(PinButton(isPinned: pin.isPinned, action: togglePin).padding(8), alignment: .topTrailing)
        .fixedSize()
    }

    private var folderRow: some View {
        HStack(spacing: 10) {
            Image(systemName: "folder.fill").foregroundColor(.accentColor).font(.title2)
            VStack(alignment: .leading, spacing: 1) {
                Text(server.folder?.lastPathComponent ?? "Выберите папку").lineLimit(1)
                if let folder = server.folder {
                    Text((folder.path as NSString).abbreviatingWithTildeInPath)
                        .font(.caption).foregroundColor(.secondary).lineLimit(1).truncationMode(.middle)
                }
            }
            .frame(minHeight: 30)
            Spacer(minLength: 8)
            Button("Выбрать…", action: chooseFolder).buttonStyle(ChipButtonStyle())
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.primary.opacity(0.06)))
    }

    @ViewBuilder private var footer: some View {
        if let error = server.error {
            Text(error).foregroundColor(.red).textSelection(.enabled)
        } else if server.networkBlocked {
            VStack(spacing: 3) {
                Text("Разрешите DLNA доступ к локальной сети, иначе телевизор не увидит этот Mac.").foregroundColor(.orange)
                Button("Открыть настройки") {
                    NSWorkspace.shared.open(URL(string:
                        "x-apple.systempreferences:com.apple.preference.security?Privacy_LocalNetwork")!)
                }
                .buttonStyle(ChipButtonStyle())
            }
        } else if server.state == .running {
            VStack(spacing: 1) {
                Text("На телевизоре откройте источник «\(server.name)»")
                if let counts = server.counts {
                    Button(counts) { if let folder = server.folder { NSWorkspace.shared.open(folder) } }
                        .buttonStyle(RowButtonStyle(fullWidth: false))
                        .help("Открыть папку")
                }
            }
        } else {
            Text("Телевизор и Mac должны быть в одной сети.").foregroundColor(.secondary)
        }
    }

    private var canToggle: Bool { server.state != .stopping }
    private var isOn: Bool { server.state != .stopped }

    private var statusText: String {
        switch server.state {
        case .stopped: return "Выключен"
        case .starting: return "Запускается…"
        case .running: return "Работает"
        case .stopping: return "Останавливается…"
        }
    }

    private var statusColor: Color {
        switch server.state {
        case .stopped: return .gray
        case .starting, .stopping: return .orange
        case .running: return .green
        }
    }

    private func toggle() {
        if server.folder == nil { chooseFolder() } else if isOn { server.stop() } else { server.start() }
    }
}

/// Булавка, как в плеере Babushkin Jam: нажата и жёлтая — программа закреплена в строке меню, отжата — отдельное окно.
private struct PinButton: View {
    let isPinned: Bool
    let action: () -> Void
    @Environment(\.colorScheme) private var colorScheme
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            PinShape()
                .stroke(color, style: StrokeStyle(lineWidth: 1.4, lineCap: .round, lineJoin: .round))
                .frame(width: 15, height: 15)
                .frame(width: 26, height: 26)
                .background(RoundedRectangle(cornerRadius: 8)
                    .fill(Color.primary.opacity(isPinned ? (hovering ? 0.18 : 0.1) : hovering ? 0.1 : 0))
                    .animation(.easeOut(duration: 0.12), value: hovering))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(isPinned ? "Открепить от строки меню" : "Закрепить в строке меню")
        .accessibilityLabel("Закрепить в строке меню")
        .accessibilityValue(isPinned ? "включено" : "выключено")
    }

    private var color: Color {
        guard isPinned else { return .secondary }
        // На светлом фоне чистый жёлтый не виден.
        return colorScheme == .dark ? Color(.sRGB, red: 1, green: 0.86, blue: 0.3) : Color(.sRGB, red: 0.8, green: 0.58, blue: 0)
    }
}

/// Контур булавки в сетке 24×24.
private struct PinShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: 12, y: 17))
        path.addLine(to: CGPoint(x: 12, y: 22))
        path.addLines([(9, 3), (15, 3), (14, 10), (17, 13), (17, 15), (7, 15), (7, 13), (10, 10)].map { CGPoint(x: $0.0, y: $0.1) })
        path.closeSubpath()
        return path.applying(CGAffineTransform(translationX: rect.minX, y: rect.minY).scaledBy(x: rect.width / 24, y: rect.height / 24))
    }
}

/// Цветная системная кнопка чуть светлеет под курсором.
private struct HoverBrighten: ViewModifier {
    @Environment(\.isEnabled) private var isEnabled
    @State private var hovering = false

    func body(content: Content) -> some View {
        content
            .brightness(hovering && isEnabled ? 0.12 : 0)
            .animation(.easeOut(duration: 0.12), value: hovering)
            .onHover { hovering = $0 }
    }
}

private extension View {
    func hoverBrighten() -> some View { modifier(HoverBrighten()) }
}

/// Небольшая серая кнопка. Своя, а не системная: та полупрозрачная и от осветления темнеет.
private struct ChipButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { Chip(configuration: configuration) }

    private struct Chip: View {
        let configuration: Configuration
        @State private var hovering = false

        var body: some View {
            configuration.label
                .padding(.horizontal, 9)
                .padding(.vertical, 3)
                .background(RoundedRectangle(cornerRadius: 6)
                    .fill(Color.primary.opacity(configuration.isPressed ? 0.42 : hovering ? 0.32 : 0.2))
                    .animation(.easeOut(duration: 0.12), value: hovering))
                .contentShape(Rectangle())
                .onHover { hovering = $0 }
        }
    }
}

/// Строка с подсветкой под курсором, как пункт меню: во всю ширину или по тексту.
/// Анимируется только фон: текст при плавной смене цвета на полупрозрачной панели мерцает.
private struct RowButtonStyle: ButtonStyle {
    var fullWidth = true

    func makeBody(configuration: Configuration) -> some View { Row(configuration: configuration, fullWidth: fullWidth) }

    private struct Row: View {
        let configuration: Configuration
        let fullWidth: Bool
        @State private var hovering = false

        var body: some View {
            configuration.label
                .foregroundColor(.secondary)
                .frame(maxWidth: fullWidth ? .infinity : nil)
                .padding(.vertical, fullWidth ? 6 : 3)
                .padding(.horizontal, fullWidth ? 0 : 8)
                .background(RoundedRectangle(cornerRadius: 6)
                    .fill(Color.primary.opacity(configuration.isPressed ? 0.18 : hovering ? 0.1 : 0))
                    .animation(.easeOut(duration: 0.12), value: hovering))
                .contentShape(Rectangle())
                .onHover { hovering = $0 }
        }
    }
}
