"""Make the app's icon drawings as template vector imagesets, in the catalog format of the Tonight tab's pot
(Assets.xcassets/Brand/brand-tab-pot): <svg> with width, height and viewBox 0 0 256 256 only, one <path> with d only
(no fill, no currentColor: template rendering takes the foreground colour), and explicit M L C Z commands only
(Phosphor's arcs and quadratic curves become the same shapes as cubic curves).

The Pilot design's screens draw every icon with Phosphor (MIT, @phosphor-icons/core 2.1.1) at the size of its box, and
the Kitchen tab with their own fridge (an outlined body with a shelf line and two handles; filled, with the lines cut
out, when the tab is on). Phosphor's files are filled outlines already; the fridge is drawn here as outlines from the
design's strokes (16 units wide, round caps, the body's corner radius 20 on the stroke's centre).
PilotIcon.assetName (Views/Pilot/PilotIcons.swift) names the drawing each icon shows.

  python3 -I -B make_icons.py <@phosphor-icons/core 2.1.1 folder> <KitchenBrain/Assets.xcassets folder>
(needs fontTools: pip install fonttools). It writes Assets.xcassets/Icons; the output is byte-identical on every run.
The Tonight tab's pot (Brand/brand-tab-pot and brand-tab-pot-fill) was made the same way, from cooking-pot.
"""
import json
import os
import re
import sys
import xml.etree.ElementTree as ET

from fontTools.pens.recordingPen import RecordingPen
from fontTools.svgLib.path import parse_path

core, catalog = sys.argv[1], sys.argv[2]
SVG_NS = "{http://www.w3.org/2000/svg}"
FOLDER = os.path.join(catalog, "Icons")

# imageset name -> Phosphor file (relative to the core folder)
PHOSPHOR = {
    "ph-caret-right": "assets/regular/caret-right.svg",
    "ph-caret-left": "assets/regular/caret-left.svg",
    "ph-check-bold": "assets/bold/check-bold.svg",
    "ph-plus": "assets/regular/plus.svg",
    "ph-plus-bold": "assets/bold/plus-bold.svg",
    "ph-minus-bold": "assets/bold/minus-bold.svg",
    "ph-x": "assets/regular/x.svg",
    "ph-x-bold": "assets/bold/x-bold.svg",
    "ph-x-circle-fill": "assets/fill/x-circle-fill.svg",
    "ph-copy": "assets/regular/copy.svg",
    "ph-magnifying-glass": "assets/regular/magnifying-glass.svg",
    "ph-camera": "assets/regular/camera.svg",
    "ph-users-three": "assets/regular/users-three.svg",
    "ph-pencil-simple": "assets/regular/pencil-simple.svg",
    "ph-gear": "assets/regular/gear.svg",
    "ph-export": "assets/regular/export.svg",
    "ph-dots-three": "assets/regular/dots-three.svg",
    "ph-timer": "assets/regular/timer.svg",
    "ph-trash": "assets/regular/trash.svg",
    "ph-calendar-blank": "assets/regular/calendar-blank.svg",
    "ph-calendar-blank-fill": "assets/fill/calendar-blank-fill.svg",
    "ph-basket": "assets/regular/basket.svg",
    "ph-basket-fill": "assets/fill/basket-fill.svg",
}


def ntos(v):
    text = ("%.3f" % v).rstrip("0").rstrip(".")
    return "0" if text in ("-0", "") else text


def path_data(recording):
    out = []
    last = start = (0, 0)
    for op, pts in recording.value:
        nums = " ".join(f"{ntos(x)} {ntos(y)}" for x, y in pts)
        if op == "moveTo":
            out.append("M" + nums)
        elif op == "lineTo":
            out.append("L" + nums)
        elif op == "curveTo":
            assert len(pts) == 3, pts
            out.append("C" + nums)
        elif op == "qCurveTo":
            # A quadratic curve as the same cubic (handles at two thirds), so the files hold M L C Z only, as the pot.
            assert len(pts) == 2, pts
            (qx, qy), (x2, y2) = pts
            x0, y0 = last
            c = [(x0 + 2 / 3 * (qx - x0), y0 + 2 / 3 * (qy - y0)), (x2 + 2 / 3 * (qx - x2), y2 + 2 / 3 * (qy - y2)), (x2, y2)]
            out.append("C" + " ".join(f"{ntos(x)} {ntos(y)}" for x, y in c))
        elif op in ("closePath", "endPath"):
            out.append("Z")
        else:
            raise SystemExit(f"unexpected pen operation {op}")
        if op == "moveTo":
            start = pts[-1]
        if op in ("closePath", "endPath"):
            last = start
        elif pts:
            last = pts[-1]
    return "".join(out)


K = 0.5522847498  # cubic handle length for a quarter circle


def rrect(x0, y0, x1, y1, r, clockwise=True, corners=(True, True, True, True)):
    """A rounded rectangle as M L C Z, corners (top-left, top-right, bottom-right, bottom-left) rounded or square.
    Clockwise on screen (y down) unless clockwise is False, which draws it the other way round (a hole)."""
    tl, tr, br, bl = (r if c else 0 for c in corners)
    pts = []  # a list of segments: ("L", (x, y)) or ("C", (c1, c2, p))
    k = K
    start = (x0 + tl, y0)
    seg = [("L", (x1 - tr, y0))]
    if tr:
        seg.append(("C", ((x1 - tr + k * tr, y0), (x1, y0 + tr - k * tr), (x1, y0 + tr))))
    seg.append(("L", (x1, y1 - br)))
    if br:
        seg.append(("C", ((x1, y1 - br + k * br), (x1 - br + k * br, y1), (x1 - br, y1))))
    seg.append(("L", (x0 + bl, y1)))
    if bl:
        seg.append(("C", ((x0 + bl - k * bl, y1), (x0, y1 - bl + k * bl), (x0, y1 - bl))))
    seg.append(("L", (x0, y0 + tl)))
    if tl:
        seg.append(("C", ((x0, y0 + tl - k * tl), (x0 + tl - k * tl, y0), (x0 + tl, y0))))
    if not clockwise:
        # Reverse: walk the same points backwards; a cubic's handles swap.
        points = [start]
        for kind, data in seg:
            points.append(data[-1] if kind == "C" else data)
        rev = []
        cur_end = points[-1]
        for i in range(len(seg) - 1, -1, -1):
            kind, data = seg[i]
            target = points[i]
            if kind == "C":
                c1, c2, _ = data
                rev.append(("C", (c2, c1, target)))
            else:
                rev.append(("L", target))
        start, seg = cur_end, rev
    d = "M" + f"{ntos(start[0])} {ntos(start[1])}"
    for kind, data in seg:
        if kind == "L":
            d += f"L{ntos(data[0])} {ntos(data[1])}"
        else:
            d += "C" + " ".join(f"{ntos(x)} {ntos(y)}" for x, y in data)
    return d + "Z"


def fridge(on):
    """The mockups' Kitchen tab. Off: <rect x=56 y=24 w=144 h=208 rx=20> stroked 16, a shelf line y=100 from x=56
    to 200 and handles x=88 from y=52 to 72 and from y=128 to 160, round caps. On: <rect x=48 y=16 w=160 h=224 rx=28>
    filled, the same lines in white (cut out here), the shelf line from x=48 to 208."""
    if not on:
        return (rrect(48, 16, 208, 240, 28)                      # the body's outer edge
                + rrect(64, 32, 192, 224, 12, clockwise=False)   # its inner edge, a hole
                + rrect(56, 92, 200, 108, 0)                     # the shelf line (inside the body's stroke at its ends)
                + rrect(80, 44, 96, 80, 8)                       # the upper handle
                + rrect(80, 120, 96, 168, 8))                    # the lower handle
    # On: the body in two parts, cut by the shelf line (its round caps reach past both sides), handles cut out.
    return (rrect(48, 16, 208, 92, 28, corners=(True, True, False, False))
            + rrect(80, 44, 96, 80, 8, clockwise=False)
            + rrect(48, 108, 208, 240, 28, corners=(False, False, True, True))
            + rrect(80, 120, 96, 168, 8, clockwise=False))


def write(name, d):
    verbs = set(re.findall(r"[A-Za-z]", d))
    assert verbs <= set("MLCZ"), (name, verbs)
    folder = os.path.join(FOLDER, name + ".imageset")
    os.makedirs(folder, exist_ok=True)
    svg = ('<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 256 256">'
           f'<path d="{d}"/></svg>\n')
    with open(os.path.join(folder, name + ".svg"), "w", encoding="utf-8") as fh:
        fh.write(svg)
    contents = {
        "images": [{"filename": name + ".svg", "idiom": "universal"}],
        "info": {"author": "xcode", "version": 1},
        "properties": {"preserves-vector-representation": True, "template-rendering-intent": "template"},
    }
    with open(os.path.join(folder, "Contents.json"), "w", encoding="utf-8") as fh:
        fh.write(json.dumps(contents, indent=2, separators=(",", " : "), sort_keys=True) + "\n")
    print(f"{name}: {len(d)} characters, verbs {''.join(sorted(verbs))}")


os.makedirs(FOLDER, exist_ok=True)
with open(os.path.join(FOLDER, "Contents.json"), "w", encoding="utf-8") as fh:
    fh.write(json.dumps({"info": {"author": "xcode", "version": 1}}, indent=2, separators=(",", " : "),
                        sort_keys=True) + "\n")
for name, rel in PHOSPHOR.items():
    root = ET.parse(os.path.join(core, rel)).getroot()
    assert root.tag == SVG_NS + "svg" and root.get("viewBox") == "0 0 256 256", (rel, root.attrib)
    paths = [el for el in root if el.tag == SVG_NS + "path"]
    assert paths and len(paths) == len(list(root)), f"{rel}: only <path> children expected"
    for el in paths:
        assert set(el.attrib) == {"d"}, (rel, el.attrib)  # no opacity, fill rule or colour of its own
    rec = RecordingPen()
    for el in paths:
        parse_path(el.get("d"), rec)
    write(name, path_data(rec))
write("brand-tab-fridge", fridge(False))
write("brand-tab-fridge-fill", fridge(True))
