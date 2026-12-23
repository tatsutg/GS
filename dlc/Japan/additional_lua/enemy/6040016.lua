-- 自動生成: echoes/floors/floor40.yaml damage_race（レギュレーション） → codegen。出典コメントを消さない。穴(TODO)は補足YAMLで埋める。
local C = require('summoner.Choreo')
local boss = C.createEnemyClass{ label = "エコーズギミック40層_サブタンク", version = 1.3, id = 6040016 }

-- 出典: レギュレーション: ヒットストップ・時止め無効
boss:add(C.NoHitStop{})

-- 出典: レギュレーション: 自分からは行動しない
boss:add(C.NoAction{})

-- 出典: レギュレーション: 倒れない。HP が 1 になったら 100% まで回復する
boss:add(C.ReviveFull{ ratio = 1.0 })

-- 出典: レギュレーション: 開幕 INFO（黄）
boss:add(C.Start{ C.Say{ color = C.Color.yellow, key = "START_MESSAGE1", text = "物理被ダメージアップ" }, C.Say{ color = C.Color.yellow, key = "START_MESSAGE2", text = "ブレイク中被ダメージアップ" }, C.Say{ color = C.Color.yellow, key = "START_MESSAGE3", text = "威圧返し：威圧無効・威圧を持つユニットのダメージ・ブレイクを軽減" }, C.Say{ color = C.Color.yellow, key = "START_MESSAGE4", text = "防御力アップ・全体防御無視無効化" } })

-- 出典: 見た目: unit/500771013.lua の takeIdle / takeBack（怒りでないとき zcloneNidle・zcloneNback）。被ダメージは原典どおり無印 damage（zcloneNdamage は無い）
boss:add(C.AnimVariant{ initial = "normal", variants = { normal = { names = { idle = "zcloneNidle", back = "zcloneNback" } } } })

-- 出典: ダメージレースの特性: 物理（物理以外の被ダメージ ×0.1・仮）
boss:add(C.Defense{
  { mult = 0.1, attackerAttribute = "physical", negate = true },
})

-- 出典: ダメージレースのブレイカー: いないときつい（ブレイクしていない間の被ダメージ ×0.01・仮）
boss:add(C.Defense{
  { mult = 0.01, breaking = false },
})

-- 出典: レギュレーション: ブレイクのたびに割れにくく（被ブレイク倍率 0:1.0, 1:0.8, 2:0.6, 3:0.4, 4:0.3・5 回目から 0.2・仮）
boss:add(C.Break{ breakByCount = { [0] = 1.0, [1] = 0.8, [2] = 0.6, [3] = 0.4, [4] = 0.3 }, breakOver = 0.2, onBreak = { C.Say{ color = C.Color.yellow, key = "BREAK_MESSAGE1", text = "ブレイク耐性アップ" } } })

-- 出典: 威圧返し: 威圧を無効（味方の startWave より前に目印 1040499 を付ける・保険でブレイク値を戻す。20・42 層と同じ。野宮 2026-12-18）
boss:add(C.DauntBlock{})

-- 出典: 威圧返し: 威圧を持つユニット（エスト 114・デューク 252・幻聖プラチナ 404）からの被ダメージ・被ブレイク ×0.01（20・42 層と同じ。野宮 2026-12-18）
boss:add(C.Defense{
  { mult = 0.01, attackerBaseID = { 114, 252, 404 } },
  { mult = 0.01, attackerBaseID = { 114, 252, 404 }, kind = "break" },
})

boss:publish()
