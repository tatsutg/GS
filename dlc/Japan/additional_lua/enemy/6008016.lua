-- 自動生成: echoes/floors/floor08.yaml damage_race（レギュレーション） → codegen。出典コメントを消さない。穴(TODO)は補足YAMLで埋める。
local C = require('summoner.Choreo')
local boss = C.createEnemyClass{ label = "エコーズギミック08層_サブタンク", version = 2.3, id = 6008016 }

-- 出典: レギュレーション: ヒットストップ・時止め無効
boss:add(C.NoHitStop{})

-- 出典: レギュレーション: 自分からは行動しない
boss:add(C.NoAction{})

-- 出典: レギュレーション: 倒れない。HP が 1 になったら 100% まで回復する
boss:add(C.ReviveFull{ ratio = 1.0 })

-- 出典: レギュレーション: 開幕 INFO（黄）
boss:add(C.Start{ C.Say{ color = C.Color.yellow, key = "START_MESSAGE1", text = "クリティカル被ダメージアップ" }, C.Say{ color = C.Color.yellow, key = "START_MESSAGE2", text = "ブレイク中被ダメージアップ" } })

-- 出典: 見た目: unit/500161013.lua の start（setSkin "Nomal"）・盾モードの待機 idle（＋エフェクト idle1・setUp1）。弾 4 系統は使わない（行動しない）
boss:add(C.KindSeeker{ funnel = false, ball = false, missile = false, laser = false })

-- 出典: ダメージレースの特性: クリティカル（クリティカルでない被ダメージ ×0.2・仮）
boss:add(C.Defense{
  { mult = 0.2, critical = false },
})

-- 出典: ダメージレースのブレイカー: いると良い（ブレイクしていない間の被ダメージ ×0.5・仮）
boss:add(C.Defense{
  { mult = 0.5, breaking = false },
})

-- 出典: レギュレーション: ブレイクのたびに割れにくく（被ブレイク倍率 0:1.0, 1:0.8, 2:0.6, 3:0.4, 4:0.3・5 回目から 0.2・仮）
boss:add(C.Break{ breakByCount = { [0] = 1.0, [1] = 0.8, [2] = 0.6, [3] = 0.4, [4] = 0.3 }, breakOver = 0.2, onBreak = { C.Say{ color = C.Color.yellow, key = "BREAK_MESSAGE1", text = "ブレイク耐性アップ" } } })

boss:publish()
