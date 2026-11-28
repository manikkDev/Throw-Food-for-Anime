#!/usr/bin/env python3
"""The beginner guide's art (design/plan/18-beginner-tutorial.md, section 4).

    python tools/ui/guide_art.py            draw assets/ui/guide/*.png and a preview sheet
    python tools/ui/guide_art.py --upload   ...then upload what has no id yet -> assets/ui/ids_guide.json
    python tools/gen_icons.py               (then) Icons.GuidePath etc. for the client

GuideHand  THE pointer: a cartoon glove, index finger up (FINGERTIP is where the client aims it), the ink outline,
           a soft shadow; it taps the one button a step needs (owner, 2026-11-28: no CLICK text, no pulsing border).
GuidePath  the ground trail's tile: ONE chevron pointing UP, white with the game's ink outline. A Beam runs a
           texture's vertical axis along the beam (measured 2026-11-25, memory "beam-texture-upright"), so the
           chevron is drawn upright; the Beam's colour tints the white, the ink keeps it readable on pale paving.
           128 x 192: at a 3.2-stud trail TextureLength 4.8 keeps the chevron's shape.
The ring, the arrow and the glow are the game's existing FxRing / IconArrow / FxGlow.
"""
from __future__ import annotations

import argparse
import json
import re
import subprocess
import sys
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent.parent
OUT = ROOT / "assets" / "ui" / "guide"
IDS = ROOT / "assets" / "ui" / "ids_guide.json"
UPLOAD = Path.home() / ".claude" / "skills" / "roblox-3d-model" / "scripts" / "upload_asset.py"
INK = (13, 15, 43, 255)
SS = 4  # supersampling


def chevron(w: int = 128, h: int = 192) -> Image.Image:
    W, H = w * SS, h * SS
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)

    def pts(inset: float):
        # a thick "^": apex at the top, flat cuts at the arm ends; `inset` shrinks it for the fill
        top, arm, thick, side = 34, 132, 44, 10
        s = SS
        return [((w / 2) * s, (top + inset * 1.4) * s),
                ((w - side - inset) * s, (top + arm - thick + inset * 0.2) * s),
                ((w - side - inset) * s, (top + arm - inset * 0.9) * s),
                ((w / 2) * s, (top + thick + inset * 1.2) * s),
                ((side + inset) * s, (top + arm - inset * 0.9) * s),
                ((side + inset) * s, (top + arm - thick + inset * 0.2) * s)]

    # a soft dark halo so the trail reads on the pale hub paving and on the lawn
    halo = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    ImageDraw.Draw(halo).polygon(pts(-6), fill=(13, 15, 43, 110))
    halo = halo.filter(ImageFilter.GaussianBlur(6 * SS))
    img.alpha_composite(halo)
    shape = pts(0)
    d.polygon(shape, fill=(255, 255, 255, 255))      # the face
    d.line(shape + [shape[0]], fill=INK, width=7 * SS, joint="curve")  # one even ink outline
    return img.resize((w, h), Image.LANCZOS)


def _shapes(d: ImageDraw.ImageDraw, grow: float, fill):
    """The glove's parts (a right hand, index finger straight up), each grown by `grow` px (for the outline)."""
    s = SS

    def rr(x0, y0, x1, y1, r):
        d.rounded_rectangle(((x0 - grow) * s, (y0 - grow) * s, (x1 + grow) * s, (y1 + grow) * s),
                            radius=(r + grow) * s, fill=fill)

    rr(98, 14, 142, 150, 22)          # the index finger
    rr(140, 96, 174, 152, 17)         # the curled middle finger
    rr(166, 108, 198, 160, 16)        # ring finger
    rr(190, 124, 216, 170, 13)        # little finger
    rr(80, 112, 200, 216, 38)         # the palm
    # the thumb: a long rounded bar leaning out to the left, laid over the palm's side
    th = Image.new("L", (256 * s, 256 * s), 0)
    ImageDraw.Draw(th).rounded_rectangle(((86 - grow) * s, (110 - grow) * s, (124 + grow) * s, (196 + grow) * s),
                                         radius=(19 + grow) * s, fill=255)
    th = th.rotate(34, center=(105 * s, 196 * s), resample=Image.BICUBIC)
    d._image.paste(Image.new("RGBA", th.size, fill), (0, 0), th)  # noqa: SLF001  (PIL draw's own image)


def hand(w: int = 256, h: int = 256) -> Image.Image:
    """THE pointer (plan 18): a cartoon glove, index finger up, the game's ink outline, a soft shadow and a
    gentle shade, so it reads on any HUD colour. The fingertip (FINGERTIP) is what the client aims."""
    W, H = w * SS, h * SS
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    # soft shadow, down and to the right
    sh = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    _shapes(ImageDraw.Draw(sh), 7, (13, 15, 43, 120))
    sh = sh.filter(ImageFilter.GaussianBlur(7 * SS))
    img.alpha_composite(sh, (5 * SS, 7 * SS))
    # ink outline (every part grown), then the white glove over it
    _shapes(ImageDraw.Draw(img), 7, INK)
    glove = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    _shapes(ImageDraw.Draw(glove), 0, (255, 255, 255, 255))
    # a cool shade toward the wrist and on the right, for volume
    shade = Image.new("L", (W, H), 0)
    sd = ImageDraw.Draw(shade)
    for i in range(64):
        y = (150 + i * 1.2) * SS
        sd.rectangle((0, y, W, y + 1.2 * SS), fill=int(i * 1.1))
    shade = shade.filter(ImageFilter.GaussianBlur(4 * SS))
    tint = Image.new("RGBA", (W, H), (196, 204, 236, 255))
    glove_rgb = Image.composite(tint, glove, shade)
    glove_rgb.putalpha(glove.split()[3])
    img.alpha_composite(glove_rgb)
    # creases where the curled fingers meet
    d = ImageDraw.Draw(img)
    line = 4 * SS
    d.line(((142 * SS, 104 * SS), (142 * SS, 138 * SS)), fill=INK, width=line)
    d.line(((168 * SS, 116 * SS), (168 * SS, 146 * SS)), fill=INK, width=line)
    d.line(((192 * SS, 130 * SS), (192 * SS, 156 * SS)), fill=INK, width=line)
    # a cuff band
    d.rounded_rectangle((88 * SS, 206 * SS, 194 * SS, 238 * SS), radius=12 * SS, fill=INK)
    d.rounded_rectangle((94 * SS, 211 * SS, 188 * SS, 232 * SS), radius=9 * SS, fill=(255, 210, 74, 255))
    return img.resize((w, h), Image.LANCZOS)


# where the fingertip is in the hand's image (fractions of its size): the client puts this point on the button
FINGERTIP = (120 / 256, 16 / 256)

def portrait(size: int = 320) -> Image.Image:
    """THE GUIDE (owner, 2026-11-28: "my avatar next to it ... it should feel like I am guiding them"; frozen: "it
    should not change even if I change it in future"): the owner's avatar bust as Roblox rendered it on 2026-11-28
    (assets/ui/guide/src/guide_avatar_bust.png, kept in the repo so a rebuild never fetches a newer look) in a
    round badge: sky-blue rays, a gold ring with the ink outline, the head and hair popping out over the ring's
    top. To change the guide's look: replace that source picture, rerun with --upload --force."""
    import math
    W = size * SS
    img = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    cx, cy, r = W // 2, int(W * 0.565), int(W * 0.385)
    # soft drop shadow under the badge
    sh = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    ImageDraw.Draw(sh).ellipse((cx - r - 8 * SS, cy - r, cx + r + 8 * SS, cy + r + 18 * SS), fill=(13, 15, 43, 130))
    img.alpha_composite(sh.filter(ImageFilter.GaussianBlur(8 * SS)))
    # the disc: a blue gradient with turning rays
    disc = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    dd = ImageDraw.Draw(disc)
    for i in range(r, 0, -SS):
        t = i / r
        dd.ellipse((cx - i, cy - i, cx + i, cy + i),
                   fill=(int(70 + 60 * (1 - t)), int(150 + 60 * (1 - t)), 255, 255))
    rays = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    rd = ImageDraw.Draw(rays)
    for k in range(12):
        a0, a1 = math.radians(k * 30), math.radians(k * 30 + 13)
        rd.polygon([(cx, cy), (cx + 2 * r * math.cos(a0), cy + 2 * r * math.sin(a0)),
                    (cx + 2 * r * math.cos(a1), cy + 2 * r * math.sin(a1))], fill=(255, 255, 255, 46))
    disc.alpha_composite(rays)
    cmask = Image.new("L", (W, W), 0)
    ImageDraw.Draw(cmask).ellipse((cx - r, cy - r, cx + r, cy + r), fill=255)
    disc.putalpha(ImageChops.multiply(disc.split()[3], cmask))
    # the ring: ink, gold, ink
    d = ImageDraw.Draw(img)
    d.ellipse((cx - r - 13 * SS, cy - r - 13 * SS, cx + r + 13 * SS, cy + r + 13 * SS), fill=INK)
    d.ellipse((cx - r - 9 * SS, cy - r - 9 * SS, cx + r + 9 * SS, cy + r + 9 * SS), fill=(255, 201, 60, 255))
    d.ellipse((cx - r - 2 * SS, cy - r - 2 * SS, cx + r + 2 * SS, cy + r + 2 * SS), fill=INK)
    img.alpha_composite(disc)
    # the bust: its foot on the disc's foot, clipped by the disc below its middle, free above it (the pop-out)
    bust = Image.open(OUT / "src" / "guide_avatar_bust.png").convert("RGBA")
    side = int(2 * r * 1.16)
    bust = bust.resize((side, side), Image.LANCZOS)
    layer = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    layer.alpha_composite(bust, (cx - side // 2, cy + r - side))
    free = Image.new("L", (W, W), 0)
    ImageDraw.Draw(free).rectangle((0, 0, W, cy - int(r * 0.55)), fill=255)   # above the disc's upper part
    keep = ImageChops.lighter(cmask, free)
    layer.putalpha(ImageChops.multiply(layer.split()[3], keep))
    # a thin ink edge round what pops out, so it reads on any sky
    alpha = layer.split()[3]
    edge = alpha.filter(ImageFilter.MaxFilter(2 * SS + 1))
    outline = Image.new("RGBA", (W, W), INK)
    outline.putalpha(ImageChops.multiply(edge, ImageChops.invert(cmask)))
    img.alpha_composite(outline)
    img.alpha_composite(layer)
    return img.resize((size, size), Image.LANCZOS)


ART = {"GuidePath": chevron, "GuideHand": hand, "GuidePortrait": portrait}


def draw() -> dict[str, Path]:
    OUT.mkdir(parents=True, exist_ok=True)
    made = {}
    for key, fn in ART.items():
        path = OUT / f"{key}.png"
        fn().save(path)
        made[key] = path
    # a preview on the hub's two grounds, tinted gold like the trail
    tile = Image.open(made["GuidePath"]).convert("RGBA")
    sheet = Image.new("RGBA", (tile.width * 4 + 40, tile.height * 3), (0, 0, 0, 255))
    for i, bg in enumerate([(206, 196, 170), (104, 170, 88)]):
        x0 = i * (tile.width * 2 + 40)
        sheet.paste(Image.new("RGBA", (tile.width * 2, tile.height * 3), bg + (255,)), (x0, 0))
        gold = Image.new("RGBA", tile.size, (255, 210, 74, 255))
        tinted = Image.composite(gold, tile, Image.new("L", tile.size, 0))
        tinted = Image.blend(tile, Image.merge("RGBA", (*[c.point(lambda v, k=k: v * k // 255) for c, k in
                                                         zip(tile.split()[:3], (255, 210, 74))], tile.split()[3])), 1)
        for row in range(3):
            sheet.alpha_composite(tinted, (x0 + tile.width // 2, row * tile.height))
    sheet.convert("RGB").save(OUT / "_preview.png")
    return made


def upload(made: dict[str, Path], force: bool) -> int:
    ids = json.loads(IDS.read_text(encoding="utf-8")) if IDS.exists() else {}
    fails = 0
    for key, path in made.items():
        if key in ids and not force:
            continue
        r = subprocess.run([sys.executable, str(UPLOAD), "--file", str(path), "--name", f"TFA_{key}",
                            "--asset-type", "Image", "--description", "Throw Food for Anime: beginner guide art"],
                           capture_output=True, text=True)
        m = re.search(r"assetId=(\d+)", r.stdout)
        if not m:
            fails += 1
            print(f"FAIL {key}: {(r.stdout + r.stderr)[-300:]}")
            continue
        ids[key] = int(m.group(1))
        IDS.write_text(json.dumps(ids, indent=1) + "\n", encoding="utf-8")
        print(f"ok {key} {ids[key]}")
    return 1 if fails else 0


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--upload", action="store_true")
    ap.add_argument("--force", action="store_true", help="upload again even when an id exists")
    a = ap.parse_args()
    made = draw()
    print("drew", ", ".join(str(p.relative_to(ROOT)) for p in made.values()))
    return upload(made, a.force) if a.upload else 0


if __name__ == "__main__":
    raise SystemExit(main())
