import Foundation

@main
struct IntegrationChecks {
    static func main() throws {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent("TraceAlong-" + UUID().uuidString)
        try fm.createDirectory(at: dir, withIntermediateDirectories: false)
        defer { try? fm.removeItem(at: dir) }
        let root = dir.appendingPathComponent("data")
        let t = try TraceStore(root: root)
        var count = 0
        func check(_ test: @autoclosure () throws -> Bool, _ name: String) throws {
            guard try test() else { throw Failure("FAIL: " + name) }
            count += 1
            print("PASS:", name)
        }
        func deny(_ name: String, _ action: () throws -> Obj) throws {
            do { _ = try action() } catch is Failure {
                try check(true, name)
                return
            }
            throw Failure("accepted invalid request: " + name)
        }
        func first(_ result: Obj) -> Obj { (result["projects"] as! [Obj])[0] }
        func contains(_ x: Any, _ key: String) throws -> Bool {
            let b = try JSONSerialization.data(withJSONObject: x, options: .withoutEscapingSlashes)
            return String(decoding: b, as: UTF8.self).contains(key)
        }
        let r = try t.run("create", ["title": "巡展月报", "note": "PRIVATE-NOTE", "cover": 1])
        let id = r["id"] as! String
        func call(_ name: String, _ arg: Obj = [:]) throws -> Obj {
            try t.run(name, ["id": id].merging(arg) { _, new in new })
        }
        func now() throws -> Obj { try first(call("list")) }
        func rev() throws -> Int { try now()["revision"] as! Int }
        func savePlan(_ args: Obj) throws -> Obj {
            var a = args
            let plan = try call("plan", args)
            a["planID"] = plan["planID"]
            return a
        }
        func text(_ name: String, _ body: String) throws -> String {
            let file = dir.appendingPathComponent(name)
            try Data(body.utf8).write(to: file, options: .atomic)
            return file.path
        }
        let x = try text("预算.csv", "运输,9600")
        let slide = try text("提案.pptx", "提案金额 9600")
        let pdf = try text("提案.pdf", "阅读版 9600")
        let info = try text("出行说明.txt", "请提前一小时到场")
        let a: Obj = ["base": 0, "paths": [x, slide, pdf, info], "note": "sensitive history"]
        let preview = try savePlan(a)
        _ = try text("预算.csv", "运输,7700")
        try deny("preview invalidated after file replacement") { try call("save", preview) }
        _ = try text("预算.csv", "运输,9600")
        _ = try call("save", savePlan(a))
        _ = try call("links", ["links": [["source": "预算.csv", "target": "提案.pptx"]]])
        try deny("derived PDF relation participates in cycle check") {
            try call("links", ["links": [["source": "提案.pdf", "target": "提案.pptx"]]])
        }
        try deny("invalid relationship") { try call("links", ["links": [["source": "提案.pdf", "target": "未知"]]]) }
        _ = try call("watch", ["paths": [x]])
        func watch() throws -> Obj { (try now()["watches"] as! [Obj])[0] }
        try check(try watch()["state"] as? String == "same", "watch baseline")
        let w = try watch()["id"] as! String
        // No scan between preview and edit; stale carries must still be rejected.
        _ = try text("出行说明.txt", "出行时间改为提前两小时")
        let pendingCarry: Obj = ["base": 1, "paths": [info], "carry": ["预算.csv", "提案.pptx", "提案.pdf"]]
        let beforeChange = try savePlan(pendingCarry)
        _ = try text("预算.csv", "运输,12800")
        try deny("changed monitored source during carry preview") { try call("save", beforeChange) }
        try deny("live changes noticed even before timer fires") { try call("save", savePlan(pendingCarry)) }
        _ = try call("scan")
        try check(try watch()["state"] as? String == "changed", "changed original detected")
        try check(try (watch()["shots"] as! [Obj]).count == 2, "automatic second snapshot")
        _ = try call("scan")
        try check(try (watch()["shots"] as! [Obj]).count == 2, "identical scan creates no duplicate")
        try check(
            try Set(now()["review"] as! [String]) == Set(["预算.csv", "提案.pptx", "提案.pdf"]), "transitive impact")
        try check(try (now()["versions"] as! [Obj]).count == 1, "backup never changes delivery")
        let b: Obj = ["base": 1, "paths": [x], "carry": ["提案.pptx", "提案.pdf", "出行说明.txt"]]
        let report = try call("plan", b)["review"] as! Obj
        try check(
            report["affected"] as! [String] == ["提案.pptx", "提案.pdf"], "only downstream files require review")
        try deny("stale cross-use carry without reason") { try call("save", savePlan(b)) }
        try deny("silent omission") { try call("save", savePlan(["base": 1, "paths": [x]])) }
        _ = try text("提案.pptx", "提案金额 12800")
        _ = try text("提案.pdf", "阅读版 12800")
        let verified = try savePlan(["base": 1, "paths": [x, slide, pdf], "carry": ["出行说明.txt"]])
        _ = try call("save", verified)
        _ = try call("scan")
        try check(try (now()["review"] as! [String]).isEmpty, "current selected originals cleared")
        try check(try call("verify")["verified"] as? Int == 10, "verify both versions and two backups")
        let recovered =
            try call("recover", ["number": 1, "watch": w, "directory": dir.path])["restored"] as! String
        try check(
            try String(contentsOfFile: recovered + "/预算.csv", encoding: .utf8) == "运输,9600",
            "earlier automatic backup restores separately")
        try fm.moveItem(atPath: x, toPath: x + ".moved")
        _ = try call("scan")
        try check(try watch()["state"] as? String == "missing", "moved source reported missing")
        _ = try call("watchMode", ["watch": w])
        try check(try watch()["enabled"] as? Bool == false, "manual pause")
        _ = try text("预算.csv", "运输,18900")
        _ = try call("scan")
        try check(try (watch()["shots"] as! [Obj]).count == 2, "no automatic backup after pause")
        _ = try call("watchMode", ["watch": w])
        try check(try (watch()["shots"] as! [Obj]).count == 3, "re-enable protection")
        try check(
            try t.cardText(URL(fileURLWithPath: info))["content"] as? String == "出行时间改为提前两小时", "inert card import")
        try deny("reject binary card input") { try t.cardText(URL(fileURLWithPath: slide)) }
        let symlink = dir.appendingPathComponent("Alias")
        try fm.createSymbolicLink(atPath: symlink.path, withDestinationPath: x)
        try deny("watch denies symlink") { try call("watch", ["paths": [symlink.path]]) }
        _ = try call("share", ["summary": "仅共享巡展进展"])
        func grant(_ name: String, _ role: String, _ files: Bool = false) throws -> (String, String) {
            let result = try call("grant", ["name": name, "role": role, "filenames": files, "confirm": true])
            return (result["grant"] as! String, result["token"] as! String)
        }
        let (a1, s1) = try grant("甲", "team", true)
        let (_, s2) = try grant("乙", "team")
        let (_, s3) = try grant("丙", "read")
        func ai(_ token: String, _ tool: String = "trace_resume", _ args: Obj = [:]) throws -> Obj {
            try t.agent(token, tool: tool, args: args)
        }
        try deny("token required") { try ai("") }
        try check(try !contains(now(), s1), "desktop has no tokens after creation")
        try check(
            try !String(contentsOf: root.appendingPathComponent("index.json"), encoding: .utf8).contains(s1),
            "token not stored")
        let reply = try ai(s3)
        for word in ["PRIVATE-NOTE", "预算.csv", "sensitive history", "出行说明", "12800", x, "digest"] {
            try check(try !contains(reply, word), "no private details in minimal projection")
        }
        try check(try contains(ai(s1), "预算.csv"), "filenames only when granted")
        try check(try !contains(ai(s1), x), "never share absolute source path")
        _ = try call("card", ["kind": "habit", "title": "排版", "text": "每页只放一个主题", "audiences": [a1]])
        try check(try contains(ai(s1, "trace_context"), "每页只放一个主题"), "scoped card")
        try check(try !contains(ai(s2, "trace_context"), "排版"), "other agent excluded")
        let (_, s4) = try grant("丁", "write")
        try check(try !contains(ai(s4, "trace_context"), "排版"), "later client does not inherit")
        try deny("duplicate skill or preference") {
            try call("card", ["kind": "habit", "title": "排版", "text": "mutate", "audiences": []])
        }
        let prev = try rev()
        let cp: Obj = [
            "revision": prev, "requestID": "A-01", "result": "核对预算", "proof": "工作表核对", "next": "检查 PDF",
        ]
        try deny("read-only checkpoint") { try ai(s3, "trace_checkpoint", cp) }
        let receipt = try ai(s1, "trace_checkpoint", cp)
        try check(receipt["saved"] as? Bool == true, "append receipt")
        try check(try ai(s1, "trace_checkpoint", cp)["duplicate"] as? Bool == true, "idempotent retry")
        try deny("other client stale write") { try ai(s2, "trace_checkpoint", cp) }
        try deny("owner stale edit") { try call("edit", ["revision": prev, "note": "旧值"]) }
        try check(try contains(ai(s2), "核对预算"), "another agent can resume")
        let entry = (try now()["log"] as! [Obj]).last!
        _ = try call("hideEvent", ["event": entry["id"]!])
        try check(try !contains(ai(s2, "trace_history"), "核对预算"), "withdraw shared event")
        let ownerTask: Obj = ["grant": a1, "title": "本地分配", "files": ["表格/数据.csv"]]
        _ = try call("assign", ownerTask)
        try deny("manual duplicate claim") { try call("assign", ownerTask) }
        let owned = (try ai(s1, "trace_assignments")["active"] as! [Obj])[0]
        try check(owned["mine"] as? Bool == true, "owner assignment received")
        _ = try call("endJob", ["job": owned["id"]!])
        try deny("non-team cannot operate") { try ai(s4, "trace_assignments") }
        let claim = try ai(
            s1, "trace_claim",
            ["revision": rev(), "title": "更新金额", "files": ["data/report.csv"], "writes": ["amount"]])
        let task = (claim["assignment"] as! Obj)["id"] as! String
        try check(claim["claimed"] as? Bool == true, "claim accepted")
        for input: Obj in [
            ["files": ["Data/Report.csv"]], ["files": ["other.csv"], "uses": ["amount"]],
            ["files": ["z.csv"], "after": [task]],
        ] {
            var args = input
            args["title"] = "另一分工"
            args["revision"] = try rev()
            try check(try ai(s2, "trace_claim", args)["claimed"] as? Bool == false, "overlap or dependency")
        }
        try deny("path traversal in assignment") {
            try ai(s1, "trace_claim", ["title": "禁止", "revision": rev(), "files": ["../foo"]])
        }
        try deny("foreign claim") { try ai(s2, "trace_release", ["id": task, "revision": rev()]) }
        try deny("mandatory preflight") {
            try ai(s1, "trace_finish", ["id": task, "revision": rev(), "message": "OK"])
        }
        _ = try ai(s1, "trace_preflight", ["id": task, "revision": rev()])
        _ = try call("record", ["result": "补充数据"])
        try deny("stale preflight") {
            try ai(s1, "trace_finish", ["id": task, "revision": rev(), "message": "OK"])
        }
        _ = try ai(s1, "trace_preflight", ["id": task, "revision": rev()])
        _ = try ai(s1, "trace_finish", ["id": task, "revision": rev(), "message": "OK"])
        let ready = try ai(
            s2, "trace_claim", ["revision": rev(), "title": "补充说明", "files": ["data/report.csv"], "after": [task]])
        try check(ready["claimed"] as? Bool == true, "dependency finished")
        _ = try call("revoke", ["grant": a1])
        try deny("revoke on open service") { try ai(s1) }
        _ = try call("edit", ["done": true])
        let round = try now()["round"] as! Int
        try check(try ai(s2)["completed"] as? Bool == true, "read completed does not reopen")
        try deny("agent cannot reopen") {
            try ai(s2, "trace_checkpoint", ["result": "no", "proof": "no", "requestID": "no", "revision": rev()])
        }
        _ = try call("edit", ["done": false])
        try check(try now()["round"] as? Int == round + 1, "new round")
        _ = try call(
            "save",
            savePlan([
                "base": 2, "paths": [x], "carry": ["提案.pptx", "提案.pdf", "出行说明.txt"],
                "confirmation": "材料采用上一期报价，核过不受影响",
            ]))
        try check(try (now()["versions"] as! [Obj]).count == 3, "local delivery after revocation")
        let exportPath = try call("export", ["directory": dir.path])["restored"] as! String
        let manifest = try String(contentsOfFile: exportPath + "/TraceAlong.json", encoding: .utf8)
        try check(
            !manifest.contains(x) && !manifest.contains(s2) && !manifest.contains(sha(Data(s2.utf8))),
            "no grant token or watcher path in transfer")
        let fresh = try TraceStore(root: dir.appendingPathComponent("other"))
        let entry2 = try first(fresh.run("import", ["directory": exportPath]))
        let other = entry2["id"] as! String
        try check(other != id && (entry2["versions"] as! [Obj]).count == 3, "portable import changes identity")
        try check((entry2["grants"] as! [Obj]).isEmpty, "no inherited grants")
        try check((entry2["watches"] as! [Obj]).first?["enabled"] as? Bool == false, "import not bound")
        try check(try fresh.run("verify", ["id": other])["verified"] as? Int == 15, "transfer verifies all bytes")
        try deny("duplicate import") { try fresh.run("import", ["directory": exportPath]) }
        let legacy = dir.appendingPathComponent("v1")
        try fm.createDirectory(at: legacy, withIntermediateDirectories: false)
        let index = try t.readIndex()
        let snap = index.projects[0].versions[0]
        var old = Project(
            id: UUID().uuidString, title: "旧稿", note: "", updated: utc(), done: false, cover: 1, versions: [snap])
        old.details = nil
        let legacyData = try JSONEncoder().encode(Index(format: 1, projects: [old]))
        try legacyData.write(to: legacy.appendingPathComponent("index.json"))
        try fm.copyItem(at: t.storage(snap), to: legacy.appendingPathComponent(snap.storage.uuidString))
        let migrated = try first(fresh.run("legacy", ["directory": legacy.path]))
        try check((migrated["versions"] as! [Obj]).count == 1, "0.1 library migration")
        try check(
            try Data(contentsOf: legacy.appendingPathComponent("index.json")) == legacyData,
            "legacy index unchanged")
        try deny("duplicate legacy import") { try fresh.run("legacy", ["directory": legacy.path]) }
        _ = try call("archive")
        try deny("archive revokes clients") { try ai(s2) }
        _ = try call("archive")
        try check(try (now()["grants"] as! [Obj]).isEmpty, "restore project stays unshared")
        _ = try call("unbind", ["watch": w])
        try check(try watch()["bound"] as? Bool == false, "detach source")
        let broken = dir.appendingPathComponent("damaged")
        try fm.copyItem(atPath: exportPath, toPath: broken.path)
        try Data("different".utf8).write(
            to: broken.appendingPathComponent(snap.storage.uuidString).appendingPathComponent("预算.csv"))
        let blank = try TraceStore(root: dir.appendingPathComponent("blank"))
        try deny("tampered backup not imported") { try blank.run("import", ["directory": broken.path]) }
        try check(try (blank.run("list", [:])["projects"] as! [Obj]).isEmpty, "whole transfer rolled back")
        let clean = try TraceStore(root: dir.appendingPathComponent("quota"))
        let protectedFile = try text("保护演练.txt", "0")
        let pid = try clean.run("create", ["title": "容量检查"])["id"] as! String
        let session = try first(clean.run("watch", ["id": pid, "paths": [protectedFile]]))
        let wid = (session["watches"] as! [Obj])[0]["id"] as! String
        for n in 1...30 {
            try Data(String(n).utf8).write(to: URL(fileURLWithPath: protectedFile), options: .atomic)
            _ = try clean.run("scan", [:])
        }
        let stopped = (try first(clean.run("list", [:]))["watches"] as! [Obj])[0]
        try check(
            stopped["state"] as? String == "limit" && (stopped["shots"] as! [Obj]).count == 30,
            "automatic backup pauses at limit")
        try deny("continuation needs acknowledgment") {
            try clean.run("continueWatch", ["id": pid, "watch": wid])
        }
        let resumed =
            (try first(clean.run("continueWatch", ["id": pid, "watch": wid, "acknowledge": true]))["watches"]
            as! [Obj])[0]
        try check((resumed["shots"] as! [Obj]).count == 31, "retain earlier backups on explicit continuation")
        print("Integration PASS:", count)
    }
}
