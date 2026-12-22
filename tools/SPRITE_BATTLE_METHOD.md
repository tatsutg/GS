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

### Cut-in colours (decompiled 2026-12-23, `libcocos2dcpp.so` arm64, Global 4.1.2)

Images: `link_burst_effect_line_<n>.png`, `link_burst_effect_lightning_<n>.png`. 1 Fire red, 2 Water blue, 3 Earth green,
4 Light gold, 5 Dark purple. 6 (orange) and 7 (teal) exist; what uses them was not found.

**Super Arts** (`FUN_00f43bcc`, `FUN_0106bdcc`, scene `SuperArtsCutin`): two numbers on the unit choose the images.

| Unit field | Scene nodes | Lua argument |
|---|---|---|
| `+0x1498` | `sa_cutin_bottom_border1` (line), `sa_cutin_bottom_border2` (lightning) | 1st |
| `+0x149c` | `sa_cutin_top_border1`, `sa_cutin_top_border2` | 2nd |

- The constructor (`FUN_018d18f4`) sets both to 1. Unit setup (`0x18d90cc`) then sets both to the unit's element
  (`+0x408`), or to the value of buff type 0x7b (123) when the unit has that buff.
- Battle Lua can override: `unit:setSuperArtsCutInBorder(bottom, top)` (binding `0x199b110`).
- Units with two colours: War Hero Fen `103617312` (3, 5), Kingsoul Orvell `104067412` (element = 4, 1).
- Canaria `103717212` starts at 2 and moves 2, 3, 1 as her Super Arts changes her element.
- Every other script that calls it passes the unit's own element, the same as the default.
- The background `UI_cutin_bg1_00000` is not swapped by these two functions.

**Cross Arts** (`FUN_00f5d9ec`): each side uses its own unit's element (`FUN_018d9b18`: buff 0x7b, else `+0x408`).
`base_unit_1/2_cutin_direction` in `link_skill_master` decide which unit is on which side.

**Protagonist mode** (`ProtagonistModeCutIn`, code near `0x106a4e0`): one number (component `+0x458`, at least 1) picks the
line, lightning and `Battle/resource/bg_%02d.png`, with number 1 / `bg_01` as fallback. Where that number comes from was not traced.

**Albion Blaze** (Guild Master Rayas `104247412`, move `skill5_AB`): own scene `Battle/AlbionBlaze/AlbionBlazeCutin.csb`, list
`AlbionBlazeCutin` (305..389), images in `Battle/resource/al_blaze.plist`, art `battle_cutin_ab_104247412.png` in `ab_cutin_unit`.
Exported as `ab` by `tools/build_cutins.py`. The scene's own keys match the user's recording (2026-12-22); nothing is added in code.

**Protagonist Mode** (9 Ascension units, `unit_master.protagonist_type`): scene `Battle/ProtagonistMode/ProtagonistModeCutIn.csb`, list
`PhantomBulletCutin` (305..389), art `battle_cutin_hero_<id>.png` in `pb_cutin_unit`, exported as `pm`. Voice `fullarts_cutin_hero`.
Type 1 / 4 / 5 / 6 / 7 = the same-numbered `bg_0N`, `link_burst_effect_line_N`, `_lightning_N`; the front panel `pb_cutin_fg` takes
`protagonist_type_master.color_code`, the back one stays white. The art comes in black and has its colours by frame ~329. Checked on the
user's recording (2026-12-22, Imperial Form Illya `108477412`, type 4); types 1, 5, 6, 7 follow the sheet colours, no recording yet.
NEEDS CONFIRMATION: the cut-in sound (no cue is named for it; the site uses the Phantom Bullet one).
Not exported: ProtagonistArtsCutin, ProtagonistTrueArtsCutin, ProtagonistSuperArtsCutin.

**Arts / True Arts / Phantom Bullet**: no colour swap found. The only code that formats these image names is listed above,
so they keep the images in their scene files.

Site: `saBorder` in WEB-DEV `js/battle-cutin.js` (element = 7th digit of the unit id, checked on all 142 Global and 167 Japan
units with a Super Arts). Not simulated: Canaria's colour change during a fight, buff 0x7b.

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
- Not checked: whether the box reaches the target (its bone is scaled / moved per impact).
- No `DAMAGEAREA` key in the animation = no damage, even with `Hit` events. Awoken Vultee-Lr `103316312` `skill3_PB_<n>`
  (bullet load) has a stray `Hit` at 0 s and no box; in game it does not hit the boss (user, 2026-11-30).
  Its damage is the `PB_Hit_<n>` orbit layer that the unit Lua `run()` spawns on spine event `PB` (4.3 s), at
  `setDamageRate(500 + 500 x (n - 1))` (800 steps when FantasyEvolutionType 5). That layer has its own box and Hits, so the
  dummy counts them (first box show + each Hit), with no number: the rate is Lua-only. How the game splits the shot
  over its hits: NEEDS CONFIRMATION.
- Lua orbit layers (manifest `orb`, from the unit Lua `run()`: `if event.spineEvent == "<name>" then addOrbitSystem(...)`)
  fire on the event name alone, in any move. Awoken Hart-Xi `103286512` Arts (index 2) fires `runScript_shot` x3, and
  each spawns a `shot` projectile: own box, `setHitCountMax(1)`, `setDamageRateOffset(0.25)`, end anim `skill2_hit`.
  Dummy: 3 body hits + 3 shots = 6. The body also gets `setDamageRateOffset(0.25)` in takeSkill index 2.
  DamageRateOffset, CONFIRMED in game (user recording 2026-11-30, Free Practice, damage monitor, all crits):
  Hart-Xi Arts total went 0 -> 28,628 -> 57,256 -> 85,884 (3 body hits) -> 171,768 -> 257,652 -> 343,536 (3 shots).
  Body hit = 28,628 = total / 12. Shot = 85,884 = total / 4 (exactly 3 x a body hit).
  So each skeleton carries offset x the move's damage, split over its own hits:
  - the body (offset 0.25) carries 25% over its 3 hits (box + 2 Hit events), about 8.33% each;
  - each shot (offset 0.25, one hit) carries 25%.
  Sum: 0.25 + 3 x 0.25 = 100%. Default offset = 1 (takeSkill / takeAttack reset it to 1).
  Site: tools/build_sprite_manifest.py `rate_offsets` -> manifest `dro` {uid: {"b": {index | "a" | "*": offset},
  "o": {orbit anim: offset}}}. Numeric values / plain fractions only (variables skipped). 70 units (2026-11-30).
  event.index = the move: 1 Skill, 2 Arts, 3 True Arts, 4 Phantom Bullet, 5 Super Arts (Hart-Xi 2 = Arts; 103436212
  index 3 True Arts body 0.2 + iceSword 0.8 = 1). The dummy: body share = total x b-offset / (Hits + 1);
  layer share = total x o-offset / (1 + layer Hits); no o-offset = no number. Hart-Xi site check: 3 x 8,287 then
  3 x 24,861 (1 : 3, same as the game).
  Other examples: 103436212 `card1-4` (0.25 each), `iceSword` (0.8). The site plays names with `#` only on PB moves.
- Site: js/unitsprite.js `dummyPlan` / `dummyHit` / `stepBody`; damage from js/dmgcalc.js `gsDummyDmg`.

### Test dummy settings and code map (WEB-DEV, added 2026-11-30)

- Turn it on or off: Settings › Dummy (on by default). Settings › Dummy setup opens the panel `.usp-dmpick`
  (shown while the dummy is on). Tabs: Dummy and Damage. The footer `.usp-dmsum` shows ATK and each move's total;
  Reset tab clears the open tab only.
  Wide desktop (`(min-width: 1600px) and (hover: hover)`, `DOCK` in unitsprite.js): `dmDock()` adds `.dock` and keeps
  the panel open on the right of the stage while the dummy is on (no close button, no Dummy setup button). It re-renders
  when the unit / form changes (`setUnit`). The `.usp-bar` gets `max-width: min(58%, 100% - 940px)` so it stays clear.
  - Dummy tab: DEF, element, race, Break, debuffs on it (DEF down %, DMG taken %, element resist %; resist is negated
    when passed on, so +20 = takes 20% more).
  - Damage tab (per unit): In-Game ATK (blank = Auto), Dream Awakening path (`s.da` from build_battle_sim.py), 3 equips,
    the unit's crest slots, Hit (By rate / Normal / Critical / Super critical), CRI rate up %, Super CRI rate up %,
    buffs received (ATK %, DMG %, crit DMG %, DEF ignore %).
  - Dummy Size: Normal / Big boss (`dcfg.size` 0 / 3, passed as `boss.size`; condition script 56 = vs big boss).
    CONFIRMED 2026-11-30: Saitama LB5 (Crimson Dream) Skill vs Valzandeth Training (enemy 100151201: DEF 100, Dragon,
    big, no RES; shows WEAK for Light, so keep Dark) with Hero Belt + Hae-In's Gauntlets worn, In-Game ATK 3,960
    (the unit screen ATK with equips). Equip skills not used: game 41,976, site 41,967. Both equip skills used
    (ATK +80 %, DMG +20 %): game 56,570, site 56,558. Auto ATK (4,035) runs ~1 % high; enter the in-game ATK.
    CONFIRMED 2026-11-30: Radiant Spear God Reyon LB5 (base 140, ATK 3,899) Skill, same boss, True "Komplettes Trio" +
    Chrono Dominator worn. Skill = 9 hits (sprite shows 9). Its ATK +3 % a use (type 13, script 41, max 10) is already on
    the 1st cast: casts 1-3 = ATK up 3 / 6 / 9 %. Game per hit 1,673 / 1,695 / 1,717, site 1,672 / 1,694 / 1,716. Equip
    skills used (DMG +40 % Light moves + DMG +34 %, DMG up 74 %): game 2,360 / 2,392 / 2,422, site 2,360 / 2,391 / 2,422.
    No Dark killer needed; "WEAK" = Light vs Dark x1.2.
    CONFIRMED 2026-11-30 (video, Takedown Battle Demon Wing Valzandeth, DEF 100): Awoken Amane LB1 (base 286, ATK 3,161,
    Sacred Sword "Grandeus" with Dark Killer Lv4 +20 %). Normal 188 / crit 240 (site 188 / 239). Skill = 7 hits of 1,140,
    crit 1,453 (site total 7,972 / 7 = 1,139; crit 10,165 / 7 = 1,452). Grandeus equip skill (type 67, 6,800 %) = 3 hits
    of 2,267 % on the same pool: 10,633 / crit 13,554 each (damage monitor +10,633, +13,554, +10,633).
    CONFIRMED 2026-11-30: Kingsoul Orvell (base 406, Light, ATK 5,477; 6,477 with True "Cross of Gran Verge" 112711 +
    True "Mirage Kimono" 107031), Valzandeth Training (DEF 100, Dark, Dragon, Big boss). Passive "Steel Successor" =
    type 17 +80 %, script 307, value 1 = 4, value 2 = 0. Lua script 307 multiplies by the team's Light units only when
    value 2 >= 1, so here it is a flat +80 % (the calc had `sv2 >= 0` and gave 0 on the dummy; Orvell is the only
    script 307 row with value 2 = 0). Skill = 3 hits. No equips: normal 905 / Skill per hit 18,092, site 904 / 18,088.
    Equips worn (Two Kingdom Blades DMG +50 % for 406, ATK +5 %): 1,251 / 25,015, site 1,251 / 25,011. Equip skills
    used (Kimono DMG +30 % self, Gran Verge DMG taken +35 % on the enemy): 1,909 / 38,175, site (DMG % 30, DMG taken
    35) 1,908 / 38,169.
    Arts "Hirondelle du Chaleur" (24,000 %) = 9 equal hits (skill2: box + 8 Hit, = mh[1]). It adds ATK +50 % a cast
    (type 13, script 173, stack max 6, portrait shows 1-5 then MAX); each cast gets its own new stage before its damage.
    The in-game rise looks small (x1.123, x1.199 …) only because of the ATK curve atk x CAP / (CRITICALPOINT + atk) in
    damage(): plain ATK +50 % x stage gives the game's normal-hit ratios to 0.1 % at all 6 stages. Crest "Promise of
    Funeral God" Lv4 = DMG +15 % Arts only (script 58) and "ATK UP" Lv4 = ATK +750 (in the screen ATK): enter the
    unit's crests or the Arts runs 6-8 % low. CONFIRMED 2026-11-30 (Valzandeth Training, crests in, ATK % = 50 x stage):
      no equips: Arts #1 30,036 / normal after 1,040 / Skill after 20,794; site 30,030 / 1,040 / 20,790.
      equips worn, unused: Arts #1 39,903, normal after 1,405; Arts #2 42,588, normal after 1,500;
      site 39,895 / 1,404 / 42,580 / 1,499.
    Free Practice Fallen Beast God Valzandeth (no element, DEF not known): Arts #1-6 per hit 33,253 / 35,490 / 37,004 /
    38,096 / 38,921 / 39,567, normals 1,043 > 1,393; all 1.9 % under the site at DEF 0 (= that boss's DEF).
    The dummy does not stack the Arts ATK on its own: set Buffs received ATK % = 50 x stage.
  - Equip skill damage on the dummy: `gsDummyDmg(base, 'eq:<id>', …)` = the sum of type 67 rows in battle_sim e[6][6]
    (element e[6][2], attr e[6][3]), ctx type 3 (no Skill / Arts only bonuses), no Super crit. The `.usp-eqsk` row
    shows worn equips that fit and deal damage. Site per hit 10,630 / crit 13,553 vs game 10,633 / 13,554.
  - Equip skill effect: skill_effect_master `animation_id` (battle_sim e[6][6] type 67 row field 8, `gsDummyKit.eqAnim`)
    = file `dlc/ASSETS/battle/effect/itemskill/itemskill<id / 10>`, animation `attack<id % 10>` (10961 = itemskill1096
    attack1). 390 files; animation ids end in 1 (9,775 rows), 2, 3 or 6. The sprite plays it on the unit's spot
    (`S.eqfx`, same scale) and its hits follow the move rule: DAMAGEAREA first show + Hit events (1096 attack1: box +
    2 Hit = 3, matches the game). No file: 3 hits without an animation. Hit count for other equips: NEEDS CONFIRMATION.
  - Equip passives (e[7]) are all target 1 (holder) or 2 (team): unit buffs. Grandeus Dark Killer Lv4 counted on Amane's
    normal attack, Skill and the equip skill hits alike. Whether an equip skill's own buff (e[6][6] non-67 rows) lands
    before its own damage: NEEDS CONFIRMATION.
  - By rate: each hit rolls CRI rate (kit type 22 + CRI rate up), then on a crit rolls Super CRI rate (type 142 + Super CRI
    rate up, Arts / True Arts / Super Arts; skill texts raise it 「自身の超奥義中」). Rolling Super only on crits: NEEDS CONFIRMATION. The footer totals are then averages.
    A fixed Super critical on Attack / Skill counts as Critical.
  - Equip slots: js/dmgcalc.js `gameSlots` from `dlc/<region>/_DATABASE/others/unit_upgrade.json` `lb[base]`
    (types [slot 1, slot 2, slot 3, slot 3's 2nd type], rarities from the top LB row). LB7 Ascension units get a dual slot 3
    (Saitama the Hero 815: Phys / Def). The site's unit sheet slots are only the fallback. Saved equips that no longer fit
    are dropped (`gsDummyKit.fits`).
  - Icon rows: `.usp-ubuf` over the unit (Idle bounds top) shows the Damage tab buffs; `.usp-dbuf` (inside `.usp-dfx`)
    over the dummy shows its debuffs. They use the game's condition icons (`gsDummyKit.icon(n)`): 3 ATK, 26 DMG and CRI DMG,
    11 CRI rate, 229 Super CRI, 89 DEF ignore, 6 DEF down, 139 DMG taken, 42 + element = element RES down.
  - Tips (bottom of both tabs, `.usp-dtips`): `gsDummyKit.tips()` = the Damage Calc's `RULES` (checked in game, see
    docs/battle-mechanics.md), `up` false for the indexes in `RULE_NO` (crits ignore DEF, ATK soft cap, one equip skill
    buff of a kind, recast refreshes). Add new rules to `RULES` in dmgcalc.js, not to the sprite.
- localStorage keys:
  - `gs_unit_battle_dummy`: '0' = off, anything else = on.
  - `gs_unit_battle_dummy_cfg`: JSON `{def, el, race, brk, defDown, taken, elRes}`. Defaults are all 0.
  - `gs_unit_battle_dummy_lo`: JSON `{uid: {atk, da, eq: [ids], cr: [ids], hit: 'r' | 0 | 1 | 2,
    mods: {atkPct, dmgPct, critDmg, defIgnore, critRate, supRate}}}`. An old `crit` key is dropped on load.
  - Element ids: 0 none, 1 Fire, 2 Water, 3 Earth, 4 Light, 5 Dark.
  - Race ids: 0 none, 1 Human, 2 Beast, 3 Spirit, 4 Giant, 5 Machine, 6 Dragon, 7 God, 8 Demon.
- Where it stands: x = -range_max (manifest `rng`), on the ground; height = the unit's body height, capped at 160 world units.
  This is the stand-in target spot that `setPosition_Target` uses.
- js/unitsprite.js:
  - Markup: `.usp-dummy` (an SVG post) holds `.usp-dhit` (the counter) and `.usp-dtag` (the stat tag).
    The `.usp-dnum` popups go in `.usp-dfx`, a twin box after the canvas (z-index 2), so they show over the unit.
    The dummy's `translate` makes its own stacking layer, so popups inside it stay under the canvas.
    Popup class by the Damage tab hit: none = normal (white), `c1` = Critical (red), `c2` = Super critical (light blue). The settings controls are `.usp-dbtn` and `.usp-dset`.
  - `dummyPlan(name)` runs at the top of `fxStart`, so it runs for the main unit and for squad guests.
    It sets `S.dp = {anim, left: Hits + 1, share, first}`. `dp` is in ACT_KEYS, so each actor keeps its own plan.
  - The first hit fires in `stepBody` when the `DAMAGEAREA` slot gets an attachment.
  - `dummyHit` runs on `Hit` events from the body (makeForm listener) and from orbit layers (orbFill listener).
  - `dummyEnd` runs on the body's `complete`. It lands any shares that are still left.
  - `dummyReset` runs in `play()` (main unit only).
  - Panel code: `loOf` / `loFor(uid)` (merges the Dummy tab's Break and debuffs into the loadout), `dmRender`,
    `dmDummyHtml`, `dmDmgHtml`, `dmSummary` (also sets the ATK placeholder "Auto N").
- js/dmgcalc.js `window.gsDummyDmg(base, kind, dummyCfg, hitEvents, lo)` returns `{share, total, guess, atk, tot, rate}`,
  or null when there is no damaging move. `tot` = the move as [normal, crit, Super crit]; `rate` = {c, s} %.
  The sprite keeps `tot` and rolls each hit (`dummyHit`); a layer hit = tot[type] x L.off / L.hits.
  - `base` = uid digits 2-5. `kind` = KIND(): `atk` / `skill` / `arts` / `ta` / `sa`. `lo` = loFor(uid), optional.
  - ATK: `lo.atk`, else base ATK + limit break ATK (the DA row when a path is set) + equip ATK `e[3]` + crest flat ATK.
  - Passives: the unit's (ALLY_T type, self / team target, not OFF_SC; LUA_P rows marked `on`), the DA path's, the
    equips' (UNIT_SC ones only for their unit, e.g. True "Hero Belt" One-Hit Wonder: script 35, sv1 707 = Saitama) and
    the crests' (flat ATK left out, it is in the ATK). One per effect group (highest priority, then value).
    All go through `kitSum()`, so Killers count only against the dummy's race.
  - ATK % goes through the game's soft cap (ATK x CAP / (CRITICALPOINT + ATK)), so +50% ATK is far less than x1.5 damage.
    Saitama 707 Arts vs a plain dummy: 104,397 (ATK 3,460); + Hero Belt 132,140 (ATK 3,960 x1.5 = x1.185 damage).
  - Not counted: equips' active skills (put their buff in DMG up), Arts gauge effects, form changes.
- `window.gsDummyKit` (panel data): load, unit, baseAtk, eqSlots, crSlots, equip(id), crest(id), equips(q, base, k, have),
  crests(q, have).
  - Normal attack: each share = the calc's per-hit rate (`guess` = true when nh is unknown).
    Other moves: total / (Hit events + 1).
- Quick check in the console: `await gsDummyDmg(251, 'arts', {def: 1000, el: 1, race: 6}, 0)`.
  Expected: Vox Arts 76,053 at DEF 0 / no element; DEF 1000 + Fire gives the same number (x 5/6 x 1.2).
- Test timing: record `gsUnitSprite.state().dhits` every 16 ms after clicking a move.
  Expected Vox: Attack 0.25 / 0.55 / 1.14 s; Arts 1.15 s.
- Ideas not done: a check that the box reaches the target; numbers for the shown form instead of the top form;
  timed buffs (equip skills, ally skills) on a timeline.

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
