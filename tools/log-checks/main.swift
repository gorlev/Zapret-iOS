// The log cut in TPWSLogFile keeps every connection counted. Run with tools/check-log.sh.
import Foundation
public enum AppGroup { public static let logURL = URL(filePath: "/dev/null"); public static let logMarkURL = URL(filePath: "/dev/null") }
let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
let log = dir.appending(path: "l"), mark = dir.appending(path: "m")
TPWSLogFile.reset(log: log, mark: mark)
let first = TPWSLogFile.mark(at: mark)!
let n = 30000
func count() -> Int { try! String(contentsOf: log, encoding: .utf8).split(separator: "\n").filter { $0.contains("connected from") }.count }
var text = ""; for i in 0..<n { text += "Socket fd=\(i) (local) connected from 198.18.0.1:\(i)\nhostname='ö\(i).com'\n" }
try Data(text.utf8).write(to: log)
for round in 1...2 {
  TPWSLogFile.trimIfNeeded(log: log, mark: mark)
  let m = TPWSLogFile.mark(at: mark)!
  let size = try Data(contentsOf: log).count
  precondition(m.id != first.id && size <= 256<<10 && m.cutConnections + count() == n * round, "round \(round)")
  let head = try String(contentsOf: log, encoding: .utf8).first!; precondition(head == "S" || head == "h")
  let h = try FileHandle(forWritingTo: log); h.seekToEndOfFile(); h.write(Data(text.utf8)); try h.close()
}
let small = dir.appending(path: "s"); try Data("a\n".utf8).write(to: small)
let before = TPWSLogFile.mark(at: mark); TPWSLogFile.trimIfNeeded(log: small, mark: mark)
precondition(before == TPWSLogFile.mark(at: mark)); print("log ok")
