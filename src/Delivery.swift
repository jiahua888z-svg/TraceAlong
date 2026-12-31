import Foundation

extension TraceStore {
    struct Candidate {
        var part: Part
        var url: URL
    }

    // Both explicit references and the common same-basename Office -> PDF relation
    // are hints. Never infer that a file's contents are semantically correct.
    func edges(_ project: Project, _ other: [String] = []) -> [Link] {
        var result = project.extra.links
        let names = Set((project.versions.last?.files.map(\.name) ?? []) + other)
        let editable = [
            "ppt", "pptx", "key", "doc", "docx", "pages", "xls", "xlsx", "numbers", "md", "odt", "odp", "ods",
        ]
        for name in names.sorted() {
            let file = name as NSString
            guard editable.contains(file.pathExtension.lowercased()) else { continue }
            let render = fold(file.deletingPathExtension + ".pdf")
            if let pdf = names.first(where: { fold($0) == render }) {
                let link = Link(source: name, target: pdf)
                if !result.contains(link) { result.append(link) }
            }
        }
        return result
    }

    func setLinks(_ p: inout Project, _ args: Obj) throws {
        guard let rows = args["links"] as? [Obj], rows.count <= 256, let v = p.versions.last else {
            throw Failure("请先保存一批文件，最多可登记 256 条引用。")
        }
        let names = Set(v.files.map(\.name))
        var links = [Link]()
        for item in rows {
            guard let a = item["source"] as? String, let b = item["target"] as? String,
                names.contains(a), names.contains(b), a != b
            else { throw Failure("请选取两份不同的现有成果。") }
            let link = Link(source: a, target: b)
            if !links.contains(link) { links.append(link) }
        }
        p.extra.links = links
        let graph = edges(p)
        for l in links {
            guard !reach(graph, from: [l.target]).contains(l.source) else { throw Failure("引用关系会绕回原文件，请检查方向。") }
        }
        p.log("links", "更新文件引用关系 · \(links.count) 条")
    }

    func reach(_ links: [Link], from seeds: Set<String>) -> Set<String> {
        var queue = Array(seeds)
        var seen = seeds
        let adjacency = Dictionary(grouping: links, by: \.source)
        while let node = queue.popLast() {
            for edge in adjacency[node] ?? [] where seen.insert(edge.target).inserted {
                queue.append(edge.target)
            }
        }
        return seen
    }

    func pending(_ p: Project) -> [String] {
        let watch = p.extra.watches.filter {
            $0.enabled && ["changed", "missing", "limit", "failed"].contains($0.state)
        }
        let seeds = Set(watch.map(\.name))
        var names = reach(edges(p), from: seeds)
        if let outstanding = p.extra.pendingFiles { names.formUnion(outstanding) }
        return p.versions.last?.files.map(\.name).filter { names.contains($0) } ?? []
    }

    // A copy that was explicitly selected for monitoring may change between
    // periodic scans. Bind the preview to its *current* fingerprint as well.
    private func observed(_ p: Project, _ parts: [Part]) -> [String: String] {
        let names = Set(parts.map(\.name) + (p.versions.last?.files.map(\.name) ?? []))
        var observations = [String: String]()
        for w in p.extra.watches where w.enabled && names.contains(w.name) {
            let hash = try? digest(watchedFile(w)).1
            observations[w.name] = hash ?? "unavailable"
        }
        return observations
    }

    func review(_ p: Project, _ parts: [Part], observed: [String: String]) -> Review {
        let prior = p.versions.last?.files ?? []
        let old = Dictionary(uniqueKeysWithValues: prior.map { ($0.name, $0.hash) })
        let present = Dictionary(uniqueKeysWithValues: parts.map { ($0.name, $0.hash) })
        let changed = parts.filter { old[$0.name] != $0.hash }.map(\.name)
        let removed = prior.filter { present[$0.name] == nil }.map(\.name)
        let pending = observed.keys.filter { observed[$0] != present[$0] }.sorted()
        let src = Set(changed + removed + pending)
        let graph = edges(p, parts.map(\.name))
        let related = reach(graph, from: src)
        let edgesToReview = graph.filter { related.contains($0.source) }
        let risk = Set(edgesToReview.map(\.target)).union(pending)
        let affected = parts.filter {
            pending.contains($0.name) || (risk.contains($0.name) && old[$0.name] == $0.hash)
        }.map(\.name)
        var reasons = edgesToReview.map { "\($0.source) → \($0.target)" }
        for w in pending { reasons.append(w + " · 原件有变化或状态待确认") }
        return Review(changed: changed, affected: affected, removed: removed, reasons: reasons, confirmation: "")
    }

    func candidates(_ p: Project, _ args: Obj) throws -> [Candidate] {
        let v = p.versions.last
        guard !p.done && !p.extra.archived else { throw Failure("请先重新打开事项。") }
        guard args["base"] as? Int == (v?.number ?? 0) else { throw Failure("有新版本，请刷新后核对。") }
        guard let paths = (args["paths"] ?? [String]()) as? [String],
            let carry = (args["carry"] ?? [String]()) as? [String],
            paths.count + carry.count > 0, paths.count + carry.count <= 200
        else {
            throw Failure("每批请选择 1 到 200 份文件。")
        }
        var selected = [Candidate]()
        var seen = Set<String>()
        for (i, path) in (paths + carry).enumerated() {
            let url: URL
            let part: Part
            if i < paths.count {
                url = try external(path)
                let name = try checkedName(url.lastPathComponent)
                let (size, hash) = try digest(url)
                part = Part(name: name, size: size, hash: hash, carried: false)
            } else {
                let name = try checkedName(path)
                guard let prev = v, let old = prev.files.first(where: { $0.name == name }) else {
                    throw Failure("找不到要沿用的留存文件。")
                }
                url = try storage(prev).appendingPathComponent(name)
                guard try digest(url) == (old.size, old.hash) else { throw Failure("上版文件未通过校验。") }
                part = Part(name: name, size: old.size, hash: old.hash, carried: true)
            }
            guard seen.insert(fold(part.name)).inserted else {
                throw Failure("「\(part.name)」重名，请区分文件或取消沿用。")
            }
            selected.append(Candidate(part: part, url: url))
        }
        if let prior = v?.files, prior.count == selected.count,
            prior.allSatisfy({ f in
                selected.contains {
                    $0.part.name == f.name && $0.part.hash == f.hash && $0.part.size == f.size
                }
            })
        {
            throw Failure("整批内容与上版相同，未新增版本。只写进展请用工作记录。")
        }
        return selected
    }

    func fingerprint(_ p: Project, _ parts: [Part], _ report: Review, _ observed: [String: String]) throws
        -> String
    {
        struct Plan: Encodable {
            let id: String
            let revision: Int
            let parts: [Part]
            let report: Review
            let observations: [String: String]
        }
        let enc = JSONEncoder()
        enc.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return sha(
            try enc.encode(
                Plan(id: p.id, revision: p.extra.revision, parts: parts, report: report, observations: observed)))
    }

    func plan(_ p: Project, _ args: Obj) throws -> Obj {
        let parts = try candidates(p, args).map(\.part)
        let seen = observed(p, parts)
        let r = review(p, parts, observed: seen)
        return [
            "planID": try fingerprint(p, parts, r, seen), "review": try jsonObject(r),
            "files": try jsonObject(parts),
        ]
    }

    func addVersion(_ p: Project, _ args: Obj, staged: inout [URL]) throws -> Snapshot {
        let selected = try candidates(p, args)
        let parts = selected.map(\.part)
        let seen = observed(p, parts)
        var report = review(p, parts, observed: seen)
        guard let planID = args["planID"] as? String, try fingerprint(p, parts, report, seen) == planID else {
            throw Failure("预览已变，请重新核对本次文件与引用关系。")
        }
        let note = try checkedText(args["note"])
        report.confirmation = try checkedText(args["confirmation"], 500)
        if !report.affected.isEmpty && report.confirmation.isEmpty {
            throw Failure("请更新受影响的成果，或填写确认使用当前文件的依据。")
        }
        if !report.removed.isEmpty && args["confirmRemoval"] as? Bool != true {
            throw Failure("请确认从本版移除的文件，历史版本会保留。")
        }
        let (key, dir) = try stage(&staged)
        for c in selected {
            _ = try copy(c.url, into: dir, expected: c.part)
        }
        for c in selected where !c.part.carried {
            guard try digest(external(c.url.path)) == (c.part.size, c.part.hash) else {
                throw Failure("复制过程中原件发生变化，未保存此批。")
            }
        }
        guard seen == observed(p, parts) else { throw Failure("受保护的原件已变化，请重新核对。") }
        return Snapshot(
            number: p.versions.count + 1, date: utc(), note: note, files: parts, storage: key,
            originalTitle: p.title, projectNote: p.note, round: p.extra.round, review: report)
    }

    func verify(_ p: Project) throws -> Int {
        var count = 0
        let entries =
            p.versions.map { ($0.storage, $0.files) }
            + p.extra.watches.flatMap { $0.shots.map { ($0.storage, [$0.file]) } }
        for (key, files) in entries {
            let dir = root.appendingPathComponent(key.uuidString, isDirectory: true)
            try checkFolder(dir)
            for f in files {
                let url = try dir.appendingPathComponent(checkedName(f.name))
                guard try digest(url) == (f.size, f.hash) else { throw Failure("「\(f.name)」校验失败，未改动。") }
                count += 1
            }
        }
        return count
    }

    func restore(_ p: Project, _ args: Obj, backup: Bool) throws -> URL {
        guard let n = args["number"] as? Int, n >= 1, let path = args["directory"] as? String else {
            throw Failure("请选择版本与恢复位置。")
        }
        let parent = try external(path)
        try checkFolder(parent)
        let suffix = String(UUID().uuidString.prefix(12))
        let tmp = parent.appendingPathComponent(".tracealong-" + suffix, isDirectory: true)
        let dest = parent.appendingPathComponent(
            "TraceAlong-\(backup ? "备份" : "第")\(n)版-" + suffix, isDirectory: true)
        try fm.createDirectory(at: tmp, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        defer { try? fm.removeItem(at: tmp) }
        if backup {
            guard let w = p.extra.watches.first(where: { $0.id == args["watch"] as? String }), n <= w.shots.count
            else {
                throw Failure("找不到所选备份。")
            }
            let shot = w.shots[n - 1]
            let dir = root.appendingPathComponent(shot.storage.uuidString, isDirectory: true)
            try checkFolder(dir)
            _ = try copy(dir.appendingPathComponent(shot.file.name), into: tmp, expected: shot.file)
        } else {
            guard n <= p.versions.count else { throw Failure("找不到所选版本。") }
            let v = p.versions[n - 1]
            try restoreVersion(v, to: tmp, withManifest: true)
        }
        try fm.moveItem(at: tmp, to: dest)
        return dest
    }

    func restoreVersion(_ v: Snapshot, to tmp: URL, withManifest: Bool) throws {
        let dir = try storage(v)
        var log = [
            "事项　" + v.originalTitle, "第 \(v.round ?? 1) 轮 · 第 \(v.number) 版　" + v.date,
            "当时的进展　" + v.projectNote, "留版说明　" + v.note,
            "沿用依据　" + (v.review?.confirmation ?? ""), "", "文件清单",
        ]
        for f in v.files {
            _ = try copy(dir.appendingPathComponent(f.name), into: tmp, expected: f)
            log.append("\(f.carried ? "沿用" : "提交")　\(f.name)　\(f.size) 字节　SHA-256 \(f.hash)")
        }
        if withManifest {
            let key = String(UUID().uuidString.prefix(10))
            try Data(log.joined(separator: "\n").utf8).write(
                to: tmp.appendingPathComponent("交接清单-\(key).txt"), options: .withoutOverwriting)
            let e = JSONEncoder()
            e.outputFormatting = [.prettyPrinted, .sortedKeys]
            try e.encode(v).write(to: tmp.appendingPathComponent("清单-\(key).json"), options: .withoutOverwriting)
        }
    }
}
