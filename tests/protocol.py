"""Exercise real independent stdio processes on synthetic temporary data."""
import tempfile, os, json, subprocess, sys, concurrent.futures
from pathlib import Path

server,seed=map(os.path.abspath,sys.argv[1:3])
new="2026-07-28"
meta={"io.modelcontextprotocol/protocolVersion":new,"io.modelcontextprotocol/clientCapabilities":{}}
seq=0
def req(method,params=None):
    global seq
    seq+=1
    return {"jsonrpc":"2.0","id":seq,"method":method,"params":params or {}}
def query(proc,msg):
    line=msg if isinstance(msg,bytes) else json.dumps(msg).encode()
    proc.stdin.write(line+b"\n")
    proc.stdin.flush()
    packet=json.loads(proc.stdout.readline())
    assert packet["jsonrpc"]=="2.0"
    if isinstance(msg,dict): assert packet["id"]==msg["id"]
    return packet
def talk(p,name,params=None,modern=False):
    data={"name":name,"arguments":params or {}}
    if modern:data["_meta"]=meta
    return query(p,req("tools/call",data))["result"]
with tempfile.TemporaryDirectory(dir="/tmp",prefix="TraceAlong-rpc.") as root:
    user=root
    if os.environ.get('TA_USE_BUNDLE')=='1':
        root=str(Path(user)/'Library/Application Support/TraceAlongSpace')
        Path(root).mkdir(mode=0o700,parents=True)
    tokens=json.loads(subprocess.check_output([seed,root,"create"]))
    def spawn(role):
        return subprocess.Popen([server],stdin=subprocess.PIPE,stdout=subprocess.PIPE,env={"HOME":user,"CFFIXED_USER_HOME":user,"TRACEALONG_TOKEN":tokens[role],"TA_FIXTURE_ROOT":root})
    a,b,c=spawn("write"),spawn("read"),spawn("team")
    try:
        assert query(a,b"{bad")["error"]["code"]==-32700
        assert query(a,b"x"*262145)["error"]["code"]==-32600
        assert query(a,req("initialize",{"protocolVersion":"2025-11-25","clientInfo":{"name":"qa","version":"1"},"capabilities":{}}))["result"]["protocolVersion"]=="2025-11-25"
        a.stdin.write(b'{"jsonrpc":"2.0","method":"notifications/initialized"}\n')
        assert query(a,req("ping"))["result"]=={}
        assert len(query(a,req("tools/list"))["result"]["tools"])==4
        assert query(b,req("server/discover"))["error"]["code"]==-32602
        assert query(b,req("server/discover",{"_meta":dict(meta,**{"io.modelcontextprotocol/protocolVersion":"bad"})}))["error"]["code"]==-32022
        assert new in query(b,req("server/discover",{"_meta":meta}))["result"]["supportedVersions"]
        assert len(query(b,req("tools/list",{"_meta":meta}))["result"]["tools"])==3
        assert query(b,req("tools/list"))["error"]["code"]==-32602
        assert query(c,req("initialize",{"protocolVersion":"2025-06-18"}))["result"]["protocolVersion"]=="2025-06-18"
        assert len(query(c,req("tools/list"))["result"]["tools"])==10
        x=talk(a,"trace_resume")["structuredContent"]
        assert x["summary"]=="供协作试验" and 'OWNER_ONLY' not in str(x)
        def checkpoint(p):
            return talk(p,"trace_checkpoint",{"revision":x["revision"],"result":"两端测试","proof":"独立子进程","requestID":"unique"})
        with concurrent.futures.ThreadPoolExecutor(max_workers=2) as pool:
            replies=list(pool.map(checkpoint,[a,c]))
        assert sum(bool(r["isError"]) for r in replies)==1
        y=talk(b,"trace_resume",modern=True)
        assert y["resultType"]=="complete" and y["structuredContent"]["recent"][0]["result"]=="两端测试"
        assert talk(b,"trace_checkpoint",{"revision":y["structuredContent"]["revision"],"result":"不准","proof":"test","requestID":"aaa"},True)["isError"]
        assert talk(a,"trace_context",{"unexpected":True})["isError"]
        assert talk(a,"trace_history",{"before":True})["isError"]
        subprocess.run([seed,root,"revoke"],check=True)
        assert talk(a,"trace_resume")["isError"]
        assert query(a,req("tools/list"))["error"]["code"]==-32000
        assert 'OWNER_ONLY' not in str(talk(b,"trace_resume",modern=True))
    finally:
        for p in (a,b,c):
            p.stdin.close()
            assert p.wait(timeout=5)==0
print("Protocol PASS: legacy, discovery, errors, 3 independent tools clients, race, live revocation")
