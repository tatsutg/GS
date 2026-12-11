--@additionalEnemy,6010091,6010092,6010093,6010094,6010095
-- 自動生成: spec/サマナーエコーズ10層ギミック.md（佐々木 2026-12-03） → codegen。出典コメントを消さない。穴(TODO)は補足YAMLで埋める。
local C = require('summoner.Choreo')
local boss = C.createEnemyClass{ label = "サマナーエコーズ10層_冥蟲姫ラドアクネ", version = 2.8, id = 6010026 }

-- 出典: WAVE 2 から先のボスの既定: ヒットストップ無効
boss:add(C.NoHitStop{})

-- 出典: 待機は idle2（原典の takeIdle）
boss:add(C.AnimVariant{ initial = "normal", variants = { normal = { names = { idle = "idle2" } } } })

-- 出典: 奥義ゲージは小技の spine の addSP（attack1〜6）で溜まる。初め 30・HP20% から 40（佐々木 2026-12-03）
boss:add(C.SpineSPGain{ value = 30 })

-- 出典: 開幕: 既定の INFO・attack_delay・主人公化の INFO（echoes_gen が入れる）
boss:add(C.Start{ C.SetAttackDelay{ 5 }, C.Say{ color = C.Color.yellow, key = "START_MESSAGE1", text = "反射・奥義ゲージ低下耐性" }, C.Say{ color = C.Color.yellow, key = "PROTAGONIST_MESSAGE1", text = "主人公化ユニットがいると被ダメージアップ" } })

-- 出典: 開幕の INFO 3 行目（黄）
boss:add(C.Start{ C.Say{ color = C.Color.yellow, key = "START_MESSAGE3", text = "冥蟲の数に応じて被ダメージ軽減" } })

-- 出典: 場の冥蟲の生存数を数える（Defense の countMinions が読む）
boss:add(C.Minions{ enemies = { 6010091, 6010092, 6010093, 6010094, 6010095 }, trackCount = true })

-- 出典: 場の冥蟲の数を属性ごとにボスのアイコンで（炎 38・水 39・樹 40・光 41・闇 42 に数・0 体は隠す。佐々木 2026-12-08）
boss:add(C.MinionIcons{ kinds = { { enemies = { 6010093 }, id = 601002691, icon = 38 }, { enemies = { 6010094 }, id = 601002692, icon = 39 }, { enemies = { 6010095 }, id = 601002693, icon = 40 }, { enemies = { 6010091 }, id = 601002694, icon = 41 }, { enemies = { 6010092 }, id = 601002695, icon = 42 } } })

-- 出典: 主人公化: いると良い（主人公化ユニットがいないと被ダメージ ×0.5。echoes/floors/floor10.yaml）
boss:add(C.Defense{
  { mult = 0.5, protagonistPresent = false },
})

-- 出典: 場の冥蟲の数で被ダメージ 0 体 ×1.0・1 体 ×0.8・2 体 ×0.5・3 体 ×0.3・4 体 ×0.1・5 体 ×0.05・6 体 ×0.01（佐々木 2026-12-03）
boss:add(C.Defense{
  { countMinions = true, byCount = { [0] = 1.0, [1] = 0.8, [2] = 0.5, [3] = 0.3, [4] = 0.1, [5] = 0.05, [6] = 0.01 } },
})

-- 出典: 小技: 6 → 4 → (1 or 2 or 3) → (2 or 4 or 5) のくり返し（佐々木 2026-12-03）
boss:add(C.Attack{ sets = { { 6 }, { 4 }, { 1, 2, 3 }, { 2, 4, 5 } }, anim = { [1] = "attack1", [2] = "attack2", [3] = "attack3", [4] = "attack4", [5] = "attack5", [6] = "attack6", [7] = "skill1", [8] = "skill3" } })

-- 出典: 奥義はフォーレンライト（7）だけ。撃つたびに、HIT に関係なく味方全員に永続で被ダメージ 30% アップ（毎回別のバフ・別のアイコン。佐々木 2026-12-03）
boss:add(C.Smash{ sets = { { 7 } }, onUse = { [7] = { C.AttachBuff{ target = C.Targeting{ side = "player", pick = "all" }, id = { base = 601002650, perUse = 1, max = 601002689 }, type = 21, value = 30, time = 999999, icon = 139, group = -1 }, C.Say{ side = "player", color = C.Color.red, key = "ARTS7_MESSAGE1", text = "プレイヤーユニットの被ダメージアップ" } } }, anim = { [1] = "attack1", [2] = "attack2", [3] = "attack3", [4] = "attack4", [5] = "attack5", [6] = "attack6", [7] = "skill1", [8] = "skill3" } })

-- 出典: HP80・60・40・20%: 天影針『リンネ』（真奥義カットイン・無敵・ゲージ引き継ぎ・ブレイク中は待つは既定）＆冥蟲を 3 種類召喚（＆バリアは既定）
boss:add(C.Phases{
  { at = 80, deferWhileSkill = true, actions = { C.Invincible{ 9999 }, function(self, e) self._trigInvArm = true end, C.AddBarrier{ id = 601002690, hpRate = 0.1, icon = 24 }, C.Say{ color = C.Color.yellow, key = "HP80_BARRIER", text = "ダメージ無効化バリア" }, C.SpawnEnemy{ enemy = { 6010091, 6010092, 6010093, 6010094, 6010095 }, mode = "distinct", kinds = 3, max = 6 }, C.Say{ color = C.Color.yellow, key = "HP80_MESSAGE1", text = "冥蟲を召喚" }, C.Say{ color = C.Color.yellow, key = "HP80_MESSAGE2", text = "冥蟲は同じ属性以外の被ダメージ無効" }, C.UseSkill{ index = 8, onUse = { C.AttachBuff{ target = C.Targeting{ pick = "self" }, id = 601002621, type = 22, value = 20, time = 60, icon = 11, group = -1 } }, cutin = C.Cutin.TrueArts, keepGauge = true } }, stop = true, deferWhileBreak = true },
  { at = 60, deferWhileSkill = true, actions = { C.Invincible{ 9999 }, function(self, e) self._trigInvArm = true end, C.AddBarrier{ id = 601002690, hpRate = 0.15, icon = 24 }, C.Say{ color = C.Color.yellow, key = "HP60_BARRIER", text = "ダメージ無効化バリア" }, C.SpawnEnemy{ enemy = { 6010091, 6010092, 6010093, 6010094, 6010095 }, mode = "distinct", kinds = 3, max = 6 }, C.AttachBuff{ target = C.Targeting{ side = "player", pick = "all" }, id = 601002611, type = 180, value = 1, time = 999999, icon = 0, group = -1, script = { id = 546, v1 = 2, v2 = 1 } }, C.Say{ color = C.Color.yellow, key = "HP60_MESSAGE1", text = "冥蟲を召喚" }, C.Say{ color = C.Color.yellow, key = "HP60_MESSAGE2", text = "冥蟲は同じ属性以外の被ダメージ無効" }, C.Say{ color = C.Color.red, key = "HP60_MESSAGE3", text = "物攻装備をロック" }, C.UseSkill{ index = 8, onUse = { C.AttachBuff{ target = C.Targeting{ pick = "self" }, id = 601002621, type = 22, value = 20, time = 60, icon = 11, group = -1 } }, cutin = C.Cutin.TrueArts, keepGauge = true } }, stop = true, deferWhileBreak = true },
  { at = 40, deferWhileSkill = true, actions = { C.Invincible{ 9999 }, function(self, e) self._trigInvArm = true end, C.AddBarrier{ id = 601002690, hpRate = 0.2, icon = 24 }, C.Say{ color = C.Color.yellow, key = "HP40_BARRIER", text = "ダメージ無効化バリア" }, C.SpawnEnemy{ enemy = { 6010091, 6010092, 6010093, 6010094, 6010095 }, mode = "distinct", kinds = 3, max = 6 }, C.Say{ color = C.Color.yellow, key = "HP40_MESSAGE1", text = "冥蟲を召喚" }, C.Say{ color = C.Color.yellow, key = "HP40_MESSAGE2", text = "冥蟲は同じ属性以外の被ダメージ無効" }, C.UseSkill{ index = 8, onUse = { C.AttachBuff{ target = C.Targeting{ pick = "self" }, id = 601002621, type = 22, value = 20, time = 60, icon = 11, group = -1 } }, cutin = C.Cutin.TrueArts, keepGauge = true } }, stop = true, deferWhileBreak = true },
  { at = 20, deferWhileSkill = true, actions = { C.Invincible{ 9999 }, function(self, e) self._trigInvArm = true end, C.AddBarrier{ id = 601002690, hpRate = 0.25, icon = 24 }, C.Say{ color = C.Color.yellow, key = "HP20_BARRIER", text = "ダメージ無効化バリア" }, C.SpawnEnemy{ enemy = { 6010091, 6010092, 6010093, 6010094, 6010095 }, mode = "distinct", kinds = 3, max = 6 }, C.SetSpineSPGain{ 40 }, C.Say{ color = C.Color.yellow, key = "HP20_MESSAGE1", text = "冥蟲を召喚" }, C.Say{ color = C.Color.yellow, key = "HP20_MESSAGE2", text = "冥蟲は同じ属性以外の被ダメージ無効" }, C.Say{ color = C.Color.yellow, key = "HP20_MESSAGE3", text = "奥義ゲージ上昇量アップ" }, C.UseSkill{ index = 8, onUse = { C.AttachBuff{ target = C.Targeting{ pick = "self" }, id = 601002621, type = 22, value = 20, time = 60, icon = 11, group = -1 } }, cutin = C.Cutin.TrueArts, keepGauge = true } }, stop = true, deferWhileBreak = true },
})

-- 出典: 天影針『リンネ』（8）の撃ち終わりでクリティカル率 20% アップを外す（この奥義中だけ）
boss:add(C.SkillFinishWatch{ onSkill = { 8 }, onFinish = { C.RemoveBuff{ id = 601002621 } } })

-- 出典: ラドアクネが倒れたら、冥蟲が残っていてもクリア（佐々木 2026-12-03）
boss:add(C.Dead{ clearWave = true })

-- 出典: WAVE 2 から先のボスの既定: トリガーの奥義の撃ち終わりで無敵を外す
boss:add(C.SkillFinishWatch{ arm = "_trigInvArm", onFinish = { C.Invincible{ 0 } } })

boss:publish()
