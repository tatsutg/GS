-- 自動生成: echoes/floors/floor31.yaml → codegen。出典コメントを消さない。穴(TODO)は補足YAMLで埋める。
local C = require('summoner.Choreo')
local quest = C.createQuestClass{ label = "エコーズギミック31層", id = 6000031 }

-- 出典: 設計 シート1 33 行目 (2026-12-15-sheet1-r26.csv)
quest:add(C.DamageRace{ waves = { [1] = { mode = "overkill", seconds = 90, goal = 125000000, formula = "42000000 * (1 + 0.5 * (n - 1)), 0, 100", defeatOnClear = true } } })

quest:publish()
