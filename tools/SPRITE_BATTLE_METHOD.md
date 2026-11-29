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

## 3b. Orbit overlays: fog, fills, text banners (example: Ashe Toto Arts)

A move's `addOrbitSystem[Camera]{-,_}<anim>` events play extra animations from the unit's **effect file**.
Find them by listing the effect file's animations (non-prefixed names are orbit layers) and grepping the body moves'
events. Parameterised spawns (`addOrbitSystemShot(...)`, `Insight`, `WithFile`) are projectiles / other files: not these.

Ashe Toto (101194312 4★ / 101195312 5★ / 101196312 6★), effect file `10119ef`:

| Form | `skill2` (Arts) events |
|---|---|
| 4★ | 0.53 `addOrbitSystem-s2orbit1` |
| 5★, 6★ | 0.40 `addOrbitSystem-s2orbit` (explosions), 0.50 `addOrbitSystemCamera-mist` (fog), 0.53 `addOrbitSystem-mist_s` (int -1) |

How the site plays them (`unitsprite.js` onEvent / orbFill):
- **Text banners** `skill<N>word*` / `skill<N>font*` (Marzex, Ryuko Matoi): on the main effect skeleton, in front of the
  unit, one track each (track 0 = the move's own effect).
- **Fills** (`mist`, `mist_s`, `s2orbit`, BG, orbit discs …): authored full-screen, so they play on a **2nd copy of the
  effect skeleton drawn behind the unit** (`S.ef.bg`), one track each, so the fog does not hide the unit.
  - Keep that copy's event listener: fill anims carry the move's sounds and hits (s2orbit fires the explosion SE,
    `shakeGround`, `setHitSound`, the gun bursts).
  - `Camera` layers are screen-fixed: x = y = 0.
- `remove*Orbit` clears all orbit layers. Starting a new move also clears them.
- Screen fades in the same events: section 4 (`blackOut*` / `whiteOut*`).

Open points (NEEDS CONFIRMATION):
- `s2orbit` has its own `setPosition-Target` event at t=0: in game the explosion layer moves itself to the target. The
  site only moves world layers to the target on PB moves (section 3), so Ashe's explosion stays on the unit.
- All fill layers share one bg skeleton, so they share one x/y. A world layer at the target and a camera layer cannot
  sit apart. They would need one skeleton copy per layer, like Cross Arts (section 4).
- Meaning of the int `-1` on `mist_s` (also `PB_back_<n>` on Vultee-Lr): probably draw order (behind). Not used.

## 4. Cross Arts (`linkskill` button)

Pairs: Grad & Nier (110), Cestina & Radak (298/299), Liza & Cygnet (300/301), Orvell & Virago (302/303),
Luahn & Chloe (304/305). Built into manifest `link` by `links()`.

- **Skeleton**: the pair's own file `link_<baseA><baseB>` (Orvell & Virago `link_302303`) holds both units, the effects,
  voices and sounds. Play `linkSkill_<baseA>`, `linkSkill_<baseB>`, `linkSkill_ef` together (skip `_origin` / `_all` /
  `_damage`: editor unions / empty).
- **One skeleton copy per animation.** As tracks of one skeleton, later tracks blank the slots earlier ones show.
  This hid Virago for the first second of Jugement Dernier. With one copy each, Virago stands there from frame 1
  and Orvell jumps onto it.
- The unit's own `linkskill` animation is only the standby pose before the move.
- Load the pair file with the unit (up to 5 MB), so the move starts at once with no blank lead-in.
- **Camera**: frame the box the pair moves through, not the one unit. Sample every 0.1 s and take the 10-90% of the
  `Chara*` / `Link_<n>` slot bone positions. Orvell & Virago fly up to ~750 units right / ~540 up; Roy & Fen stay low.
- **Screen fades** (Spine events): `blackOutBack` / `whiteOutBack` darken / whiten the field behind the units; `whiteOut`
  covers everything. Args read as (fade in, hold, fade out) s: NEEDS CONFIRMATION (fits Orvell & Virago: black field
  from the start, white flash at the end fading ~1.5 s).
- **Cut-in** (Battle.csb `cutin_link`): both units' `unit/battle_cutin/link_cutin_<pair>_<id>.png` side by side, the
  pair's first unit on the left. No True Arts cut-ins before it, and no chain cut-in.
  - Element art swap from unit_master.element (1 Fire, 2 Water, 3 Earth, 4 Light, 5 Dark): `link_burst_effect_line_<e>` /
    `lightning_<e>` per side, and `bg_0<e>` split, left colour on one half and right on the other
    (Orvell gold / Virago blue, Cestina green / Radak red).
  - Name: modal.js `CROSS_ARTS` by base id (JP text on JP server, else EN).
- **Voices**: cut-in cue `FULLARTS_LINK_CUTIN_A` is two lines, one per unit, said one after the other. It lives in one
  unit's bank:
  - Gap from line 1 to line 2: `LINK_CUT` = { 298: 0.74, 300: 0.9, 302: 1.3, 304: 0.98 } s (Virago then Orvell = 302,
    timed from game videos). Grad & Nier has one line: NEEDS CONFIRMATION.
  - The 2nd line may land after the cut-in ends (Orvell at 1.3 s): keep that timer alive into the move.
  - Shared clips are stored once in GS-voice under the first cue's name: per-bank alias table `VALIAS` (298 / 300 /
    302 / 303 / 304) maps `linkcut1`, `linkcut2` and `fullarts_link_now_*` to the real clip names.
  - Takes rotate in turn, not random.
- **BREAK** on the Unit Info card: from skill_master, e.g. Jugement Dernier 2350 / 2350. Chloe's own BREAK is 0 in the data.

## 5. Manifest keys (`sprite_manifest.json`)

`units` (animation order), `ef` (effect file + prefix), `trans`, `md`, `link`,
`orb` = `{"<unit id>": {"<runScript event>": ["<anim>", ...]}}`, `rng` = `{"<unit id>": range_max}` (PB/AB units).

## 6. Verify on the site

1. Load the local manifest: GS animation folder served on `127.0.0.1:8781`, the site on `localhost:8765`.
2. Log the positions while the move plays:
   ```js
   const s = gsUnitSprite.state(); [s.sk.x, s.ef.bg.on, s.ef.bg.sk.x, s.ef.bg.sk.y]
   ```
3. Take screenshots on desktop and mobile (375x812), then reset the viewport. Restore the cut-in toggle.
4. Replay the exact moment in the recording and on the site side by side to compare.
