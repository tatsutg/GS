-- 自動生成: 草案_Fateコラボ中編_ランサー・アーチャー_EX1～真EX極_1224_V4.md ランサー（Fake）【EX1】 → codegen。出典コメントを消さない。穴(TODO)は補足YAMLで埋める。
local C = require('summoner.Choreo')
local boss = C.createEnemyClass{ label = "ランサー（Fake）", version = 1.2, id = 2087960 }

-- 出典: ヒットストップ・時止め無効（Lua）
boss:add(C.NoHitStop{})

-- 出典: 奥義ゲージ自然上昇オフ（addSP は AttackSPGain で加算）
boss:add(C.SPGain{ value = 0 })

-- 出典: addSP=15（Lua）
boss:add(C.AttackSPGain{ value = 15 })

-- 出典: attack_delay=8（Lua）／開始INFO（緑1行・黄1行）
boss:add(C.Start{ C.SetAttackDelay{ 8 }, C.Say{ color = C.Color.green, key = "START_MESSAGE1", text = "マスターの安全が最優先だ。" }, C.Say{ color = C.Color.yellow, key = "START_MESSAGE2", text = "反射・奥義ゲージ低下耐性" } })

-- 出典: スキル：スキル1 -> スキル2 -> 繰り返し
boss:add(C.Attack{ sets = { { 1 }, { 2 } }, anim = { [1] = "attack1", [2] = "skill1", [3] = "skill2", [4] = "skill3" } })

-- 出典: 奥義：奥義3 -> 繰り返し
boss:add(C.Smash{ sets = { { 3 } }, anim = { [1] = "attack1", [2] = "skill1", [3] = "skill2", [4] = "skill3" } })

-- 出典: HP50%：カットインなしで奥義4発動
boss:add(C.Phases{
  { at = 50, actions = { C.UseSkill{ index = 4, keepGauge = true }, C.Say{ color = C.Color.green, key = "HP50_MESSAGE1", text = "僕は兵器だ。その事実を証明しよう。" } } },
})

-- 出典: 戦闘不能時（緑）：君は強いね。
boss:add(C.Dead{ actions = { C.Say{ color = C.Color.green, key = "DEAD_MESSAGE1", text = "君は強いね。" } } })

-- [データ] 反射耐性100%・奥義ゲージ低下耐性100%（アビリティ 60006700／60022800）、状態異常耐性、HP・防御力・break_capacity、技の追加効果は本番マスタ側（csv/1231 で登録済み）（マスタ設定・Choreo外）

boss:publish()
