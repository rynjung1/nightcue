import Foundation
import Testing

/// The search has to find a text before "not found" means anything.
@Suite struct ByteSearchTests {
    private func search(_ mark: Mark, in data: Data, name: String = "file") throws -> Trace? {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let file = folder.appending(path: name)
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try data.write(to: file)
        let files = try ByteSearch.traces(of: [Mark("other"), mark], under: folder)
        #expect(files.map(\.path) == [name])
        #expect(files.first?.size == data.count)
        #expect(files.first?.found["other"] == nil)
        return files.first?.found[mark.label]
    }

    @Test(arguments: [String.Encoding.utf8, .utf16LittleEndian, .utf16BigEndian], [0, 1, 2, 3])
    func findsBothTextsInEveryEncodingAtEveryPosition(encoding: String.Encoding, offset: Int) throws
    {
        let mark = Mark("mark")
        for text in [mark.short, mark.long] {
            let bytes = try #require(text.data(using: encoding))
            let data = Data(repeating: 0, count: offset) + bytes + Data([0, 7])
            #expect(try search(mark, in: data) == .whole)
        }
    }

    @Test func findsAPieceOfAText() throws {
        let mark = Mark("mark")
        #expect(try search(mark, in: Data(mark.short.utf8.dropFirst(10).prefix(8))) == .part)
        #expect(try search(mark, in: Data(mark.short.utf8.prefix(7))) == nil)
    }

    @Test func findsALongTextSplitOverPages() throws {
        let mark = Mark("mark")
        var data = Data()
        var rest = Data(mark.long.utf8)
        while !rest.isEmpty {
            data += Data([0, 0, 0, 9]) + rest.prefix(4092)
            rest = Data(rest.dropFirst(4092))
        }
        #expect(data.range(of: Data(mark.long.utf8)) == nil)
        #expect(try search(mark, in: data) == .whole)
    }

    @Test func looksInHiddenFilesAndFolders() throws {
        let mark = Mark("mark")
        #expect(try search(mark, in: Data(mark.short.utf8), name: ".hidden/.file") == .whole)
    }

    @Test func aTextThatIsNotThereIsNotFound() throws {
        #expect(try search(Mark("mark"), in: Data(Mark("mark").long.utf8)) == nil)
    }

    @Test func aLongTextHasAtLeast20000Characters() {
        #expect(Mark("mark").long.count >= 20_000)
    }
}
