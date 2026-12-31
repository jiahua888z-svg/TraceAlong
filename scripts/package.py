#!/usr/bin/env python3
"""Assemble offline release candidates from explicitly listed files. Never pushes."""
from pathlib import Path, PurePosixPath
from xml.etree import ElementTree
import hashlib, os, re, subprocess, sys, tempfile, zipfile, shutil, io
import unicodedata

ROOT = Path(__file__).resolve().parents[1]
os.chdir(ROOT)
version = re.search(r"^VERSION=([0-9a-z.-]+)$", Path("scripts/version.sh").read_text(), re.M)[1]
tag = "TraceAlong-" + version
app = Path("dist", version + "-universal", "TraceAlong.app")
out = ROOT / "release" / version
names = [
    ".github/ISSUE_TEMPLATE/bug_report.yml", ".github/PULL_REQUEST_TEMPLATE.md",
    ".gitignore", "LICENSE", "README.md", "README.en.md", "CHANGELOG.md",
    "CONTRIBUTING.md", "SECURITY.md", "PRIVACY.md", "NOTICE.md", "build.sh", "install.sh", "INSTALL.md", "AGENTS.md",
    "skills/tracealong/SKILL.md", "mcp/main.swift", "examples/README.txt",
    "examples/01/出行说明.docx",
]
groups = {
    "src": "Models.swift Coordination.swift Delivery.swift Protection.swift Sharing.swift Store.swift Transfer.swift AgentSpace.swift LibrarySearch.swift ClientSetup.swift main.swift",
    "web": "setup.js setup.css app.js assets/logo.png demo.js files.js icons.js index.html style.css trace.css trace.js views.css views.js workspace.css workspace.js",
    "scripts": "preview.py test.sh version.sh package.py",
    "tests": "AgentFlow.swift AgentFixture.swift first_run.py Advanced.swift BridgeTest.sh Exercise.swift Fixture.swift StoreTests.swift interop.mjs interop.py protocol.py",
    "docs": "AGENTS-GUIDE.md QUICKSTART.md RELEASE.md RELEASE_NOTES.md STORAGE.md images/agents.png images/folders.png images/detail.png images/home.png images/map.png",
}
for d, files in groups.items():
    names.extend(d + "/" + x for x in files.split())
for folder in ("01","02","03"):
    names.extend("examples/"+folder+"/"+file for file in ("运输预算.xlsx","巡展提案.pptx","巡展提案.pdf"))
names.sort()
assert len(names) == len(set(names))
forbidden = [
    rb'(?i)/(?:Users|home)/[^/\s]{2,}/',
    rb'-----BEGIN [A-Z ]{1,32}PRIVATE KEY-----',
    rb'ta[12]_[a-zA-Z0-9+/]{43}=',
    rb'(?:github_pat_|gh[pousr]_)[a-zA-Z0-9_]{25,}',
    rb'(?i)\b(?:sk-[a-zA-Z0-9_-]{24,}|AKIA[A-Z0-9]{16})\b',
]
def stop(reason):
    raise SystemExit(reason)
def checkfile(path):
    p = Path(path)
    if not p.is_file() or p.resolve() != ROOT / p:
        stop("Missing file or symlink: " + str(p))
def inspect(name, raw):
    if any(re.search(rx, raw) for rx in forbidden):
        stop("Review potentially sensitive data in " + name)
    if name.endswith((".xlsx",".docx",".pptx")):
        with zipfile.ZipFile(io.BytesIO(raw)) as package:
            for key in package.namelist():
                if not key.endswith((".xml",".rels")):
                    stop("Unexpected embedded object: " + name+"/"+key)
                doc = package.read(key)
                inspect(name+"/"+key, doc)
                dom = ElementTree.fromstring(doc)
                if any(e.get("TargetMode")=="External" for e in dom.iter()):
                    stop("External relationship in "+name)
                if key=="docProps/core.xml":
                    for element in dom:
                        if element.tag.split("}")[-1] in ("creator","lastModifiedBy") and element.text not in ("TraceAlong",None):
                            stop("Unexpected author in "+name)
    if name.endswith(".pdf") and any(tag in raw for tag in (b'/JavaScript',b'/Launch ',b'/EmbeddedFile',b'/URI ')):
        stop("Review PDF active content in "+name)
def digest(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()

def run(*args):
    subprocess.run(args,check=True)

def check_app(path):
    run("codesign","--verify","--strict","--deep",str(path))
    sign=subprocess.run(["codesign","-dv","--verbose=4",str(path)],capture_output=True,check=True).stderr
    if b"Signature=adhoc" not in sign or b"runtime" not in sign:
        stop("This script accepts local ad hoc builds with hardened runtime only.")
    for binary in ("MacOS/TraceAlong","Helpers/tracealong-mcp"):
        run("xcrun","lipo",str(path/"Contents"/binary),"-verify_arch","arm64","x86_64")
    expected={"Contents/"+x for x in (
        "Info.plist","_CodeSignature/CodeResources","MacOS/TraceAlong","Helpers/tracealong-mcp",
        "Resources/AppIcon.icns","Resources/LICENSE")}
    for n in names:
        if n.startswith(("web/","examples/")) or n=="LICENSE":
            k="Contents/Resources/"+n
            expected.add(k)
            if digest(path/k)!=digest(n):
                stop("Bundle is stale: "+n)
    present=set()
    for f in path.rglob("*"):
        if f.is_symlink():stop("No symlinks in app")
        if f.is_file():
            key=unicodedata.normalize("NFC",f.relative_to(path).as_posix())
            present.add(key)
            inspect(key,f.read_bytes())
    if present!=expected:
        stop("Unexpected application contents: "+str(expected^present))

if (ROOT/"release").is_symlink() or out.exists() or out.is_symlink():
    stop("Refusing to overwrite an existing delivery or use a symlink.")
for name in names:
    checkfile(name)
    inspect(name,Path(name).read_bytes())
    if name.endswith(".md"):
        for rel in re.findall(r'\]\(([^)\s]+)\)',Path(name).read_text()):
            if rel.startswith(("https://","#")):continue
            target=(Path(name).parent/rel).resolve().relative_to(ROOT).as_posix()
            if target not in names and not any(f.startswith(target+"/") for f in names):
                stop("Unresolved documentation link in "+name+": "+rel)
check_app(app)
run(sys.executable,"-B","scripts/preview.py")
out.parent.mkdir(exist_ok=True)
with tempfile.TemporaryDirectory(dir=out.parent) as stage:
    tmp=Path(stage)
    source=tmp/(tag+"-source.zip")
    with zipfile.ZipFile(source,"w",compression=zipfile.ZIP_DEFLATED) as z:
        for n in names:
            item=zipfile.ZipInfo("TraceAlong/"+n,(2026,12,31,0,0,0))
            item.create_system=3
            item.external_attr=(0o100755 if n.endswith(".sh") else 0o100644)<<16
            item.compress_type=zipfile.ZIP_DEFLATED
            z.writestr(item,Path(n).read_bytes())
    native=tmp/(tag+"-macOS-universal-local-only.zip")
    # Ad hoc local builds only. Set deterministic member timestamps and modes
    # so the archive carries neither home-directory permissions nor build times.
    # This does not apply to notarized packages with stapled metadata.
    with zipfile.ZipFile(native, "w") as z:
        for f in sorted(app.rglob("*")):
            if not f.is_file():
                continue
            key=unicodedata.normalize("NFC",f.relative_to(app.parent).as_posix())
            item=zipfile.ZipInfo(key,(2026,12,31,0,0,0))
            item.create_system=3
            executable=key.endswith(("/MacOS/TraceAlong","/Helpers/tracealong-mcp"))
            item.external_attr=(0o100755 if executable else 0o100644)<<16
            item.compress_type=zipfile.ZIP_DEFLATED
            z.writestr(item,f.read_bytes())
    for path in (source,native):
        with zipfile.ZipFile(path) as z:
            if z.testzip() or len(set(z.namelist()))!=len(z.namelist()):stop("Archive error")
            for item in z.infolist():
                k=PurePosixPath(item.filename)
                if k.is_absolute() or ".." in k.parts or any(elem in (".DS_Store","__MACOSX",".git") for elem in k.parts):
                    stop("Invalid ZIP entry")
                if (item.external_attr>>16)&0o170000==0o120000:stop("Symbolic link found")
    with tempfile.TemporaryDirectory() as clean:
        run("/usr/bin/ditto","-x","-k",str(native),clean)
        check_app(Path(clean)/"TraceAlong.app")
    shutil.copyfile("preview/TraceAlong.html",tmp/(tag+"-preview.html"))
    shutil.copyfile("docs/RELEASE_NOTES.md",tmp/"RELEASE_NOTES.md")
    sums=[]
    for f in sorted(tmp.iterdir()):
        inspect(f.name,f.read_bytes())
        sums.append(digest(f)+"  "+f.name)
    (tmp/"SHA256SUMS").write_text("\n".join(sums)+"\n")
    if out.exists():stop("Newer output detected")
    tmp.rename(out)
print("Files in source:",len(names))
print("Local artifacts:",out.relative_to(ROOT))
