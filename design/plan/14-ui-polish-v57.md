# Plan 14: UI v5.7, the premium pass (owner, 2026-11-27)

## What the owner said

- The borders are "just pitch black": v5.6 swapped the buttons' light rim for a dark outline and nothing else.
- The hotbar ("the character below") is still not what the reference shows.
- The Focus stars cannot be seen; show the progress round the TAP button's border instead.
- A level-up while training needs a moment (a zoom, a flash); a Perfect tap needs one too.
- Research it, plan it, do all of it, and add anything missed.

## What the reference does (measured from the owner's screenshots)

| Piece | Reference | Ours (v5.6) |
|---|---|---|
| HUD button (Index / Shop) | dark charcoal face, thick black outline, a second thin light ring set ~4 px inside it ("frame in a frame"), big icon, label in heavy white or gold text with a thick black stroke | candy face, black outline only |
| Hotbar tile | ~80 px, translucent slate face, dark outline, hero model fills the tile, green income on the top edge, white key number bottom-left, mutation word (GOLD) bottom-right, nothing else | dark navy tile, rarity rim, small portrait, tick or backpack badge |
| Popup | gradient header bar with black outline, white title with thick black stroke, text in a white-to-pale-blue gradient | flat header, thin text strokes |
| Text | every display word has a thick (~3 px at 1080p) black stroke and a light top-to-bottom gradient | 2 to 2.5 px stroke, flat fill |

## What Roblox can do (checked in Studio, 2026-11-27)

- `UIStroke.BorderStrokePosition` (Outer / Center / Inner), `UIStroke.BorderOffset` and `UIStroke.ZIndex`: **two
  strokes on one frame render**, and render under a `UIListLayout` (a child frame would be laid out with the icon
  and caption). The docs note these "may require" the Improved UIStrokes beta; they render in a Studio play session.
- A `UIGradient` under a `UIStroke` shades the stroke; a `UIGradient` under a `TextLabel` shades the text fill.

## The plan

1. **Borders (mp4, every screen).** Every button and card face keeps the ink outline (Outer) and gets a second
   stroke `Bevel`: Inner, set 3 px in on buttons (white, bright at the top and fading down: the glossy bevel) and
   5 px in on cards and windows (a pale ring with a gap: the reference's frame in a frame). The v5.6 `Rim` frame
   goes.
2. **Text.** Every display label of 18 px and up gets `TextShade` (white to a light cool grey, top to bottom), and
   text strokes are heavier (3 px from 28 px).
3. **Hotbar** after the reference: 72 px tiles, translucent slate, ink outline + pale bevel, the hero filling the
   tile, green income on top, key bottom-left, the mutation (or the rarity from Rare up, in its colour)
   bottom-right. A placed hero gets a small green dot; one in the backpack is dimmed.
4. **Focus ring.** Twenty segments round the TAP button (`FocusRing.Seg1..20`), lighting gold one by one with a
   pop; full = awakening, when they all blaze and run out with the seconds. The games without the TAP button
   (sweep, rods, beat track, gauge) show the same ring round a small FOCUS dial beside their picture. The stars go.
5. **Perfect.** The button flashes white and squashes, two shockwave rings run out from it, a bigger star burst,
   the camera kicks, PERFECT! slams in with a tilt; the ding rises in pitch with the combo; every fifth in a row
   adds a gold screen flash. A Good gets one small ring.
6. **Level up.** The camera zooms in hard and springs back, a white flash, LEVEL UP! slams in over a spinning
   sunburst with the new number under it, a ring of stars, `PowerUp_Burst` on the hero, the level-up sound, and the
   level bar shimmers gold. A new title still raises the big banner as well.
7. **Look at it in the game**: HUD, hotbar, shop, store, rebirth, the ring game, one other game, a level-up and a
   Perfect. Gates green, commit.

## Not in this pass

- A phone layout check (the touch report still lists small targets on 844 x 390).
- Republishing the Big Bench game pass under a new name (it is a Roblox asset; the owner renames it in the Creator Hub).
