#!/usr/bin/env python3
"""Every gate this game has, in one command.

    python tools/gate.py

Runs, in order, and stops at the first failure (12 steps):
  1. roblox-code check.py   rojo build, lune tests, selene, stylua
  2. gen_config.py --check  GameConfig.luau still matches design/game.json
  3. gen_server_config.py --check  the server-only config too, and no promo code is in `config`
  4. gen_icons.py --check   Icons.luau matches the uploaded icon ids
  5. icon_fit_check         no icon is cut off in its frame
  6. gen_anim_ids.py --check  Animations.luau matches the uploaded clips
  7. gen_food_feel.py --check  every Signature dish has its effects and sounds
  8. gen_auras.py --check   Auras.luau matches design/auras.json
  9. verify_labels          every UI label is bound by client code
 10. validate.py            the contract has no gaps
 11. gen_characters.py --check  config.Characters still matches design/characters/lineup.json
 12. economy/econ_v3.py check   pacing still lands inside config.Pacing (plans 12 and 13)

WHY: the Luau hook only runs (1). A number edited in design/game.json without regenerating the
config, or a retune that moves a zone gate by an hour, passes (1) and is caught only by (2) to (4).
Run this before every Studio playtest and before closing a section.
"""
from __future__ import annotations

import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SKILLS = Path.home() / ".claude" / "skills"

STEPS = [
    ("code gates", [str(SKILLS / "roblox-code" / "scripts" / "check.py")]),
    ("config matches contract", [str(SKILLS / "create-roblox-game" / "scripts" / "gen_config.py"), "--dir", str(ROOT), "--check"]),
    ("server config matches contract", [str(ROOT / "tools" / "gen_server_config.py"), "--check"]),
    ("icon table matches uploads", [str(ROOT / "tools" / "gen_icons.py"), "--check"]),
    ("icons framed (nothing cut off)", [str(ROOT / "tools" / "ui" / "icon_fit_check.py")]),
    ("animation table matches uploads", [str(ROOT / "tools" / "gen_anim_ids.py"), "--check"]),
    ("food feel table, effects and sounds", [str(ROOT / "tools" / "gen_food_feel.py"), "--check"]),
    ("hero aura table matches design", [str(ROOT / "tools" / "gen_auras.py"), "--check"]),
    ("ui labels all bound", [str(SKILLS / "roblox-ui" / "scripts" / "verify_labels.py"), "--ui", str(ROOT / "src" / "ui"), "--client", str(ROOT / "src" / "client")]),
    ("contract valid", [str(SKILLS / "create-roblox-game" / "scripts" / "validate.py")]),
    ("heroes match the lineup", [str(ROOT / "tools" / "gen_characters.py"), "--check"]),
    ("pacing", [str(ROOT / "tools" / "economy" / "econ_v3.py"), "check"]),
]


def main() -> int:
    for name, cmd in STEPS:
        r = subprocess.run([sys.executable, *cmd], cwd=ROOT, capture_output=True, text=True,
                           encoding="utf-8", errors="replace")
        ok = r.returncode == 0
        print(f"  {'PASS' if ok else 'FAIL'}  {name}")
        if not ok:
            tail = (r.stdout + r.stderr).strip().splitlines()[-25:]
            print("\n".join("        " + line for line in tail))
            return 1
    print("all gates green.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
