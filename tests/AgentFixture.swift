import Foundation

// Never use an installed client's real home. Both the MCP process and the native
// configuration writer run against this isolated account in tests.
@main struct AgentFixture {
    static func main() throws {
        guard CommandLine.arguments.count == 4 else { exit(2) }
        let home = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        var s = stat()
        guard
            home.path.range(
                of: #"^/(private/)?tmp/TraceAlong-fresh\.[A-Za-z0-9_-]+$"#, options: .regularExpression) != nil,
            lstat(home.path, &s) == 0, s.st_mode & S_IFMT == S_IFDIR, s.st_uid == geteuid(), s.st_mode & 0o077 == 0
        else { exit(2) }
        let tool = URL(fileURLWithPath: CommandLine.arguments[2])
        let app = home.appendingPathComponent("Library/Application Support/TraceAlongSpace")
        let store = try TraceStore(root: app)
        let mode = CommandLine.arguments[3]
        let fm = FileManager.default
        if mode == "minimal" {
            guard (try store.run("list", [:])["agents"] as? [Obj])?.isEmpty == true else { exit(2) }
            let specs: [Obj] = [
                ["client": "codex", "name": "A", "role": "write", "future": true],
                ["client": "workbuddy", "name": "B", "role": "read", "future": true],
            ]
            let saved = try store.run("registerAgents", ["entries": specs, "confirm": true])
            let ids = saved["added"] as! [String]
            print(String(decoding: try JSONSerialization.data(withJSONObject: ids), as: UTF8.self))
            return
        }
        if mode == "create" {
            guard (try store.run("list", [:])["agents"] as? [Obj])?.isEmpty == true else { exit(2) }
            for name in ["稿件", "知识", "技能/巡展"] {
                try fm.createDirectory(at: home.appendingPathComponent(name), withIntermediateDirectories: true)
            }
            try Data("巡展策划。提前复核运费。".utf8).write(to: home.appendingPathComponent("知识/巡展.md"))
            try Data("巡展导出前用阅读版复核。".utf8).write(to: home.appendingPathComponent("技能/巡展/SKILL.md"))
            let entries: [Obj] = ["codex", "claude", "cursor", "workbuddy", "mcp"].map { name in
                [
                    "client": name, "name": name, "role": name == "mcp" ? "read" : "write", "future": true,
                    "preferences": "先给结论",
                    "work": home.appendingPathComponent("稿件").path,
                    "knowledge": home.appendingPathComponent("知识").path,
                    "skills": home.appendingPathComponent("技能").path,
                ]
            }
            _ = try store.run("registerAgents", ["entries": entries, "confirm": true])
        }
        let list = try store.run("list", [:])
        let profiles = list["agents"] as! [Obj]
        if mode == "check" {
            guard profiles.count == 5, let project = (list["projects"] as? [Obj])?.first,
                let versions = project["versions"] as? [Obj], versions.count == 2,
                let files = versions.last?["files"] as? [Obj], files.count == 4
            else { throw Failure("lost checkpoint") }
            guard try store.run("verify", ["id": project["id"]!])["verified"] as? Int == 8 else { exit(1) }
            print("Two real batches validated from fresh workspace")
            return
        }
        var clients = Obj()
        for profile in profiles {
            let id = profile["id"] as! String
            let name = profile["client"] as! String
            let preview = try store.setupClient("previewClient", ["entry": id], home: home, helper: tool)
            guard preview["warning"] == nil else { throw Failure("invalid fixture preview") }
            if name != "mcp" {
                _ = try store.setupClient(
                    mode == "create" ? "installClient" : "detachClient",
                    ["entry": id, "receipt": preview["receipt"]!, "confirm": true], home: home, helper: tool)
            }
            clients[name] = preview["config"]
        }
        print(String(decoding: try JSONSerialization.data(withJSONObject: clients), as: UTF8.self))
    }
}
