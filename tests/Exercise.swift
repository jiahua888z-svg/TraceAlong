import Foundation

/// Repeat the README exercise with the distributed, genuinely openable office files.
@main
struct Exercise {
    static func main() throws {
        let fm = FileManager.default
        let tmp = fm.temporaryDirectory.appendingPathComponent("TraceAlong-" + UUID().uuidString)
        defer { try? fm.removeItem(at: tmp) }
        try fm.createDirectory(at: tmp, withIntermediateDirectories: false)
        let source = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        let target = tmp.appendingPathComponent("sample")
        try fm.copyItem(at: source, to: target)
        let t = try TraceStore(root: tmp.appendingPathComponent("home"))
        let id = try t.run("create", ["title": "春季巡展提案"])["id"] as! String
        let names = ["运输预算.xlsx", "巡展提案.pptx", "巡展提案.pdf", "出行说明.docx"]
        func plan(_ n: Int, _ choosing: Int, _ carry: [String]) throws -> (Obj, Obj) {
            let dir = target.appendingPathComponent("0\(n)")
            let paths = names.prefix(choosing).map { dir.appendingPathComponent($0).path }
            var input: Obj = ["id": id, "base": n - 1, "paths": paths, "carry": carry]
            let data = try t.run("plan", input)
            input["planID"] = data["planID"]!
            return (input, data["review"] as! Obj)
        }
        func run(_ n: Int, _ count: Int, _ carry: [String]) throws {
            let (input, r) = try plan(n, count, carry)
            guard (r["affected"] as! [String]).isEmpty else { throw Failure("unexpected review flags") }
            _ = try t.run("save", input)
        }
        try run(1, 4, [])
        _ = try t.run("links", ["id": id, "links": [["source": names[0], "target": names[1]]]])
        try run(2, 3, [names[3]])
        let (bad, report) = try plan(3, 1, Array(names.dropFirst()))
        guard report["affected"] as? [String] == [names[1], names[2]] else { throw Failure("wrong impact list") }
        do {
            _ = try t.run("save", bad)
            fatalError("unconfirmed carry accepted")
        } catch is Failure {}
        try run(3, 3, [names[3]])
        // Remove ONLY the synthetic inputs copied to this test sandbox.
        try fm.removeItem(at: target)
        for n in 1...3 {
            let reply = try t.run("restore", ["id": id, "number": n, "directory": tmp.path])
            let location = URL(fileURLWithPath: reply["restored"] as! String)
            for (j, name) in names.enumerated() {
                let path = source.appendingPathComponent(j == 3 ? "01" : "0\(n)").appendingPathComponent(name)
                let copy = location.appendingPathComponent(name)
                guard try Data(contentsOf: path) == Data(contentsOf: copy) else { throw Failure("copy mismatch") }
            }
        }
        print("Exercise PASS: office set, 3 versions, 2 impact flags, 12 byte-for-byte recoveries")
    }
}
