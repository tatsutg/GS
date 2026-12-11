-- 自動生成: quest_md/1001901_ダメージレース検証1.md → codegen。出典コメントを消さない。穴(TODO)は補足YAMLで埋める。
local C = require('summoner.Choreo')
local boss = C.createEnemyClass{ label = "ダメージレース検証1 ヴァルザンデス", version = 1.2, id = 1001901 }

-- 出典: テンプレ定型: 受動的SP獲得を停止（addSPはAttackSPGainで加算）
boss:add(C.SPGain{ value = 0 })

-- 出典: テンプレ定型: スキル攻撃ごとにaddSP=20（奥義直後スキップ）
boss:add(C.AttackSPGain{ value = 20 })

-- 出典: 開幕INFO（黄）
boss:add(C.Start{ C.Say{ text = "ダメージレース：制限時間内にダメージを与えよう" } })

-- 出典: HP0%: 死なずに HP 1 で残り続ける（ダメージレースを時間切れまで続ける。2026-11-14 佐々木）
boss:add(C.Reraise{ times = 999999, hp = 1 })

-- 出典: 行動パターン: 1 → 2 → 3 → 4 → 繰り返し
boss:add(C.Attack{ sets = { { 1 }, { 2 }, { 3 }, { 4 } }, anim = { [1] = "attack1", [2] = "attack2", [3] = "attack3", [4] = "attack4", [5] = "skill1" } })

-- 出典: 奥義: ゲージが溜まったら 5
boss:add(C.Smash{ sets = { { 5 } }, anim = { [1] = "attack1", [2] = "attack2", [3] = "attack3", [4] = "attack4", [5] = "skill1" } })

boss:publish()
