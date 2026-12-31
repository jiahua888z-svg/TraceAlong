"""Optional Python and TypeScript interoperability. No agents, cloud or accounts."""
import asyncio, tempfile, os, sys, subprocess, json
from pathlib import Path
from mcp import ClientSession, StdioServerParameters
from mcp.client.stdio import stdio_client

async def run():
    exe,fixture,script,multi=map(os.path.abspath,sys.argv[1:])
    for long in (False,True):
        with tempfile.TemporaryDirectory(dir="/tmp",prefix="TraceAlong-fresh.") as user:
            root=user
            if os.environ.get('TA_USE_BUNDLE')=='1' or long:
                root=str(Path(user)/'Library/Application Support/TraceAlongSpace')
                Path(root).mkdir(mode=0o700,parents=True)
            base=dict(HOME=user,CFFIXED_USER_HOME=user,TA_FIXTURE_ROOT=root,PATH=os.environ['PATH'])
            if long:
                profiles=json.loads(subprocess.check_output([multi,user,exe,"create"]))
                writer=dict(base,TA_ARGS=json.dumps(profiles["codex"]["args"]))
                reader=base
                args=profiles["mcp"]["args"]
            else:
                keys=json.loads(subprocess.check_output([fixture,root,'create']))
                writer=dict(base,TRACEALONG_TOKEN=keys["write"])
                reader=dict(base,TRACEALONG_TOKEN=keys["read"])
                args=[]
            subprocess.run(['node',script,exe],env=writer,check=True,timeout=35)
            settings=StdioServerParameters(command=exe,env=reader,args=args)
            async with stdio_client(settings) as (read,write):
                async with ClientSession(read,write) as client:
                    result=await client.initialize()
                    names=[x.name for x in (await client.list_tools()).tools]
                    assert 'trace_checkpoint' not in names
                    content=await client.call_tool("trace_resume",{"query":"接着上次的巡展策划"} if long else {})
                    output=json.loads(content.content[0].text)
                    assert not content.isError and output["recent"][0]["result"]=="第一端已复核"
                    assert 'OWNER_ONLY' not in content.content[0].text
                    if long:
                        assert output["state"]=="matched" and output["latest"]["count"]==1
                        assert output["context"]["preferences"]=="先给结论"
                        assert len(output["context"]["references"])==2 and 'trace_status' in names
                    else: assert len(names)==3
                    print("Python SDK · read after TS PASS",result.protocolVersion,"persistent" if long else "single")
asyncio.run(run())
