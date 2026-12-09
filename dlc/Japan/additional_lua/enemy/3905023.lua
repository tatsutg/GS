--@additionalEnemy,3905024
-- 自動生成: 草案_聖女イリス_EX1～真EX極_1124_V1.md ゼルム【EX2】 → codegen。出典コメントを消さない。穴(TODO)は補足YAMLで埋める。
local C = require('summoner.Choreo')
local boss = C.createEnemyClass{ label = "ゼルム", version = 1.2, id = 3905023 }

-- 別ファイルのオービットの素材（makeAll が配信に載せる。実行はしない）
if false then boss:addOrbitSystemWithFile("50017ef") end

-- 出典: ヒットストップ・時止め無効（Lua）
boss:add(C.NoHitStop{})

-- 出典: 奥義ゲージ自然上昇オフ（addSP は SpineSPGain で加算）
boss:add(C.SPGain{ value = 0 })

-- 出典: addSP=20（Lua。spine の addSP イベントに合わせて加算）
boss:add(C.SpineSPGain{ value = 20 })

-- 出典: attack_delay=8（Lua）／開始INFO（紫1行・黄2行）
boss:add(C.Start{ C.SetAttackDelay{ 8 }, C.Say{ color = C.Color.magenta, key = "START_MESSAGE1", text = "ヒョヒョヒョ！ かかれー！" }, C.Say{ color = C.Color.yellow, key = "START_MESSAGE2", text = "反射・奥義ゲージ低下耐性" }, C.Say{ color = C.Color.yellow, key = "START_MESSAGE3", text = "スケルトンがいる間、被ダメージ軽減" } })

-- 出典: スケルトンが場にいる間（guard）／いない間（normal）
boss:add(C.Mode{ initial = "normal", states = { normal = {  }, guard = {  } } })

-- 出典: スケルトンが場にいる間、自身の被ダメージ×0.3（Lua）
boss:add(C.Minions{ enemies = { 3905024 }, onAlive = { C.SetMode{ "guard" } }, onEmpty = { C.SetMode{ "normal" } } })

-- 出典: スケルトンが場にいる間、自身の被ダメージ×0.3（Lua）
boss:add(C.Defense{
  { mult = 0.3, mode = "guard" },
})

-- 出典: スキル：スキル1 -> 繰り返し
boss:add(C.Attack{ sets = { { 1 } }, anim = { [1] = "attack1", [2] = "skill1", [3] = "skill1" }, animeff = { [2] = "skill1", [3] = "skill1" } })

-- 出典: 奥義：奥義2 -> 奥義3 -> 繰り返し／奥義を発動するたびに、スケルトンを1体召喚（場に2体まで）（Lua）
boss:add(C.Smash{ sets = { { 2 }, { 3 } }, onUse = { [2] = { C.SpawnEnemy{ enemy = 3905024, count = 1, max = 2 }, C.After{ seconds = 0.27, actions = { C.SpawnOrbit{ file = "50017ef", anim = "orbit1", at = { x = -215, y = 200 }, zOrder = 99999, skill = 2, damageRate = 0.25 } } } }, [3] = { C.SpawnEnemy{ enemy = 3905024, count = 1, max = 2 }, C.After{ seconds = 0.27, actions = { C.SpawnOrbit{ file = "50017ef", anim = "orbit1", at = { x = -215, y = 200 }, zOrder = 99999, skill = 3, damageRate = 0.25 } } } } }, anim = { [1] = "attack1", [2] = "skill1", [3] = "skill1" }, animeff = { [2] = "skill1", [3] = "skill1" } })

-- 出典: HP50%：真奥義カットインで奥義2を発動＆スケルトンを召喚（場のスケルトンが2体になるまで）。スキップ可
boss:add(C.Phases{
  { at = 50, actions = { C.UseSkill{ index = 2, cutin = C.Cutin.TrueArts }, C.SpawnEnemy{ enemy = 3905024, count = 2, max = 2 } } },
})

-- 出典: 戦闘不能時（紫）：バッ…バカなぁあああああああ！！
boss:add(C.Dead{ actions = { C.Say{ color = C.Color.magenta, key = "DEAD_MESSAGE1", text = "バッ…バカなぁあああああああ！！" } } })

-- [データ] 反射耐性100%・奥義ゲージ低下耐性100%（アビリティ 60006700／60022800。skill_relation_master relation_type=4 に未登録）、毒・病気・燃焼・暗闇耐性0%・氷結耐性30%・気絶耐性50%・その他の状態異常耐性200%、HP 1,600,000・break_capacity 100,000・damage_drop_sp 20 は本番マスタ側（enemy_master.csv id=3905023。⚠ いまは仮の値）。イルディザイアの燃焼（30%・10秒・500ダメージ／秒）・暗闇（30%・10秒・命中率30%ダウン）はデータの技効果。スケルトン（3905024）の技（通常攻撃・ボーンクラッシャー・スカルデストロイ）と並びはデータ（is_lua=0）（マスタ設定・Choreo外）

boss:publish()
