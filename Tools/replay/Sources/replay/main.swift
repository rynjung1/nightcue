import Foundation
import ReplayReport

exit(
    ReplayReport.run(
        Array(CommandLine.arguments.dropFirst()),
        read: { FileManager.default.contents(atPath: $0) },
        show: { print($0) },
        complain: { FileHandle.standardError.write(Data(($0 + "\n").utf8)) }))
