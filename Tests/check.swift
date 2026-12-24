// Vérifie Logic.swift sans Xcode : ./build.sh test
import Foundation

@main
enum Check {
    static func main() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        for name in ["10.mp3", "2.MP3", "sub/1.mp3", "note.txt", ".cache.mp3"] {
            let url = root.appending(path: name)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
            try Data().write(to: url)
        }
        let found = Scanner.mp3s(in: [root, root]).map(\.lastPathComponent)
        precondition(found == ["2.MP3", "10.mp3", "1.mp3"], "scan : \(found)")

        var queue = PlayQueue()
        queue.load(count: 50, start: 7, shuffled: true)
        precondition(queue.current == 7 && queue.order.sorted() == Array(0..<50))
        precondition(queue.next() && queue.previous() && queue.current == 7)
        queue.setShuffled(false)
        precondition(queue.current == 7 && queue.order == Array(0..<50))
        queue.load(count: 1, start: nil, shuffled: false)
        precondition(!queue.next() && !queue.previous())
        print("OK")
    }
}
