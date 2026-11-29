# Battle sprite animations: how to add / check a unit

How the site's Unit Info **Battle** stage (WEB-DEV `js/unitsprite.js`) gets everything it plays from game data.
Rule: everything comes from the database / game files. Never fit numbers from videos. Anything the data does not
give is marked **NEEDS CONFIRMATION** in code and changelog.

## 1. Files

| What | Where |
|---|---|
| Unit body skeleton | `dlc/Japan/unit/animation/<unit id>.json/.atlas/.png` (Spine 3.0.12 / 3.6.53) |
| Battle effects | `dlc/Japan/unit/animation/1<base>ef.*`; animations prefixed `<evolution_stage>-<move>` (`5-skill2`) |
| Transformed body | `<unit id>trans` + `<unit id>transef` |
| Cross Arts pair | `link_<baseA><baseB>` |
| Battle script (Lua) | `dlc/{Global,Japan}/additional_lua/unit/<unit id>.lua` (decrypt: `tools/decrypt_lua.py`) |
| Unit stats / range | `dlc/{Japan,Global}/_DATABASE/others/unit_master.csv` |
| Skills | `_DATABASE/others/skill_master.csv` (PB rows: `help_view_key` = `PageHelp_PhantomBullet`) |
| Site manifest | `dlc/Japan/unit/animation/sprite_manifest.json`, built by `python -I tools/build_sprite_manifest.py` |

Rebuild the manifest after adding animation files or Lua. Its asserts must pass.

## 2. Checklist for a unit

1. **Animations**: list the body's animations and their Spine events:
   ```js
   // in the site console, on the unit's Battle tab
   const S = gsUnitSprite.state();
   S.data.findAnimation('skill3_PB').timelines.forEach(t => t.events && t.events.forEach(e =>
     console.log(e.time.toFixed(2), e.data.name, e.stringValue, e.intValue)));
   ```
2. **Effect prefix**: `unit_master.evolution_stage` gives `<prefix>-<move>` in the ef file (manifest `ef`).
3. **Lua**: read `class:run` for `if event.spineEvent == "<event>"` blocks. Check:
   - `unit:addOrbitSystem("<anim>", 0)`: spawns `<anim>` of the effect file **at the target**. A `.."var"` suffix is a
     runtime number (Vultee-Lr `PB_Hit_<bullets>`); the manifest writes it `#`, and the site uses the move's `_<n>`.
   - `addOrbitSystemWithFile("MD_n")`: Magia Drive aura (manifest `md`).
   - `setNextAnimationName` / `setNextAnimationEffectName`: which move or effect actually plays (5★ forms may have
     no Lua: then no script burst).
   - `class:inheritFromUnit("<id>")`: take the parent's blocks (Simon 104306512 takes 104307512).
4. **Range**: `unit_master.range_min` / `range_max` = how far from its target the unit attacks (target HITBOX edge).
   The PB skill rows and `addOrbitSystem(anim, 0)` carry **no position**.
5. **Position events** (Spine event strings):
   - `setPosition_Target` (int N): the unit moves to N from its target.
   - `addOrbitSystem_<anim>`: a world layer at the target (PB moves) or on the unit (other moves).
   - `addOrbitSystemCamera_<anim>`: a camera / screen layer. It stays on the unit's spot and is never moved to the target.
   - `runScript_<event>`: runs the Lua block above (manifest `orb`).
6. **Height**: the game puts an orbit on the target's body, not its feet. The site draws world PB layers at the
   unit's mid-body height (`(ib.foot + ib.y1) / 2`; the sprite's HITBOX centre is the same, ~62 for Hart-Xi).

## 3. Phantom Bullet / Albion Blaze (moves `*_PB`, `*_PB_<n>`, `*_AB`)

Showcase model (no enemy on the site):
- Target = `range_max` in front (left) of the unit (manifest `rng`).
- `setPosition_Target N` gives unit x = `N - range_max` (positive = back, to the right).
- World orbit layers: x = `-range_max`, y = mid-body. Camera layers: x = y = 0.
- On return to idle, the unit goes back to x = 0.
- The real showcase dummy spot is NEEDS CONFIRMATION (the data has none; recordings land further out than range_max).

| Unit | id | setPosition_Target | range_max | Bursts |
|---|---|---|---|---|
| Hart-Xi | 103285512 / 103286512 | 550 (jumps back 430) | 120 | event `addOrbitSystem_PB_HIt` + `PB_back` |
| Priscilla | 103305512 / 103306512 | none | 200 | event `PB_Hit` + `PB_back` |
| Vultee-Lr | 103315312 / 103316312 | none | 250 | `runScript_PB` gives Lua `PB_Hit_<n>` (103316312 only); event `PB_back_<n>` |
| Priscilla-Is | 103415212 / 103416212 | none | 260 | Lua `Library_PB_Hit` gives `PB_Hit` (103416212 only) |
| Holy Knight Roy | 103826212 / 103827212 | 240 (stays) | 220 | Lua `Library_PB_Hit` + `Library_PB_back` (inherits 103827212) |
| Awoken Simon | 104306512 / 104307512 | 155 (stays) | 150 | Lua `Library_PB_back` (inherits 104307512) |
| Rayas AB | 104247412 | none | 100 | none |

## 4. Manifest keys (`sprite_manifest.json`)

`units` (animation order), `ef` (effect file + prefix), `trans`, `md`, `link`,
`orb` = `{"<unit id>": {"<runScript event>": ["<anim>", ...]}}`, `rng` = `{"<unit id>": range_max}` (PB/AB units).

## 5. Verify on the site

1. Load the local manifest: GS animation folder served on `127.0.0.1:8781`, the site on `localhost:8765`.
2. Log the positions while the move plays:
   ```js
   const s = gsUnitSprite.state(); [s.sk.x, s.ef.bg.on, s.ef.bg.sk.x, s.ef.bg.sk.y]
   ```
3. Take screenshots on desktop and mobile (375x812), then reset the viewport. Restore the cut-in toggle.
4. Replay the exact moment in the recording and on the site side by side to compare.
