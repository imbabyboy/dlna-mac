import SwiftUI

struct ContentView: View {
    @ObservedObject var server: Server
    let chooseFolder: () -> Void

    var body: some View {
        VStack(spacing: 18) {
            VStack(spacing: 6) {
                Image(systemName: "tv")
                    .font(.system(size: 44, weight: .light))
                    .foregroundColor(server.state == .running ? .green : .secondary)
                HStack(spacing: 7) {
                    Circle().fill(statusColor).frame(width: 9, height: 9)
                    Text(statusText).font(.title3.weight(.semibold))
                }
            }

            folderRow

            Button(action: toggle) {
                Text(isOn ? "Остановить" : "Запустить").frame(maxWidth: .infinity)
            }
            .controlSize(.large)
            .buttonStyle(.borderedProminent)
            .tint(isOn ? .red : .accentColor)
            .keyboardShortcut(.defaultAction)
            .disabled(server.folder == nil || server.state == .stopping)

            footer
                .font(.callout)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: 54, alignment: .top)

            Divider()
            Button("Выйти") { NSApp.terminate(nil) }
                .buttonStyle(.plain)
                .foregroundColor(.secondary)
                .keyboardShortcut("q")
        }
        .padding(EdgeInsets(top: 20, leading: 24, bottom: 16, trailing: 24))
        .frame(width: 380)
        .fixedSize()
    }

    private var folderRow: some View {
        HStack(spacing: 10) {
            Image(systemName: "folder.fill").foregroundColor(.accentColor).font(.title2)
            VStack(alignment: .leading, spacing: 1) {
                Text(server.folder?.lastPathComponent ?? "Папка не выбрана").lineLimit(1)
                Text(server.folder.map { ($0.path as NSString).abbreviatingWithTildeInPath }
                     ?? "Выбери папку с фильмами")
                    .font(.caption).foregroundColor(.secondary).lineLimit(1).truncationMode(.middle)
            }
            Spacer(minLength: 8)
            Button("Выбрать…", action: chooseFolder)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.primary.opacity(0.06)))
    }

    @ViewBuilder private var footer: some View {
        if let error = server.error {
            Text(error).foregroundColor(.red).textSelection(.enabled)
        } else if server.networkBlocked {
            VStack(spacing: 6) {
                Text("Разреши DLNA доступ к локальной сети, иначе телевизор не увидит этот Mac.").foregroundColor(.orange)
                Button("Открыть настройки") {
                    NSWorkspace.shared.open(URL(string:
                        "x-apple.systempreferences:com.apple.preference.security?Privacy_LocalNetwork")!)
                }
            }
        } else if server.state == .running {
            VStack(spacing: 4) {
                Text("На телевизоре открой источник «\(server.name)»")
                if let counts = server.counts { Text(counts).foregroundColor(.secondary) }
            }
        } else {
            Text("Телевизор и Mac должны быть в одной сети.").foregroundColor(.secondary)
        }
    }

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

    private func toggle() { isOn ? server.stop() : server.start() }
}
