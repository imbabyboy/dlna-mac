import AppKit
import CryptoKit

/// Обновление из релизов GitHub, как в Babushkin Jam. Само ничего не ставит, чтобы не прервать фильм: показывает кнопку,
/// а по клику скачивает новую версию, сверяет контрольную сумму, подменяет программу и запускает её снова.
@MainActor
final class Updater: ObservableObject {
    enum State: Equatable {
        case idle
        case available(String)
        case downloading(Int)
        case installing
        /// Не вышло или нет прав на замену: кнопка открывает страницу релиза.
        case manual
    }

    @Published private(set) var state = State.idle

    private struct Release: Decodable {
        struct Asset: Decodable {
            let name: String
            let digest: String?
            let browser_download_url: URL
        }
        let tag_name: String
        let assets: [Asset]
        var version: String { tag_name.hasPrefix("v") ? String(tag_name.dropFirst()) : tag_name }
    }

    private struct Failure: Error { let text: String }

    private static let feed = URL(string: "https://api.github.com/repos/imbabyboy/lancast/releases/latest")!
    private static let page = URL(string: "https://github.com/imbabyboy/lancast/releases/latest")!
    private static let archive = "lanCast.tar.xz"

    private let app = Bundle.main.bundleURL
    private let current = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    private var staged: URL { app.deletingLastPathComponent().appendingPathComponent(app.lastPathComponent + ".new") }
    private var release: Release?
    private let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 60 // столько ждём следующий кусочек, а не весь файл
        return URLSession(configuration: config)
    }()

    private var lastCheck: Date?

    /// Первая проверка через 5 секунд после запуска, потом раз в 6 часов и когда открывают панель.
    func start() {
        lastCheck = Date() // панель при запуске открывается сама, проверка для неё уже назначена
        try? FileManager.default.removeItem(at: staged) // остаток прерванного обновления
        Task {
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            while true {
                await check()
                try? await Task.sleep(nanoseconds: 6 * 3600 * 1_000_000_000)
            }
        }
    }

    /// Открыли панель или окно. Не чаще раза в 10 минут: у GitHub лимит на запросы.
    func panelOpened() {
        if let lastCheck, abs(lastCheck.timeIntervalSinceNow) < 600 { return }
        Task { await check() }
    }

    private func check() async {
        switch state {
        case .idle, .available: break
        default: return
        }
        lastCheck = Date()
        guard let (data, _) = try? await session.data(from: Self.feed),
              let latest = try? JSONDecoder().decode(Release.self, from: data) else {
            lastCheck = nil // нет сети или GitHub занят — спросим в следующий раз
            return
        }
        // Пока ждали ответа, могли нажать «Обновить».
        switch state {
        case .idle, .available: break
        default: return
        }
        guard latest.version.compare(current, options: .numeric) == .orderedDescending,
              latest.assets.contains(where: { $0.name == Self.archive && $0.digest != nil }) else { return }
        release = latest
        state = .available(latest.version)
    }

    func install() {
        if state == .manual { NSWorkspace.shared.open(Self.page); return }
        guard case .available = state, let release else { return }
        guard canReplace else { NSWorkspace.shared.open(Self.page); return }
        state = .downloading(0)
        Task {
            do {
                let temp = FileManager.default.temporaryDirectory.appendingPathComponent("lancast-update-" + UUID().uuidString)
                try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
                do {
                    let file = try await download(release, to: temp)
                    state = .installing
                    try await unpack(file, in: temp, version: release.version)
                    try swapAfterExit(temp: temp)
                } catch {
                    try? FileManager.default.removeItem(at: temp)
                    try? FileManager.default.removeItem(at: staged)
                    throw error
                }
                NSApp.terminate(nil)
            } catch {
                NSLog("Обновление: %@", (error as? Failure)?.text ?? error.localizedDescription)
                state = .manual
            }
        }
    }

    /// Нельзя заменить программу, запущенную из .dmg или лежащую там, куда нет прав на запись.
    private var canReplace: Bool {
        let files = FileManager.default
        return app.pathExtension == "app" && files.isWritableFile(atPath: app.path)
            && files.isWritableFile(atPath: app.deletingLastPathComponent().path)
    }

    private func download(_ release: Release, to temp: URL) async throws -> URL {
        guard let asset = release.assets.first(where: { $0.name == Self.archive }) else { throw Failure(text: "нет архива") }
        let file = temp.appendingPathComponent(Self.archive)
        var progress: NSKeyValueObservation?
        defer { progress?.invalidate() }
        try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, Error>) in
            let task = session.downloadTask(with: asset.browser_download_url) { url, response, error in
                do {
                    guard let url else { throw error ?? Failure(text: "не скачалось") }
                    let code = (response as? HTTPURLResponse)?.statusCode ?? 0
                    guard code == 200 else { throw Failure(text: "ответ \(code)") }
                    // Файл живёт только до выхода отсюда.
                    try FileManager.default.moveItem(at: url, to: file)
                    done.resume()
                } catch {
                    done.resume(throwing: error)
                }
            }
            progress = task.progress.observe(\.fractionCompleted) { [weak self] progress, _ in
                let percent = Int(progress.fractionCompleted * 100)
                Task { @MainActor in
                    if case .downloading(let shown) = self?.state, percent > shown { self?.state = .downloading(percent) }
                }
            }
            task.resume()
        }
        let hash = SHA256.hash(data: try Data(contentsOf: file)).map { String(format: "%02x", $0) }.joined()
        guard asset.digest == "sha256:" + hash else { throw Failure(text: "контрольная сумма не совпала") }
        return file
    }

    /// Кладёт проверенную новую версию рядом со старой, пока та ещё работает: ошибка здесь ничему не помешает.
    private func unpack(_ file: URL, in temp: URL, version: String) async throws {
        try await run("/usr/bin/tar", "-xf", file.path, "-C", temp.path)
        let fresh = temp.appendingPathComponent("lanCast.app")
        try await run("/usr/bin/codesign", "--verify", "--deep", "--strict", fresh.path)
        let info = NSDictionary(contentsOf: fresh.appendingPathComponent("Contents/Info.plist"))
        guard info?["CFBundleIdentifier"] as? String == Bundle.main.bundleIdentifier,
              info?["CFBundleShortVersionString"] as? String == version else { throw Failure(text: "в архиве не та программа") }
        try? FileManager.default.removeItem(at: staged)
        try await run("/usr/bin/ditto", fresh.path, staged.path)
    }

    private func run(_ tool: String, _ arguments: String...) async throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = arguments
        try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, Error>) in
            process.terminationHandler = { finished in
                if finished.terminationStatus == 0 { done.resume() } else {
                    done.resume(throwing: Failure(text: "\(tool): код \(finished.terminationStatus)"))
                }
            }
            do { try process.run() } catch {
                process.terminationHandler = nil
                done.resume(throwing: error)
            }
        }
    }

    /// Работающую программу изнутри не заменить: короткий скрипт ждёт её закрытия, меняет папки и запускает новую.
    /// Не вышло — возвращает старую на место.
    private func swapAfterExit(temp: URL) throws {
        let script = """
        i=0
        while kill -0 "$1" 2>/dev/null && [ "$i" -lt 60 ]; do sleep 0.5; i=$((i + 1)); done
        if ! kill -0 "$1" 2>/dev/null && mv "$2" "$4/old.app"; then
          mv "$3" "$2" || mv "$4/old.app" "$2"
        fi
        rm -rf "$3"
        open "$2"
        rm -rf "$4"
        """
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", script, "lancast-update", String(getpid()), app.path, staged.path, temp.path]
        try process.run()
    }
}
