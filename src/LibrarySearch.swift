import Darwin
import Foundation

// A capability is pinned to the directory the person picked, not to a future
// file or link which happens to have the same name.
struct LocalFolder: Codable, Equatable {
    let path: String
    let device: Int32
    let inode: UInt64

    static func bind(_ url: URL, library: URL, home: URL = FileManager.default.homeDirectoryForCurrentUser) throws
        -> Self
    {
        let path = url.standardizedFileURL
        let resolved = path.resolvingSymlinksInPath()
        var st = stat()
        guard path.isFileURL, !path.lastPathComponent.isEmpty, lstat(path.path, &st) == 0,
            st.st_mode & S_IFMT == S_IFDIR, st.st_uid == geteuid(),
            (try? resolved.resourceValues(forKeys: [.volumeIsLocalKey]).volumeIsLocal) == true
        else { throw Failure("请选择本人名下的本机普通目录，不接受链接或网络盘。") }
        let real = fold(resolved.path)
        let personal = fold(home.resolvingSymlinksInPath().path)
        let lib = fold(library.resolvingSymlinksInPath().path)
        guard !real.contains("\n"), !real.contains("\r"), !real.contains("\0"),
            ![
                "/", "/users", "/volumes", "/private", "/private/tmp", "/system", "/applications", "/library",
                personal, personal + "/library", personal + "/.ssh", personal + "/.gnupg", personal + "/.codex",
                personal + "/.claude", personal + "/.workbuddy", personal + "/.cursor", personal + "/.agents",
            ].contains(real),
            !personal.hasPrefix(real + "/"), real != lib, !real.hasPrefix(lib + "/"), !lib.hasPrefix(real + "/"),
            !real.contains("/.ssh/"), !real.contains("/.gnupg/"), !real.contains("/library/keychains"),
            !real.contains("/.git/"), !real.hasSuffix("/.git")
        else { throw Failure("范围过大或包含私有配置，请选择一个专用子目录。") }
        return LocalFolder(path: resolved.path, device: st.st_dev, inode: st.st_ino)
    }

    func location() throws -> URL {
        var st = stat()
        let url = URL(fileURLWithPath: path, isDirectory: true)
        guard url.resolvingSymlinksInPath().path == path, lstat(path, &st) == 0,
            st.st_mode & S_IFMT == S_IFDIR, st.st_uid == geteuid(), st.st_dev == device, st.st_ino == inode
        else { throw Failure("绑定目录已移动或被替换，请本人在设置中重新选择。") }
        return url
    }
    func overlaps(_ other: Self) -> Bool {
        let a = fold(path)
        let b = fold(other.path)
        return a == b || a.hasPrefix(b + "/") || b.hasPrefix(a + "/")
            || (device == other.device && inode == other.inode)
    }
}

enum LocalSource {
    static let denied: Set<String> = [
        "node_modules", "vendor", "build", "dist", "cache", "tmp", "backups", "credentials", "secrets", "tokens",
        "__pycache__", "private", "keys", "logs", "attachments", "keychains", "auth", "sessions", "chats",
        "library", "垃圾箱", "私密", "私人", "聊天记录", "凭据", "账号", "密钥", "证件",
    ]
    static let forbidden = try! NSRegularExpression(
        pattern:
            #"(?i)(?:-----BEGIN [A-Z ]*PRIVATE KEY|(?:sk-|ghp_|github_pat_|ta[12]_)[a-zA-Z0-9+/=_-]{12,}|(?:password|passwd|access.token|api.key|client.secret|secret.key|authorization|密钥|口令|密码|访问令牌)\s*[:=：]|--entry\s+[0-9a-f-]{36}|\bBearer\s+\S+|/(?:Users|home)/[^/]+/)"#
    )
    static func risky(_ s: String) -> Bool {
        forbidden.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) != nil
    }

    static func safeName(_ value: String) -> Bool {
        let name = fold(value.precomposedStringWithCompatibilityMapping)
        return !name.isEmpty && !name.hasPrefix(".") && !name.hasPrefix("~") && !name.hasPrefix("$")
            && !name.contains("/") && !name.contains("\\") && !name.contains(":")
            && !denied.contains(name) && name.rangeOfCharacter(from: .controlCharacters) == nil
            && ![
                "token", "password", "secret", "credential", "id_rsa", "auth.json", "config.toml", "api_key",
                "access_key", "密码", "私密", "密钥", "证件", "身份证", "工资", "通讯录", "手机号", "员工名单", "个人隐私", "聊天记录", "隐私清单",
            ].contains(where: name.contains)
    }

    static func words(_ raw: String) -> [String] {
        let q = fold(raw).replacingOccurrences(of: #"[\s，。？！、：/\\:\-_.]+"#, with: " ", options: .regularExpression)
        var result = q.split(separator: " ").map(String.init).filter { $0.count >= 2 }
        for w in result where w.count > 2 && w.unicodeScalars.contains(where: { $0.value >= 0x3400 }) {
            let letters = Array(w.prefix(48))
            for i in 1..<letters.count { result.append(String(letters[i - 1...i])) }
        }
        return Array(
            Set(result.filter { !["上次", "接着", "继续", "帮我", "这个", "一下", "文件", "工作", "处理", "之前"].contains($0) })
        ).sorted()
    }

    static func read(_ file: URL, root: LocalFolder) -> String? {
        guard file.path.hasPrefix(root.path + "/"), file.resolvingSymlinksInPath().path == file.path else {
            return nil
        }
        let fd = Darwin.open(file.path, O_RDONLY | O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK)
        guard fd >= 0 else { return nil }
        let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        defer { try? handle.close() }
        var st = stat()
        guard fstat(fd, &st) == 0, st.st_uid == geteuid(), st.st_dev == root.device, st.st_nlink == 1,
            st.st_mode & S_IFMT == S_IFREG, st.st_size <= 256 * 1024,
            let bytes = try? handle.read(upToCount: 256 * 1024 + 1), bytes.count == st.st_size,
            let body = String(data: bytes, encoding: .utf8), !body.contains("\0"), !risky(body)
        else { return nil }
        return body
    }

    // Only walk a directory after a nonempty, explicit lookup. No body cache.
    static func search(_ folder: LocalFolder, skill: Bool, query: String, ref: String? = nil, limit: Int = 4)
        throws -> Obj
    {
        let base = try folder.location()
        let fm = FileManager.default
        let terms = words(query)
        guard ref != nil || !terms.isEmpty else { return ["hits": [Obj](), "limited": false] }
        var todo = [(base, 0)]
        var examined = 0
        var scanned = 0
        var limited = false
        var hits = [(score: Int, record: Obj)]()
        let keys: [URLResourceKey] = [
            .isSymbolicLinkKey, .isRegularFileKey, .isDirectoryKey, .isPackageKey, .isHiddenKey,
            .isUbiquitousItemKey, .fileSizeKey,
        ]
        outer: while let (dir, depth) = todo.popLast() {
            guard dir.resolvingSymlinksInPath().path == dir.path, depth <= 6 else {
                limited = true
                continue
            }
            guard
                let children = try? fm.contentsOfDirectory(
                    at: dir, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles])
            else {
                limited = true
                continue
            }
            for listed in children.sorted(by: { $0.path < $1.path }) {
                examined += 1
                if examined > 4000 || scanned >= 600 {
                    limited = true
                    break outer
                }
                let name = listed.lastPathComponent
                let url = dir.appendingPathComponent(name)
                guard safeName(name), let a = try? url.resourceValues(forKeys: Set(keys)),
                    a.isSymbolicLink != true, a.isHidden != true, a.isUbiquitousItem != true, a.isPackage != true
                else { continue }
                if a.isDirectory == true {
                    todo.append((url, depth + 1))
                    continue
                }
                guard a.isRegularFile == true, (a.fileSize ?? Int.max) <= 256 * 1024 else { continue }
                if skill {
                    guard name.lowercased() == "skill.md" else { continue }
                } else {
                    guard ["md", "markdown", "txt"].contains(url.pathExtension.lowercased()),
                        name.lowercased() != "skill.md"
                    else { continue }
                }
                let relative = String(url.path.dropFirst(base.path.count + 1))
                let pointer = sha(Data((String(folder.inode) + "/" + relative).utf8))
                if let ref = ref, ref != pointer { continue }
                scanned += 1
                guard let text = read(url, root: folder) else { continue }
                let heading =
                    skill
                    ? (dir == base ? "SKILL.md" : dir.lastPathComponent)
                    : url.deletingPathExtension().lastPathComponent
                let title = fold(heading)
                let body = fold(String(text.prefix(12000)))
                var score = 0
                if ref == nil {
                    if title.contains(fold(query)) { score += 40 }
                    for term in terms {
                        if title.contains(term) {
                            score += term.count >= 3 ? 20 : 8
                        } else if body.contains(term) {
                            score += term.count >= 3 ? 7 : 2
                        }
                    }
                    if score < 2 { continue }
                }
                var snippet = String(text.prefix(440))
                if ref != nil {
                    snippet = String(text.prefix(12000))
                } else if let target = ([query] + terms.sorted { $0.count > $1.count }).first(where: {
                    body.contains(fold($0))
                }),
                    let whereFound = text.range(of: target, options: .caseInsensitive)
                {
                    let start =
                        text.index(whereFound.lowerBound, offsetBy: -100, limitedBy: text.startIndex)
                        ?? text.startIndex
                    snippet = String(text[start...].prefix(440))
                }
                let record: Obj = [
                    "source": skill ? "skill" : "knowledge", "ref": pointer, "title": heading,
                    "relative": relative, "text": snippet, "truncated": text.count > snippet.count,
                ]
                hits.append((score, record))
                if ref != nil { break outer }
            }
        }
        _ = try folder.location()
        let sorted = hits.sorted {
            $0.score == $1.score
                ? ($0.record["relative"] as? String ?? "") < ($1.record["relative"] as? String ?? "")
                : $0.score > $1.score
        }
        return ["hits": sorted.prefix(limit).map(\.record), "limited": limited || hits.count > limit]
    }
}
