-- 自動生成: 草案_Fateコラボ中編_ダメージバトル_ゴロンドーラ_1224_V1.md 猛餓獣樹ゴロンドーラ【ダメージバトル】 → codegen。出典コメントを消さない。穴(TODO)は補足YAMLで埋める。
local C = require('summoner.Choreo')
local boss = C.createEnemyClass{ label = "猛餓獣樹ゴロンドーラ", version = 1.2, id = 2087996 }

-- 出典: 奥義ゲージ自然上昇オフ（addSP は AttackSPGain で加算）
boss:add(C.SPGain{ value = 0 })

-- 出典: addSP=10（Lua）
boss:add(C.AttackSPGain{ value = 10 })

-- 出典: attack_delay=12（Lua）／開始INFO（黄2行）
boss:add(C.Start{ C.SetAttackDelay{ 12.0 }, C.Say{ color = C.Color.yellow, key = "START_MESSAGE1", text = "超回復" }, C.Say{ color = C.Color.yellow, key = "START_MESSAGE2", text = "Fakeユニットのダメージアップ" } })

-- 出典: 超回復（ダメージで倒れることはない）
boss:add(C.SuperRegen{})

-- 出典: 60秒経過でクエストクリア
boss:add(C.SurviveClear{ seconds = 60, redtime = 10, png = "unit/animation/timeLimit.png", x = 620, y = -100, scale = 0.8 })

-- 出典: スキル：スキル1 -> スキル2 -> スキル3 -> 繰り返し
boss:add(C.Attack{ sets = { { 1 }, { 2 }, { 3 } }, anim = { [1] = "attack1", [2] = "attack2", [3] = "attack4", [4] = "skill2", [5] = "skill3" } })

-- 出典: 奥義：奥義4 -> 奥義5 -> 繰り返し
boss:add(C.Smash{ sets = { { 4 }, { 5 } }, anim = { [1] = "attack1", [2] = "attack2", [3] = "attack4", [4] = "skill2", [5] = "skill3" } })

-- 出典: Fakeユニット以外のダメージは TakeDamageValue補正×0.5
boss:add(C.Defense{
  { mult = 0.5, attackerBaseID = { 855, 856, 857, 858, 859, 860 }, negate = true },
})

-- [データ] 奥義ゲージ低下耐性100%（アビリティ 60006800）、状態異常耐性0%、HP・break_capacity・size 3 は本番マスタ側（csv/1231 で登録済み）（マスタ設定・Choreo外）

boss:publish()
