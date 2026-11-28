"""Experience settings over Open Cloud (section 6): the server size matches the plots and the store
description. Visibility is NOT touched here (making the game public is the owner's call).

    python tools/set_experience.py          # show what would change
    python tools/set_experience.py --apply  # write it

The key is read from ROBLOX_API_KEY and never printed.
"""

from __future__ import annotations

import argparse
import json
import os
import sys
import urllib.error
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
API = "https://apis.roblox.com/cloud/v2"

DESCRIPTION = """Throw food down a lane of 17 anime worlds and catch the hero it lures! The further and more perfectly you throw, the rarer the hero.

- Time your throw: hit the gold for a PERFECT and extra luck
- 180 heroes from Common to Secret, with mutations and giant sizes
- Heroes on your pedestals earn Yen every second, even while you are away
- Train on six training grounds to throw further and open new worlds
- 51 dishes: better food means rarer heroes, and every hero has a favourite
- Fuse duplicates, complete the Hero Index, Rebirth to unseal new worlds
- Daily rewards, playtime gifts and codes (Settings)

New here? Your guide will show you the ropes!"""


def call(method: str, url: str, key: str, body: dict | None = None):
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(url, data=data, method=method,
                                 headers={"x-api-key": key, "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req, timeout=30) as r:
            return r.status, json.loads(r.read() or b"{}")
    except urllib.error.HTTPError as e:
        return e.code, e.read().decode()[:400]


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--apply", action="store_true")
    a = ap.parse_args()
    key = os.environ.get("ROBLOX_API_KEY")
    if not key:
        raise SystemExit("ROBLOX_API_KEY is not set")
    game = json.loads((ROOT / "design" / "game.json").read_text(encoding="utf-8"))
    universe, place = game["publish"]["universe_id"], game["publish"]["place_id"]
    players = game["config"]["Server"]["MaxPlayers"]
    u_url = f"{API}/universes/{universe}"
    p_url = f"{u_url}/places/{place}"
    _, u = call("GET", u_url, key)
    _, p = call("GET", p_url, key)
    print(f"universe: visibility {u.get('visibility')}, description {len(u.get('description') or '')} chars")
    print(f"place: serverSize {p.get('serverSize')} -> {players}, description {len(p.get('description') or '')} chars")
    if not a.apply:
        return 0
    s, r = call("PATCH", f"{u_url}?updateMask=description", key, {"description": DESCRIPTION})
    print("universe description:", s, "" if s == 200 else r)
    s, r = call("PATCH", f"{p_url}?updateMask=description,serverSize", key,
                {"description": DESCRIPTION, "serverSize": players})
    print("place description + serverSize:", s, "" if s == 200 else r)
    _, p = call("GET", p_url, key)
    print("read back: serverSize", p.get("serverSize"), "description", len(p.get("description") or ""), "chars")
    return 0


if __name__ == "__main__":
    sys.exit(main())
