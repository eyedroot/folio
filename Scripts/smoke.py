import json
import os
import plistlib
from collections import Counter
from pathlib import Path
import subprocess
from tempfile import TemporaryDirectory

project = Path(__file__).resolve().parents[1]
bundle = project / "dist/release/Folio.app"
contents = bundle / "Contents"
helper = contents / "Helpers/folio"
resources = contents / "Resources"
info = plistlib.loads((contents / "Info.plist").read_bytes())
picker = contents / "Helpers/FolioPicker.app/Contents"
picker_info = plistlib.loads((picker / "Info.plist").read_bytes())
assert picker_info["CFBundleIdentifier"] == info["CFBundleIdentifier"] + ".Picker"
assert picker_info["LSUIElement"] and picker_info["CFBundleExecutable"] == "FolioPicker"
assert picker_info["CFBundleShortVersionString"] == info["CFBundleShortVersionString"]
assert os.access(picker / "MacOS/FolioPicker", os.X_OK)
icon = info["CFBundleIconFile"]
assert (resources / icon).read_bytes() == (project / "Resources" / icon).read_bytes()
assert bundle.stat().st_mtime_ns >= (resources / icon).stat().st_mtime_ns
diagrams = resources / "Folio_FolioApp.bundle/Contents/Resources/Mermaid"
for name in ("mermaid.min.js", "render.js", "LICENSE", "THIRD_PARTY_NOTICES"):
    assert (diagrams / name).read_bytes() == (project / "Sources/FolioApp/Mermaid" / name).read_bytes()
strings = project / "Sources/FolioStrings/Languages"
languages = {path.stem for path in strings.glob("*.strings")}
for code in languages:
    copied = resources / "Folio_FolioStrings.bundle/Contents/Resources/Languages" / f"{code}.strings"
    assert copied.read_bytes() == (strings / f"{code}.strings").read_bytes(), code
for folder in (resources, picker / "Resources"):
    assert {path.stem for path in folder.glob("*.lproj")} == languages | {"en"}


def invoke(*args, input_text="", success=True):
    process = subprocess.run([str(helper), "--vault", str(vault), *args],
                             input=input_text, capture_output=True, text=True, timeout=20,
                             env=launch_env)
    assert (process.returncode == 0) == success, (args, process.stderr)
    return json.loads(process.stdout if success else process.stderr)


def send(method, params=None, notification=False):
    message = {"jsonrpc": "2.0", "method": method}
    if not notification:
        message["id"] = 1
    if params is not None:
        message["params"] = params
    server.stdin.write(json.dumps(message) + "\n")
    server.stdin.flush()
    if notification:
        return
    response = json.loads(server.stdout.readline())
    assert response["id"] == 1 and "result" in response, response
    return response["result"]


with TemporaryDirectory(prefix="folio-smoke-") as workspace:
    isolated_home = Path(workspace) / "home"
    isolated_home.mkdir()
    launch_env = os.environ.copy()
    launch_env.update(HOME=str(isolated_home), CFFIXED_USER_HOME=str(isolated_home))
    history = isolated_home / "Library/Application Support/Folio/History"

    def versions():
        return Counter(path.read_bytes() for path in history.rglob("*.mdhistory"))

    version = subprocess.run([str(helper), "--version"], capture_output=True, text=True,
                             timeout=20, env=launch_env, check=True)
    assert version.stdout.strip() == "folio " + info["CFBundleShortVersionString"]
    vault = Path(workspace) / "검증용 노트"
    vault.mkdir()
    name = "일정.md"
    initial = "# 여행 계획\r\n\r\n기차표 예약\r\n"
    assert invoke("create", name, "--stdin", input_text=initial, success=False)["code"] == "write_disabled"
    created = invoke("--allow-write", "create", name, "--stdin", input_text=initial)
    assert created["text"] == initial
    assert not versions()
    assert invoke("--allow-write", "create", name, "--stdin", success=False)["code"] == "exists"
    assert invoke("list")["files"][0]["path"] == name
    assert invoke("read", name)["text"] == initial
    assert invoke("read", "../outside.md", success=False)["code"] == "invalid_path"
    options = ["--allow-write", "patch", name, "--if-version", created["version"], "--stdin"]
    patch = json.dumps({"old": "기차표 예약", "new": "기차표 예약 완료"})
    assert invoke(*options, input_text=patch)["dryRun"]
    assert (vault / name).read_bytes() == initial.encode()
    assert not versions()
    result = invoke(*options, "--apply", input_text=patch)
    patched = initial.replace("예약", "예약 완료")
    assert (vault / name).read_bytes() == patched.encode()
    assert versions() == Counter([initial.encode()])
    assert invoke(*options, "--apply", input_text=patch, success=False)["code"] == "version_conflict"
    assert versions() == Counter([initial.encode()])

    names = {tool["name"] for tool in invoke("tools")["tools"]}
    assert "read_note" in names and "create_note" not in names
    assert invoke("call", "read_note", "--stdin",
                  input_text=json.dumps({"path": name}))["text"] == patched
    assert invoke("call", "create_note", "--stdin", success=False,
                  input_text=json.dumps({"path": "a.md", "text": "a"}))["code"] == "write_disabled"

    for write in [False, True]:
        arguments = [str(helper), "--vault", str(vault)] + (["--allow-write"] if write else []) + ["mcp"]
        with subprocess.Popen(arguments, stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True,
                              env=launch_env) as server:
            try:
                hello = send("initialize", {"protocolVersion": "2025-11-25", "capabilities": {},
                                            "clientInfo": {"name": "FolioTest", "version": "1"}})
                assert hello["protocolVersion"] == "2025-11-25"
                assert hello["serverInfo"]["version"] == info["CFBundleShortVersionString"]
                send("notifications/initialized", notification=True)
                tools = {tool["name"] for tool in send("tools/list")["tools"]}
                assert ("create_note" in tools) == write
                assert ("patch_note" in tools) == write
                assert {"list_notes", "search_notes", "get_links", "read_note"}.issubset(tools)
                note = send("tools/call", {"name": "read_note", "arguments": {"path": name}})
                assert json.loads(note["content"][0]["text"]) == note["structuredContent"]
                assert note["structuredContent"]["version"] == result["version"]
                resource = send("resources/list")["resources"][0]
                read = send("resources/read", {"uri": resource["uri"]})["contents"][0]
                assert read["text"] == patched
                prompt = send("prompts/list")["prompts"][0]
                assert prompt["name"] and prompt["description"]
                if write:
                    draft = send("tools/call", {"name": "create_note", "arguments": {
                        "path": "여행.md", "text": "# 준비물\n[[일정]]"}})
                    assert draft["structuredContent"]["text"] == "# 준비물\n[[일정]]"
                    assert versions() == Counter([initial.encode()])
                    dated = send("tools/call", {"name": "set_dates", "arguments": {
                        "path": "여행.md", "version": draft["structuredContent"]["version"],
                        "createdAt": "2025-12-22T10:00:00+09:00",
                        "modifiedAt": "2025-12-23T04:13:40Z"}})["structuredContent"]
                    assert dated["created"] == "2025-12-22T01:00:00Z"
                    file = (vault / "여행.md").stat()
                    assert (file.st_birthtime, file.st_mtime) == (1766365200, 1766463220)
                    saved = send("tools/call", {"name": "save_artifact", "arguments": {
                        "path": "보고서.html", "html": "<!DOCTYPE html><title>보고서</title>"}})
                    assert saved["structuredContent"]["link"] == "[[보고서.html]]"
                    assert 'folio:source" content="FolioTest"' in (vault / "보고서.html").read_text()
                    params = {"name": "patch_note", "arguments": {
                        "path": name, "version": result["version"], "old": "기차표", "new": "승차권"}}
                    assert send("tools/call", params)["structuredContent"]["dryRun"]
                    assert versions() == Counter([initial.encode()])
                    params["arguments"]["dryRun"] = False
                    assert "승차권" in send("tools/call", params)["structuredContent"]["text"]
                    assert versions() == Counter([initial.encode(), patched.encode()])
            finally:
                server.stdin.close()
                server.wait(timeout=10)
                assert server.returncode == 0

    assert {entry.name for entry in vault.iterdir()} == {name, "여행.md", "보고서.html"}

    print("Folio CLI, MCP and isolated history smoke tests passed")
