-- 自動生成: quest_md/9900142_レイド巨神ロイ（NORMAL）.md → codegen。出典コメントを消さない。穴(TODO)は補足YAMLで埋める。
local C = require('summoner.Choreo')
local boss = C.createEnemyClass{ label = "レイド_NORMAL_巨神ロイ", version = 1.3, id = 600000149 }

-- 出典: 戦闘開始時: ヒットストップ・時止め無効
boss:add(C.NoHitStop{})

-- 出典: 戦闘開始時・INFO
boss:add(C.Start{ C.SetAttackDelay{ 8 }, C.Say{ key = "START_MESSAGE1", text = "反射・奥義ゲージ低下・全体クリティカル・庇う無効", color = C.Color.yellow }, C.Say{ key = "START_MESSAGE2", text = "水属性ユニットからの攻撃無効", color = C.Color.yellow }, C.Say{ key = "START_MESSAGE3", text = "主人公化で被クリティカル率ダウン", color = C.Color.yellow } })

-- 出典: 戦闘開始時: addSP=20（attack1〜4 の spine の addSP ごと）
boss:add(C.SpineSPGain{ value = 20 })

-- 出典: 相手が主人公化している時、ボスのクリティカル率100%ダウン
boss:add(C.OnProtagonist{ buffs = { { id = 600149013, type = 22, value = -100, icon = 12, group = -1 } } })

-- 出典: 水属性ユニットからのダメージを1にする（ブレイクダメージも1）
boss:add(C.Defense{
  { set = 1, attackerMainElement = 2 },
  { set = 1, attackerMainElement = 2, kind = "break" },
})

-- 出典: HPトリガーは発動から打ち終わるまでブレイク不可
boss:add(C.Break{ lockWhileInvincible = true })

-- 出典: スキル1 -> スキル2 -> スキル3 -> スキル1 or スキル2（各50%） -> スキル4 -> 繰り返し
boss:add(C.Attack{ sets = { { 1 }, { 2 }, { 3 }, { 1, 2 }, { 4 } }, anim = { [1] = "attack1", [2] = "attack2", [3] = "attack3", [4] = "attack4", [5] = "skill1", [6] = "skill2" } })

-- 出典: 奥義5 -> 繰り返し。奥義6 は8000万ダメージ毎だけ
boss:add(C.Smash{ sets = { { 5 } }, cutin = { [6] = C.Cutin.TrueArts }, onUse = { [5] = { C.IfUseCount{ count = { 1, 2, 3, 4, 5 }, actions = { C.StackBuff{ id = 600149021, type = 22, value = 20, max = 5, time = 999999, icon = 11, group = -1 }, C.Say{ key = "SKILL5_MESSAGE1", text = "クリティカル率アップ", color = C.Color.yellow } } }, C.IfUseCount{ count = { 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 30, 31, 32, 33, 34, 35, 36, 37, 38, 39, 40, 41, 42, 43, 44, 45, 46, 47, 48, 49, 50, 51, 52, 53, 54, 55, 56, 57, 58, 59, 60, 61, 62, 63, 64, 65, 66, 67, 68, 69, 70, 71, 72, 73, 74, 75, 76, 77, 78, 79, 80, 81, 82, 83, 84, 85, 86, 87, 88, 89, 90, 91, 92, 93, 94, 95, 96, 97, 98, 99, 100, 101, 102, 103, 104 }, actions = { C.StackBuff{ id = 600149022, type = 17, value = 30, max = 99, time = 999999, icon = 26, group = -1 }, C.Say{ key = "SKILL5_MESSAGE2", text = "与ダメージアップ", color = C.Color.yellow } } } }, [6] = { C.StackDebuff{ id = 600149023, type = 129, value = 1, max = 99, time = 999999, icon = 180, group = -1, script = { id = 228 } } } }, anim = { [1] = "attack1", [2] = "attack2", [3] = "attack3", [4] = "attack4", [5] = "skill1", [6] = "skill2" } })

-- 出典: 8000万ダメージ毎（1ユーザーごと）に奥義6。残りをエクストラゲージ1本で出す（青）。状態異常を回復・無敵・ブレイク不可・スキップ不可・直前の奥義ゲージを引き継ぐ
boss:add(C.DamageStep{ every = 80000000, deferWhileBreak = true, deferWhileSkill = true, actions = { C.CureStatus{}, C.UseSkill{ index = 6, invincible = 99, keepGauge = true } }, steps = { [1] = { C.AttachBuff{ target = C.Targeting{ pick = "self" }, id = 600149041, type = 112, value = 30, time = 999999, icon = 67, group = -1 }, C.AttachBuff{ target = C.Targeting{ pick = "self" }, id = 600149042, type = 113, value = 30, time = 999999, icon = 0, group = -1 }, C.Say{ key = "STEP1_MESSAGE1", text = "状態異常耐性アップ", color = C.Color.yellow } }, [2] = { C.SetSpineSPGain{ 30 }, C.Say{ key = "STEP2_MESSAGE1", text = "奥義ゲージ上昇量アップ", color = C.Color.yellow } }, [3] = { C.SetAttackDelay{ 4 }, C.Say{ key = "STEP3_MESSAGE1", text = "行動速度アップ", color = C.Color.yellow } }, [4] = { C.SetSpineSPGain{ 50 }, C.Say{ key = "STEP4_MESSAGE1", text = "奥義ゲージ上昇量アップ", color = C.Color.yellow } } }, otherwise = { C.StackDebuff{ id = 600149044, type = 21, value = 50, max = 99, time = 999999, icon = 196, group = -1, script = { id = 22 } }, C.Say{ key = "STEP5_MESSAGE1", text = "ユニットのクリティカル被ダメージアップ", color = C.Color.red } }, gauge = { color = { 0, 128, 255 }, offsetY = 0 } })

-- 出典: 打ち終わりで無敵を解く
boss:add(C.SkillFinishWatch{ onSkill = { 6 }, onFinish = { C.Invincible{ seconds = 0 } } })

boss:publish()
