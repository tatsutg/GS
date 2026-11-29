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
5. **Position events**: see section 2b. Also:
   - `addOrbitSystem_<anim>`: a world layer (effect-file animation), starts on the unit's spot.
   - `addOrbitSystemCamera_<anim>`: a camera / screen layer, screen-fixed; ignores position events.
   - `runScript_<event>`: runs the Lua block above (manifest `orb`).

## 2b. Position events (`setPosition*`): where a body or a layer goes

Survey of the JP files (2026-11-29). Count = event occurrences.

| Event | In orbit layers (`1<base>ef`, unprefixed anims) | In unit body moves |
|---|---|---|
| `setPosition_Target` (also `-Target`, `-target`, `(0,50,0)` args) | 232 + 8 + 3 | 399 (int N = distance from target) + 6 on PB moves |
| `setPosition_TargetMain` | 224 | 20 |
| `setPosition_Center` | 110 | 115 |
| `setPositionX_Target` / `setPositionY_Target` | 14 / 18 | 32 / 15 |
| `setPositionX` / `setPositionY` (no target) | 5 / 5 | 14 / 17 |
| `setPosition_Default` (back home) | 0 | 64 (+ `-default`) |

189 effect files have self-positioning orbit layers (meteors, eruptions, vortexes, arrow rain, PB bursts …).
Find them:
```py
# python -I -X utf8, in dlc/Japan/unit/animation
import json, glob, re
for f in glob.glob('1*ef.json'):
    d = json.loads(open(f, 'rb').read().decode('utf-8', 'replace'))
    for n, an in d['animations'].items():
        if not re.match(r'^\d-', n):   # unprefixed = orbit layer
            ev = [e.get('string') for e in an.get('events', []) if 'setPosition' in str(e.get('string'))]
            if ev: print(f, n, ev)
```

Meaning (from the names; the stand-in target on the site = `range_max` in front, the unit's own size):
- `Target`: the target's position (feet): x = -range_max, y = 0.
- `TargetMain`: the target's MAIN bone (body): x = -range_max, y = the unit's MAIN bone world y in setup pose
  (Hart-Xi 70, Vultee-Lr 62, Simon 74, Ashe 45). All PB bursts use this.
- `X_Target` / `Y_Target`: that axis only.
- `Center`: the field centre. On the site, halfway (x = -range_max / 2): NEEDS CONFIRMATION.
- `(a,b,c)` args (3 layers): read as plain Target; the args' meaning is NEEDS CONFIRMATION.
- No position event = the layer stays where it spawned: on the unit (Simon's full-screen `PB_back`, ±1440 wide).

Site (`unitsprite.js`):
- **Orbit layers**: `orbFill` gives every layer its own skeleton copy, and `orbPos` reads the layer's own event and
  moves only that layer. The event is not passed on, so a layer's `setPosition_Target` never moves the unit.
- **Body moves** (`bodyPos`, only events from the unit's own skeleton): target T = -range_max.
  `Target(N)` / `TargetMain(N)` put the unit at x = T + N (no N: onto the target; negative N: past it). `X_Target(N)` sets x only,
  `Y_Target(N)` sets y = N, `Center` puts it at x = T / 2, and `Default` sends it home. The animation then plays from there,
  with its effect skeleton following. Back home on Idle or a new move. Layers with no position event spawn where the unit stands.
  Not read: `setPositionX` / `setPositionY` without a target (meaning unknown). Sonic True Arts: 0, then 150
  (Target 400), then -125 (Center), then -250 (Target), then 100 (Target 350), then home.
  Effect-skeleton `setPosition*` events never move the unit.
- Camera: a move path too big for the stage runs out of view; the unit keeps its spot (Sonic's Arts swings ~2000 across).
- Known limit: on a phone the camera frames the unit, so a far target (Ashe 450) is off screen.

## 2c. Cut-in art: which form's file (confirmed in game by the user, 2026-11-30)

Files in `dlc/Japan/unit/battle_cutin/`. The form is the 6th digit of the unit id (`10251 6 212`).

| Unit | Arts (`battle_cutin_`, 512 x 256) | True Arts (`battle_cutin_512_`) | Super Arts (`battle_cutin_sa_`) |
|---|---|---|---|
| Awoken (6) | **5★** form's art | Awoken, or the **SP art** if equipped | - |
| Ascension (7) | **Awoken** form's art | Awoken | Ascension, or the **SP art** if equipped |

- Awoken Vox `102516212` Arts -> `battle_cutin_102515212.png` (water art). The Awoken id's own 512 x 256 file is only a
  crop of its True Arts art.
- SP art = `sp_cutin/unit_sp_cutin_<key>.png` of the SP art selected in the popup.
- No file for that form: the unit's own id, then another tier's art (site fallback).

Site: `unitsprite.js` `cutArt` (CUT_FORM) and `battlesim.js` `artOf`.

## 2d. Library moves (`<move>-library`): what the in-game unit preview plays

166 JP unit skeletons have `<move>-library` (or `<move>library`) animations. Counts: skill3 67, skill2 58, skill1 53,
attack1 28, skill5 21. Their effect file has `<prefix>-<move>-library` to go with them.
They are the whole move as the in-game unit preview (Library) shows it. They do not hand off to battle Lua.
Example: Awoken Naofumi 107256411.
- `skill1`: only `runScript_reflectStart` / `End`. The counter (`skill1_2`) runs from Lua when he is hit.
- `skill1-library`: skill1 plus the counter, with its voice (`skill_all`) and the pink burst.
- `skill3`: `runScript_ShieldPrisonStart`.
- `skill3-library`: the Shield Prison (`EF_ShieldPrison_start`, `judgment`, rank6 voice, full SE).

Confirmed against the user's in-game preview recording (2026-11-29).

Site: `libOf(name)` plays the library body animation and its effect for the move's button. The button keeps the
plain name. Odd names are not mapped: `skill3-library2`, `skill2counterlibrary`.

## 2e. When a hit lands (`DAMAGEAREA` + `Hit` events), the site's test dummy

- Unit skeletons have two bounding boxes: `HITBOX` (the body, what gets hit) and `DAMAGEAREA` (the attack box).
- `DAMAGEAREA` has an attachment timeline in each attacking move: it shows for a few frames at each impact.
- The `Hit` events (string `resetHitList`) clear the list of enemies already hit, so the still-showing box can hit again.
- So a move lands Hit events + 1 hits: the first when `DAMAGEAREA` first shows, then one per `Hit`.
  - Awoken Vox `102516212`: Attack box 0.27 s, Hits 0.57 / 1.17 = 3. Skill box 0.40, 5 Hits = 6. Arts box 1.10, no Hit = 1.
    True Arts (skill3-library) box 0.60, 6 Hits = 7.
  - This matches the per-hit numbers from game recordings (War Hero Fen: total / (Hits + 1); both Isliids' normal attack).
- Not checked: whether the box reaches the target (its bone is scaled / moved per impact). Moves with no `DAMAGEAREA`
  key: the site lands the extra hit when the animation ends (NEEDS CONFIRMATION).
- Site: js/unitsprite.js `dummyPlan` / `dummyHit` / `stepBody`; damage from js/dmgcalc.js `gsDummyDmg`.

## 3. Phantom Bullet / Albion Blaze (moves `*_PB`, `*_PB_<n>`, `*_AB`)

Showcase model (no enemy on the site):
- Target = `range_max` in front (left) of the unit (manifest `rng`).
- `setPosition_Target N` gives unit x = `N - range_max` (positive = back, to the right).
- Bursts go to the target by their own `setPosition_TargetMain` (section 2b): x = `-range_max`, y = MAIN bone.
  Camera layers: x = y = 0.
- On return to idle, the unit goes back to x = 0.
- The real showcase dummy spot is NEEDS CONFIRMATION (the data has none; recordings land further out than range_max).

| Unit | id | setPosition_Target | range_max | Bursts |
|---|---|---|---|---|
| Hart-Xi | 103285512 / 103286512 | 550 (jumps back 430) | 120 | event `addOrbitSystem_PB_HIt` + `PB_back` |
| Priscilla | 103305512 / 103306512 | none | 200 | event `PB_Hit` + `PB_back` |
| Vultee-Lr | 103315312 / 103316312 | none | 250 | `runScript_PB` gives Lua `PB_Hit_<n>` (103316312 only); event `PB_back_<n>` |
| Priscilla-Is | 103415212 / 103416212 | none | 260 | Lua `Library_PB_Hit` gives `PB_Hit` (103416212 only) |
| Holy Knight Roy | 103826212 / 103827212 | 240 (stays) | 220 | Lua `Library_PB_Hit` + `Library_PB_back` (inherits 103827212) |
| Awoken Simon | 104306512 / 104307512 | 155 (stays) | 150 | Lua `Library_PB_back` (inherits 104307512); `PB_back` is full-screen with no position event: stays on the stage |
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
- **Fills** (`mist`, `mist_s`, `s2orbit`, BG, orbit discs …): authored full-screen, so they play behind the unit,
  **each on its own copy of the effect skeleton** (`S.ef.bg.layers`), so the fog does not hide the unit and each layer
  sits at its own spot (section 2b).
  - **Draw them slot by slot together** (`orbDraw`), in the effect file's draw order, as one skeleton would. Layers
    interleave: Vultee-Lr's `PB_Hit_<n>` chains use slots 0-203 and `PB_back_<n>`'s dark backdrop sits at 19-43 in
    between. Drawn one layer after another, the backdrop covered the chains. Effect files have no clipping
    attachments, so single-slot draws are safe.
  - Keep that copy's event listener: fill anims carry the move's sounds and hits (s2orbit fires the explosion SE,
    `shakeGround`, `setHitSound`, the gun bursts).
  - `Camera` layers are screen-fixed: x = y = 0.
- `remove*Orbit` clears all orbit layers. Starting a new move also clears them.
- Screen fades in the same events: section 4 (`blackOut*` / `whiteOut*`).

Ashe on the site: `s2orbit` (arrow rain, `setPosition-Target`) at -450 (his range_max), `mist` on screen,
`mist_s` (`setPosition_Center`) at -225.

Open points (NEEDS CONFIRMATION):
- Body `setPositionY_Target(N)` read as y = N above the ground: a guess.
- `blackOutBack` in the showcase: Sonic's True Arts recording (2026-11-29) keeps the arena visible, while the site turns the
  field black. Orvell & Virago's recording showed a black field. Maybe the showcase skips it: unknown.
- `setPosition_Center` = field centre in game; the site's halfway spot is a stand-in.
- Meaning of the int `-1` on `mist_s` (also `PB_back_<n>` on Vultee-Lr), and of `addOrbitSystem(anim, 0|1|2)`'s 2nd
  argument in Lua: probably draw order / layer. Not used.
