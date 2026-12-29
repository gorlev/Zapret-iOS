import Foundation

/// tpws appends to its log for as long as it runs, which can be days. The tunnel
/// cuts the file down now and then; the app then reads it again from the start.
public nonisolated enum TPWSLogFile {
    /// A log bigger than this is cut down to its last `keptBytes`.
    static let maxBytes = 1 << 20
    static let keptBytes = 256 << 10

    /// Says which file is there now, and what was cut off it.
    public struct Mark: Codable, Equatable, Sendable {
        /// New after every start and every cut.
        public var id = UUID()
        /// Connections in the lines that were cut since the tunnel started.
        public var cutConnections = 0
    }

    public static func mark(at url: URL = AppGroup.logMarkURL) -> Mark? {
        (try? Data(contentsOf: url)).flatMap { try? JSONDecoder().decode(Mark.self, from: $0) }
    }

    /// Empties the log for a new start.
    public static func reset(log: URL = AppGroup.logURL, mark: URL = AppGroup.logMarkURL) {
        try? Data().write(to: log)
        save(Mark(), to: mark)
    }

    /// Cuts the log at a line end when it is too big. tpws opens the file anew
    /// for every line, so it goes on in the new file.
    public static func trimIfNeeded(log: URL = AppGroup.logURL, mark markURL: URL = AppGroup.logMarkURL) {
        let size = (try? FileManager.default.attributesOfItem(atPath: log.path)[.size] as? Int) ?? 0
        guard size > maxBytes, let data = try? Data(contentsOf: log) else { return }
        let from = data.index(data.endIndex, offsetBy: -min(keptBytes, data.count))
        guard let newline = data[from...].firstIndex(of: UInt8(ascii: "\n")) else { return }
        let cut = data[..<data.index(after: newline)]
        var next = Mark()
        next.cutConnections = (mark(at: markURL)?.cutConnections ?? 0) + connections(in: cut)
        guard (try? Data(data[cut.endIndex...]).write(to: log, options: .atomic)) != nil else { return }
        save(next, to: markURL)
    }

    /// The lines LogLine counts as connections.
    private static func connections(in data: Data) -> Int {
        let needle = Data("connected from".utf8)
        var count = 0
        var at = data.startIndex
        while let found = data.range(of: needle, in: at..<data.endIndex) {
            count += 1
            at = found.upperBound
        }
        return count
    }

    private static func save(_ mark: Mark, to url: URL) {
        try? JSONEncoder().encode(mark).write(to: url, options: .atomic)
    }
}
