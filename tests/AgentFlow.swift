import Foundation

@main struct AgentFlow {
    static func main() throws {
        setbuf(stdout, nil)
        let fm = FileManager.default
        let base = fm.temporaryDirectory.appendingPathComponent("TraceAlongTest-" + UUID().uuidString)
        try fm.createDirectory(at: base, withIntermediateDirectories: false)
        defer { try? fm.removeItem(at: base) }
        let home = base.appendingPathComponent("user", isDirectory: true)
        let store = try TraceStore(root: base.appendingPathComponent("library"))
        let tool = URL(fileURLWithPath: "/usr/bin/true")
        var count = 0
        func ok(_ result: @autoclosure () throws -> Bool, _ name: String) throws {
            guard try result() else { throw Failure("FAIL " + name) }
            count += 1
            print("PASS:", name)
        }
        func reject(_ name: String, _ f: () throws -> Obj) throws {
            do { _ = try f() } catch is Failure {
                try ok(true, name)
                return
            }
            throw Failure("allowed: " + name)
        }
        func folder(_ name: String) throws -> URL {
            let d = home.appendingPathComponent(name, isDirectory: true)
            try fm.createDirectory(
                at: d, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            return d
        }
        func put(_ content: String, _ path: URL) throws {
            try Data(content.utf8).write(to: path, options: .atomic)
        }
        let docs = try folder("知识库")
        let skills = try folder("技能")
        let work = try folder("工作稿")
        let relevant = docs.appendingPathComponent("巡展提案.md")
        try put("巡展提案先核对预算，再核实配套 PDF。", relevant)
        try put("巡展提案安排", try folder("技能/巡展").appendingPathComponent("SKILL.md"))
        try put("不应传入", skills.appendingPathComponent("other.md"))
        try put("不可见", docs.appendingPathComponent(".巡展提案.md"))
        try put("password: fake", docs.appendingPathComponent("巡展提案秘密.md"))
        try put("巡展提案越界", home.appendingPathComponent("outside.txt"))
        try fm.createSymbolicLink(
            at: docs.appendingPathComponent("link.md"),
            withDestinationURL: home.appendingPathComponent("outside.txt"))
        func spec(_ name: String, _ client: String, _ role: String) -> Obj {
            [
                "name": name, "client": client, "role": role, "future": true, "preferences": "结论前置",
                "work": work.path, "knowledge": docs.path, "skills": skills.path,
            ]
        }
        func connection(_ action: String, _ args: Obj) throws -> Obj {
            try store.setupClient(action, args, home: home, helper: tool)
        }
        let personal = try store.run("create", ["title": "个人日记", "note": "不可见"])
        let personalID = personal["id"] as! String
        let one = spec("甲", "codex", "team")
        let two = spec("乙", "claude", "write")
        let three = spec("丙", "cursor", "read")
        func add(_ specs: [Obj]) throws -> [String] {
            try store.run("registerAgents", ["entries": specs, "confirm": true])["added"] as! [String]
        }
        try reject("explicit permission required") { try store.run("registerAgents", ["entries": [one]]) }
        try reject("reject overlapping folders") {
            try store.run(
                "registerAgents",
                ["entries": [one.merging(["knowledge": work.path]) { _, new in new }], "confirm": true])
        }
        let ids = try add([one, two, three])
        let tokens = try ids.map { try store.connectionToken($0) }
        let t = try TraceStore(root: store.root)
        func call(_ client: Int, _ name: String, _ params: Obj = [:]) throws -> Obj {
            try t.agent(tokens[client], tool: name, args: params)
        }
        func contains(_ obj: Obj, _ key: String) throws -> Bool {
            String(decoding: try JSONSerialization.data(withJSONObject: obj), as: UTF8.self).contains(key)
        }
        try ok(try !contains(store.run("list", [:]), tokens[0]), "no key in desktop data")
        try ok(try call(0, "trace_status")["visibleCount"] as? Int == 0, "no old data by default")
        try reject("cannot access private case by ID") { try call(0, "trace_resume", ["projectID": personalID]) }
        try ok(try call(1, "trace_resume", ["query": "春季巡展提案"])["state"] as? String == "none", "new subject")
        try reject("read-only cannot start") { try call(2, "trace_start", ["topic": "新工作"]) }
        try reject("restricted new subject") { try call(1, "trace_start", ["topic": "密码记录"]) }
        let start = try call(0, "trace_start", ["topic": "春季巡展提案", "period": "2027-03"])
        let id = start["projectID"] as! String
        let revision = start["revision"] as! Int
        let dir = URL(fileURLWithPath: start["workdir"] as! String, isDirectory: true)
        try ok(
            dir.path.hasPrefix(work.resolvingSymlinksInPath().path + "/"),
            "working directory created under approved root")
        let ctx = start["context"] as! Obj
        try ok((ctx["references"] as! [Obj]).count == 2, "relevant knowledge and SKILL only")
        try ok(ctx["preferences"] as? String == "结论前置", "shared habits")
        try ok(
            try !contains(ctx, "不可见") && !contains(ctx, "越界") && !contains(ctx, "fake"),
            "skip linked, secret and hidden material")
        let hits = try call(0, "trace_lookup", ["query": "巡展"])["references"] as! [Obj]
        let ref = hits.first { $0["source"] as? String == "knowledge" }!["ref"] as! String
        try put("巡展提案已调整，请以新方案为准。", relevant)
        try ok(try contains(call(0, "trace_lookup", ["ref": ref]), "以新方案为准"), "live reference re-read")
        try fm.moveItem(at: relevant, to: base.appendingPathComponent("hidden.md"))
        try reject("removed reference not cached") { try call(0, "trace_lookup", ["ref": ref]) }
        let names = ["运输预算.csv", "提案.md", "提案.pdf", "出行说明.txt"]
        for n in names { try put("样例 " + n, dir.appendingPathComponent(n)) }
        let first: Obj = [
            "projectID": id, "revision": revision, "requestID": "first-1", "result": "初版已核对", "proof": "预算与阅读版",
            "next": "收到报价后更正", "outputs": names,
        ]
        let saved = try call(0, "trace_checkpoint", first)
        try ok(
            try call(0, "trace_resume", ["query": "春季巡展提案", "period": "2027年3月"])["projectID"] as? String == id,
            "normalized Chinese period")
        try ok((saved["delivery"] as? Obj)?["count"] as? Int == 4, "no UI: checkpoint and first batch")
        try ok(try call(0, "trace_checkpoint", first)["duplicate"] as? Bool == true, "request retry")
        let follow = try call(1, "trace_resume", ["query": "接着上次的春季巡展提案", "period": "2027-03"])
        try ok(
            follow["projectID"] as? String == id && (follow["latest"] as? Obj)?["count"] as? Int == 4,
            "cross client finds exact batch")
        try ok(try contains(follow, "收到报价后更正"), "handoff with proof")
        try ok(
            try call(1, "trace_resume", ["query": "继续"])["state"] as? String == "matched",
            "one visible unfinished case")
        try put("新版", dir.appendingPathComponent("提案.md"))
        func record(_ names: [String], _ req: String) throws -> Obj {
            let rev = try call(1, "trace_resume", ["projectID": id])["revision"]!
            return try call(
                1, "trace_checkpoint",
                [
                    "projectID": id, "revision": rev, "requestID": req, "result": "改稿", "proof": "新文件",
                    "outputs": names,
                ])
        }
        let flagged = try record(["提案.md"], "second-1")
        try ok(
            (flagged["delivery"] as? Obj)?["reviewRequired"] as? Bool == true && flagged["saved"] as? Bool == true,
            "progress and blocked delivery distinct")
        try ok(
            try (call(0, "trace_resume", ["projectID": id])["latest"] as! Obj)["needsReview"] as? [String] == [
                "提案.pdf"
            ], "another agent sees blocked dependency")
        try put("新的阅读版", dir.appendingPathComponent("提案.pdf"))
        let second = try record(["提案.md", "提案.pdf"], "second-2")
        try ok(
            try (call(0, "trace_resume", ["projectID": id])["latest"] as! Obj)["needsReview"] as? [String] == [],
            "review clears after resubmission")
        try ok((second["delivery"] as? Obj)?["carried"] as? Int == 2, "automatic partial carry")
        try ok(
            try (record(["提案.md"], "same-output")["delivery"] as? Obj)?["unchanged"] as? Bool == true,
            "no duplicate delivery")
        try fm.createSymbolicLink(
            at: dir.appendingPathComponent("link.md"), withDestinationURL: base.appendingPathComponent("hidden.md")
        )
        for blocked in ["../hidden.md", ".hidden.txt", "link.md", "secret.txt", "/file.pdf", "bad.sh"] {
            try reject("blocked non-output") {
                try record([blocked], blocked.hasPrefix("/") ? "absolute" : "block")
            }
        }
        let next = try call(1, "trace_start", ["topic": "春季巡展提案", "period": "2027-04"])
        try ok(
            next["created"] as? Bool == true && next["projectID"] as? String != id,
            "same title different period creates separately")
        try ok(
            try call(0, "trace_resume", ["query": "春季巡展提案"])["state"] as? String == "choose",
            "date ambiguity prompts")
        try ok(
            try call(0, "trace_resume", ["query": "继续"])["state"] as? String == "choose", "ambiguous continuation")
        let outside = try add([spec("丁", "mcp", "write")])[0]
        let newer = try store.connectionToken(outside)
        try ok(
            try store.agent(newer, tool: "trace_status", args: [:])["visibleCount"] as? Int == 0,
            "new profile never inherits previous cases")
        _ = try store.run("members", ["id": id, "members": [ids[0], outside], "confirm": true])
        try reject("removed participant blocked immediately") { try call(1, "trace_resume", ["projectID": id]) }
        try ok(
            try store.agent(newer, tool: "trace_resume", args: ["projectID": id])["state"] as? String == "matched",
            "explicit exception")
        _ = try store.run("toggleAgent", ["entry": ids[0]])
        try reject("paused long entry") { try call(0, "trace_status") }
        _ = try store.run("toggleAgent", ["entry": ids[0]])
        let codex = try folder(".codex")
        let toml = codex.appendingPathComponent("config.toml")
        let rules = codex.appendingPathComponent("AGENTS.md")
        try put("# own configuration\n", toml)
        try put("只保留我的规则", rules)
        func install(_ k: Int, _ undo: Bool = false) throws -> Obj {
            let preview = try connection("previewClient", ["entry": ids[k]])
            return try connection(
                undo ? "detachClient" : "installClient",
                ["entry": ids[k], "confirm": true, "receipt": preview["receipt"] ?? ""])
        }
        try reject("no blind install") { try connection("installClient", ["entry": ids[0], "confirm": true]) }
        _ = try install(0)
        try ok(try String(contentsOf: rules, encoding: .utf8).contains("trace_resume"), "Codex agent rules active")
        try ok(
            try !String(contentsOf: toml, encoding: .utf8).contains(tokens[0]),
            "client config has no embedded token")
        _ = try install(0, true)
        try ok(
            try String(contentsOf: toml, encoding: .utf8) == "# own configuration\n"
                && String(contentsOf: rules, encoding: .utf8) == "只保留我的规则", "undo byte identical")
        let trust = "[projects.\"/tmp/TraceAlong\"]\ntrust_level = \"trusted\"\n"
        try put(trust, toml)
        _ = try install(0)
        try ok(try String(contentsOf: toml, encoding: .utf8).hasPrefix(trust), "installer checkout path allowed")
        _ = try install(0, true)
        try ok(try String(contentsOf: toml, encoding: .utf8) == trust, "preserve project trust settings")
        for collision in ["[ mcp_servers . \"tracealong\" ]\n", "mcp_servers={ }\n", "[mcp_servers.tracealong.env]\n"] {
            try put(collision, toml)
            try reject("protect existing MCP definitions") { try install(0) }
            try ok(try String(contentsOf: toml, encoding: .utf8) == collision, "MCP definition untouched")
        }
        try put("", toml)
        _ = try install(0)
        _ = try install(0, true)
        try ok(try Data(contentsOf: toml).isEmpty, "restore empty configuration")
        _ = try install(1)
        try ok(
            fm.fileExists(atPath: home.appendingPathComponent(".claude/skills/tracealong/SKILL.md").path),
            "claude skill")
        _ = try install(1, true)
        _ = try install(2)
        let changed = home.appendingPathComponent(".cursor/skills/tracealong/SKILL.md")
        try put("本地改动", changed)
        try reject("hand edits protected on detach") { try install(2, true) }
        try ok(try String(contentsOf: changed, encoding: .utf8) == "本地改动", "local change kept")
        _ = try store.run("forgetAgent", ["entry": ids[2]])
        try reject("revoked long entry") { try call(2, "trace_status") }
        try ok(!fm.fileExists(atPath: try store.keyPath(ids[2]).path), "revoked entry key removed")
        print("Agent flow PASS:", count)
    }
}
