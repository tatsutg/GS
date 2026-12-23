-- 自動生成: 草案_Fateコラボ前編_アサシン・セイバー_EX1～真EX極_1217_V15.md アサシン（Fake）【EX1】 → codegen。出典コメントを消さない。穴(TODO)は補足YAMLで埋める。
local C = require('summoner.Choreo')
local boss = C.createEnemyClass{ label = "アサシン（Fake）", version = 1.2, id = 2087660 }

-- 出典: ヒットストップ・時止め無効（Lua）
boss:add(C.NoHitStop{})

-- 出典: 奥義ゲージ自然上昇オフ（addSP は AttackSPGain で加算）
boss:add(C.SPGain{ value = 0 })

-- 出典: addSP=15（Lua）
boss:add(C.AttackSPGain{ value = 15 })

-- 出典: attack_delay=8（Lua）／開始INFO（紫1行・黄1行）
boss:add(C.Start{ C.SetAttackDelay{ 8 }, C.Say{ color = C.Color.magenta, key = "START_MESSAGE1", text = "私にマスターなどいない。" }, C.Say{ color = C.Color.yellow, key = "START_MESSAGE2", text = "反射・奥義ゲージ低下耐性" } })

-- 出典: スキル：スキル1 -> スキル2 -> 繰り返し
boss:add(C.Attack{ sets = { { 1 }, { 2 } }, anim = { [1] = "attack1", [2] = "skill1", [3] = "skill2", [4] = "skill3" } })

-- 出典: 奥義：奥義3 -> 繰り返し
boss:add(C.Smash{ sets = { { 3 } }, anim = { [1] = "attack1", [2] = "skill1", [3] = "skill2", [4] = "skill3" } })

-- 出典: HP50%：カットインなしで奥義4発動（スキップ可）
boss:add(C.Phases{
  { at = 50, actions = { C.UseSkill{ index = 4, keepGauge = true }, C.Say{ color = C.Color.magenta, key = "HP50_MESSAGE1", text = "夜影を巡れ。" } } },
})

-- 出典: 戦闘不能時（紫）：やはり、未熟だ…
boss:add(C.Dead{ actions = { C.Say{ color = C.Color.magenta, key = "DEAD_MESSAGE1", text = "やはり、未熟だ…" } } })

-- [データ] 反射耐性100%・奥義ゲージ低下耐性100%（アビリティ 60006700／60022800）、燃焼・病気・毒・暗闇耐性0%・氷結耐性30%・気絶耐性50%・その他200%、HP 500,000・防御力 500・break_capacity 60,000・damage_drop_sp 20 は本番マスタ側（enemy_master.csv id=2087660）。強襲の黒影の自身の奥義ゲージ10アップ、夢想髄液の燃焼（50%・15秒・effect_value 500）と病気（50%・15秒・30）、狂想閃影の敵の魔法耐性20%ダウン（30秒）はデータの技効果（マスタ設定・Choreo外）

boss:publish()
