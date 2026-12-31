import Foundation

extension TraceStore {
    func closeClaims(_ p: inout Project, grant: String?) {
        for k in p.extra.jobs.indices
        where p.extra.jobs[k].state == "active" && (grant == nil || grant == p.extra.jobs[k].principal) {
            p.extra.jobs[k].state = "released"
            p.extra.jobs[k].updated = utc()
        }
    }

    private func declarations(_ args: Obj, _ name: String, paths: Bool = false) throws -> [String] {
        guard let strings = (args[name] ?? [String]()) as? [String], strings.count <= 32 else {
            throw Failure("单类声明最多 32 项。")
        }
        var seen = Set<String>()
        var valid = [String]()
        for raw in strings {
            let val = try checkedText(raw, 200, required: true, single: true)
            let components = val.components(separatedBy: "/")
            guard !val.hasPrefix("~"), !val.contains(":"), !val.contains("\\"),
                !components.contains(where: { $0 == ".." || $0 == "." || $0.isEmpty }),
                paths || components.count == 1
            else {
                throw Failure("请使用具体相对文件名或字段名，不接受目录跳转和绝对路径。")
            }
            if seen.insert(fold(val)).inserted { valid.append(val) }
        }
        return valid
    }

    func team(_ p: inout Project, _ g: Access, tool: String, args: Obj, byOwner: Bool = false) throws -> Obj {
        guard g.role == "team" else { throw Failure("此入口没有协作权限。") }
        let now = Date().timeIntervalSince1970
        let jobs = p.extra.jobs
        func live(_ job: Assignment) -> Bool { job.state == "active" && job.expires > now }
        func summary(_ job: Assignment) -> Obj {
            [
                "id": job.id, "mine": job.principal == g.id, "title": job.title, "author": job.author,
                "files": job.files, "writes": job.writes, "uses": job.uses, "after": job.after,
                "expires": utc(Date(timeIntervalSince1970: job.expires)),
                "state": job.state == "active" && !live(job) ? "expired" : job.state,
                "message": job.message, "updated": job.updated,
            ]
        }
        if tool == "trace_assignments" {
            return [
                "active": jobs.filter(live).map(summary),
                "history": jobs.filter { !live($0) }.suffix(20).map(summary),
                "notice": "协作只核对参与入口的声明，不会锁住磁盘或授权改文件。",
            ]
        }
        func conflicts(_ plan: Assignment) -> [Obj] {
            let files = Set(plan.files.map(fold))
            let writes = Set(plan.writes.map(fold))
            let uses = Set(plan.uses.map(fold))
            var hits = [Obj]()
            for job in jobs where live(job) && job.id != plan.id {
                let same = files.intersection(job.files.map(fold))
                let risk = writes.intersection((job.writes + job.uses).map(fold)).union(
                    uses.intersection(job.writes.map(fold)))
                if !same.isEmpty || !risk.isEmpty {
                    hits.append([
                        "id": job.id, "owner": job.author, "files": same.sorted(), "fields": risk.sorted(),
                    ])
                }
            }
            return hits
        }
        if tool == "trace_check" || tool == "trace_claim" {
            let plan = Assignment(
                title: try checkedText(args["title"], 120, required: true, single: true),
                principal: g.id, author: g.name, files: try declarations(args, "files", paths: true),
                writes: try declarations(args, "writes"), uses: try declarations(args, "uses"),
                after: try declarations(args, "after"),
                state: "active", expires: now + 1800, message: "")
            guard !plan.files.isEmpty || !plan.writes.isEmpty else { throw Failure("请声明要改的文件或字段。") }
            let blocks = conflicts(plan)
            let waiting = plan.after.filter { id in
                !jobs.contains(where: { $0.id == id && $0.state == "finished" })
            }
            var answer: Obj = [
                "conflicts": blocks, "waiting": waiting, "available": blocks.isEmpty && waiting.isEmpty && !p.done,
                "claimed": false, "notice": "这不是磁盘锁或业务授权。修改前请调用 trace_preflight。",
            ]
            if tool == "trace_check" || !blocks.isEmpty || !waiting.isEmpty { return answer }
            try checkRevision(p, args)
            guard jobs.filter(live).count < 64 else { throw Failure("活动分工过多，请先交回。") }
            p.extra.jobs.append(plan)
            p.log(
                "claim", (byOwner ? "分配给 " + g.name + " · " : "登记分工 · ") + plan.title,
                author: byOwner ? "本人" : g.name)
            answer["claimed"] = true
            answer["assignment"] = summary(plan)
            return answer
        }
        try checkRevision(p, args)
        guard let k = jobs.firstIndex(where: { $0.id == args["id"] as? String && $0.principal == g.id }),
            live(jobs[k])
        else {
            throw Failure("分工已过期、已交回或不属于此入口。")
        }
        var job = jobs[k]
        var receipt: Obj = ["id": job.id]
        switch tool {
        case "trace_preflight":
            guard conflicts(job).isEmpty else { throw Failure("分工存在重叠，请先协调。") }
            job.expires = now + 1800
            job.checkedRevision = p.extra.revision + 1
            p.log("check", "复核分工 · " + job.title, author: g.name)
            receipt["checked"] = true
            receipt["expires"] = utc(Date(timeIntervalSince1970: job.expires))
        case "trace_release":
            job.state = "released"
            p.log("release", "解除分工 · " + job.title, author: g.name)
        case "trace_finish":
            guard job.checkedRevision == p.extra.revision else { throw Failure("请先核对最新进展并重新执行 trace_preflight。") }
            job.message = try checkedText(args["message"], 800, required: true)
            job.state = "finished"
            p.log("finish", "交回分工 · " + job.title, proof: job.message, author: g.name)
        default: throw Failure("不支持的协作操作。")
        }
        job.updated = utc()
        p.extra.jobs[k] = job
        receipt["state"] = job.state
        return receipt
    }
}
