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


def main() -> int:
    OUT.mkdir(parents=True, exist_ok=True)
    seal().save(OUT / "HubSeal.png")
    print(f"HubSeal -> {OUT / 'HubSeal.png'}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
