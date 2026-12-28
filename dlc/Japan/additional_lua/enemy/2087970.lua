-- 自動生成: 草案_Fateコラボ中編_ランサー・アーチャー_EX1～真EX極_1224_V4.md ランサー（Fake）【EX2】 → codegen。出典コメントを消さない。穴(TODO)は補足YAMLで埋める。
local C = require('summoner.Choreo')
local boss = C.createEnemyClass{ label = "ランサー（Fake）", version = 1.2, id = 2087970 }

-- 出典: ヒットストップ・時止め無効（Lua）
boss:add(C.NoHitStop{})

-- 出典: 奥義ゲージ自然上昇オフ（addSP は AttackSPGain で加算）
boss:add(C.SPGain{ value = 0 })

-- 出典: addSP=20（Lua）
boss:add(C.AttackSPGain{ value = 20 })

-- 出典: attack_delay=8（Lua）／開始INFO（緑1行・黄1行）
boss:add(C.Start{ C.SetAttackDelay{ 8 }, C.Say{ color = C.Color.green, key = "START_MESSAGE1", text = "マスターの安全が最優先だ。" }, C.Say{ color = C.Color.yellow, key = "START_MESSAGE2", text = "反射・奥義ゲージ低下耐性" } })

-- 出典: スキル：スキル1 -> スキル2 -> 繰り返し
boss:add(C.Attack{ sets = { { 1 }, { 2 } }, anim = { [1] = "attack1", [2] = "skill1", [3] = "skill2", [4] = "skill3", [5] = "skill5" } })

-- 出典: 奥義：奥義3 -> 奥義4 -> 繰り返し
boss:add(C.Smash{ sets = { { 3 }, { 4 } }, anim = { [1] = "attack1", [2] = "skill1", [3] = "skill2", [4] = "skill3", [5] = "skill5" } })

-- 出典: HP50%：カットインなしで奥義5発動
boss:add(C.Phases{
  { at = 50, actions = { C.UseSkill{ index = 5, keepGauge = true }, C.Say{ color = C.Color.green, key = "HP50_MESSAGE1", text = "呼び起こすは星の息吹。人と共に歩もう、僕は。故に――" } } },
})

-- 出典: 戦闘不能時（緑）：君は強いね。
boss:add(C.Dead{ actions = { C.Say{ color = C.Color.green, key = "DEAD_MESSAGE1", text = "君は強いね。" } } })

-- [データ] 反射耐性100%・奥義ゲージ低下耐性100%（アビリティ 60006700／60022800）、状態異常耐性、HP・防御力・break_capacity、技の追加効果は本番マスタ側（csv/1231 で登録済み）（マスタ設定・Choreo外）

boss:publish()
