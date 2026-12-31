import Foundation

extension TraceStore {
    // A watch follows an explicitly chosen pathname, never a directory tree.
    // It is intentionally not stored in project exports.
    static let maxOriginal = 256 * 1024 * 1024
    static let maxPerWatch = 2 * 1024 * 1024 * 1024

    func watchedFile(_ w: Watch) throws -> URL {
        guard let path = w.path else { throw Failure("原件已解除关联，请重新选择。") }
        let url = try external(path)
        guard url.path == path, url.resolvingSymlinksInPath().path == path, url.lastPathComponent == w.name,
            !stamp(url).isEmpty
        else { throw Failure("无法找到原件，请检查位置或重新选择。") }
        let meta = try url.resourceValues(forKeys: [
            .isRegularFileKey, .isUbiquitousItemKey, .isSymbolicLinkKey,
            .isAliasFileKey, .volumeIsLocalKey, .fileSizeKey,
        ])
        guard meta.isRegularFile == true, meta.isUbiquitousItem != true, meta.isAliasFile != true,
            meta.isSymbolicLink != true, meta.volumeIsLocal == true
        else {
            throw Failure("自动保护只接受本机普通文件。请勿选择云盘占位符、链接或网络盘。")
        }
        guard let size = meta.fileSize, size <= Self.maxOriginal else {
            throw Failure("自动保护的单文件上限为 256 MB。")
        }
        return url
    }

    func original(_ p: Project, _ args: Obj) throws -> URL {
        guard let w = p.extra.watches.first(where: { $0.id == args["watch"] as? String }) else {
            throw Failure("未登记此原件。")
        }
        return try watchedFile(w)
    }

    func updateWatch(_ w: inout Watch, latest: Snapshot?, force: Bool, staged: inout [URL]) throws -> Bool {
        let u = try watchedFile(w)
        let current = stamp(u)
        let previous = w.shots.last?.file
        let archive = latest?.files.first(where: { $0.name == w.name })
        let label: String
        if !force && !["limit", "missing", "failed"].contains(w.state) && w.stamp == current, let prev = previous {
            label = archive == nil ? "protected" : (archive!.hash == prev.hash ? "same" : "changed")
            if label == w.state { return false }
        } else {
            let (size, hash) = try digest(u)
            guard size <= Self.maxOriginal, !current.isEmpty, stamp(u) == current else {
                throw Failure("原件正在变化，请稍后检查。")
            }
            if previous?.hash != hash {
                let start = min(w.shots.count, max(0, w.periodStart ?? 0))
                let used = w.shots.dropFirst(start).reduce(Int64(0)) { $0 + Int64($1.file.size) }
                guard w.shots.count - start < 30, used + Int64(size) <= Self.maxPerWatch else {
                    let changed = w.state != "limit"
                    w.state = "limit"
                    w.checked = utc()
                    return changed
                }
                let (key, dir) = try stage(&staged)
                do {
                    let f = try copy(
                        u, into: dir, expected: Part(name: w.name, size: size, hash: hash, carried: false))
                    guard stamp(u) == current else { throw Failure("原件正在变化，请稍后再试。") }
                    w.shots.append(Backup(storage: key, date: utc(), file: f))
                } catch {
                    try? fm.removeItem(at: dir)
                    staged.removeLast()
                    throw error
                }
            }
            label = archive == nil ? "protected" : (archive!.hash == hash ? "same" : "changed")
        }
        w.checked = utc()
        w.stamp = current
        w.state = label
        return true
    }

    func configureWatch(_ p: inout Project, action: String, args: Obj, staged: inout [URL]) throws {
        guard !p.extra.archived else { throw Failure("请先移回事项。") }
        if action == "watch" {
            guard let paths = args["paths"] as? [String], !paths.isEmpty,
                paths.count <= 20
            else { throw Failure("一次请选择 1 至 20 份原件。") }
            for path in paths {
                let url = try external(path)
                guard !stamp(url).isEmpty else { throw Failure("请选择可用的本机文件。") }
                let name = try checkedName(url.lastPathComponent)
                let canonical = url.resolvingSymlinksInPath().path
                let index = p.extra.watches.firstIndex { fold($0.name) == fold(name) }
                var w = Watch(name: name, path: canonical, enabled: true, state: "new", checked: "", shots: [])
                if let k = index {
                    w = p.extra.watches[k]
                    guard w.name == name && (w.path == nil || w.path == canonical) else {
                        throw Failure("已有另一份同名原件，若已移动请先解除原关联。")
                    }
                    w.path = canonical
                    w.enabled = true
                }
                _ = try updateWatch(&w, latest: p.versions.last, force: true, staged: &staged)
                guard w.state != "limit" else { throw Failure("备份已达上限，请在原件保护页确认是否继续。") }
                if let k = index { p.extra.watches[k] = w } else { p.extra.watches.append(w) }
            }
            p.log("watch", "为 \(paths.count) 份原件启用保护")
        } else {
            guard let k = p.extra.watches.firstIndex(where: { $0.id == args["watch"] as? String }) else {
                throw Failure("未找到保护记录。")
            }
            var w = p.extra.watches[k]
            if action == "continueWatch" {
                guard w.state == "limit", w.enabled, args["acknowledge"] as? Bool == true else {
                    throw Failure("只有达到上限的保护记录可以继续分段。")
                }
                w.periodStart = w.shots.count
                _ = try updateWatch(&w, latest: p.versions.last, force: true, staged: &staged)
                p.extra.watches[k] = w
                p.log("watch", "保留早期版本并重新开始一段保护 · " + w.name)
                return
            }
            if action == "unbind" {
                w.enabled = false
                w.path = nil
                w.state = "unbound"
                w.stamp = nil
            } else if w.enabled {
                w.enabled = false
                w.state = "paused"
            } else {
                guard w.path != nil else { throw Failure("请重新选择原件。") }
                w.enabled = true
                _ = try updateWatch(&w, latest: p.versions.last, force: true, staged: &staged)
            }
            p.extra.watches[k] = w
            p.log("watch", (w.enabled ? "继续保护 " : (w.path == nil ? "解除原件关联 " : "暂停保护 ")) + w.name)
        }
    }

    func scan(_ state: inout Index, only: String?, staged: inout [URL]) throws -> Bool {
        var dirty = false
        for k in state.projects.indices {
            var p = state.projects[k]
            if p.extra.archived || (only != nil && p.id != only) { continue }
            var changed = false
            for j in p.extra.watches.indices {
                var w = p.extra.watches[j]
                if !w.enabled { continue }
                do {
                    changed =
                        try updateWatch(&w, latest: p.versions.last, force: only != nil, staged: &staged)
                        || changed
                } catch {
                    let status = (w.path != nil && !fm.fileExists(atPath: w.path!)) ? "missing" : "failed"
                    if status != w.state || only != nil {
                        w.state = status
                        w.stamp = nil
                        w.checked = utc()
                        changed = true
                    }
                }
                p.extra.watches[j] = w
            }
            if changed {
                p.extra.revision += 1
                state.projects[k] = p
                dirty = true
            }
        }
        return dirty
    }
}
