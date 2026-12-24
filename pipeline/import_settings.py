"""How Godot imports some of the pipeline's models, set in their .import files, which are not in git.

usage: import_settings.py        before an import; tools/godot.sh runs it before every one (standard library only)

A model whose one mesh reaches across a whole map is cut into tiles as it is imported (game/tools/cut_to_tiles.gd, task V19).
"""
from pathlib import Path

GAME = Path(__file__).resolve().parents[1] / "game"
WHOLE_MAP = ["assets/bridges.glb", "assets/backdrop.glb", "resorts/*/backdrop.glb"]
# In full precision, since Godot's packed places are 1/65,536 of a mesh's length: half a metre along the city's bridges.
CUT = {"import_script/path": '"res://tools/cut_to_tiles.gd"', "meshes/force_disable_compression": "true"}


def pin_import(glb, params):
    """Make Godot import `glb` with `params` ({"meshes/force_disable_compression": "true"}), whatever the importer's
    defaults say and whether or not the file has an .import yet. Godot fills in every option the file leaves out, and
    reimports a glb whose .import changed. An existing file keeps its other lines. Returns whether anything changed."""
    path = glb.with_name(glb.name + ".import")
    lines = path.read_text().splitlines() if path.exists() else ['[remap]', '', 'importer="scene"', 'type="PackedScene"']
    if "[params]" not in lines:
        lines += ["", "[params]", ""]
    changed = False
    for key, value in params.items():
        want = f"{key}={value}"
        at = lines.index("[params]") + 1
        end = next((i for i in range(at, len(lines)) if lines[i].startswith("[")), len(lines))
        have = [i for i in range(at, end) if lines[i].startswith(key + "=")]
        if have and lines[have[0]] != want:
            lines[have[0]] = want
            changed = True
        elif not have:
            while end > at and lines[end - 1] == "":
                end -= 1
            lines.insert(end, want)
            changed = True
    if changed or not path.exists():
        path.write_text("\n".join(lines) + "\n")
    return changed


if __name__ == "__main__":
    for pattern in WHOLE_MAP:
        for model in sorted(GAME.glob(pattern)):
            if pin_import(model, CUT):
                print(f"{model.relative_to(GAME).as_posix()}: imported in tiles from now on")
