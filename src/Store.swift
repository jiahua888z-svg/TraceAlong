import CryptoKit
import Darwin
import Foundation

/// Both the UI and stdio helper transact on the same locked file.
/// agent projections and the desktop view are intentionally different.
final class TraceStore {
    let fm = FileManager.default
    let root: URL
    let dates = ISO8601DateFormatter()
    var indexURL: URL { root.appendingPathComponent("index.json") }

    init(root: URL) throws {
        guard root.isFileURL, root.path != "/" else { throw Failure("本地资料目录无效。") }
        self.root = root.standardizedFileURL
        dates.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        do {
            try fm.createDirectory(
                at: self.root, withIntermediateDirectories: true,
                attributes: [.posixPermissions: 0o700])
            try checkFolder(self.root)
        } catch { throw Failure("无法打开本地资料目录，请检查位置和权限。") }
    }

    func checkFolder(_ url: URL) throws {
        let v = try url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        guard v.isDirectory == true, v.isSymbolicLink != true else {
            throw Failure("请选择原始文件夹，不能使用链接。")
        }
    }

    func readIndex() throws -> Index {
        let entries = try fm.contentsOfDirectory(atPath: root.path)
        guard entries.contains("index.json") else {
            guard !entries.contains(where: { UUID(uuidString: $0) != nil }) else {
                throw Failure("发现留存文件，但资料索引缺失。请先恢复资料索引，不会新建空库。")
            }
            return Index()
        }
        do {
            let v = try indexURL.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
            guard v.isRegularFile == true, v.isSymbolicLink != true, (v.fileSize ?? Int.max) <= 64 * 1024 * 1024
            else { throw Failure("") }
            let state = try JSONDecoder().decode(Index.self, from: Data(contentsOf: indexURL))
            guard state.format == 2 else { throw Failure("") }
            try validate(state)
            return state
        } catch { throw Failure("资料索引损坏或版本不兼容，已保留原文件，未覆盖。") }
    }

    func title(_ value: Any?) throws -> String {
        guard let s = (value as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
            !s.isEmpty, s.count <= 150, !s.contains(where: { $0.isNewline })
        else {
            throw Failure("请填写单行事项名称。")
        }
        return s
    }

    func cover(_ value: Any?) throws -> Int {
        guard let c = value as? Int, (1...4).contains(c) else { throw Failure("请重新选择封面。") }
        return c
    }

    func checkedName(_ name: String) throws -> String {
        guard !name.isEmpty, name.utf8.count <= 255, name != ".", name != "..", !name.contains("/"),
            !name.contains("\\"), !name.contains(":"),
            name.rangeOfCharacter(from: .controlCharacters) == nil
        else {
            throw Failure("文件名含有无效字符，无法保存。")
        }
        return name
    }

    func external(_ path: String) throws -> URL {
        guard path.hasPrefix("/"), !path.contains("\0"),
            !path.split(separator: "/").contains("..")
        else {
            throw Failure("请选择本机上的文件或文件夹。")
        }
        let url = URL(fileURLWithPath: path).standardizedFileURL
        let real = url.resolvingSymlinksInPath().path
        let base = root.resolvingSymlinksInPath().path
        guard fold(real) != fold(base), !fold(real).hasPrefix(fold(base) + "/") else {
            throw Failure("请选择资料库以外的位置。")
        }
        guard
            url.deletingLastPathComponent().resolvingSymlinksInPath().appendingPathComponent(url.lastPathComponent)
                .path == real
        else {
            throw Failure("不能选取符号链接。")
        }
        return url
    }

    func storage(_ snapshot: Snapshot) throws -> URL {
        let dir = root.appendingPathComponent(snapshot.storage.uuidString, isDirectory: true)
        try checkFolder(dir)
        return dir
    }

    /// Stream, do not load an entire office document into memory. Read back the copy.
    func digest(_ source: URL, copyingTo destination: URL? = nil) throws -> (Int, String) {
        let fd = open(source.path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
        guard fd >= 0 else { throw Failure("无法读取「\(source.lastPathComponent)」，请检查文件和权限。") }
        let input = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        defer { try? input.close() }
        var before = stat()
        var after = stat()
        guard fstat(fd, &before) == 0, before.st_mode & S_IFMT == S_IFREG else {
            throw Failure("请选择普通文件，不接受目录、链接或设备。")
        }
        var output: FileHandle?
        if let dst = destination {
            let out = open(dst.path, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0o600)
            guard out >= 0 else { throw Failure("无法新建文件，请检查重名、权限或可用空间。") }
            output = FileHandle(fileDescriptor: out, closeOnDealloc: true)
        }
        var hash = SHA256()
        var count = 0
        while let bytes = try input.read(upToCount: 1024 * 1024), !bytes.isEmpty {
            count += bytes.count
            hash.update(data: bytes)
            try output?.write(contentsOf: bytes)
        }
        try output?.synchronize()
        try output?.close()
        guard fstat(fd, &after) == 0, before.st_size == count, after.st_size == count,
            before.st_mtimespec.tv_sec == after.st_mtimespec.tv_sec,
            before.st_mtimespec.tv_nsec == after.st_mtimespec.tv_nsec
        else {
            throw Failure("复制时原文件发生变化，请保存文档后再试。")
        }
        return (count, hash.finalize().map { String(format: "%02x", $0) }.joined())
    }

    func copy(_ source: URL, into dir: URL, expected: Part? = nil) throws -> Part {
        let name = try checkedName(source.lastPathComponent)
        let dest = dir.appendingPathComponent(name)
        let (size, hash) = try digest(source, copyingTo: dest)
        if let old = expected {
            guard old.name == name, old.size == size, old.hash == hash else {
                throw Failure("「\(name)」的留存内容已变化，已取消整批操作。")
            }
        }
        guard try digest(dest) == (size, hash) else { throw Failure("文件复核未通过，请重新操作。") }
        return Part(name: name, size: size, hash: hash, carried: expected != nil)
    }

    func transaction<T>(_ operation: () throws -> T) throws -> T {
        let fd = Darwin.open(root.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        guard fd >= 0 else { throw Failure("无法访问本地资料目录。") }
        defer { Darwin.close(fd) }
        var locked = false
        for _ in 0..<80 {
            if flock(fd, LOCK_EX | LOCK_NB) == 0 {
                locked = true
                break
            }
            if errno != EWOULDBLOCK { break }
            usleep(25000)
        }
        guard locked else { throw Failure("资料库忙，请稍后重试。") }
        defer { flock(fd, LOCK_UN) }
        do { return try operation() } catch let e as Failure { throw e } catch {
            throw Failure("操作未完成。请检查可用空间、文件位置和读写权限。")
        }
    }

    func validate(_ state: Index) throws {
        var ids = Set<String>()
        var dirs = Set<UUID>()
        func require(_ flag: Bool) throws { if !flag { throw Failure("资料格式或版本不兼容。") } }
        func validPart(_ f: Part) throws {
            _ = try checkedName(f.name)
            try require(f.size >= 0 && f.hash.utf8.count == 64 && f.hash.allSatisfy(\.isHexDigit))
        }
        try require(state.projects.count <= 5000)
        let agents = state.agents ?? []
        try require(agents.count <= 32)
        for a in agents {
            try require(
                UUID(uuidString: a.id) != nil && ids.insert(a.id).inserted && Self.clientNames[a.client] != nil
                    && ["read", "write", "team"].contains(a.access.role) && a.access.digest.count == 64)
        }
        for p in state.projects {
            try require(UUID(uuidString: p.id) != nil && ids.insert(p.id).inserted && p.details != nil)
            try require(Set(p.extra.memberIDs ?? []).isSubset(of: Set(agents.map { $0.id })))
            _ = try title(p.title)
            _ = try cover(p.cover)
            try require((1...1_000_000_000).contains(p.extra.revision) && (1...10_000_000).contains(p.extra.round))
            for (n, v) in p.versions.enumerated() {
                try require(n + 1 == v.number && !v.files.isEmpty && dirs.insert(v.storage).inserted)
                try require(Set(v.files.map { fold($0.name) }).count == v.files.count)
                for f in v.files { try validPart(f) }
            }
            for w in p.extra.watches {
                _ = try checkedName(w.name)
                try require(UUID(uuidString: w.id) != nil && ids.insert(w.id).inserted)
                for item in w.shots {
                    try require(dirs.insert(item.storage).inserted)
                    try validPart(item.file)
                }
            }
            for id in p.extra.log.map(\.id) + p.extra.grants.map(\.id) + p.extra.jobs.map(\.id)
                + p.extra.cards.map(\.id)
            {
                try require(UUID(uuidString: id) != nil && ids.insert(id).inserted)
            }
            try require(
                p.extra.grants.allSatisfy { ["read", "write", "team"].contains($0.role) && $0.digest.count == 64 })
        }
    }

    func commit(_ state: Index) throws {
        try validate(state)
        let bytes = try JSONEncoder().encode(state)
        guard bytes.count <= 64 * 1024 * 1024 else { throw Failure("索引达到 64 MB 上限，请先导出并整理资料。") }
        // Write and sync a unique sibling before the single atomic publication.
        let tmp = root.appendingPathComponent(".index-" + UUID().uuidString)
        let fd = Darwin.open(tmp.path, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0o600)
        guard fd >= 0 else { throw Failure("无法写入索引。") }
        defer { try? fm.removeItem(at: tmp) }
        let h = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        try h.write(contentsOf: bytes)
        try h.synchronize()
        try h.close()
        guard rename(tmp.path, indexURL.path) == 0 else { throw Failure("索引未更新，请检查磁盘空间。") }
        syncFolder(root)
    }

    func syncFolder(_ u: URL) {
        let fd = Darwin.open(u.path, O_RDONLY | O_DIRECTORY | O_CLOEXEC | O_NOFOLLOW)
        if fd >= 0 {
            _ = fsync(fd)
            Darwin.close(fd)
        }
    }

    func stage(_ dirs: inout [URL]) throws -> (UUID, URL) {
        let key = UUID()
        let dir = root.appendingPathComponent(key.uuidString, isDirectory: true)
        try fm.createDirectory(at: dir, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        dirs.append(dir)
        return (key, dir)
    }

    func stamp(_ url: URL) -> String {
        var st = stat()
        guard lstat(url.path, &st) == 0, st.st_mode & S_IFMT == S_IFREG else { return "" }
        return
            "\(st.st_dev)-\(st.st_ino)-\(st.st_size)-\(st.st_mtimespec.tv_sec)-\(st.st_mtimespec.tv_nsec)-\(st.st_ctimespec.tv_sec)-\(st.st_ctimespec.tv_nsec)"
    }

    func view(_ p: Project, participants: [LongAgent] = []) throws -> Obj {
        let versions: [Obj] = try p.versions.map { v in
            var data: Obj = [
                "number": v.number, "date": v.date, "note": v.note, "round": v.round ?? 1,
                "title": v.originalTitle, "progress": v.projectNote, "files": try jsonObject(v.files),
            ]
            if let review = v.review { data["review"] = try jsonObject(review) }
            return data
        }
        let extra = p.extra
        let connected = participants.filter { $0.active }.map { $0.access }
        let grants: [Obj] = (extra.grants + connected).map { a in
            [
                "id": a.id, "name": a.name, "role": a.role, "filenames": a.filenames, "created": a.created,
                "lastRead": a.lastRead ?? "", "lastWrite": a.lastWrite ?? "", "lastTool": a.lastTool ?? "",
            ]
        }
        let watches: [Obj] = extra.watches.map { w in
            let shots: [Obj] = w.shots.enumerated().map { n, s in
                ["number": n + 1, "date": s.date, "size": s.file.size, "hash": s.file.hash]
            }
            return [
                "id": w.id, "name": w.name, "enabled": w.enabled, "state": w.state, "checked": w.checked,
                "shots": shots, "bound": w.path != nil,
            ]
        }
        let impact = pending(p)
        return [
            "id": p.id, "title": p.title, "note": p.note, "cover": p.cover, "updated": p.updated,
            "done": p.done, "versions": versions, "revision": extra.revision, "round": extra.round,
            "summary": extra.summary, "log": try jsonObject(extra.log), "cards": try jsonObject(extra.cards),
            "memberIDs": extra.memberIDs ?? [], "period": extra.period ?? "", "hasFolder": extra.workFolder != nil,
            "grants": grants, "jobs": try jsonObject(extra.jobs), "links": try jsonObject(extra.links),
            "watches": watches, "review": impact, "archived": extra.archived,
        ]
    }

    func run(_ action: String, _ args: Obj) throws -> Obj {
        try transaction { try perform(action, args) }
    }

    private func perform(_ action: String, _ args: Obj) throws -> Obj {
        let initial = stamp(indexURL)
        if action == "poll", let stamp = args["stamp"] as? String, stamp == initial { return ["unchanged": true] }
        var state = try readIndex()
        var reply = Obj()
        var staged = [URL]()
        var dirty = false
        defer { for url in staged { try? fm.removeItem(at: url) } }
        switch action {
        case "list", "poll": break
        case "registerAgents", "editAgent", "toggleAgent", "forgetAgent":
            reply = try longOperation(action, args, &state, staged: &staged)
            dirty = true
        case "create":
            var p = Project(
                id: UUID().uuidString, title: try title(args["title"]),
                note: try checkedText(args["note"]), updated: utc(), done: false,
                cover: try cover(args["cover"] ?? 1), versions: [])
            if args["allowAgents"] as? Bool == true {
                p.extra.memberIDs = (state.agents ?? []).filter { $0.active && $0.future }.map { $0.id }
            }
            p.log("create", "建立事项", next: p.note)
            reply["id"] = p.id
            state.projects.insert(p, at: 0)
            dirty = true
        case "import", "legacy":
            let loaded = try importFolder(args, legacy: action == "legacy", state: state, staged: &staged)
            guard !loaded.isEmpty else { throw Failure("没有新事项。同一份导出内容不会重复导入。") }
            state.projects.insert(contentsOf: loaded, at: 0)
            reply["id"] = loaded[0].id
            reply["count"] = loaded.count
            dirty = true
        case "scan":
            dirty = try scan(&state, only: args["id"] as? String, staged: &staged)
            if !dirty { return ["unchanged": true, "stamp": initial] }
        default:
            let id = args["id"] as? String ?? ""
            guard let idx = state.projects.firstIndex(where: { $0.id == id }) else { throw Failure("请重新选择事项。") }
            var p = state.projects[idx]
            let before = p.extra.revision
            if let expected = args["revision"] as? Int, expected != before {
                throw Failure("这件事已有新进展。请关闭当前面板，刷新后重新核对。")
            }
            reply["id"] = p.id
            switch action {
            case "edit":
                let done = args["done"] as? Bool ?? p.done
                if done != p.done {
                    if done {
                        closeClaims(&p, grant: nil)
                        p.log("done", "完成本轮")
                    } else {
                        p.extra.round += 1
                        p.log("reopen", "重新打开事项")
                    }
                    p.done = done
                }
                if args["title"] != nil || args["note"] != nil || args["cover"] != nil {
                    let previous = p.note
                    if let name = args["title"] { p.title = try title(name) }
                    if let note = args["note"] { p.note = try checkedText(note) }
                    if let c = args["cover"] { p.cover = try cover(c) }
                    p.log("edit", "更新事项 · " + p.title, proof: previous == p.note ? "" : previous, next: p.note)
                }
            case "members":
                guard let ids = args["members"] as? [String], args["confirm"] as? Bool == true else {
                    throw Failure("请核对共享范围。")
                }
                try attach(ids, to: &p, in: state)
            case "record":
                p.log(
                    "progress", try checkedText(args["result"], 800, required: true),
                    proof: try checkedText(args["proof"], 800), next: try checkedText(args["next"], 800))
            case "archive":
                if !p.extra.archived {
                    p.extra.grants = []
                    p.extra.memberIDs = nil
                    for k in p.extra.cards.indices { p.extra.cards[k].audiences = [] }
                    closeClaims(&p, grant: nil)
                    for k in p.extra.watches.indices { p.extra.watches[k].enabled = false }
                }
                p.extra.archived.toggle()
                p.log("archive", p.extra.archived ? "已收起，已撤销 agent 并暂停保护" : "已移回事项")
            case "plan":
                return try plan(p, args)
            case "save":
                let snapshot = try addVersion(p, args, staged: &staged)
                p.versions.append(snapshot)
                p.extra.pendingFiles = nil
                for j in p.extra.watches.indices where p.extra.watches[j].enabled {
                    let watch = p.extra.watches[j]
                    if !["limit", "missing", "failed"].contains(watch.state), let path = watch.path,
                        stamp(URL(fileURLWithPath: path)) == watch.stamp, let shot = watch.shots.last
                    {
                        let new = snapshot.files.first(where: { $0.name == watch.name })
                        p.extra.watches[j].state =
                            new == nil ? "protected" : (new?.hash == shot.file.hash ? "same" : "changed")
                    }
                }
                let names = Set(snapshot.files.map { $0.name })
                p.extra.links.removeAll { !names.contains($0.source) || !names.contains($0.target) }
                p.log("version", "留存第 \(snapshot.number) 版 · \(snapshot.files.count) 份", proof: snapshot.note)
            case "links":
                try setLinks(&p, args)
            case "verify":
                reply["verified"] = try verify(p)
            case "restore", "recover":
                reply["restored"] = try restore(p, args, backup: action == "recover").path
            case "export":
                reply["restored"] = try export(p, args).path
            case "watch", "watchMode", "unbind", "continueWatch":
                try configureWatch(&p, action: action, args: args, staged: &staged)
            case "revealWork":
                guard let folder = p.extra.workFolder, !p.extra.archived else { throw Failure("没有已关联的工作稿。") }
                let url = URL(fileURLWithPath: folder, isDirectory: true)
                guard url.lastPathComponent.hasSuffix(String(id.prefix(12))),
                    url.resolvingSymlinksInPath().path == folder
                else { throw Failure("工作稿位置已变化。") }
                try checkFolder(url)
                reply["reveal"] = url.path
            case "reveal":
                reply["reveal"] = try original(p, args).path
            case "assign":
                guard
                    let g = (p.extra.grants + members(p, in: state).filter { $0.active }.map { $0.access }).first(
                        where: { $0.id == args["grant"] as? String && $0.role == "team" })
                else {
                    throw Failure("请先为当前事项添加可协作的 agent。")
                }
                var plan = args
                plan["revision"] = p.extra.revision
                let result = try team(&p, g, tool: "trace_claim", args: plan, byOwner: true)
                if result["claimed"] as? Bool != true {
                    if let conflicts = result["conflicts"] as? [Obj], let c = conflicts.first {
                        let fields = (c["fields"] as? [String] ?? []) + (c["files"] as? [String] ?? [])
                        let other = c["owner"] as? String ?? ""
                        throw Failure("与 " + other + " 的分工重叠 · " + fields.joined(separator: "、"))
                    }
                    throw Failure("前置分工还未交回，未分配。")
                }
            case "grant", "revoke", "share", "hideEvent", "card", "removeCard", "endJob":
                reply.merge(
                    try configure(
                        &p, action: action, args: args,
                        visibleAgents: members(p, in: state).filter { $0.active }.map { $0.id })
                ) { _, b in b }
            default: throw Failure("不支持此操作。")
            }
            if p.extra.revision != before {
                state.projects.remove(at: idx)
                state.projects.insert(p, at: 0)
                dirty = true
            }
        }
        if dirty {
            for s in staged where s.hasDirectoryPath { syncFolder(s) }
            try commit(state)
            staged.removeAll()
        }
        if action == "forgetAgent", let key = args["entry"] as? String, let u = try? keyPath(key) {
            _ = Darwin.unlink(u.path)
        }
        reply["projects"] = try state.projects.map { try view($0, participants: members($0, in: state)) }
        reply["agents"] = (state.agents ?? []).map { $0.view() }
        reply["stamp"] = stamp(indexURL)
        return reply
    }
}
