-- 自動生成: spec/サマナーエコーズ10層ギミック.md（佐々木 2026-12-03） → codegen。出典コメントを消さない。穴(TODO)は補足YAMLで埋める。
local C = require('summoner.Choreo')
local boss = C.createEnemyClass{ label = "サマナーエコーズ10層_紫冥蟲", version = 2.8, id = 6010092 }

-- 出典: ヒットストップ無効（原典の setReduceHitStop に近い）
boss:add(C.NoHitStop{})

-- 出典: 原典の start: オーラ（fire）を重ねる
boss:add(C.Start{ C.PlayAnimation{ track = 1, name = "fire", loop = true } })

-- 出典: 闇属性（攻撃した側の主・副）のダメージ以外は 1
boss:add(C.Defense{
  { set = 1, attackerElement = 5, negate = true },
})

-- 出典: 通常攻撃ごとに奥義ゲージ +25（AI）
boss:add(C.AttackSPGain{ value = 25 })

-- 出典: 小技: 触手突きのくり返し
boss:add(C.Attack{ sets = { { 1 } }, anim = { [1] = "attack1", [2] = "skill1" } })

-- 出典: 奥義: 封塵のくり返し（状態異常なし）
boss:add(C.Smash{ sets = { { 2 } }, anim = { [1] = "attack1", [2] = "skill1" } })

boss:publish()
