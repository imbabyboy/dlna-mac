import Foundation

/// Состояние папки: что в ней было при прошлом обходе и какие файлы ещё меняются.
struct FolderState {
    struct Stamp: Equatable {
        var size: Int64
        var modified: timespec
        /// Занято на диске. Растёт и тогда, когда торрент заполняет файл, созданный сразу в полный размер.
        var blocks: Int64
        /// Последнее изменение файла в секундах. Его, в отличие от даты, не подделывает копирование.
        var changed: Int

        static func == (a: Stamp, b: Stamp) -> Bool {
            a.size == b.size && a.blocks == b.blocks
                && a.modified.tv_sec == b.modified.tv_sec && a.modified.tv_nsec == b.modified.tv_nsec
        }
    }

    struct Listing {
        var files: [String: Stamp] = [:]
        var folders: Set<String> = []
        /// Папки, которые не удалось прочитать: про их содержимое ничего не известно.
        var unreadable: [String] = []
    }

    enum Change: Equatable { case updated(String), missing(String), removed(String), removedFolder(String) }

    /// Столько файл должен не меняться, чтобы сервер его перечитал.
    static let quiet: TimeInterval = 10

    private var known: Listing
    private var pending: [String: TimeInterval] = [:]

    /// `recent` — секунда, начиная с которой файл мог измениться уже после того, как сервер его прочитал.
    init(_ listing: Listing, recent: Int, now: TimeInterval) {
        known = listing
        for (path, stamp) in listing.files where stamp.changed >= recent { pending[path] = now }
    }

    /// Сравнивает папку с прошлым разом. Удалённое сообщает сразу, новое и изменённое — когда файл затих.
    mutating func update(_ listing: Listing, now: TimeInterval) -> [Change] {
        var listing = listing
        for folder in listing.unreadable {
            let inside = folder + "/"
            for (path, stamp) in known.files where path.hasPrefix(inside) { listing.files[path] = stamp }
            listing.folders.formUnion(known.folders.filter { $0 == folder || $0.hasPrefix(inside) })
        }

        var changes: [Change] = []
        for path in known.files.keys where listing.files[path] == nil {
            pending[path] = nil
            changes.append(.removed(path))
        }
        for path in known.folders.subtracting(listing.folders) { changes.append(.removedFolder(path)) }
        for (path, stamp) in listing.files where known.files[path] != stamp { pending[path] = now }
        for (path, since) in pending where now - since >= Self.quiet {
            pending[path] = nil
            changes.append(.updated(path))
        }
        known = listing
        return changes
    }
}

/// Следит за папкой и сообщает серверу об изменениях. Работает в своём потоке: медленный диск не задержит ни окно, ни сервер.
/// Обходит папку сам, а не ждёт событий macOS: о дозаписи файла и об изменениях на сетевом диске они приходят не всегда.
final class FolderWatcher: @unchecked Sendable {
    private let root: String
    private let started = Int(Date().timeIntervalSince1970)
    private let output: Int32
    private let queue = DispatchQueue(label: "folder-watcher", qos: .utility)
    private let lock = NSLock()
    private var stopped = false
    private var state: FolderState?
    /// Папка пропадала: диск отключали. Сервер мог не дочитать её, поэтому потом сверяем весь список.
    private var wasLost = false

    /// `output` — труба к серверу. Наблюдатель закрывает её сам.
    init(folder: URL, output: Int32) {
        root = Self.realPath(folder.path)
        self.output = output
        _ = fcntl(output, F_SETFL, O_NONBLOCK)
        _ = fcntl(output, F_SETNOSIGPIPE, 1) // сервер упал — это ошибка записи, а не конец программы
        queue.async { self.tick() }
    }

    func stop() {
        lock.lock(); stopped = true; lock.unlock()
        queue.async { close(self.output) }
    }

    private var isStopped: Bool { lock.lock(); defer { lock.unlock() }; return stopped }

    private func tick() {
        guard !isStopped else { return }
        let begin = Self.uptime()
        // Диск отключили — ждём, пока вернётся, и список не трогаем.
        if let listing = Self.list(root, cancelled: { self.isStopped }) {
            if state == nil {
                state = FolderState(listing, recent: started - Int(FolderState.quiet), now: begin)
            } else if let changes = state?.update(listing, now: Self.uptime()) {
                for change in changes where !send(change) { return }
            }
            if wasLost {
                for path in listing.files.keys where !send(.missing(path)) { return }
                wasLost = false
            }
        } else {
            wasLost = true
        }
        // Обход занимает не больше двадцатой части времени, даже если папка огромная или диск медленный.
        let pause = max(2, (Self.uptime() - begin) * 20)
        queue.asyncAfter(deadline: .now() + pause) { [weak self] in self?.tick() }
    }

    private func send(_ change: FolderState.Change) -> Bool {
        let line: String
        switch change {
        case .updated(let path): line = "+" + path
        case .missing(let path): line = "?" + path
        case .removed(let path): line = "-" + path
        case .removedFolder(let path): line = "/" + path
        }
        let bytes = Array(line.utf8) + [0]
        var sent = 0
        while sent < bytes.count {
            let n = bytes[sent...].withUnsafeBytes { write(output, $0.baseAddress, $0.count) }
            if n > 0 { sent += n; continue }
            guard n < 0, errno == EAGAIN || errno == EINTR, !isStopped else { return false }
            usleep(50_000) // сервер ещё занят прошлыми файлами
        }
        return true
    }

    // MARK: - Обход

    /// Скрытое пропускаем, по ссылкам переходим — как сам сервер.
    static func list(_ root: String, cancelled: () -> Bool = { false }) -> FolderState.Listing? {
        var result = FolderState.Listing()
        // Рядом с папкой — номера всех папок над ней: ссылка на одну из них водила бы по кругу.
        var queue: [(folder: String, above: [UInt64])] = [(root, [])]
        while let (folder, above) = queue.popLast() {
            if cancelled() { return nil }
            guard let dir = opendir(folder) else {
                if folder == root { return nil }
                result.unreadable.append(folder)
                continue
            }
            defer { closedir(dir) }
            errno = 0
            while let entry = readdir(dir) {
                let name = withUnsafePointer(to: &entry.pointee.d_name) {
                    $0.withMemoryRebound(to: CChar.self, capacity: Int(entry.pointee.d_namlen) + 1) { String(cString: $0) }
                }
                if name.hasPrefix(".") { continue }
                let path = folder + "/" + name
                var info = stat()
                guard stat(path, &info) == 0 else { errno = 0; continue }
                switch info.st_mode & S_IFMT {
                case S_IFDIR:
                    guard !above.contains(info.st_ino) else { continue }
                    result.folders.insert(path)
                    queue.append((path, above + [info.st_ino]))
                case S_IFREG:
                    result.files[path] = .init(size: info.st_size, modified: info.st_mtimespec, blocks: info.st_blocks,
                                               changed: info.st_ctimespec.tv_sec)
                default: break
                }
                errno = 0
            }
            if errno != 0 {
                if folder == root { return nil }
                result.unreadable.append(folder)
            }
        }
        return result
    }

    /// Сервер хранит пути без символических ссылок, имена должны совпасть до байта.
    private static func realPath(_ path: String) -> String {
        guard let real = realpath(path, nil) else { return path }
        defer { free(real) }
        return String(cString: real)
    }

    private static func uptime() -> TimeInterval { ProcessInfo.processInfo.systemUptime }
}
