import AppKit
import Network

/// Управляет вшитым minidlnad: пишет конфиг, запускает, следит, останавливает.
@MainActor
final class Server: ObservableObject {
    enum State { case stopped, starting, running, stopping }

    @Published private(set) var state: State = .stopped
    /// Включено с точки зрения человека. Не гаснет, пока сервер перезапускается без его просьбы: новая папка, сеть, разрешение.
    @Published private(set) var isOnAir = false
    /// Пока человек не выбрал свою — «Фильмы» (~/Movies).
    @Published private(set) var folder = UserDefaults.standard.string(forKey: "folder")
        .map { URL(fileURLWithPath: $0, isDirectory: true) }
        ?? FileManager.default.urls(for: .moviesDirectory, in: .userDomainMask)[0]
    @Published private(set) var error: String?
    @Published private(set) var counts: String?
    /// macOS 15+ не пускает программу в локальную сеть, пока это не разрешат: телевизор её не увидит.
    @Published private(set) var networkBlocked = false

    /// Под этим именем сервер виден на телевизоре.
    let name = (Host.current().localizedName ?? "Mac")
        .replacingOccurrences(of: "\n", with: " ")

    private var process: Process?
    private var poller: Task<Void, Never>?
    private var activity: NSObjectProtocol?
    private var watcher: FolderWatcher?
    private var usedInterfaces: [String] = []
    /// Когда сервер падал. Поднимаем его сами, но не бесконечно.
    private var crashes: [Date] = []
    private var revival: Task<Void, Never>?
    private var launch: Task<Void, Never>?
    /// Сервер закрывается, чтобы сразу подняться снова.
    private var restartAfterStop = false
    private let pathMonitor = NWPathMonitor()
    private let binary = Bundle.main.bundleURL.appendingPathComponent("Contents/MacOS/minidlnad")
    private let support = FileManager.default
        .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("lanCast", isDirectory: true)

    private var pidFile: URL { support.appendingPathComponent("minidlna.pid") }
    private var logFile: URL { support.appendingPathComponent("minidlna.log") }

    init() {
        killLeftover()
        pathMonitor.pathUpdateHandler = { [weak self] _ in
            Task { @MainActor in self?.networkChanged() }
        }
        pathMonitor.start(queue: .main)
    }

    // MARK: - Действия

    /// Новая папка сразу включает трансляцию.
    func choose(_ url: URL) {
        if url == folder, isOnAir { return }
        folder = url
        error = nil
        UserDefaults.standard.set(url.path, forKey: "folder")
        if state == .running || state == .starting { restart() } else { start() }
    }

    /// Программу открыли — сервер включается сам. Сети или диска ещё нет (Mac только включился) — ждём их.
    func startAtLaunch() {
        launch = Task {
            while !Task.isCancelled, state == .stopped, !isOnAir {
                start()
                guard state == .stopped else { return }
                try? await Task.sleep(nanoseconds: 3_000_000_000)
            }
        }
    }

    func start() {
        // Прошлый ещё закрывается: новый поднимется сразу после него.
        if state == .stopping { restartAfterStop = true; return }
        guard state == .stopped else { return }
        revival?.cancel()
        error = nil
        counts = nil

        guard (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) != nil else {
            error = "Папка недоступна. Возможно, диск отключён или нет разрешения. Выберите папку ещё раз."
            return
        }
        let interfaces = Self.lanInterfaces()
        guard !interfaces.isEmpty else {
            error = "Нет подключения к сети. Подключитесь к тому же Wi-Fi, что и телевизор."
            return
        }
        guard let port = (8200...8230).first(where: Self.isPortFree) else {
            error = "Порты 8200–8230 заняты другими программами."
            return
        }

        // До запуска: сервер объявляет себя сразу, и без разрешения эти объявления пропадут.
        networkBlocked = !Self.canReachLocalNetwork()

        do {
            let config = support.appendingPathComponent("minidlna.conf")
            try FileManager.default.createDirectory(
                at: support.appendingPathComponent("cache"), withIntermediateDirectories: true)
            FileManager.default.createFile(atPath: logFile.path, contents: nil)
            let log = try FileHandle(forWritingTo: logFile)
            try """
            media_dir=\(folder.path)
            friendly_name=\(name)
            db_dir=\(support.path)/cache
            log_level=general,artwork,database,inotify,scanner,metadata,http,ssdp,tivo=error
            network_interface=\(interfaces.map(\.name).joined(separator: ","))
            port=\(port)
            uuid=\(serverID())
            inotify=no
            notify_interval=300

            """.write(to: config, atomically: true, encoding: .utf8)

            // Сервер держит открытой каждую подпапку, а у программ из Finder лимит всего 256.
            var limit = rlimit()
            getrlimit(RLIMIT_NOFILE, &limit)
            limit.rlim_cur = min(limit.rlim_max, 10240)
            setrlimit(RLIMIT_NOFILE, &limit)

            let process = Process()
            process.executableURL = binary
            // -R — собрать список файлов заново, -S — не уходить в фон, лог в stdout, -C — об изменениях в папке сообщаем мы.
            process.arguments = ["-f", config.path, "-P", pidFile.path, "-R", "-S", "-C"]
            var pipe: [Int32] = [0, 0]
            guard Darwin.pipe(&pipe) == 0 else { throw POSIXError(.init(rawValue: errno) ?? .EMFILE) }
            process.standardInput = FileHandle(fileDescriptor: pipe[0], closeOnDealloc: false)
            process.standardOutput = log
            process.standardError = log
            process.terminationHandler = { [weak self] finished in
                Task { @MainActor in self?.didExit(finished) }
            }
            do { try process.run() } catch { close(pipe[0]); close(pipe[1]); throw error }
            close(pipe[0])
            self.process = process
            watcher = FolderWatcher(folder: folder, output: pipe[1])
        } catch {
            self.error = "Не удалось запустить сервер: \(error.localizedDescription)"
            return
        }

        state = .starting
        usedInterfaces = interfaces.map { $0.name + $0.address }
        // Пока сервер работает, Mac сам не засыпает — иначе фильм оборвётся.
        activity = ProcessInfo.processInfo.beginActivity(
            options: [.userInitiated, .idleSystemSleepDisabled], reason: "Телевизор смотрит с этого Mac")
        poller = Task { [weak self] in await self?.poll(port: port) }
    }

    /// Нажали на телевизор или «Запустить сервер»: выключенный включается, включённый выключается и включается снова.
    func relaunch() {
        crashes = []
        guard state == .running || state == .starting else { start(); return }
        isOnAir = false // чтобы перезапуск было видно
        restart()
    }

    private func restart() {
        restartAfterStop = true
        terminate()
    }

    private func terminate() {
        guard let process, state == .running || state == .starting else { return }
        state = .stopping
        process.terminate()
        let pid = process.processIdentifier
        Task {
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            if self.process === process, process.isRunning { kill(pid, SIGKILL) }
        }
    }

    func stopAndWait() {
        launch?.cancel()
        revival?.cancel()
        guard let process else { return }
        process.terminationHandler = nil
        process.terminate()
        let deadline = Date().addingTimeInterval(3)
        while process.isRunning, Date() < deadline { usleep(50_000) }
        if process.isRunning { kill(process.processIdentifier, SIGKILL) }
    }

    // MARK: - Наблюдение

    private func didExit(_ finished: Process) {
        guard finished === process else { return }
        let expected = state == .stopping
        process = nil
        poller?.cancel()
        poller = nil
        watcher?.stop()
        watcher = nil
        counts = nil
        networkBlocked = false
        if let activity { ProcessInfo.processInfo.endActivity(activity) }
        activity = nil
        state = .stopped
        if expected, restartAfterStop {
            restartAfterStop = false
            start()
            if state == .stopped { isOnAir = false } // не поднялся
        } else if !expected {
            restartAfterStop = false
            let log = (try? String(contentsOf: logFile, encoding: .utf8)) ?? ""
            let portTaken = log.contains("bind(udp): Address already in use")
            if !portTaken, isOnAir, revive() { return }
            isOnAir = false
            if portTaken {
                error = "На этом Mac уже работает другой медиасервер. Остановите его и запустите снова."
            } else {
                let last = log.split(separator: "\n").last.map { "\n\($0)" } ?? ""
                error = "Сервер неожиданно остановился.\(last)"
            }
        }
    }

    /// Работал и упал — поднимаем снова. Пять падений за десять минут — значит, дело не в случайности.
    private func revive() -> Bool {
        crashes = crashes.filter { $0.timeIntervalSinceNow > -600 } + [Date()]
        guard crashes.count < 5 else { return false }
        // Журнал при запуске начнётся заново, а причина падения в старом.
        let kept = support.appendingPathComponent("minidlna.crash.log")
        try? FileManager.default.removeItem(at: kept)
        try? FileManager.default.copyItem(at: logFile, to: kept)
        revival = Task {
            try? await Task.sleep(nanoseconds: 1_000_000_000)
            guard !Task.isCancelled, state == .stopped, isOnAir else { return }
            start()
            if state == .stopped { isOnAir = false } // не поднялся
        }
        return true
    }

    /// Страница состояния minidlna: отвечает — сервер готов; на ней же число найденных файлов.
    private func poll(port: Int) async {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 3
        let session = URLSession(configuration: config)
        let url = URL(string: "http://127.0.0.1:\(port)/")!
        var silent = 0
        while !Task.isCancelled {
            // Доступ разрешили: перезапуск сразу объявит сервер телевизору.
            if state == .running, networkBlocked, Self.canReachLocalNetwork() { restart(); return }
            if let (data, _) = try? await session.data(from: url), !Task.isCancelled {
                silent = 0
                if state == .starting {
                    state = .running
                    isOnAir = true
                }
                let html = String(decoding: data, as: UTF8.self)
                func count(_ label: String) -> String {
                    guard let range = html.range(of: "\(label) files</td><td>") else { return "0" }
                    // Пока сервер читает папку, вместо числа бывает «-1».
                    let digits = html[range.upperBound...].prefix(while: \.isNumber)
                    return digits.isEmpty ? "0" : String(digits)
                }
                counts = "Видео: \(count("Video")) · Музыка: \(count("Audio")) · Фото: \(count("Image"))"
            } else if state == .running, !Task.isCancelled {
                // Около минуты без ответа: завис. Закрываем, а поднимется он сам, как после падения.
                silent += 1
                if silent >= 10, let process { kill(process.processIdentifier, SIGKILL); return }
            }
            try? await Task.sleep(nanoseconds: state == .starting ? 300_000_000 : networkBlocked ? 1_000_000_000 : 3_000_000_000)
        }
    }

    /// Сменился Wi-Fi или адрес: сервер привязан к старому, поэтому перезапускаем.
    private func networkChanged() {
        guard state == .running else { return }
        let now = Self.lanInterfaces().map { $0.name + $0.address }
        if !now.isEmpty, now != usedInterfaces { restart() }
    }

    /// Программа упала, а сервер остался — убираем его по pid-файлу, но только если это точно он.
    private func killLeftover() {
        guard let text = try? String(contentsOf: pidFile, encoding: .utf8),
              let pid = pid_t(text.trimmingCharacters(in: .whitespacesAndNewlines)), pid > 1 else { return }
        var buffer = [CChar](repeating: 0, count: 4096)
        guard proc_pidpath(pid, &buffer, UInt32(buffer.count)) > 0,
              String(cString: buffer).hasSuffix(".app/Contents/MacOS/minidlnad") else { return }
        kill(pid, SIGTERM)
        // Ждём: пока старый жив, новый откажется запускаться.
        for _ in 0..<40 where kill(pid, 0) == 0 { usleep(50_000) }
        if kill(pid, 0) == 0 { kill(pid, SIGKILL) }
    }

    private func serverID() -> String {
        if let id = UserDefaults.standard.string(forKey: "uuid") { return id }
        let id = UUID().uuidString.lowercased()
        UserDefaults.standard.set(id, forKey: "uuid")
        return id
    }

    // MARK: - Сеть

    /// Wi-Fi и Ethernet с IPv4. VPN, AirDrop и прочие виртуальные сюда не попадают. Больше 4 minidlna не умеет.
    private static func lanInterfaces() -> [(name: String, address: String)] {
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0 else { return [] }
        defer { freeifaddrs(list) }
        var result: [(name: String, address: String)] = []
        for item in sequence(first: list, next: { $0?.pointee.ifa_next }) {
            guard let item = item?.pointee, let address = item.ifa_addr,
                  address.pointee.sa_family == UInt8(AF_INET),
                  item.ifa_flags & UInt32(IFF_UP | IFF_RUNNING) == UInt32(IFF_UP | IFF_RUNNING) else { continue }
            let name = String(cString: item.ifa_name)
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            getnameinfo(address, socklen_t(address.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST)
            let ip = String(cString: host)
            guard name.hasPrefix("en"), !ip.hasPrefix("169.254."),
                  !result.contains(where: { $0.name == name }) else { continue }
            result.append((name, ip))
        }
        return Array(result.prefix(4))
    }

    /// Пробный запрос поиска, как у телевизоров и плееров. Без разрешения macOS отвечает «No route to host».
    private static func canReachLocalNetwork() -> Bool {
        let fd = socket(AF_INET, SOCK_DGRAM, 0)
        guard fd >= 0 else { return true }
        defer { close(fd) }
        var address = sockaddr_in()
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = in_port_t(1900).bigEndian
        address.sin_addr.s_addr = inet_addr("239.255.255.250")
        let message = "M-SEARCH * HTTP/1.1\r\nHOST: 239.255.255.250:1900\r\nMAN: \"ssdp:discover\"\r\nMX: 1\r\n"
            + "ST: urn:schemas-upnp-org:device:MediaRenderer:1\r\n\r\n"
        let sent = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                sendto(fd, message, message.utf8.count, 0, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        return sent >= 0 || errno != EHOSTUNREACH
    }

    private static func isPortFree(_ port: Int) -> Bool {
        let fd = socket(AF_INET, SOCK_STREAM, 0)
        guard fd >= 0 else { return false }
        defer { close(fd) }
        var yes: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &yes, socklen_t(MemoryLayout<Int32>.size))
        var address = sockaddr_in()
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = in_port_t(port).bigEndian
        address.sin_addr.s_addr = INADDR_ANY
        return withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) == 0
            }
        }
    }
}
