import Cocoa
import Darwin
import WebKit

private let fm = FileManager.default
private let appName = "TraceAlong"
private let smoke = CommandLine.arguments.contains("--smoke")
private typealias Reply = (Any?, String?) -> Void

private enum ShellError: Error { case invalidFolder, alreadyRunning }

/// Only a new, user-owned and private directory created by mktemp may be used for testing.
private func dataDirectory() throws -> URL {
    let path: URL
    if smoke {
        let argv = CommandLine.arguments
        guard argv.count == 3, argv[1] == "--smoke",
            argv[2].range(
                of: #"^/(private/)?tmp/TraceAlong-smoke\.[a-zA-Z0-9]{6,20}$"#,
                options: .regularExpression) != nil
        else { throw ShellError.invalidFolder }
        path = URL(fileURLWithPath: argv[2], isDirectory: true)
    } else {
        return try Release.library(create: true)
    }
    var info = stat()
    guard lstat(path.path, &info) == 0, info.st_uid == geteuid(),
        info.st_mode & S_IFMT == S_IFDIR,
        info.st_mode & (smoke ? 0o077 : 0o022) == 0
    else { throw ShellError.invalidFolder }
    if smoke, !(try fm.contentsOfDirectory(atPath: path.path)).isEmpty {
        throw ShellError.invalidFolder
    }
    return path
}

private func fail(_ description: String) -> Never {
    if smoke {
        fputs("Smoke failed: \(description)\n", stderr)
    } else {
        let alert = NSAlert()
        alert.messageText = "TraceAlong 无法启动"
        alert.informativeText = description
        alert.runModal()
    }
    exit(1)
}

private func installMenus() {
    let bar = NSMenu()
    func menu(_ name: String) -> NSMenu {
        let parent = bar.addItem(withTitle: name, action: nil, keyEquivalent: "")
        let m = NSMenu(title: name)
        parent.submenu = m
        return m
    }
    let app = menu(appName)
    app.addItem(
        withTitle: "关于 " + appName, action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)),
        keyEquivalent: "")
    app.addItem(.separator())
    app.addItem(withTitle: "隐藏 " + appName, action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
    app.addItem(withTitle: "退出 " + appName, action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    let edit = menu("编辑")
    for (title, selector, key) in [
        ("撤销", "undo:", "z"), ("重做", "redo:", "Z"), ("剪切", "cut:", "x"),
        ("复制", "copy:", "c"), ("粘贴", "paste:", "v"), ("全选", "selectAll:", "a"),
    ] {
        edit.addItem(withTitle: title, action: NSSelectorFromString(selector), keyEquivalent: key)
    }
    let window = menu("窗口")
    window.addItem(withTitle: "最小化", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
    window.addItem(withTitle: "缩放", action: #selector(NSWindow.performZoom(_:)), keyEquivalent: "")
    window.addItem(withTitle: "关闭", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
    NSApp.mainMenu = bar
    NSApp.windowsMenu = window
}

private final class Driver: NSObject, NSApplicationDelegate, WKNavigationDelegate, WKUIDelegate,
    WKScriptMessageHandlerWithReply
{
    private var window: NSWindow!
    private var browser: WKWebView!
    private var index: URL!
    private var folder: URL!
    private var store: TraceStore!
    private var started = false
    private var activePanel = false
    private var lock: Int32 = -1
    private var selected: [String: URL] = [:]
    private var folders: [String: URL] = [:]
    private var watchTimer: Timer?
    private var checking = false
    private let io = DispatchQueue(label: "TraceAlong.storage", qos: .userInitiated)

    func applicationDidFinishLaunching(_ notification: Notification) {
        if smoke {
            DispatchQueue.main.asyncAfter(deadline: .now() + 4.85) { fail("加载超时") }
        }
        do {
            folder = try dataDirectory()
            // Keep this descriptor open until exit, even if the surface closes during a write.
            lock = open(
                folder.appendingPathComponent(".instance.lock").path,
                O_RDONLY | O_CREAT | O_NOFOLLOW | O_CLOEXEC | O_NONBLOCK, 0o600)
            guard lock >= 0, flock(lock, LOCK_EX | LOCK_NB) == 0 else { throw ShellError.alreadyRunning }
            store = try TraceStore(root: folder)
        } catch ShellError.alreadyRunning { fail("资料库已被占用，请先关闭另一个实例。") } catch {
            fail("无法打开独立资料库。请检查文件夹权限、可用空间和存储格式。")
        }

        guard let web = Bundle.main.resourceURL?.appendingPathComponent("web", isDirectory: true)
        else { fail("界面资源缺失。") }
        index = web.appendingPathComponent("index.html").absoluteURL
        guard fm.isReadableFile(atPath: index.path) else { fail("未找到首页，请重新构建应用。") }
        installMenus()
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.preferences.javaScriptCanOpenWindowsAutomatically = false
        config.userContentController.addScriptMessageHandler(self, contentWorld: .page, name: "trace")

        let safeBounds = NSScreen.main?.visibleFrame.size ?? NSSize(width: 1440, height: 965)
        let rect = NSRect(x: 0, y: 0, width: min(1440, safeBounds.width), height: min(940, safeBounds.height - 32))
        window = NSWindow(
            contentRect: rect, styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered, defer: false)
        window.title = "TraceAlong · 轨迹　1.0 RC 2"
        window.contentMinSize = NSSize(width: 1040, height: 720)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: .aqua)
        window.center()
        browser = WKWebView(frame: rect, configuration: config)
        browser.navigationDelegate = self
        browser.uiDelegate = self
        browser.allowsLinkPreview = false
        window.contentView = browser
        if !smoke {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            // No login item or background daemon. Only opted-in originals are checked.
            watchTimer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
                self?.checkWatches()
            }
        }
        browser.loadFileURL(index, allowingReadAccessTo: web)
    }

    func checkWatches() {
        guard !smoke, !checking, !activePanel else { return }
        checking = true
        io.async { [self] in
            let result = try? store.run("scan", [:])
            let changed = result?["projects"] != nil
            let failed = result == nil
            DispatchQueue.main.async { [self] in
                checking = false
                if changed || failed {
                    browser.evaluateJavaScript(failed ? "window.scanNotice?.(false)" : "window.scanNotice?.(true)")
                }
            }
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
    func applicationWillTerminate(_ notification: Notification) {
        watchTimer?.invalidate()
        io.sync {}
    }

    func webView(
        _ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
        decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
    ) {
        let allowed = !started && action.targetFrame?.isMainFrame == true && action.request.url == index
        if allowed { started = true }
        decisionHandler(allowed ? .allow : .cancel)
    }
    func webView(
        _ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error
    ) {
        if error._code != NSURLErrorCancelled { fail("无法载入本地界面。") }
    }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        if smoke { fail("页面进程退出") }
        selected.removeAll()
        started = false
        webView.loadFileURL(index, allowingReadAccessTo: index.deletingLastPathComponent())
    }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        guard smoke else { return }
        let js = """
            const data = await window.webkit.messageHandlers.trace.postMessage({action:'list',args:{}});
            return {title:document.title, body:document.body.innerText.slice(0,250), projects:data.projects.length};
            """
        webView.callAsyncJavaScript(js, arguments: [:], in: nil, in: .page) { result in
            guard case .success(let value) = result, let info = value as? Obj,
                let title = info["title"] as? String, !title.isEmpty,
                let text = info["body"] as? String, !text.isEmpty,
                let count = info["projects"] as? Int
            else { fail("首页或本地接口无法读取") }
            print("Smoke OK · \(title) · list=\(count)\n\(text)")
            exit(0)
        }
    }

    private func dialog(
        _ text: String, field: NSTextField? = nil, cancel: Bool = false, then: @escaping (Bool) -> Void
    ) {
        guard !smoke else {
            then(false)
            return
        }
        let alert = NSAlert()
        alert.messageText = text
        alert.accessoryView = field
        alert.addButton(withTitle: "确定")
        if cancel { alert.addButton(withTitle: "取消") }
        if let field = field { alert.window.initialFirstResponder = field }
        alert.beginSheetModal(for: window) { response in then(response == .alertFirstButtonReturn) }
    }
    func webView(
        _ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String,
        initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void
    ) {
        dialog(message) { _ in completionHandler() }
    }
    func webView(
        _ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String,
        initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void
    ) {
        dialog(message, cancel: true, then: completionHandler)
    }
    func webView(
        _ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String,
        defaultText: String?, initiatedByFrame frame: WKFrameInfo,
        completionHandler: @escaping (String?) -> Void
    ) {
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 300, height: 26))
        field.stringValue = defaultText ?? ""
        dialog(prompt, field: field, cancel: true) { accepted in
            completionHandler(accepted ? field.stringValue : nil)
        }
    }

    func userContentController(
        _ controller: WKUserContentController, didReceive message: WKScriptMessage,
        replyHandler reply: @escaping (Any?, String?) -> Void
    ) {
        guard message.webView === browser, message.frameInfo.isMainFrame, browser.url == index,
            let body = message.body as? Obj, let action = body["action"] as? String,
            !smoke || action == "list"
        else {
            reply(nil, "仅允许本地页面操作。")
            return
        }
        let args = body["args"] as? Obj ?? [:]
        guard args["paths"] == nil, args["directory"] == nil, args["token"] == nil else {
            reply(nil, "请通过系统选择文件。")
            return
        }
        switch action {
        case "chooseFolder":
            guard !activePanel else {
                reply(nil, "请先完成当前选择。")
                return
            }
            let folderPanel = NSOpenPanel()
            folderPanel.canChooseDirectories = true
            folderPanel.canChooseFiles = false
            folderPanel.canCreateDirectories = true
            folderPanel.resolvesAliases = false
            folderPanel.allowsMultipleSelection = false
            folderPanel.message = "只选专用目录。只在你确认后授权，不要选整个主目录或私密资料。"
            folderPanel.prompt = "选这个目录"
            activePanel = true
            folderPanel.beginSheetModal(for: window) { [self] response in
                activePanel = false
                guard response == .OK, let url = folderPanel.urls.first else {
                    reply(["cancelled": true], nil)
                    return
                }
                do {
                    let checked = try LocalFolder.bind(url, library: folder)
                    let ref = UUID().uuidString
                    folders[ref] = url
                    reply(["ref": ref, "display": (checked.path as NSString).abbreviatingWithTildeInPath], nil)
                } catch { reply(nil, error.localizedDescription) }
            }
        case "registerAgents", "editAgent":
            guard let entries = args["entries"] as? [Obj] else {
                reply(nil, "请先选 agent。")
                return
            }
            var mapped = [Obj]()
            for var e in entries {
                for key in ["work", "knowledge", "skills"] {
                    let ref = e[key] as? String ?? ""
                    if ref.isEmpty || (action == "editAgent" && ref == "keep") { continue }
                    guard let whereAt = folders[ref] else {
                        reply(nil, "目录选择已过期，请重新选择。")
                        return
                    }
                    e[key] = whereAt.path
                }
                mapped.append(e)
            }
            var checked = args
            checked["entries"] = mapped
            submit(action, checked, [], reply)
        case "previewClient", "installClient", "detachClient", "members", "forgetAgent", "toggleAgent":
            submit(action, args, [], reply)
        case "pick", "readCard", "practice", "restore", "recover", "export", "import", "legacy":
            guard !activePanel else {
                reply(nil, "请先完成当前选择。")
                return
            }
            let readCard = action == "readCard"
            let restore = action != "pick" && !readCard
            let fromDisk = action == "legacy" || action == "import"
            let panel = NSOpenPanel()
            panel.prompt = fromDisk ? "导入副本" : (restore ? "在此另存" : "选择")
            panel.message = restore ? "请选择一个位置，将在其中新建文件夹，保留原文件。" : "请选择本次要留存的文件。"
            if fromDisk {
                panel.message =
                    action == "import" ? "选择含 TraceAlong.json 的本机资料包。请仅导入可信的自有资料。" : "请选择旧版 0.1 资料库文件夹。只复制，不改动原库。"
                if action == "legacy" {
                    panel.directoryURL = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                }
            }
            if action == "practice" {
                panel.message = "选择演练文件的保存位置。将另建文件夹，包含 3 批虚构材料及说明。"
            }
            panel.canChooseDirectories = restore
            panel.canChooseFiles = !restore
            panel.canCreateDirectories = restore && !fromDisk
            panel.allowsMultipleSelection = !restore && !readCard
            if readCard { panel.message = "选择一份 UTF-8 文本或 Markdown。只读取正文，不执行代码。" }
            panel.resolvesAliases = false
            activePanel = true
            panel.beginSheetModal(for: window) { [self] response in
                activePanel = false
                guard response == .OK, let first = panel.urls.first else {
                    reply(["cancelled": true], nil)
                    return
                }
                if action == "practice" {
                    guard let source = Bundle.main.resourceURL?.appendingPathComponent("examples") else {
                        reply(nil, "未找到演练资料。")
                        return
                    }
                    do {
                        let base = try store.external(first.path)
                        try store.checkFolder(base)
                        let dest = base.appendingPathComponent(
                            "TraceAlong-练习-" + String(UUID().uuidString.prefix(8)), isDirectory: true)
                        try fm.copyItem(at: source, to: dest)
                        NSWorkspace.shared.open(dest)
                        reply(["ok": true], nil)
                    } catch { reply(nil, "无法另存演练包，请选择可写的普通文件夹。") }
                } else if readCard {
                    io.async { [self] in
                        do {
                            let data = try store.cardText(first)
                            DispatchQueue.main.async { reply(data, nil) }
                        } catch {
                            DispatchQueue.main.async {
                                reply(nil, "只支持最多 12,000 字、64 KB 以内的 UTF-8 .md 和 .txt 普通文件。")
                            }
                        }
                    }
                } else if restore {
                    var nativeArgs = args
                    nativeArgs["directory"] = first.path
                    submit(action, nativeArgs, [], reply)
                } else {
                    var files: [Obj] = []
                    var found: [String: URL] = [:]
                    for url in panel.urls {
                        guard
                            let rv = try? url.resourceValues(forKeys: [
                                .isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey, .isAliasFileKey,
                            ]),
                            rv.isRegularFile == true, rv.isSymbolicLink != true, rv.isAliasFile != true
                        else {
                            reply(nil, "请选择普通文件，不接受目录、别名或链接。")
                            return
                        }
                        let token = UUID().uuidString
                        found[token] = url
                        files.append(["token": token, "name": url.lastPathComponent, "size": rv.fileSize ?? 0])
                    }
                    selected.merge(found) { _, new in new }
                    reply(["files": files], nil)
                }
            }
        case "clearSelection":
            selected.removeAll()
            reply(["ok": true], nil)
        case "copy":
            guard let text = args["text"] as? String else {
                reply(nil, "缺少待复制内容。")
                return
            }
            NSPasteboard.general.clearContents()
            if NSPasteboard.general.setString(text, forType: .string) {
                reply(["ok": true], nil)
            } else {
                reply(nil, "未能写入剪贴板。")
            }
        case "plan", "save", "watch":
            let keys = args["tokens"] as? [String] ?? []
            let paths = keys.compactMap { selected[$0]?.path }
            guard paths.count == keys.count else {
                reply(nil, "本次文件选择已失效，请重新选择。")
                return
            }
            var nativeArgs = args
            nativeArgs.removeValue(forKey: "tokens")
            nativeArgs["paths"] = paths
            submit(action, nativeArgs, action == "plan" ? [] : keys, reply)
        case "create", "edit", "list", "poll", "record", "archive", "links", "verify", "scan", "watchMode",
            "unbind", "continueWatch", "reveal", "revealWork", "assign", "grant", "revoke", "share", "hideEvent",
            "card",
            "removeCard", "endJob":
            submit(action, args, [], reply)
        default: reply(nil, "不支持此操作。")
        }
    }

    private func submit(_ action: String, _ args: Obj, _ tokens: [String], _ reply: @escaping Reply) {
        io.async { [self] in
            do {
                var result = Obj()
                if ["previewClient", "installClient", "detachClient"].contains(action) {
                    guard !smoke else { throw Failure("隔离运行不写入客户端。") }
                    let helper = Bundle.main.bundleURL.appendingPathComponent(
                        "Contents/Helpers/" + Release.helperName)
                    result = try store.setupClient(
                        action, args, home: fm.homeDirectoryForCurrentUser, helper: helper)
                } else {
                    result = try store.run(action, args)
                }
                if action == "list", CommandLine.arguments.count == 3, CommandLine.arguments[1] == "--setup" {
                    let requested = CommandLine.arguments[2]
                    result["preset"] = TraceStore.clientNames[requested] != nil ? requested : "choose"
                }
                let restored = result.removeValue(forKey: "restored") as? String
                let reveal = result.removeValue(forKey: "reveal") as? String
                if action == "grant" {
                    let helper = Bundle.main.bundleURL.appendingPathComponent(
                        "Contents/Helpers/" + Release.helperName)
                    result["command"] = helper.path
                }
                let response = result
                DispatchQueue.main.async { [self] in
                    tokens.forEach { selected.removeValue(forKey: $0) }
                    if ["registerAgents", "editAgent"].contains(action) { folders.removeAll() }
                    if let path = reveal {
                        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
                    }
                    if let path = restored {
                        NSWorkspace.shared.open(URL(fileURLWithPath: path, isDirectory: true))
                    }
                    reply(response, nil)
                }
            } catch {
                let text = (error as? LocalizedError)?.errorDescription ?? "文件读写未完成，请检查权限、可用空间和所选文件。"
                DispatchQueue.main.async { reply(nil, text) }
            }
        }
    }
}

let app = NSApplication.shared
app.setActivationPolicy(smoke ? .prohibited : .regular)
private let driver = Driver()
app.delegate = driver
app.run()
