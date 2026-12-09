--@additionalEnemy,3905021
-- 自動生成: 草案_聖女イリス_EX1～真EX極_1124_V1.md ゼルム【EX1】 → codegen。出典コメントを消さない。穴(TODO)は補足YAMLで埋める。
local C = require('summoner.Choreo')
local boss = C.createEnemyClass{ label = "ゼルム", version = 1.2, id = 3905020 }

-- 別ファイルのオービットの素材（makeAll が配信に載せる。実行はしない）
if false then boss:addOrbitSystemWithFile("50017ef") end

-- 出典: ヒットストップ・時止め無効（Lua）
boss:add(C.NoHitStop{})

-- 出典: 奥義ゲージ自然上昇オフ（addSP は SpineSPGain で加算）
boss:add(C.SPGain{ value = 0 })

-- 出典: addSP=15（Lua。spine の addSP イベントに合わせて加算）
boss:add(C.SpineSPGain{ value = 15 })

-- 出典: attack_delay=8（Lua）／開始INFO（紫1行・黄2行）
boss:add(C.Start{ C.SetAttackDelay{ 8 }, C.Say{ color = C.Color.magenta, key = "START_MESSAGE1", text = "ヒョヒョヒョ！ かかれー！" }, C.Say{ color = C.Color.yellow, key = "START_MESSAGE2", text = "反射・奥義ゲージ低下耐性" }, C.Say{ color = C.Color.yellow, key = "START_MESSAGE3", text = "スケルトンがいる間、被ダメージ軽減" } })

-- 出典: スケルトンが場にいる間（guard）／いない間（normal）
boss:add(C.Mode{ initial = "normal", states = { normal = {  }, guard = {  } } })

-- 出典: スケルトンが場にいる間、自身の被ダメージ×0.5（Lua）
boss:add(C.Minions{ enemies = { 3905021 }, onAlive = { C.SetMode{ "guard" } }, onEmpty = { C.SetMode{ "normal" } } })

-- 出典: スケルトンが場にいる間、自身の被ダメージ×0.5（Lua）
boss:add(C.Defense{
  { mult = 0.5, mode = "guard" },
})

-- 出典: スキル：スキル1 -> 繰り返し
boss:add(C.Attack{ sets = { { 1 } }, anim = { [1] = "attack1", [2] = "skill1" }, animeff = { [2] = "skill1" } })

-- 出典: 奥義：奥義2 -> 繰り返し
boss:add(C.Smash{ sets = { { 2 } }, onUse = { [2] = { C.After{ seconds = 0.27, actions = { C.SpawnOrbit{ file = "50017ef", anim = "orbit1", at = { x = -215, y = 200 }, zOrder = 99999, skill = 2, damageRate = 0.25 } } } } }, anim = { [1] = "attack1", [2] = "skill1" }, animeff = { [2] = "skill1" } })

-- 出典: HP50%：奥義カットインで奥義2を発動＆スケルトンを召喚（場のスケルトンが2体になるまで）。スキップ可
boss:add(C.Phases{
  { at = 50, actions = { C.UseSkill{ index = 2, cutin = C.Cutin.Arts }, C.SpawnEnemy{ enemy = 3905021, count = 2, max = 2 } } },
})

-- 出典: 戦闘不能時（紫）：バッ…バカなぁあああああああ！！
boss:add(C.Dead{ actions = { C.Say{ color = C.Color.magenta, key = "DEAD_MESSAGE1", text = "バッ…バカなぁあああああああ！！" } } })

-- [データ] 反射耐性100%・奥義ゲージ低下耐性100%（アビリティ 60006700／60022800。skill_relation_master relation_type=4 に未登録）、毒・病気・燃焼・暗闇耐性0%・氷結耐性30%・気絶耐性50%・その他の状態異常耐性200%、HP 800,000・break_capacity 60,000・damage_drop_sp 20 は本番マスタ側（enemy_master.csv id=3905020。⚠ いまは仮の値）。イルディザイアの燃焼（20%・10秒・300ダメージ／秒）はデータの技効果。スケルトン（3905021）の技（通常攻撃・ボーンクラッシャー）と並びはデータ（is_lua=0）（マスタ設定・Choreo外）

boss:publish()
