"""What an equip's skill does, as short comparable rows, for "Similar" in Equip Info (js/equipsim.js on the website).

effects(rows) -> [[key, value, extra, secs, condition?], ...]; key = "kind:scope:side"
  kind   hit, dmg, taken, cut, elres, atk, arts, regen ... (the labels are in js/equipsim.js)
  scope  what the effect covers: all, phys, magic, e1-e5 (element), break, crit, arts, equip ...
  side   s own, a all allies, t one ally, e enemy
  value  what every user gets; extra = what a condition adds (user / target element or race, HP, first use ...)
  condition  who or when `extra` is for: e1-e5 / r1-r8 = the user is that element / race, ge / gr = only allies of it,
             vr / ve = only against it, hp, first = first use, x = something else; two or more joined by |
Codes: effect_type, target and script_id of skill_effect_master; the scripts are in additional_lua/other/skill_effect.lua.
"""
from collections import defaultdict

SIDE = {1: 's', 2: 'a', 3: 'e', 4: 'e', 5: 't', 6: 's'}
AILMENTS = ('poison', 'paralysis', 'seal', 'blind', 'disease', 'curse', 'freeze', 'burn')
PLAIN = {8: 'arts', 10: 'artsauto', 29: 'skillct', 30: 'equipct', 11: 'be', 22: 'critrate', 23: 'critres', 32: 'accuracy',
         31: 'evasion', 25: 'breakup', 24: 'breakflat', 7: 'regen', 3: 'heal', 4: 'healpct', 110: 'healrecv', 98: 'nullify',
         13: 'atk', 15: 'def', 2: 'maxhp', 80: 'pierce', 82: 'revive', 83: 'autorevive', 99: 'healondmg', 70: 'lifesteal',
         71: 'artshit', 27: 'noflinch', 33: 'noflinch', 119: 'cover', 125: 'artsdrain', 1: 'hpflat', 129: 'cost', 242: 'cost',
         243: 'cost', 34: 'addailment', 89: 'inflict:faint', 90: 'inflict:poison', 91: 'inflict:paralysis', 93: 'inflict:blind',
         94: 'inflict:disease', 96: 'inflict:freeze', 97: 'inflict:burn', 112: 'ailres:all', 113: 'ailres:all',
         72: 'dmg:r1', 78: 'dmg:r7', 79: 'dmg:r8', 61: 'elres:e1', 62: 'elres:e2', 63: 'elres:e3', 64: 'elres:e4', 65: 'elres:e5'}
PLAIN.update({53 + i: 'ailres:' + a for i, a in enumerate(AILMENTS)})
PLAIN.update({102 + i: 'ailres:' + a for i, a in enumerate(AILMENTS)})
PLAIN.update({44 + i: 'cure:' + a for i, a in enumerate(AILMENTS)})
MOVE = {1: 'phys', 2: 'magic', 3: 'crit'}                       # lua moveType()
TYPE = {1: 'skill', 2: 'arts', 7: 'ta', 8: 'ta', 9: 'sa', 10: 'ta'}

# script -> scope, or which script_value holds it: ('m', n) moveType, ('t', n) move, ('e', n) element
DMG = {4: 'phys', 5: 'magic', 22: 'crit', 58: 'arts', 59: 'equip', 152: 'equip', 94: 'equip', 452: 'equip', 99: 'equip', 76: 'skill',
       20: 'break', 73: 'break', 27: 'adv', 56: 'boss', 353: 'adv', 80: 'crit', 143: 'crit', 2022: 'crit',
       125: 'arts', 127: 'arts', 271: 'arts', 113: 'magic', 275: 'ta', 276: 'ta', 14: 'vsel', 169: ('m', 3), 97: 'vsail', 1703: 'vsail',
       96: 'nonboss', 70: ('e', 1), 255: ('e', 1), 348: ('e', 2), 177: ('e', 2), 218: ('e', 3), 299: ('e', 3), 347: ('t', 1), 339: ('t', 1),
       149: ('t', 1), 246: ('t', 2), 82: ('t', 2), 286: ('m', 2), 191: ('m', 2), 194: ('m', 2), 317: ('m', 2), 324: ('m', 2), 370: ('m', 2), 372: ('m', 2),
       380: ('m', 2), 176: ('m', 2), 172: ('m', 2), 261: ('m', 2), 292: ('m', 2), 471: ('m', 2), 472: ('m', 2), 551: ('m', 2),
       197: ('m', 3), 280: ('m', 3), 360: ('m', 1), 459: ('m', 1), 173: ('m', 4)}
TAKEN = {2: 'phys', 3: 'magic', 22: 'crit', 80: 'crit', 259: 'crit', 28: 'adv', 191: ('m', 2), 194: ('m', 2), 324: ('m', 2), 317: ('m', 2),
         446: ('m', 2), 456: ('m', 2), 236: ('m', 3), 235: ('m', 3), 254: ('m', 3), 197: ('m', 3), 252: ('m', 1), 289: ('m', 1),
         459: ('m', 1), 493: ('m', 1), 394: ('m', 4), 322: ('m', 4)}
# only for some users / targets / moments: the value goes to `extra`
COND = {12, 16, 17, 21, 23, 24, 48, 50, 80, 82, 85, 114, 123, 125, 127, 143, 151, 160, 169, 172, 173, 176, 177, 189, 191, 192, 194, 197, 218,
        234, 235, 236, 246, 249, 252, 254, 255, 261, 271, 272, 280, 292, 299, 307, 317, 322, 324, 333, 341, 348, 353, 357, 359, 367, 370,
        372, 375, 377, 380, 387, 394, 459, 471, 472, 493, 550, 551, 142}
CURED = {90: 'poison', 91: 'paralysis', 92: 'seal', 93: 'blind', 94: 'disease', 95: 'curse', 96: 'freeze', 97: 'burn'}
BLEED = {2242, 224, 522, 523}


# user must be this element / race (script_value_1)
USER_E, USER_R = {23, 191, 380, 246, 80, 172, 359, 371}, {24, 194, 123, 177, 348, 82, 235, 341, 353}
GROUP_E, GROUP_R = {12, 372, 377, 169, 250, 151}, {16, 176, 272, 376}   # only allies of this element / race get it
HP = {21, 85, 127, 142, 143, 160, 197, 218, 236, 249, 280, 299, 322, 333, 357, 367, 394}


def otherwise(r):
    """The row for users who do NOT meet the condition: what everybody gets, its twin row has the higher total."""
    s, v3, v5 = r['script_id'], r['script_value_3'], r['script_value_5']
    return s in (317, 370, 324) or (s == 387 and v3 == 3) or (s in (341, 348, 359) and v5 == 1)


def condition(r):
    s, v = r['script_id'], [num(r[f'script_value_{i}']) for i in (1, 2, 3)]
    if s in USER_E:
        return f'e{v[0]}' if v[0] else 'first' if s == 371 else 'x'
    if s == 387:
        return {1: f'r{v[0]}', 2: f'e{v[1]}'}.get(v[2], f'r{v[0]}|e{v[1]}')
    if s in USER_R:
        return '|'.join(f'r{n}' for n in (v if s == 341 else v[:1]) if n) or 'x'
    if s in GROUP_E or s in GROUP_R:
        side = 'v' if r['target'] in (3, 4) else 'g'
        return f"{side}{'e' if s in GROUP_E else 'r'}{v[0]}" if v[0] else 'x'
    if s in (17, 192):
        return f'vr{v[0]}'
    return 'hp' if s in HP else 'first' if s in (234, 459) else 'x'


def num(v):
    return v if isinstance(v, (int, float)) else 0


def scope(table, r):
    s = table.get(r['script_id'], 'all')
    if isinstance(s, str):
        return s
    kind, n = s
    v = num(r[f'script_value_{n}'])
    return (f'e{v}' if 1 <= v <= 5 else 'all') if kind == 'e' else (MOVE if kind == 'm' else TYPE).get(v, 'all')


def effects(rows, element=0):
    """rows: the skill_effect_master rows of one skill; element: the skill's own element (its hit)."""
    out = {}   # key -> [value, {script: extra}, secs, [conditions], what users without the condition get]
    for r in rows:
        t, sc, val = r['effect_type'], r['script_id'], num(r['effect_value'])
        side = SIDE.get(r['target'], 's')
        if t in (67, 69):
            key = f"hit:{'phys' if t == 67 else 'magic'}:e{element if element in (1, 2, 3, 4, 5) else 0}"
        elif t == 17 and sc == 206:
            key, val = 'artshit:crit:s', num(r['script_value_1'])
        elif t == 17:
            key = f'dmg:{scope(DMG, r)}:{side}'
            if sc in (275, 276):
                val = num(r['script_value_3'])
        elif t == 0:   # everything is in the script: HP cost, Arts gauge of the lowest ally, Equip DMG to an element
            if sc not in (9, 139, 266, 417, 505):
                continue
            key = {266: 'arts:all:t', 505: 'dmg:equip:s'}.get(sc, f'cost:all:{side}')
            val = num(r['script_value_4' if sc == 505 else 'script_value_1'])
            if sc == 417:   # cures this ailment, and Arts gauge for who was healed
                out[f"cure:{CURED.get(num(r['script_value_1']), 'all')}:{side}"] = [1, defaultdict(int), 0, [], 0]
                key, val = f'arts:all:{side}', num(r['script_value_2'])
        elif t == 8 and sc == 399:   # the leader's Arts gauge
            key, val = 'arts:all:t', num(r['script_value_2'])
        elif t == 21 and sc in BLEED:
            key = 'inflict:bleed:e'
        elif t == 21:
            key = f"{'cut' if val < 0 else 'taken'}:{scope(TAKEN, r)}:{side}"
        elif t in PLAIN:
            k = PLAIN[t]
            key = (k if ':' in k else k + ':all') + ':' + side
        else:
            continue
        o = out.setdefault(key, [0, defaultdict(int), 0, [], 0])
        if t in (67, 69):
            o[0] += val
        elif sc == 347 and o[0]:   # the same buff written twice, once for matching users with the higher total
            low, high = sorted((o[0], val))
            o[0], o[1][sc] = low, high - low
        elif otherwise(r):
            o[4] = max(o[4], val, key=abs)
        elif sc in COND:   # exclusive variants of one script (387: Dark / Spirit / both): the best one
            o[1][sc] = max(o[1][sc], val, key=abs)
            o[3] += [c for c in condition(r).split('|') if c not in o[3]]
        else:
            o[0] = max(o[0], val, key=abs)
        o[2] = max(o[2], num(r['effect_time']))
    for o in out.values():
        if o[4]:   # its twin row holds the total for matching users, not an addition
            best = max([o[4], *o[1].values()], key=abs)
            o[0], o[1] = max(o[0], o[4], key=abs), {}
            o[1] = {0: best - o[0]} if abs(best) > abs(o[0]) else {}
    # HP + ATK + DEF together = all stats; 5 or more ailments = all ailments
    for side in 'sate':
        three = [f'{k}:all:{side}' for k in ('maxhp', 'atk', 'def')]
        if all(k in out for k in three):
            out[f'stats:all:{side}'] = out[three[1]]
            for k in three:
                del out[k]
        for kind in ('ailres', 'cure'):
            ks = [k for k in out if k.startswith(kind + ':') and k.endswith(':' + side)]
            if len(ks) >= 5:
                keep = out[ks[0]]
                for k in ks:
                    del out[k]
                out[f'{kind}:all:{side}'] = keep
    return [[k, v, sum(x.values()), secs] + (['|'.join(c)] if c and sum(x.values()) else []) for k, (v, x, secs, c, _) in out.items()]
