"""Build a network-free, self-contained HTML preview with simulated data only."""
from pathlib import Path
import re,base64
root=Path(__file__).resolve().parent.parent
web=root/'web'
logo='data:image/png;base64,'+base64.b64encode((web/'assets/logo.png').read_bytes()).decode()
html=(web/'index.html').read_text().replace('href="assets/logo.png"','href="data:,"')
html=html.replace("script-src 'self'","script-src 'unsafe-inline'")
def sty(m):
    return '<style>\n'+(web/m[1]).read_text()+'\n</style>'
def script(m):
    content=(web/m[1]).read_text()
    if m[1]=='app.js':
        content,c=re.subn(r"const bridge\s*=\s*window\.webkit\?\.messageHandlers\?\.trace",'const bridge = null',content)
        assert c==1
    assert '</script' not in content.lower()
    return '<script>\n'+content.replace('assets/logo.png',logo)+'\n</script>'
html=re.sub('<link rel="stylesheet" href="([^"]+)">',sty,html)
html=re.sub('<script src="([^"]+)"></script>',script,html)
assert 'window.webkit' not in html and 'assets/' not in html and 'script src=' not in html
out=root/'preview'/'TraceAlong.html'
out.parent.mkdir(exist_ok=True)
out.write_text(html)
print(out.name)
