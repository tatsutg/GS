-- 自動生成: 草案_メイン39章NORMAL・HARD_クォ・ヴァディス_1127_V10.md クオ・ヴァディス【NORMAL】 → codegen。出典コメントを消さない。穴(TODO)は補足YAMLで埋める。
local C = require('summoner.Choreo')
local boss = C.createEnemyClass{ label = "クオ・ヴァディス", version = 2.8, id = 3905035 }

-- 出典: ヒットストップ・時止め無効（Lua）
boss:add(C.NoHitStop{})

-- 出典: 白亜の巨神の立ち位置（位置 (-20, -30)・zOrder 1・スケルトン位置 (0, 0)・味方を X 35 まで押し戻す）／足場は状態異常の色を付けない
boss:add(C.KindWhiteGiant{})

-- 出典: addSP=20（Lua）
boss:add(C.SpineSPGain{ value = 20 })

-- 出典: attack_delay=6.0（Lua）／奥義ゲージ40（Lua）／INFO 戦闘開始時（黄1行）
boss:add(C.Start{ C.SetAttackDelay{ 6 }, C.GainSP{ 40 }, C.Say{ key = "START_MESSAGE1", text = "反射・HP吸収・奥義ゲージ低下耐性" } })

-- 出典: スキル：1 →（1 or 2）→ 2 → 3 →（3 or 4）→ 4 → 繰り返し
boss:add(C.Attack{ sets = { { 1 }, { 1, 2 }, { 2 }, { 3 }, { 3, 4 }, { 4 } }, anim = { [1] = "attack1", [2] = "attack2", [3] = "attack3", [4] = "attack4", [5] = "skill1", [6] = "skill2", [7] = "skill3", [8] = "skill3" }, animeff = { [1] = "1-attack1", [2] = "1-attack2", [3] = "1-attack3", [4] = "1-attack4", [5] = "1-skill1", [6] = "1-skill2", [7] = "1-skill3", [8] = "1-skill3" } })

-- 出典: 奥義：奥義5 → 奥義6 → 繰り返し。奥義5・6 は奥義カットイン
boss:add(C.Smash{ sets = { { 5 }, { 6 } }, cutin = { [5] = C.Cutin.Arts, [6] = C.Cutin.Arts }, anim = { [1] = "attack1", [2] = "attack2", [3] = "attack3", [4] = "attack4", [5] = "skill1", [6] = "skill2", [7] = "skill3", [8] = "skill3" }, animeff = { [1] = "1-attack1", [2] = "1-attack2", [3] = "1-attack3", [4] = "1-attack4", [5] = "1-skill1", [6] = "1-skill2", [7] = "1-skill3", [8] = "1-skill3" } })

boss:publish()
