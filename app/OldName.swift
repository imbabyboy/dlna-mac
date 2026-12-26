import AppKit

/// До версии 1.14 программа называлась DLNA. Кнопка «Обновить» в тех версиях кладёт новую программу на место старой,
/// под именем DLNA.app, поэтому при первом запуске она сама переименовывается и забирает папку настроек.
/// Идентификатор программы прежний: по нему старые версии узнают обновление, а macOS хранит выбранную папку.
enum OldName {
    /// true — программа переименована и сейчас откроется заново, эту копию нужно закрыть.
    static func migrate() -> Bool {
        let files = FileManager.default
        let support = files.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let settings = support.appendingPathComponent("lanCast")
        if !files.fileExists(atPath: settings.path) {
            try? files.moveItem(at: support.appendingPathComponent("DLNA"), to: settings)
        }

        let app = Bundle.main.bundleURL
        let renamed = app.deletingLastPathComponent().appendingPathComponent("lanCast.app")
        guard app.lastPathComponent == "DLNA.app", !files.fileExists(atPath: renamed.path),
              (try? files.moveItem(at: app, to: renamed)) != nil else { return false }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", "while kill -0 \"$1\" 2>/dev/null; do sleep 0.1; done; open \"$2\"",
                             "lancast-rename", String(getpid()), renamed.path]
        do { try process.run() } catch {
            // Открыть заново некому: возвращаем имя и работаем дальше, переименуется в следующий раз.
            try? files.moveItem(at: renamed, to: app)
            return false
        }
        return true
    }
}
