"""Fresh home. Cross-connection workflow, no GUI, installed models or accounts."""
from pathlib import Path
import json,sys,os,tempfile,subprocess,shutil
tool,fixture=map(os.path.abspath,sys.argv[1:3])
with tempfile.TemporaryDirectory(prefix='TraceAlong-fresh.',dir='/tmp') as loc:
    home=Path(loc)
    root=home/'Library/Application Support/TraceAlongSpace'
    env=dict(HOME=loc,CFFIXED_USER_HOME=loc,TA_FIXTURE_ROOT=str(root),CODEX_HOME=str(home/'.codex'),
             PATH=os.environ['PATH'],LANG='en_US.UTF-8')
    def invoke(exe,*values,body=None):
        data=None if body is None else json.dumps(body).encode('utf8')+b'\n'
        return subprocess.check_output([exe,*values],env=env,input=data,timeout=15)
    conf=json.loads(invoke(fixture,loc,tool,'create'))
    assert len(conf)==5
    assert 'tracealong' in (home/'.codex/config.toml').read_text()
    assert 'trace_start' in (home/'.codex/AGENTS.md').read_text()
    for sub in ['.claude','.cursor','.workbuddy']:
        skill=(home/sub/'skills/tracealong/SKILL.md').read_text()
        assert 'trace_checkpoint' in skill and 'ta2_' not in skill
    if os.environ.get("TA_CHECK_CODEX")=="1":
        # No account or model access. Read the generated fixture config only.
        cfg=json.loads(invoke('codex','mcp','get','tracealong','--json'))
        assert cfg['transport']['command']==tool and cfg['transport']['args']==conf["codex"]["args"]
        print("Codex CLI · isolated config parse PASS")
    def call(client,name,**args):
        return json.loads(invoke(tool,*conf[client]['args'],'--call',name,body=args))
    for c in conf:
        assert call(c,'trace_status')['active']
    assert call("codex","trace_resume",query="巡展策划")["state"]=="none"
    p=call("codex","trace_start",topic="巡展策划",period="2027-03")
    assert p["created"] and len(p["context"]["references"])==2
    folder=Path(p['workdir'])
    assert folder.parent.samefile(home/'稿件')
    names=['报价.csv','提案.md','提案.pdf','交通.txt']
    for n in names: (folder/n).write_text('合成文件 '+n)
    a=call("codex","trace_checkpoint",projectID=p["projectID"],revision=p["revision"],
           result="初稿完成",proof="四件套",requestID="first",outputs=names,next="复核报价")
    assert a['delivery']['archived'] and a['delivery']['count']==4
    p2=call('workbuddy','trace_resume',query="接着上次的巡展策划")
    assert p2['projectID']==p['projectID'] and p2['recent'][0]['next']=='复核报价'
    assert p2['context']['preferences']=='先给结论'
    assert p2['workdir']==p['workdir']
    (folder/names[0]).write_text("新价")
    a2=call('workbuddy','trace_checkpoint',projectID=p2['projectID'],revision=p2['revision'],
            result="更新报价",proof="核对采购凭据",requestID="second",outputs=names[:1])
    assert a2['delivery']['carried']==3
    assert call('claude','trace_resume',query='继续')['latest']['number']==2
    assert len(call('cursor','trace_lookup',query='巡展')['references'])==2
    config=conf["mcp"]
    with subprocess.Popen([tool,*config['args']],env=env,stdin=subprocess.PIPE,stdout=subprocess.PIPE) as client:
        def rpc(method,params):
            client.stdin.write(json.dumps({"jsonrpc":"2.0","method":method,"id":1,"params":params}).encode()+b'\n')
            client.stdin.flush()
            return json.loads(client.stdout.readline())["result"]
        assert rpc("initialize",{"protocolVersion":"2025-11-25"})["protocolVersion"]=="2025-11-25"
        tools=rpc('tools/list',{})['tools']
        assert 'trace_status' in [t["name"] for t in tools] and "trace_start" not in [t["name"] for t in tools]
        r=rpc("tools/call",{"name":"trace_resume","arguments":{"query":"巡展策划"}})
        assert r["structuredContent"]['latest']['number']==2
        client.stdin.close()
    invoke(fixture,loc,tool,'check')
    invoke(fixture,loc,tool,'undo')
    assert not (home/'.codex/config.toml').exists() and not (home/'.codex/AGENTS.md').exists()
    assert not (home/'.claude/CLAUDE.md').exists()
    print("First run PASS: 5 scoped entries, actual stdio + CLI, 2 handoffs, 4 files, rules restored, no UI")


with tempfile.TemporaryDirectory(prefix='TraceAlong-fresh.',dir='/tmp') as loc:
    home=Path(loc)
    env=dict(HOME=loc,CFFIXED_USER_HOME=loc,TA_FIXTURE_ROOT=str(home/'Library/Application Support/TraceAlongSpace'),
             PATH=os.environ['PATH'],LANG='en_US.UTF-8')
    a,b=json.loads(invoke(fixture,loc,tool,'minimal'))
    def minimal(entry,method,**fields):
        return json.loads(invoke(tool,'--entry',entry,'--call',method,body=fields))
    state=minimal(a,'trace_status')
    assert state['visibleCount']==0 and not any(state[k] for k in ('knowledge','skills','canSaveFiles'))
    assert minimal(b,'trace_status')['role']=='read'
    assert minimal(a,'trace_resume',query='纸鸢春季巡展方案')['state']=='none'
    start=minimal(a,'trace_start',topic='纸鸢春季巡展方案')
    assert start['created'] and 'workdir' not in start and not start['autoDeliveryEnabled']
    assert not start['context']['references']
    saved=minimal(a,'trace_checkpoint',projectID=start["projectID"],revision=start["revision"],
                  requestID='note',result='巡展路线已定',proof='场地确认开放三天',next='补充运费报价')
    assert saved['saved'] and 'delivery' not in saved
    found=minimal(b,'trace_resume',query='接着上次的纸鸢春季巡展方案做')
    assert found['state']=='matched' and found['projectID']==start['projectID']
    assert found['versions']==0 and 'latest' not in found and 'workdir' not in found
    assert found['recent'][-1]['proof']=='场地确认开放三天' and found['recent'][-1]['next']=='补充运费报价'
    assert 'trace_checkpoint' not in found['permissions']
    assert not any((home/k).exists() for k in ['稿件','知识','技能','.codex','.workbuddy'])
    print("Text-only PASS: no folders or files, read-only second client, proof and next step recovered")
