-- 自動生成: echoes/floors/floor49.yaml damage_race（レギュレーション） → codegen。出典コメントを消さない。穴(TODO)は補足YAMLで埋める。
local C = require('summoner.Choreo')
local boss = C.createEnemyClass{ label = "エコーズギミック49層_サブタンク", version = 1.3, id = 6049016 }

-- 出典: レギュレーション: ヒットストップ・時止め無効
boss:add(C.NoHitStop{})

-- 出典: レギュレーション: 自分からは行動しない
boss:add(C.NoAction{})

-- 出典: レギュレーション: 倒れない。HP が 1 になったら 100% まで回復する
boss:add(C.ReviveFull{ ratio = 1.0 })

-- 出典: レギュレーション: 開幕 INFO（黄）
boss:add(C.Start{ C.Say{ color = C.Color.yellow, key = "START_MESSAGE1", text = "クリティカル無効・防御力アップ・全体防御無視無効化" }, C.Say{ color = C.Color.yellow, key = "START_MESSAGE2", text = "ブレイク中被ダメージアップ" }, C.Say{ color = C.Color.yellow, key = "START_MESSAGE3", text = "威圧返し：威圧無効・威圧を持つユニットのダメージ・ブレイクを軽減" } })

-- 出典: 見た目: unit/501591013.lua の takeIdle（idle_3）・takeDamage（damage_3）＝ Lv3 の姿。セットアップは setUp3
boss:add(C.AnimVariant{ initial = "lv3", apply = { idle = "idle", damage = "damage" }, setupAtStart = true, variants = { lv3 = { names = { idle = "idle_3", damage = "damage_3" }, setup = "setUp3" } } })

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

boss:publish()
