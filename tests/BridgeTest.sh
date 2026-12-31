#!/bin/bash
# Exercises WKWebView's real promise/Swift bridge and TraceStore with a temporary mock picker.
set -eu
cd "$(dirname "$0")/.."
/usr/bin/python3 -B - <<'PY'
from pathlib import Path
import os, plistlib, shutil, subprocess, tempfile
shell = Path("src/main.swift").read_text()

def replace(before, after):
    global shell
    if shell.count(before) != 1:
        raise SystemExit("Update test fixture for changed native code: " + before[:56])
    if before.startswith("const data ="):
        after = chr(10).join("            "+line.strip() for line in after.splitlines() if line.strip())
    shell = shell.replace(before, after)

# A fresh executable in a temporary bundle has no normal launch path or Finder access.
replace("folder = try dataDirectory()", "guard smoke else { exit(9) }; folder = try dataDirectory()")
replace('!smoke || action == "list"', 'smoke && action != "copy"')
replace("let panel = NSOpenPanel()", "let panel = MockPanel()")
replace("NSWorkspace.shared.open(dest)", "precondition(dest.path.hasPrefix(MockPanel.root.path))")
replace("NSWorkspace.shared.open(URL(fileURLWithPath: path, isDirectory: true))",
        'precondition(path.hasPrefix(MockPanel.root.path + "/"))')
replace('let folderPanel = NSOpenPanel()', 'var folderPanel=MockPanel()')
replace('guard !smoke else { throw Failure("隔离运行不写入客户端。") }', 'guard smoke else{exit(3)}')
replace('home: fm.homeDirectoryForCurrentUser, helper: helper','home:MockPanel.root.appendingPathComponent("user"),helper:helper')
replace("deadline: .now() + 4.85","deadline: .now() + 45")
shell += """
private struct MockPanel {
    static let root = Bundle.main.bundleURL.deletingLastPathComponent()
    var prompt = "", message = ""
    var directoryURL:URL?
    var canChooseDirectories = false, canChooseFiles = true, canCreateDirectories = false
    var allowsMultipleSelection = false, resolvesAliases = false
    var urls: [URL] {
        if canChooseDirectories { return [Self.root.appendingPathComponent("export")] }
        return [Self.root.appendingPathComponent("sample.txt")]
    }
    func beginSheetModal(for window: NSWindow, completionHandler: (NSApplication.ModalResponse) -> Void) {
        completionHandler(.OK)
    }
}
"""
replace("let panel = MockPanel()", "var panel = MockPanel()")
replace("const data = await window.webkit.messageHandlers.trace.postMessage({action:'list',args:{}});", """
        const request = (action,args={}) => window.webkit.messageHandlers.trace.postMessage({action,args});
        const check = (value,name) => {if (!value) throw Error(name)};
        check((await request('list')).projects.length === 0, 'empty');
        const id = (await request('create',{title:'试验',cover:2,note:'修改前'})).id;
        const edit = await request('edit',{id,done:false,title:'巡展',cover:1,note:'修改后'});
        check(edit.projects[0].note === '修改后', 'edit');
        const [f] = (await request('pick')).files;
        check(f.token && f.size>0 && f.name==='sample.txt' && !f.path, 'picked');
        const plan = await request('plan',{id,tokens:[f.token],base:0,note:'首批',carry:[]});
        const first = await request('save',{id,tokens:[f.token],base:0,note:'首批',carry:[],planID:plan.planID});
        check(first.projects[0].versions[0].files[0].name===f.name,'save');
        let stale = false;
        try { await request('save',{id,tokens:[f.token],base:1,carry:[]}) }
        catch(e) { stale = String(e).includes('选择已失效') }
        check(stale,'stale file choice');
        const restored = await request('restore',{id,number:1});
        check(restored.projects && !restored.restored,'restore');

        const find = s => document.querySelector(s);
        const hit = s => { const node=find(s);check(node && !node.disabled, 'no target ' + s);node.click() };
        async function until(fn){for(let n=0;n<400;n++){if(fn()&&!document.body.classList.contains("busy"))return;if(find("#err")&&!find("#err").hidden)throw Error(find("#err").innerText); await request("list")}throw Error('UI timed out: '+fn.toString()+document.body.innerText.slice(-500))}
        await until(()=>find('.journey-page'));
        hit('[data-step="0"]');
        check(find('.fold').innerText.includes('第 2 版'),'first stop');
        hit('#advance');hit('#advance');hit('#advance');hit('#advance');
        check(find('.fold').innerText.includes('新旧两套'),'finish simulation');
        hit('[data-do=history]');
        check(find('.version')?.innerText.includes('第 3 版'),'simulation ties to history');
        hit('[data-do=home]');hit('#advance');
        hit('[data-do=practice]');
        await until(()=>find('#flash')?.innerText.includes('已另存三批'));
        hit('[data-do=gallery]');
        check(find('.ta-book'),'gallery');
        hit('[data-do=map]');
        check(find('.ta-node'),'map');
        hit('[data-do=home]');
        hit('.trailNav [data-do=detail]');hit('#bar [data-do=create]');
        find('#title').value='巡展月报';
        find('#note').value='仅本机测试备注';
        hit('[data-do=commitCreate]');
        await until(()=>find('.paper h1')?.textContent==='巡展月报');
        hit('[data-do=save]');
        hit('#pick');
        await until(()=>find('#picked .fileline'));
        find('#verNote').value='保留本批';
        hit('#reviewBatch');
        await until(()=>find('#commitSave'));
        hit('#commitSave');
        await until(()=>find('.paper .fileline'));
        hit('[data-do=history]');
        check(find('.version')?.innerText.includes('sample.txt'),'version');
        hit('[data-do=handoff]');
        check(find('#memo').value.includes('巡展月报')&&!find('#memo').value.includes('仅本机测试备注')&&!find('#memo').value.includes('保留本批')&&!find('#memo').value.includes('sample.txt'),'private notes and file names excluded');
        hit('#addNames');
        check(find('#memo').value.includes('sample.txt')&&find('#addNames').disabled,'optional file names');
        hit('#panel [data-do=close]');
        hit('[data-do=toggle]');
        await until(()=>find('[data-do=toggle]').innerText==='重新打开');
        hit('[data-do=toggle]');
        await until(()=>find('[data-do=toggle]').innerText==='标记完成');
        hit('[data-do=access]');
        hit('[data-do=grant]');
        find('#agentName').value='测试 agent';
        find('#role').value='team';
        find('#role').dispatchEvent(new Event('change'));
        hit('#consent');
        hit('#agree');
        await until(()=>find('#config'));
        const item=JSON.parse(find('#config').value);
        const entry=Object.values(item.mcpServers)[0];
        check(entry.command.endsWith('/Contents/Helpers/tracealong-mcp')&&entry.env.TRACEALONG_TOKEN.length===48,'config');
        hit('#panel [data-do=close]');
        hit('[data-do=team]');hit('[data-do=assign]');
        find('#taskName').value='检查示例';
        find('#fileNames').value='sample.txt';
        hit('#agree');
        await until(()=>find('[data-do^=endJob]'));
        hit('[data-do=context]');
        hit('[data-do=card]');
        find('#cardName').value='排版';
        find('#body').value='分段列示';
        hit('input[name=to]');
        hit('#agree');
        await until(()=>find('.bodytext')?.textContent==='分段列示');
        hit('[data-do=access]');
        hit('[data-do^=revoke]');
        hit('#agree');
        await until(()=>!find('[data-do^=revoke]'));
        hit('[data-do=protect]');
        hit('[data-do=watch]');
        hit('#agree');
        await until(()=>find('[data-do^=watchMode]'));
        hit('[data-do^=watchMode]');
        await until(()=>find('[data-do^=watchMode]').textContent==='继续保护');
        hit('[data-do=storage]');
        hit('[data-do^=export]');
        hit('#agree');
        await until(()=>!find('dialog').open);
        hit('[data-do=home]');hit('#bar [data-do=setup]');
        hit('input[value=codex]');
        hit('input[value=claude]');
        hit('#forward');await until(()=>find('[data-folder=work]'));hit('[data-folder=work]');
        await until(()=>find('[data-reset=work]'));
        find('#habits').value='先简述结论';
        hit('#forward');
        check(find('#forward').disabled,'consent is not preselected');
        await until(()=>find('#approve'));hit('#approve');hit('#forward');
        await until(()=>find('#applyClient'));
        check(find('.onboarding').innerText.includes('config.toml'),'configuration diff');
        hit('#applyClient');
        await until(()=>find('#pTitle')?.textContent==='回到你的 agent');
        hit('#panel [data-do=close]');
        check(find('.connect').innerText.includes('等首次调用'),'installed distinct from connected');
        hit('[data-do^=testAgent]');
        check(find('#verifyCopy')&&find('blockquote').innerText.includes('trace_status')&&!find('blockquote').innerText.includes('trace_start'),'read-only verification prompt');
        hit('#panel [data-do=close]');
        hit('[data-do^=pause]');
        await until(()=>find('.connect').innerText.includes('已暂停'));
        const data = await request('list');
        check(data.agents.length===2&&!data.agents[0].active,'two client setup');
        check(!data.projects[0].memberIDs.length,'older work still private');
        check(!data.projects[0].grants.length && !data.projects[0].cards[0].audiences.length,'revocation clears selection');
        check(!data.projects[0].watches[0].enabled,'pause');
        check(data.projects[0].jobs[0].state==='released','revoke active assignment');
        hit('[data-do=home]');
        check(find('#journeyChoice').value==='0'&&find('.ink-route'), 'actual project visible');
        hit('[data-step="0"]');
        check(find('.trailNav button').dataset.do==='agents'&&find('.fold').innerText.includes('共享进展')&&!find('.fold').innerText.includes('仅本机测试备注'),'real home starts with agent progress');
        hit('[data-step="1"]');
        check(find('.fold').innerText.includes('依据'),'proof');
        hit('[data-step="2"]');
        check(find('.fold').innerText.includes('只有你可见'),'private audience');
        hit('[data-step="3"]');
        check(find('.fold').innerText.includes('交接摘要'),'next step');
        hit('.trailNav [data-do=detail]');
        check(find('.tab.on').textContent==='工作记录','record tab before files');

        check(data.projects[0].versions[0].files[0].name==='sample.txt','saved from UI');
        check(data.projects[1].title==='巡展' && data.projects[1].versions.length===1,'final list');
        """)
replace('guard case .success(let value) = result,', '''
            if case .failure(let e) = result { print(e) }
            guard case .success(let value) = result,''')

with tempfile.TemporaryDirectory(prefix="TraceAlong-test.", dir="/tmp") as tmp:
    p = Path(tmp)
    app = p / "Fixture.app"
    contents = app / "Contents"
    web = contents / "Resources" / "web"
    exe = contents / "MacOS" / "Fixture"
    web.mkdir(parents=True)
    (p/"user").mkdir()
    (contents/"Helpers").mkdir()
    shutil.copyfile("/usr/bin/true",contents/"Helpers"/"tracealong-mcp")
    (contents/"Helpers"/"tracealong-mcp").chmod(0o755)
    exe.parent.mkdir()
    (p / "export").mkdir()
    (p / "sample.txt").write_text("本机文件交接试验")
    (p / "main.swift").write_text(shell)
    (contents / "Info.plist").write_bytes(plistlib.dumps(dict(
        CFBundleIdentifier="org.tracealong.tests.bridge",CFBundleExecutable="Fixture",CFBundlePackageType="APPL")))
    shutil.copytree("web",web,dirs_exist_ok=True)
    shutil.copytree("examples",web.parent/"examples")
    subprocess.run(["xcrun","swiftc","-swift-version","5",*[str(f) for f in sorted(Path("src").glob("*.swift")) if f.name != "main.swift"],str(p/"main.swift"),"-o",str(exe)],check=True)
    subprocess.run(["codesign","--sign","-","--timestamp=none",str(app)],check=True)
    root = Path(subprocess.check_output(["mktemp","-d","/tmp/TraceAlong-smoke.XXXXXXXX"],text=True).strip())
    try:
        subprocess.run([str(exe),"--smoke",str(root)],check=True,timeout=55)
        if len(list((p / "export").glob("*/02/*.pdf")))!=1:raise SystemExit("no sample exported")
        assert "mcp_servers.tracealong" in (p/"user/.codex/config.toml").read_text()
        assert (p/"user/.claude/skills/tracealong/SKILL.md").exists()
        restored = list((p / "export").glob("*/sample.txt"))
        if len(list((p / "export").glob("*/TraceAlong.json")))!=1 or len(restored) != 1 or restored[0].read_bytes() != "本机文件交接试验".encode():
            raise SystemExit("Export check failed")
        print("Bridge PASS: list, create, edit, pick, save, stale selection, restore, bytes + UI journey, practice, gallery, map, create, save, history, handoff, close, reopen, grant, assignment, cards, revoke, watch, pause, export, onboarding, isolated settings, progress-first home, private summary")
    finally:
        shutil.rmtree(root)
PY
