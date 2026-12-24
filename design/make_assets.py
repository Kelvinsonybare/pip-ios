"""Turns the renders into the app's asset catalog, app icon included.

    python make_assets.py RENDER_DIR ../Pip/Resources/Assets.xcassets
"""
import json
import pathlib
import sys

from PIL import Image, ImageDraw

source, catalog = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2])
INFO = {"author": "xcode", "version": 1}


def write(folder, contents):
    folder.mkdir(parents=True, exist_ok=True)
    (folder / "Contents.json").write_text(json.dumps({**contents, "info": INFO}, indent=2) + "\n")


write(catalog, {})
layers = {}
for name in ("body", "lids", "arm"):
    layers[name] = Image.open(source / f"{name}.png").convert("RGBA")
    folder = catalog / f"pip-{name}.imageset"
    write(folder, {
        "images": [{"filename": f"pip-{name}.png", "idiom": "universal"}],
        "properties": {"compression-type": "lossy"},
    })
    layers[name].save(folder / f"pip-{name}.png", optimize=True)

# App icon: Pip close up. Same face as PipFace in the app, drawn at 4x.
W, H = layers["body"].size
unit = H / 2.95
face = Image.new("RGBA", (W * 2, H * 2))
draw = ImageDraw.Draw(face)
INK = (18, 20, 51, 255)


def oval(x, y, w, h, colour):
    cx, cy = (W / 2 + x * unit) * 2, (H / 2 - (y - 0.10) * unit) * 2
    draw.ellipse([cx - w * unit, cy - h * unit, cx + w * unit, cy + h * unit], fill=colour)


for side in (-1, 1):
    oval(side * 0.35, 0.26, 0.29, 0.29, INK)
    oval(side * 0.35 + 0.067, 0.327, 0.058, 0.058, "white")
top, half = 0.09, 0.20
box = [(W / 2 - half * unit) * 2, (H / 2 - (top + half * 1.15 - 0.10) * unit) * 2,
       (W / 2 + half * unit) * 2, (H / 2 - (top - half * 1.15 - 0.10) * unit) * 2]
draw.chord(box, 0, 180, fill=INK)
oval(0, -0.055, 0.20, 0.13, (242, 140, 143, 255))
pip = Image.alpha_composite(layers["body"], face.resize((W, H), Image.LANCZOS))

side = int(1.62 * unit)
left, upper = int(W / 2 - side / 2), int(H / 2 - (1.16 - 0.10) * unit)
icon = Image.new("RGBA", (side, side), (220, 236, 249, 255))
icon.alpha_composite(pip.crop((left, upper, left + side, upper + side)))
folder = catalog / "AppIcon.appiconset"
write(folder, {"images": [{
    "filename": "icon.png", "idiom": "universal", "platform": "ios", "size": "1024x1024"}]})
icon.convert("RGB").resize((1024, 1024), Image.LANCZOS).save(folder / "icon.png", optimize=True)
