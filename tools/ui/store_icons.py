#!/usr/bin/env python3
"""The owner's game pass and developer product icons (2026-11-29): ONE picture per pass and product,
used in the game's own UI AND as the item's icon on Roblox, so the Store card, the purchase
celebration and Roblox's purchase dialog all show the same art.

    python tools/ui/store_icons.py build <folder>   the owner's PNGs -> assets/ui/store_icons/<Key>.png (512 px)
    python tools/ui/store_icons.py sheet            assets/ui/store_icons/sheet.png, every icon with its key
    python tools/ui/store_icons.py upload [--force] each icon -> an Image asset -> assets/ui/ids_store_icons.json
                                                    (keys StoreIcon_<Key>; then python tools/gen_icons.py)
    python tools/ui/store_icons.py listing [--only KEY]   set each pass's / product's icon ON ROBLOX (Open Cloud)

The owner's files are named by what they show (`big-backpack-gp.png`); FILES maps them to the config
keys (`BigBench`: the pass keeps its saved key). A config row with no icon keeps the old glyph
(StoreText.icon falls back). The key is read from ROBLOX_API_KEY and never printed.
"""
from __future__ import annotations

import argparse
import json
import os
import re
import subprocess
import sys
import time
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent.parent
OUT = ROOT / "assets" / "ui" / "store_icons"
MAP = ROOT / "assets" / "ui" / "ids_store_icons.json"
GAME = ROOT / "design" / "game.json"
UPLOAD = Path.home() / ".claude" / "skills" / "roblox-3d-model" / "scripts" / "upload_asset.py"
SIZE = 512

# the owner's file name (no extension) -> config key
FILES = {
    # passes
    "2x-yen-gp": "DoubleYen",
    "2x-training-gp": "DoubleTraining",
    "vip-gp": "Vip",
    "auto-throw-gp": "AutoThrow",
    "lucky-aura-gp": "LuckyAura",
    "big-backpack-gp": "BigBench",
    # products
    "lucky-throw-1": "LuckyThrow1",
    "lucky-throw-3": "LuckyThrow3",
    "lucky-throw-5": "LuckyThrow5",
    "lucky-throw-25": "LuckyThrow25",
    "server-luck": "ServerLuck",
    "festival": "Festival10m",
    "yen-15-min": "YenPack15m",
    "yen-2-hours": "YenPack2h",
    "yen-12-hours": "YenPack12h",
    "2x-yen-30m": "YenBoost30m",
    "training-5-min": "Train5m",
    "training-30-min": "Train30m",
    "2x-training-5m": "TrainBoost5m",
    "offline-claim-2x": "OfflineDouble",
    "summon-scroll-1": "SummonScroll1",
    "summon-scroll-3": "SummonScroll3",
    "summon-scroll-10": "SummonScroll10",
    "starter-pack": "StarterPack",
    "first-sun-swordsman": "SakuraShogun",
    "gift-2x-yen": "GiftDoubleYen",
    "gift-2x-training": "GiftDoubleTraining",
    "gift-vip": "GiftVip",
    "gift-auto-throw": "GiftAutoThrow",
    "gift-lucky-aura": "GiftLuckyAura",
    "gift-big-backpack": "GiftBigBench",
}


def rows() -> dict[str, tuple[str, dict]]:
    """config key -> ("pass" | "product", row)"""
    mon = json.loads(GAME.read_text(encoding="utf-8"))["config"]["Monetization"]
    out = {p["Key"]: ("pass", p) for p in mon["Passes"]}
    out.update({p["Key"]: ("product", p) for p in mon["Products"]})
    return out


def build(folder: Path) -> int:
    known = rows()
    bad = [k for k in FILES.values() if k not in known]
    if bad:
        print(f"keys not in config.Monetization: {bad}")
        return 1
    missing = [k for k in known if k not in FILES.values()]
    if missing:
        print(f"note: no icon for {missing} (they keep the old glyph)")
    OUT.mkdir(parents=True, exist_ok=True)
    fails = 0
    for stem, key in FILES.items():
        src = folder / f"{stem}.png"
        if not src.exists():
            print(f"MISSING {src.name}")
            fails += 1
            continue
        im = Image.open(src).convert("RGBA")
        if im.width != im.height:
            print(f"NOT SQUARE {src.name} {im.size}")
            fails += 1
            continue
        alpha = im.getchannel("A")
        w = im.width
        corners = [alpha.getpixel(p) for p in ((2, 2), (w - 3, 2), (2, w - 3), (w - 3, w - 3))]
        if max(corners) > 8:
            print(f"NOT TRANSPARENT at the corners {src.name} {corners}")
            fails += 1
            continue
        im.resize((SIZE, SIZE), Image.LANCZOS).save(OUT / f"{key}.png", optimize=True)
        print(f"ok   {stem:22} -> {key}.png")
    return 1 if fails else 0


def sheet() -> int:
    files = sorted(p for p in OUT.glob("*.png") if p.stem != "sheet")
    cell, cols = 200, 8
    rows_n = (len(files) + cols - 1) // cols
    img = Image.new("RGB", (cols * cell, rows_n * (cell + 22)), (34, 36, 48))
    d = ImageDraw.Draw(img)
    for i, p in enumerate(files):
        icon = Image.open(p).convert("RGBA").resize((cell - 24, cell - 24), Image.LANCZOS)
        x, y = (i % cols) * cell + 12, (i // cols) * (cell + 22) + 6
        img.paste(icon, (x, y), icon)
        d.text((x, y + cell - 18), p.stem, fill=(255, 255, 255))
    img.save(OUT / "sheet.png")
    print(OUT / "sheet.png")
    return 0


def upload(force: bool) -> int:
    ids = json.loads(MAP.read_text(encoding="utf-8")) if MAP.exists() else {}
    fails = []
    for key in sorted(FILES.values()):
        png = OUT / f"{key}.png"
        name = f"StoreIcon_{key}"
        if not png.exists():
            fails.append(key)
            print(f"MISSING {png.name}: run build first")
            continue
        if name in ids and not force:
            continue
        r = subprocess.run([sys.executable, str(UPLOAD), "--file", str(png), "--name", f"TFA_{name}",
                            "--asset-type", "Image"], capture_output=True, text=True)
        m = re.search(r"assetId=(\d+)", r.stdout)
        if not m:
            fails.append(key)
            print(f"FAIL {key}: {(r.stdout + r.stderr)[-300:]}")
            continue
        ids[name] = int(m.group(1))
        MAP.write_text(json.dumps(ids, indent=2) + "\n", encoding="utf-8")
        print(f"ok   {name} {ids[name]}")
    return 1 if fails else 0


def listing(only: str | None) -> int:
    """Set each pass's and product's icon on Roblox to the same picture (PATCH with imageFile)."""
    sys.path.insert(0, str(ROOT / "tools"))
    import mint_monetization as mint  # noqa: E402 - the Open Cloud helpers live there

    key = os.environ.get("ROBLOX_API_KEY")
    if not key:
        print("ROBLOX_API_KEY is not set")
        return 1
    universe = json.loads(GAME.read_text(encoding="utf-8"))["publish"]["universe_id"]
    pass_url = f"{mint.API}/game-passes/v1/universes/{universe}/game-passes"
    prod_url = f"{mint.API}/developer-products/v2/universes/{universe}/developer-products"
    known = rows()
    fails = 0
    for cfg_key in FILES.values():
        if only and cfg_key != only:
            continue
        kind, row = known[cfg_key]
        pid = row.get("ProductId") or 0
        png = OUT / f"{cfg_key}.png"
        if not pid or not png.exists():
            print(f"skip {cfg_key}: {'not minted' if not pid else 'no icon file'}")
            continue
        body, ctype = mint.multipart({}, png)
        url = f"{pass_url}/{pid}" if kind == "pass" else f"{prod_url}/{pid}"
        status, data = mint.request("PATCH", url, key, body, ctype)
        if status in (200, 204):
            print(f"set  {kind:7} {cfg_key:20} {pid}")
        else:
            fails += 1
            print(f"FAIL {kind:7} {cfg_key:20} {status}: {str(data)[:200]}")
        time.sleep(0.6)
    return 1 if fails else 0


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    sub = ap.add_subparsers(dest="cmd", required=True)
    b = sub.add_parser("build")
    b.add_argument("folder", type=Path)
    sub.add_parser("sheet")
    u = sub.add_parser("upload")
    u.add_argument("--force", action="store_true")
    li = sub.add_parser("listing")
    li.add_argument("--only")
    a = ap.parse_args()
    if a.cmd == "build":
        return build(a.folder)
    if a.cmd == "sheet":
        return sheet()
    if a.cmd == "upload":
        return upload(a.force)
    return listing(a.only)


if __name__ == "__main__":
    sys.exit(main())
