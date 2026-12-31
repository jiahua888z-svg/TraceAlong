import Foundation

@main
enum StoreTests {
    static func check(
        _ condition: @autoclosure () throws -> Bool,
        _ description: String
    ) throws {
        guard try condition() else { fatalError("FAIL: " + description) }
        print("PASS:", description)
    }

    static func rejects(_ label: String, _ action: () throws -> Obj) {
        do {
            _ = try action()
            fatalError("Accepted invalid operation: " + label)
        } catch {
            print("PASS:", label, error.localizedDescription)
        }
    }

    static func main() throws {
        let fm = FileManager.default
        let temp = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try fm.createDirectory(at: temp, withIntermediateDirectories: false)
        defer { try? fm.removeItem(at: temp) }
        let root = temp.appendingPathComponent("library")
        let store = try TraceStore(root: root)
        let restoreFolder = temp.appendingPathComponent("out")
        try fm.createDirectory(at: restoreFolder, withIntermediateDirectories: false)
        func versionList(_ state: Obj) -> [Obj] {
            let p = (state["projects"] as! [Obj])[0]
            return p["versions"] as! [Obj]
        }
        let fresh = try store.run("list", [:])
        try check((fresh["projects"] as! [Obj]).isEmpty, "empty library")
        rejects("empty title") { try store.run("create", ["title": " "]) }
        let created = try store.run("create", ["title": "纸鸢巡展月报", "note": "交接测试", "cover": 2])
        let id = created["id"] as! String
        let names = ["主表.csv", "展出提案.txt", "说明.md", "路线.txt"]
        let paths = names.map { temp.appendingPathComponent($0) }
        for (index, file) in paths.enumerated() {
            try Data("第 \(index) 份".utf8).write(to: file)
        }
        let link = temp.appendingPathComponent("shortcut")
        try fm.createSymbolicLink(at: link, withDestinationURL: paths[0])
        func save(_ base: Int, _ files: [URL], _ carry: [String] = []) throws -> Obj {
            var args: Obj = ["id": id, "base": base, "paths": files.map { $0.path }, "carry": carry, "note": "检查"]
            args["planID"] = try store.run("plan", args)["planID"]
            return try store.run("save", args)
        }
        rejects("symlink source") { try save(0, [link]) }
        rejects("directory source") { try save(0, [restoreFolder]) }
        rejects("repeat basename") { try save(0, [paths[0], paths[0]]) }
        rejects("empty selection") { try save(0, []) }
        let one = try save(0, paths)
        try check(versionList(one).count == 1, "first version")
        try check((versionList(one)[0]["files"] as! [Obj]).count == 4, "four files")
        try check(
            String(
                data: JSONSerialization.data(withJSONObject: one, options: .withoutEscapingSlashes),
                encoding: .utf8)?.contains(temp.path) == false,
            "no original paths in project list")
        rejects("stale version") { try save(0, paths) }
        rejects("same contents in new order") { try save(1, paths.reversed()) }
        rejects("all carried without updates") { try save(1, [], names) }
        rejects("traversal name") { try save(1, [], ["../主表.csv"]) }
        let first = try fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil).first {
            $0.hasDirectoryPath
        }!
        let actual = first.appendingPathComponent(names[3])
        try Data("新版".utf8).write(to: paths[0])
        try Data("尚未交付的改动".utf8).write(to: paths[3])
        let two = try save(1, [paths[0]], Array(names.dropFirst()))
        let batch = versionList(two)[1]["files"] as! [Obj]
        try check(batch.filter { $0["carried"] as? Bool == true }.count == 3, "partial carry")
        for url in paths { try fm.moveItem(at: url, to: url.appendingPathExtension("moved")) }
        let reopened = try TraceStore(root: root)
        func restore(_ number: Int) throws -> Obj {
            try reopened.run("restore", ["id": id, "number": number, "directory": restoreFolder.path])
        }
        let a = URL(fileURLWithPath: try restore(1)["restored"] as! String)
        let b = URL(fileURLWithPath: try restore(2)["restored"] as! String)
        try check(a != b, "unique folders")
        try check(
            String(contentsOf: a.appendingPathComponent(names[0]), encoding: .utf8) == "第 0 份", "history survives")
        try check(
            String(contentsOf: b.appendingPathComponent(names[0]), encoding: .utf8) == "新版", "saved new document")
        try check(
            String(contentsOf: b.appendingPathComponent(names[3]), encoding: .utf8) == "第 3 份",
            "carried archive unchanged")
        try check(fm.contentsOfDirectory(atPath: b.path).count == 6, "four documents and two manifests")
        let old = try reopened.run("edit", ["id": id, "done": true])
        try check((old["projects"] as! [Obj])[0]["done"] as? Bool == true, "close")
        rejects("save to closed project") { try save(2, [], [names[0]]) }
        _ = try reopened.run("edit", ["id": id, "done": false, "title": "修订"])
        try check(versionList(store.run("list", [:])).count == 2, "reopen preserves versions")
        try Data("已被破坏".utf8).write(to: actual)
        rejects("damaged archive") { try restore(1) }
        try check(fm.contentsOfDirectory(atPath: restoreFolder.path).count == 2, "no partial restores")
        rejects("missing source mid-batch") { try save(2, [a.appendingPathComponent(names[0]), paths[1]]) }
        try check(fm.contentsOfDirectory(atPath: root.path).count == 3, "failed save leaves no new batch")
        try fm.moveItem(
            at: root.appendingPathComponent("index.json"), to: temp.appendingPathComponent("index.json"))
        rejects("missing index cannot hide existing archives") { try store.run("list", [:]) }
        rejects("missing index cannot start new library") { try store.run("create", ["title": "测试"]) }
        try Data("broken".utf8).write(to: root.appendingPathComponent("index.json"))
        rejects("corrupt index") { try store.run("create", ["title": "测试"]) }
    }
}
