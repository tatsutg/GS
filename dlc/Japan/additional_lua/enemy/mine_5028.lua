-- 自動生成: 【草案】鉱山／マヴロギアス.md → codegen。出典コメントを消さない。穴(TODO)は補足YAMLで埋める。
local C = require('summoner.Choreo')
local boss = C.createEnemyClass{ label = "鉱山マヴロギアス", version = 2.5, id = "mine_5028" }

-- 出典: 戦闘開始時: ヒットストップ・時止め無効（Lua）
boss:add(C.NoHitStop{})

-- 出典: 戦闘開始時: addSP=25（Lua）。HP30% で 35
boss:add(C.SpineSPGain{ value = 25 })

-- 出典: スキル1 火球: attack1 の spine fire イベントで火球オービットを発射
boss:add(C.KindDragon{ fire = {  } })

-- 出典: 戦闘開始時: attack_delay=8（Lua）＋開始INFO（黄）
boss:add(C.Start{ C.SetAttackDelay{ 8 }, C.Say{ color = C.Color.yellow, key = "START_MESSAGE1", text = "反射・HP吸収・奥義ゲージ低下・気絶耐性" }, C.Say{ color = C.Color.yellow, key = "START_MESSAGE2", text = "全体クリティカル・防御無視無効" }, C.Say{ color = C.Color.yellow, key = "START_MESSAGE3", text = "一定時間経過するたびに与ダメージアップ" }, C.Say{ color = C.Color.yellow, key = "START_MESSAGE4", text = "クリティカルダメージで一定時間遅延" }, C.Say{ color = C.Color.yellow, key = "START_MESSAGE5", text = "水属性ユニットからの被ダメージ大幅軽減" } })

-- 出典: 一定時間（10秒間）で永続でボスのダメージ20%アップ（最大99・回数表示）。ブレイク中・HPフラグ中（無敵中）は停止
boss:add(C.ExtraTimer{ key = "power", maxTime = 10, loopLimit = 99, icon = { 26, 0 }, onRound = { C.StackBuff{ id = 502800001, type = 17, value = 20, max = 99, icon = 26, group = -1 } }, speedRules = { { when = { breaking = true }, speed = 0 }, { when = { invincible = true }, speed = 0 } } })

-- 出典: クリティカルダメージを与えると5秒間遅延する（タイマーの進みが1/2）。重複無しで上書き
boss:add(C.OnTakeCritical{ actions = { C.SetExtraTimerSpeed{ key = "power", speed = 0.5, duration = 5 } } })

-- 出典: スキル：スキル1 -> スキル2 -> スキル3 -> スキル4 -> 繰り返し
boss:add(C.Attack{ sets = { { 1 }, { 2 }, { 3 }, { 4 } }, anim = { [1] = "attack1", [2] = "attack2", [3] = "attack3", [4] = "attack4", [5] = "attack5", [6] = "skill1", [7] = "skill2fixed", [8] = "skill2fixed" }, animeff = { [7] = "1-skill2", [8] = "1-skill2" } })

-- 出典: 奥義：奥義6 -> 奥義7 -> 繰り返し
boss:add(C.Smash{ sets = { { 6 }, { 7 } }, anim = { [1] = "attack1", [2] = "attack2", [3] = "attack3", [4] = "attack4", [5] = "attack5", [6] = "skill1", [7] = "skill2fixed", [8] = "skill2fixed" }, animeff = { [7] = "1-skill2", [8] = "1-skill2" } })

-- 出典: HPトリガーは発動から打ち終わるまでブレイク不可（無敵中ロック）
boss:add(C.Break{ lockWhileInvincible = true })

-- 出典: HP50%以下: 被ダメージ補正の状態
boss:add(C.Mode{ initial = "normal", states = { normal = {  }, low = {  } } })

-- 出典: HP70%：重力吸い込み／HP50%：被ダメージ補正／HP30%：奥義8＆attack_delay=5＆addSP=35（いずれも状態異常回復（出血除く）・発動から打ち終わるまで無敵・ブレイク不可・スキップ不可・直前の奥義ゲージを引き継ぐ）
boss:add(C.Phases{
  { at = 70, stop = true, deferWhileBreak = true, deferWhileSkill = true, actions = { C.CureStatus{ types = { 89, 90, 91, 92, 93, 94, 95, 96, 97, 201, 202, 203, 204, 205, 206, 207, 208 } }, C.UseSkill{ index = 5, invincible = 30, keepGauge = true } } },
  { at = 50, stop = true, deferWhileSkill = true, actions = { C.CureStatus{ types = { 89, 90, 91, 92, 93, 94, 95, 96, 97, 201, 202, 203, 204, 205, 206, 207, 208 } }, C.SetMode{ "low" }, C.Say{ color = C.Color.yellow, key = "HP50_MESSAGE1", text = "被ダメージ軽減" }, C.Say{ color = C.Color.yellow, key = "HP50_MESSAGE2", text = "出血・毒・暗闇・病気・燃焼の数に応じて被ダメージアップ（最大5つ）" } } },
  { at = 30, stop = true, deferWhileBreak = true, deferWhileSkill = true, actions = { C.CureStatus{ types = { 89, 90, 91, 92, 93, 94, 95, 96, 97, 201, 202, 203, 204, 205, 206, 207, 208 } }, C.SetAttackDelay{ 5 }, C.SetSpineSPGain{ 35 }, C.Say{ color = C.Color.yellow, key = "HP30_MESSAGE1", text = "奥義ゲージ上昇量・行動速度アップ" }, C.UseSkill{ index = 8, cutin = C.Cutin.TrueArts, invincible = 30, keepGauge = true } } },
})

-- 出典: HP70%（スキル5）・HP30%（奥義8）を撃ち終わったら無敵を閉じる
boss:add(C.SkillFinishWatch{ onSkill = { 5, 8 }, onFinish = { C.Invincible{ seconds = 0 } } })

-- 出典: HP50%以下: 全てのダメージ×[1/(階層×20)]、状態異常の数×[階層×4×状態異常数]（出血はLvぶん・最大5個・0個は1）／開幕から水属性ユニットのダメージを1
boss:add(C.Defense{
  { mode = "low", mult = { base = 0, perFloor = 20, inverse = true } },
  { mode = "low", countStatus = { 90, 93, 94, 97, 201, 204, 205, 208 }, countBleed = true, maxCount = 5, byCount = { [0] = 1, [1] = { perFloor = 4 }, [2] = { perFloor = 8 }, [3] = { perFloor = 12 }, [4] = { perFloor = 16 }, [5] = { perFloor = 20 } } },
  { set = 1, attackerMainElement = 2 },
})

-- 出典: 重力吸い込みの対象＝HP70%到達時点で累計ダメージが最大のユニット
boss:add(C.HateTarget{})

-- 出典: 重力吸い込み: 累計ダメージ最大を気絶状態にして拘束（9999秒）。継続ダメージ秒間[階層×5]＆奥義ゲージ強制0。ボスの気絶・ブレイク・ユニットの死亡で解除。拘束中はボスの気絶耐性（回避＋耐性）200%ダウン
boss:add(C.MavrosGravity{ duration = 9999, target = C.Targeting{ pick = "hate" }, keepInvincible = true, resetCT = false, releaseDebuffs = {  }, dot = { base = 0, perFloor = 5 }, zeroSP = true, wipeWhenAlone = true, releaseOn = { "stun", "break" }, bossDebuffs = { { id = 502800011, type = 101, value = -200 }, { id = 502800012, type = 52, value = -200 } }, messageColor = "red", captureMessages = { { text = "を拘束中：気絶耐性ダウン", color = C.Color.white, name = true }, { text = "気絶状態・ブレイクで拘束解除", color = C.Color.white } }, releaseMessages = { { text = "拘束解除成功！！", color = C.Color.white } } })

-- [データ] 反射・奥義ゲージ低下・HP吸収耐性100%、毒・病気・暗闇・燃焼耐性0%、その他の状態異常200%、攻撃力50%アップ、命中率50%アップ、与ダメージ[階層×1]%アップ、全体クリティカル・防御無視無効、気絶回避[math.atan(a*0.01)*2/math.pi*60]%、ステータス式・break_capacity・damage_drop_sp 15 は本番マスタ側（mine_enemy_master id=5028）。スキルの付随効果（燃焼・暗闇・気絶・被ダメージアップ）もデータ側（マスタ設定・Choreo外）

boss:publish()
