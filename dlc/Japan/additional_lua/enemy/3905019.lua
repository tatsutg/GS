-- 自動生成: ユーザー依頼 2026-11-27 ベルギラス・絶（390505）の行動ルーティンのみ → codegen。出典コメントを消さない。穴(TODO)は補足YAMLで埋める。
local C = require('summoner.Choreo')
local boss = C.createEnemyClass{ label = "ベルギラス・絶", version = 2.8, id = 3905019 }

-- 出典: ヒットストップ・時止め無効（Lua）
boss:add(C.NoHitStop{})

-- 出典: 開幕に setSkin("normal")／addSP=30（Lua。34章NORMAL 3405032 と同じ）
boss:add(C.KindBelgirus{ spineSP = 30 })

-- 出典: スキル：1 → 2 → 3 → 4 → 繰り返し
boss:add(C.Attack{ sets = { { 1 }, { 2 }, { 3 }, { 4 } }, anim = { [1] = "attack1", [2] = "attack2", [3] = "attack3", [4] = "attack4", [5] = "skill1", [6] = "skill2" } })

-- 出典: 奥義：5 → 6 → 繰り返し
boss:add(C.Smash{ sets = { { 5 }, { 6 } }, anim = { [1] = "attack1", [2] = "attack2", [3] = "attack3", [4] = "attack4", [5] = "skill1", [6] = "skill2" } })

boss:publish()
