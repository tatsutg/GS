-- 自動生成: echoes/floors/floor41.yaml damage_race（レギュレーション） → codegen。出典コメントを消さない。穴(TODO)は補足YAMLで埋める。
local C = require('summoner.Choreo')
local boss = C.createEnemyClass{ label = "エコーズギミック41層_サブタンク", version = 1.3, id = 6041016 }

-- 出典: レギュレーション: ヒットストップ・時止め無効
boss:add(C.NoHitStop{})

-- 出典: レギュレーション: 自分からは行動しない
boss:add(C.NoAction{})

-- 出典: レギュレーション: 倒れない。HP が 1 になったら 100% まで回復する
boss:add(C.ReviveFull{ ratio = 1.0 })

-- 出典: レギュレーション: 開幕 INFO（黄）
boss:add(C.Start{ C.Say{ color = C.Color.yellow, key = "START_MESSAGE1", text = "魔法被ダメージアップ" }, C.Say{ color = C.Color.yellow, key = "START_MESSAGE2", text = "ブレイク中被ダメージアップ" }, C.Say{ color = C.Color.yellow, key = "START_MESSAGE3", text = "威圧返し：威圧無効・威圧を持つユニットのダメージ・ブレイクを軽減" }, C.Say{ color = C.Color.yellow, key = "START_MESSAGE4", text = "物理攻撃のブレイク耐性アップ" } })

-- 出典: ダメージレースの特性: 魔法（魔法以外の被ダメージ ×0.1・仮）
boss:add(C.Defense{
  { mult = 0.1, attackerAttribute = "magic", negate = true },
})

-- 出典: ダメージレースのブレイカー: ほぼ必須（ブレイクしていない間の被ダメージ ×0.01・仮）
boss:add(C.Defense{
  { mult = 0.01, breaking = false },
})

-- 出典: レギュレーション: ブレイクのたびに割れにくく（被ブレイク倍率 0:1.0, 1:0.8, 2:0.6, 3:0.4, 4:0.3・5 回目から 0.2・仮）
boss:add(C.Break{ breakByCount = { [0] = 1.0, [1] = 0.8, [2] = 0.6, [3] = 0.4, [4] = 0.3 }, breakOver = 0.2, onBreak = { C.Say{ color = C.Color.yellow, key = "BREAK_MESSAGE1", text = "ブレイク耐性アップ" } } })

-- 出典: 威圧返し: 威圧を無効（味方の startWave より前に目印 1040499 を付ける・保険でブレイク値を戻す。20・43・47 層と同じ。kojima 2026-12-21）
boss:add(C.DauntBlock{})

-- 出典: 威圧返し: 威圧を持つユニット（エスト 114・デューク 252・幻聖プラチナ 404）からの被ダメージ・被ブレイク ×0.01（20・43・47 層と同じ。kojima 2026-12-21）
boss:add(C.Defense{
  { mult = 0.01, attackerBaseID = { 114, 252, 404 } },
  { mult = 0.01, attackerBaseID = { 114, 252, 404 }, kind = "break" },
})

-- 出典: 物理攻撃のブレイク耐性: 物理攻撃からの被ブレイク ×0.01（40 層以降の葬魂神オルデウスのサンドバッグ。kojima 2026-12-21）
boss:add(C.Defense{
  { mult = 0.01, attackerAttribute = "physical", kind = "break" },
})

boss:publish()
