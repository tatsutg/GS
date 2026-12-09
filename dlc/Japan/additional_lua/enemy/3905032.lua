-- 自動生成: 草案_メイン39章HARD_クォ・ヴァディス_1126_V10.md クオ・ヴァディス【HARD】 → codegen。出典コメントを消さない。穴(TODO)は補足YAMLで埋める。
local C = require('summoner.Choreo')
local boss = C.createEnemyClass{ label = "クオ・ヴァディス", version = 2.8, id = 3905032 }

-- 出典: ヒットストップ・時止め無効（Lua）
boss:add(C.NoHitStop{})

-- 出典: 白亜の巨神の立ち位置（位置 (-20, -30)・zOrder 1・スケルトン位置 (0, 0)・味方を X 35 まで押し戻す）／足場は状態異常の色を付けない
boss:add(C.KindWhiteGiant{})

-- 出典: addSP=30（Lua）
boss:add(C.SpineSPGain{ value = 30 })

-- 出典: attack_delay=6.0（Lua）／奥義ゲージ40（Lua）／INFO 戦闘開始時（黄3行・赤2行）
boss:add(C.Start{ C.SetAttackDelay{ 6 }, C.GainSP{ 40 }, C.Say{ key = "START_MESSAGE1", text = "反射・HP吸収・奥義ゲージ低下耐性" }, C.Say{ color = C.Color.red, key = "START_MESSAGE2", text = "クオ・ヴァディス：状態異常中の奥義発動で、行動が変化" }, C.Say{ key = "START_MESSAGE3", text = "白亜の殻：物理・魔法の被ダメージ軽減" }, C.Say{ key = "START_MESSAGE4", text = "白亜の殻はクオ・ヴァディスが使用する奥義によっていずれかの軽減量が低下" }, C.Say{ color = C.Color.red, key = "START_MESSAGE5", text = "状態異常でないとき、回避率アップ" } })

-- 出典: クオ・ヴァディスの行動パターンはＡモードから開始する
boss:add(C.Mode{ initial = "A", states = { A = {  }, B = {  } } })

-- 出典: 奥義ゲージが100になった時点で状態異常（毒・燃焼・気絶・麻痺）なら、状態異常を回復して現在のモードの奥義を使用、その後吸収を経てモード変化（INFO 黄）
boss:add(C.StatusModeSwap{ status = { 90, 97, 89, 91 }, smash = { 5, 6 }, swap = { A = "B", B = "A" }, onStatus = { C.CureStatus{} }, onSwap = { ["B"] = { C.Say{ key = "MODE_MESSAGE1", text = "白亜の殻：魔法に影響する奥義に変化" } }, ["A"] = { C.Say{ key = "MODE_MESSAGE2", text = "白亜の殻：物理に影響する奥義に変化" } } } })

-- 出典: 状態異常（毒・燃焼・気絶・麻痺）のとき、回避率が0％になる（－150％にする）
boss:add(C.OnStatus{ key = "evasion", types = { 90, 97, 89, 91 }, actions = { C.AttachBuff{ target = C.Targeting{ pick = "self" }, id = 390503240, type = 31, value = -150, time = 99999, icon = 17, group = -1 } }, onEnd = { C.RemoveBuff{ id = 390503240 } } })

-- 出典: 白亜の殻：物理・魔法の被ダメージ ×0.05。ひび 1〜4 で ×0.2 / 0.4 / 0.6 / 1.0（物理・魔法で別々に数える）。物理でも魔法でもない攻撃はダメージ1
boss:add(C.Defense{
  { attackerAttribute = "physical", countStack = 390503201, byCount = { [0] = 0.05, [1] = 0.2, [2] = 0.4, [3] = 0.6, [4] = 1.0 } },
  { attackerAttribute = "magic", countStack = 390503202, byCount = { [0] = 0.05, [1] = 0.2, [2] = 0.4, [3] = 0.6, [4] = 1.0 } },
  { set = 1, attackerAttribute = { "physical", "magic" }, negate = true },
})

-- 出典: 全てのHPトリガーは発動から奥義を打ち終わるまでブレイク不可
boss:add(C.Break{ lockWhileInvincible = true })

-- 出典: スキル（Aモード）：1 →（1 or 2）→ 2 → 繰り返し／（Bモード）：3 →（3 or 4）→ 4 → 繰り返し
boss:add(C.Attack{ byMode = { A = { sets = { { 1 }, { 1, 2 }, { 2 } }, restart = true }, B = { sets = { { 3 }, { 3, 4 }, { 4 } }, restart = true } }, anim = { [1] = "attack1", [2] = "attack2", [3] = "attack3", [4] = "attack4", [5] = "skill1", [6] = "skill2", [7] = "skill3", [8] = "skill3" }, animeff = { [1] = "1-attack1", [2] = "1-attack2", [3] = "1-attack3", [4] = "1-attack4", [5] = "1-skill1", [6] = "1-skill2", [7] = "1-skill3", [8] = "1-skill3" } })

-- 出典: 奥義（Aモード）：奥義5／（Bモード）：奥義6。奥義5・6 は奥義カットイン（7・8 の真奥義カットインは UseSkill で付ける）
boss:add(C.Smash{ byMode = { A = { skill = 5 }, B = { skill = 6 } }, cutin = { [5] = C.Cutin.Arts, [6] = C.Cutin.Arts }, onUse = { [5] = { C.StackBuff{ id = 390503201, type = 0, value = 0, max = 4, icon = 185, group = -1 }, C.Say{ color = C.Color.red, key = "SKILL5_MESSAGE1", text = "白亜の殻：物理に亀裂が入る" } }, [6] = { C.StackBuff{ id = 390503202, type = 0, value = 0, max = 4, icon = 175, group = -1 }, C.Say{ color = C.Color.red, key = "SKILL6_MESSAGE1", text = "白亜の殻：魔法に亀裂が入る" } } }, anim = { [1] = "attack1", [2] = "attack2", [3] = "attack3", [4] = "attack4", [5] = "skill1", [6] = "skill2", [7] = "skill3", [8] = "skill3" }, animeff = { [1] = "1-attack1", [2] = "1-attack2", [3] = "1-attack3", [4] = "1-attack4", [5] = "1-skill1", [6] = "1-skill2", [7] = "1-skill3", [8] = "1-skill3" } })

-- 出典: HP70%：奥義7＆物理・魔法のひびを0／HP20%：奥義8＆ひびを0＆attack_delay=4.0＆addSP=40
boss:add(C.Phases{
  { at = 70, stop = true, actions = { C.StopStance{ key = "absorb" }, C.CureStatus{}, C.RemoveBuff{ id = 390503201 }, C.RemoveBuff{ id = 390503202 }, C.AttachBuff{ target = C.Targeting{ pick = "self" }, id = 390503211, type = 112, value = 1000, group = -1 }, C.AttachBuff{ target = C.Targeting{ pick = "self" }, id = 390503212, type = 113, value = 1000, group = -1 }, C.AttachBuff{ target = C.Targeting{ pick = "self" }, id = 390503213, type = 108, value = 1000, group = -1 }, C.AttachBuff{ target = C.Targeting{ pick = "self" }, id = 390503214, type = 109, value = 1000, group = -1 }, C.UseSkill{ index = 7, cutin = C.Cutin.TrueArts, keepGauge = true, invincible = 99 }, C.Say{ color = C.Color.red, key = "HP70_MESSAGE1", text = "白亜の殻が再生" }, C.Say{ color = C.Color.red, key = "HP70_MESSAGE2", text = "被ダメージアップ" } } },
  { at = 20, stop = true, actions = { C.StopStance{ key = "absorb" }, C.CureStatus{}, C.RemoveBuff{ id = 390503201 }, C.RemoveBuff{ id = 390503202 }, C.AttachBuff{ target = C.Targeting{ pick = "self" }, id = 390503211, type = 112, value = 1000, group = -1 }, C.AttachBuff{ target = C.Targeting{ pick = "self" }, id = 390503212, type = 113, value = 1000, group = -1 }, C.AttachBuff{ target = C.Targeting{ pick = "self" }, id = 390503213, type = 108, value = 1000, group = -1 }, C.AttachBuff{ target = C.Targeting{ pick = "self" }, id = 390503214, type = 109, value = 1000, group = -1 }, C.SetAttackDelay{ 4 }, C.SetSpineSPGain{ 40 }, C.UseSkill{ index = 8, cutin = C.Cutin.TrueArts, keepGauge = true, invincible = 99 }, C.Say{ color = C.Color.red, key = "HP20_MESSAGE1", text = "白亜の殻が再生" }, C.Say{ color = C.Color.red, key = "HP20_MESSAGE2", text = "絶点黙示録：ダメージ無効化無効" }, C.Say{ color = C.Color.red, key = "HP20_MESSAGE3", text = "被ダメージアップ" }, C.Say{ key = "HP20_MESSAGE4", text = "行動速度・奥義ゲージ増加量アップ" } } },
})

-- 出典: 吸収：奥義5・6を打ち終わると4秒間待機して吸収状態。毒・燃焼・気絶・麻痺で中止。4秒経つと敵全体の最大HPUP・奥義ゲージ自然上昇を反転、ダメージ無効化を解除し、反転・解除した数1つにつきクリティカル率5UP（永続・アイコンに数値・MAX20）
boss:add(C.Stance{ key = "absorb", after = { 5, 6 }, seconds = 4, buff = { id = 390503220, icon = 19 }, stopBy = { status = { 90, 97, 89, 91 } }, count = { kinds = { { 1, 2 }, { 10, 146, 237 }, { 98 } } }, onStart = { C.Say{ color = C.Color.red, key = "ABSORB_MESSAGE1", text = "吸収状態：一定時間の間、最大HPアップ・奥義ゲージ自然上昇を反転、ダメージ無効化を解除" }, C.Say{ color = C.Color.red, key = "ABSORB_MESSAGE5", text = "反転・解除された数が多いほど、クオ・ヴァディスのクリティカル率がアップ" }, C.Say{ key = "ABSORB_MESSAGE4", text = "吸収状態はクオ・ヴァディスが毒・燃焼・気絶・麻痺状態で停止" } }, onSuccess = { C.InvertBuffs{ types = { 1, 2, 10, 146, 237 }, time = 30, timedOnly = true }, C.DispelBuffs{ types = { 98 } }, C.StackBuff{ id = 390503230, type = 22, value = 5, max = 20, icon = 11 }, C.Say{ color = C.Color.red, key = "ABSORB_MESSAGE2", text = "クリティカル率アップ" } }, onStatus = { C.Say{ key = "ABSORB_MESSAGE3", text = "吸収状態の阻止に成功！" } } })

-- 出典: 全てのHPトリガーは発動から奥義を打ち終わるまで無敵・状態異常無効
boss:add(C.SkillFinishWatch{ onSkill = { 7, 8 }, onFinish = { C.Invincible{ 0 }, C.RemoveBuff{ id = 390503211 }, C.RemoveBuff{ id = 390503212 }, C.RemoveBuff{ id = 390503213 }, C.RemoveBuff{ id = 390503214 } } })

boss:publish()
