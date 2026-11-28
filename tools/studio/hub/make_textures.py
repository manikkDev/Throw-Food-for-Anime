"""The hub districts' drawn textures (design/plan/15-hub-districts-v2.md).

    python tools/studio/hub/make_textures.py            # -> assets/hub/textures/*.png
    python ~/.claude/skills/roblox-ui/scripts/upload_icons.py --icons assets/hub/textures \
        --map assets/hub/ids_hub_textures.json --prefix Hub      # uploads only what changed (Image, never Decal)

run_hub.py build hands the ids to the builders as HUB_TEX.<Name>.

  HubSeal   the summon hall's floor seal: rings, ticks, sixteen sun rays and a mitsudomoe (three magatama
            swirling) in the middle. WHITE line art on transparent: the Decal's Color3 makes it gold, and the
            client's HubAmbience flares it brighter when the local player buys a summon.
"""
from __future__ import annotations

import math
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[3]
OUT = ROOT / "assets" / "hub" / "textures"
N = 1024
SS = 2  # drawn at 2x, downsampled once


def seal() -> Image.Image:
    n = N * SS
    c = n / 2
    im = Image.new("L", (n, n), 0)
    d = ImageDraw.Draw(im)

    def ring(r, w):
        d.ellipse([c - r * n, c - r * n, c + r * n, c + r * n], outline=255, width=int(w * SS))

    ring(0.485, 12)
    ring(0.455, 5)
    ring(0.395, 7)
    ring(0.205, 9)
    # 48 ticks between the outer rings
    for i in range(48):
        a = math.radians(i * 7.5)
        r0, r1 = (0.405, 0.448) if i % 2 == 0 else (0.415, 0.44)
        d.line([(c + math.cos(a) * r0 * n, c + math.sin(a) * r0 * n),
                (c + math.cos(a) * r1 * n, c + math.sin(a) * r1 * n)], fill=255, width=int(5 * SS))
    # sixteen sun rays, long and short in turn, between the inner and middle rings
    for i in range(16):
        a = math.radians(i * 22.5 - 90)
        r0, r1 = 0.225, (0.385 if i % 2 == 0 else 0.33)
        half = math.radians(4.2 if i % 2 == 0 else 3.2)
        pts = [(c + math.cos(a - half) * r0 * n, c + math.sin(a - half) * r0 * n),
               (c + math.cos(a) * r1 * n, c + math.sin(a) * r1 * n),
               (c + math.cos(a + half) * r0 * n, c + math.sin(a + half) * r0 * n)]
        d.polygon(pts, fill=255)
    # the mitsudomoe: three tomoe (the magatama's own shape) turning round the middle
    R, r = 0.085, 0.0425
    for k in range(3):
        tilt = math.radians(k * 120)

        def arc(cx, cy, rad, a0, a1, steps=60):
            return [(cx + rad * math.cos(math.radians(a0 + (a1 - a0) * i / steps)),
                     cy + rad * math.sin(math.radians(a0 + (a1 - a0) * i / steps))) for i in range(steps + 1)]

        # one tomoe in a unit frame centred on (0, -0.09): head up, tail sweeping round
        local = arc(0, -0.09, R, 270, 90) + arc(0, -0.09 + r, r, 90, 270) + arc(0, -0.09 - r, r, 90, -90)
        pts = []
        for x, y in local:
            xr = x * math.cos(tilt) - y * math.sin(tilt)
            yr = x * math.sin(tilt) + y * math.cos(tilt)
            pts.append((c + xr * n, c + yr * n))
        d.polygon(pts, fill=255)
    im = im.filter(ImageFilter.GaussianBlur(SS * 0.6)).resize((N, N), Image.LANCZOS)
    out = Image.new("RGBA", (N, N), (255, 255, 255, 0))
    out.putalpha(im)
    return out


def namako(n: int = 512) -> Image.Image:
    """HubNamako: the kura's tiled base (namako-kabe): dark square tiles set on the diagonal, held by raised white
    plaster joints. A seamless tile: two diamonds across, the joints along both diagonals."""
    ss = 2
    m = n * ss
    im = Image.new("RGB", (m, m), (58, 61, 70))
    d = ImageDraw.Draw(im)
    step = m // 2  # two diamonds across the tile, so the lattice repeats seamlessly
    # each diamond lit a little on its upper half (the tiles bulge slightly)
    for i in range(-1, 4):
        for j in range(-1, 4):
            cx, cy = i * step + (step // 2 if j % 2 else 0), j * step // 2
            h = step // 2
            d.polygon([(cx, cy - h), (cx + h, cy), (cx - h, cy)], fill=(66, 69, 79))
    # the joints: white plaster bands along both diagonals, drawn from far outside the tile so the image edge cuts
    # them (never their own flat ends): a dark relief edge under each, a bright crest on top
    w = int(m * 0.06)
    lines = []
    for k in range(-4, 6):
        c = k * step
        lines.append(((-m, -m + c), (2 * m, 2 * m + c)))  # y = x + c
        lines.append(((-m, m + c), (2 * m, -2 * m + c)))  # y = -x + c
    # layer by layer over BOTH directions, so the joints cross cleanly (drawn line by line they looked woven)
    for dy, colour, width in ((w * 0.35, (30, 31, 36), w), (0, (233, 228, 216), w), (-w * 0.22, (250, 248, 240), max(2, w // 4))):
        for (x0, y0), (x1, y1) in lines:
            d.line([(x0, y0 + dy), (x1, y1 + dy)], fill=colour, width=width)
    return im.resize((n, n), Image.LANCZOS)


def main() -> int:
    OUT.mkdir(parents=True, exist_ok=True)
    seal().save(OUT / "HubSeal.png")
    print(f"HubSeal -> {OUT / 'HubSeal.png'}")
    namako().save(OUT / "HubNamako.png")
    print(f"HubNamako -> {OUT / 'HubNamako.png'}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
