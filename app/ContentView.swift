import SwiftUI

struct ContentView: View {
    @ObservedObject var server: Server
    @State private var dropping = false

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
        }
        .padding(EdgeInsets(top: 12, leading: 24, bottom: 16, trailing: 24))
        .frame(width: 380)
        .fixedSize()
    }

    private var folderRow: some View {
        HStack(spacing: 10) {
            Image(systemName: "folder.fill").foregroundColor(.accentColor).font(.title2)
            VStack(alignment: .leading, spacing: 1) {
                Text(server.folder?.lastPathComponent ?? "Папка не выбрана").lineLimit(1)
                Text(server.folder.map { ($0.path as NSString).abbreviatingWithTildeInPath }
                     ?? "Выбери или перетащи сюда")
                    .font(.caption).foregroundColor(.secondary).lineLimit(1).truncationMode(.middle)
            }
            Spacer(minLength: 8)
            Button("Выбрать…", action: chooseFolder)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.primary.opacity(dropping ? 0.14 : 0.06)))
        .onDrop(of: [.fileURL], isTargeted: $dropping) { items in
            guard let item = items.first else { return false }
            _ = item.loadObject(ofClass: URL.self) { url, _ in
                guard let url, (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true else { return }
                Task { @MainActor in server.choose(url) }
            }
            return true
        }
    }

    @ViewBuilder private var footer: some View {
        if let error = server.error {
            Text(error).foregroundColor(.red).textSelection(.enabled)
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

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.prompt = "Выбрать"
        panel.message = "Какую папку показывать на телевизоре?"
        panel.directoryURL = server.folder
        if panel.runModal() == .OK, let url = panel.url { server.choose(url) }
    }
}
