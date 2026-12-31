import Darwin
import Foundation

extension TraceStore {
    // Strip publication and source capabilities in BOTH directions. Even a pack
    // hand-edited by somebody else cannot authorize tools or auto-monitor paths.
    func portable(_ source: Project) -> Project {
        var p = source
        p.extra.grants = []
        p.extra.memberIDs = nil
        p.extra.autoKey = nil
        p.extra.workFolder = nil
        p.extra.jobs = []
        p.extra.summary = ""
        p.extra.importedID = nil
        p.extra.importedSignature = nil
        for n in p.extra.cards.indices {
            p.extra.cards[n].audiences = []
        }
        for n in p.extra.watches.indices {
            p.extra.watches[n].path = nil
            p.extra.watches[n].stamp = nil
            p.extra.watches[n].enabled = false
            p.extra.watches[n].state = "unbound"
        }
        for n in p.extra.log.indices {
            p.extra.log[n].shared = false
            p.extra.log[n].grantID = nil
            p.extra.log[n].requestID = nil
            p.extra.log[n].sentFiles = nil
            p.extra.log[n].delivery = nil
        }
        return p
    }

    func export(_ source: Project, _ args: Obj) throws -> URL {
        guard let path = args["directory"] as? String else { throw Failure("请选择导出位置。") }
        let parent = try external(path)
        try checkFolder(parent)
        let p = portable(source)
        let suffix = String(UUID().uuidString.prefix(10))
        let tmp = parent.appendingPathComponent(".tracealong-export-" + suffix, isDirectory: true)
        let dest = parent.appendingPathComponent("TraceAlong-Project-" + suffix, isDirectory: true)
        try fm.createDirectory(at: tmp, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        defer { try? fm.removeItem(at: tmp) }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        let manifest = try encoder.encode(Portable(project: p))
        guard manifest.count <= 64 * 1024 * 1024 else { throw Failure("导出索引过大。") }
        var text = ["TraceAlong · " + p.title, p.note, "", "交付历史（按版）"]
        for v in p.versions {
            let to = tmp.appendingPathComponent(v.storage.uuidString, isDirectory: true)
            try fm.createDirectory(
                at: to, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
            try restoreVersion(v, to: to, withManifest: false)
            text.append("第 \(v.number) 版　\(v.date)　\(v.storage.uuidString)")
            text.append(v.note)
            for f in v.files { text.append("  " + (f.carried ? "沿用 " : "提交 ") + f.name) }
        }
        text.append("\n原件备份（与交付历史分开）")
        for w in p.extra.watches {
            for b in w.shots {
                let dir = root.appendingPathComponent(b.storage.uuidString, isDirectory: true)
                try checkFolder(dir)
                let to = tmp.appendingPathComponent(b.storage.uuidString, isDirectory: true)
                try fm.createDirectory(
                    at: to, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
                _ = try copy(dir.appendingPathComponent(b.file.name), into: to, expected: b.file)
                text.append("\(w.name)　\(b.date)　\(b.storage.uuidString)")
            }
        }
        text.append("\n工作记录（包含本人和 agent 历史）")
        for event in p.extra.log {
            text.append("\(event.date)　\(event.author)　\(event.result)")
            if !event.proof.isEmpty { text.append("  依据　" + event.proof) }
            if !event.next.isEmpty { text.append("  下一步　" + event.next) }
        }
        text.append("\n个人资料卡")
        for card in p.extra.cards { text.append("\(card.title)\n\(card.text)") }
        try manifest.write(to: tmp.appendingPathComponent("TraceAlong.json"), options: .withoutOverwriting)
        try Data(text.joined(separator: "\n").utf8).write(
            to: tmp.appendingPathComponent("阅读我.txt"), options: .withoutOverwriting)
        try Data(sha(manifest).utf8).write(
            to: tmp.appendingPathComponent("TraceAlong.sha256"), options: .withoutOverwriting)
        try fm.moveItem(at: tmp, to: dest)
        return dest
    }

    private func manifestBytes(_ url: URL, max: Int = 64 * 1024 * 1024) throws -> Data {
        let fd = Darwin.open(url.path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
        guard fd >= 0 else { throw Failure("未找到清单。请选取完整的项目导出文件夹或指定的旧资料库。") }
        let h = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        defer { try? h.close() }
        var st = stat()
        guard fstat(fd, &st) == 0, st.st_mode & S_IFMT == S_IFREG, st.st_size <= max, st.st_nlink == 1 else {
            throw Failure("清单必须是普通文件。")
        }
        let data = try h.read(upToCount: max + 1) ?? Data()
        guard data.count == st.st_size else { throw Failure("读取清单时内容发生了变化。") }
        return data
    }

    func cardText(_ url: URL) throws -> Obj {
        let source = try external(url.path)
        guard ["md", "txt"].contains(source.pathExtension.lowercased()),
            let body = String(data: try manifestBytes(source, max: 65536), encoding: .utf8)
        else {
            throw Failure("仅支持本机 Markdown 或纯文本。")
        }
        let content = try checkedText(body, 12000, required: true)
        let skill = source.lastPathComponent.lowercased() == "skill.md"
        let name =
            skill
            ? source.deletingLastPathComponent().lastPathComponent
            : source.deletingPathExtension().lastPathComponent
        return ["title": String(name.prefix(100)), "content": content, "skill": skill]
    }

    func importFolder(_ args: Obj, legacy: Bool, state: Index, staged: inout [URL]) throws -> [Project] {
        guard let path = args["directory"] as? String else { throw Failure("请选择导出包所在目录。") }
        let parent = try external(path)
        try checkFolder(parent)
        let data = try manifestBytes(parent.appendingPathComponent(legacy ? "index.json" : "TraceAlong.json"))
        let decoder = JSONDecoder()
        let raw: [Project]
        if legacy {
            guard let i = try? decoder.decode(Index.self, from: data), i.format == 1,
                i.projects.allSatisfy({ $0.details == nil })
            else { throw Failure("请选择 0.1.0 的原始资料库文件夹。") }
            raw = i.projects
        } else {
            let sum = try manifestBytes(parent.appendingPathComponent("TraceAlong.sha256"), max: 1024)
            guard String(data: sum, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) == sha(data),
                let pack = try? decoder.decode(Portable.self, from: data),
                pack.format == 2, pack.product == "TraceAlong", pack.project.details != nil
            else {
                throw Failure("清单校验失败，未导入。")
            }
            raw = [pack.project]
        }
        let sanitized = raw.map { portable($0) }
        try validate(Index(projects: sanitized))
        var imported = [Project]()
        for item in sanitized {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            let signature = sha(try encoder.encode(item))
            if state.projects.contains(where: {
                $0.extra.importedID == item.id && $0.extra.importedSignature == signature
            }) {
                continue
            }
            var p = item
            p.id = UUID().uuidString
            p.extra.importedID = item.id
            p.extra.importedSignature = signature
            p.extra.archived = false
            p.extra.revision = 1
            for n in p.extra.cards.indices { p.extra.cards[n].id = UUID().uuidString }
            for n in p.extra.log.indices {
                p.extra.log[n].id = UUID().uuidString
                p.extra.log[n].revision = n + 1
            }
            p.extra.revision = p.extra.log.count + 1
            func load(_ key: UUID, _ files: [Part]) throws -> UUID {
                let dir = parent.appendingPathComponent(key.uuidString, isDirectory: true)
                try checkFolder(dir)
                let (uid, dest) = try stage(&staged)
                for f in files {
                    let file = dir.appendingPathComponent(try checkedName(f.name))
                    var st = stat()
                    guard lstat(file.path, &st) == 0, st.st_nlink == 1, st.st_mode & S_IFMT == S_IFREG,
                        st.st_size == f.size
                    else { throw Failure("包内文件缺失或无效，未导入。") }
                    _ = try copy(file, into: dest, expected: f)
                }
                return uid
            }
            for j in p.versions.indices {
                let v = p.versions[j]
                p.versions[j] = Snapshot(
                    number: v.number, date: v.date, note: v.note, files: v.files,
                    storage: try load(v.storage, v.files), originalTitle: v.originalTitle,
                    projectNote: v.projectNote,
                    round: v.round, review: v.review)
            }
            for j in p.extra.watches.indices {
                var w = p.extra.watches[j]
                w.id = UUID().uuidString
                for k in w.shots.indices {
                    let b = w.shots[k]
                    w.shots[k] = Backup(storage: try load(b.storage, [b.file]), date: b.date, file: b.file)
                }
                p.extra.watches[j] = w
            }
            if (state.projects + imported).contains(where: { $0.title == p.title }) {
                let base = String(p.title.prefix(120))
                p.title = base + " · 导入 " + String(p.id.prefix(5))
            }
            p.log("import", legacy ? "从 0.1.0 只读导入" : "从独立资料包导入，未启用任何 agent 或原件监视")
            imported.append(p)
        }
        return imported
    }
}
