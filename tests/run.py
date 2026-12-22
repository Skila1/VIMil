"""Run the pure career tests and load the full entry script in a simulated VISE host."""
from pathlib import Path
from subprocess import run
from tempfile import TemporaryDirectory
import json
import sys

root = Path(__file__).resolve().parents[1]
luau = sys.argv[1] if len(sys.argv) > 1 else "luau"
run([luau, str(root / "tests/service.luau")], check=True)
run([luau, str(root / "tests/escort.luau")], check=True)
run([luau, str(root / "tests/autopilot.luau")], check=True)
run([luau, str(root / "tests/jet.luau")], check=True)
run([luau, str(root / "tests/logistics.luau")], check=True)
manifest = json.loads((root / "mods.json").read_text())
assert set(manifest["files"]) == {p.relative_to(root).as_posix() for p in (root / "scripts").rglob("*.luau")}
source = (root / "tests/host.luau").read_text(encoding="utf8")
for script in manifest["files"]:
    assert "GET_CLOSEST_VEHICLE" not in (root / script).read_text(encoding="utf8"), f"Unstable vehicle lookup in {script}"
modules = []
for path in manifest["files"]:
    if path.startswith("scripts/lib/"):
        name = Path(path).stem
        body = (root / path).read_text(encoding="utf8")
        modules.append(f'modules["{name}"]=(function()\n{body}\nend)()')
source = source.replace("-- LIBRARIES", "\n".join(modules))
source = source.replace("-- ENTRY", (root / "scripts/vimil.luau").read_text(encoding="utf8"))
with TemporaryDirectory() as tmp:
    script = Path(tmp) / "host.luau"
    script.write_text(source, encoding="utf8")
    run([luau, str(script)], check=True)
