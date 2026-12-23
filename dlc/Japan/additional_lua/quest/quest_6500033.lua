-- 自動生成: echoes/floors/floor33.yaml → codegen。出典コメントを消さない。穴(TODO)は補足YAMLで埋める。
local C = require('summoner.Choreo')
local quest = C.createQuestClass{ label = "エコーズギミック33層", id = 6500033 }

-- 出典: 設計 シート1 35 行目 (2026-12-15-sheet1-r27.csv)
quest:add(C.DamageRace{ waves = { [1] = { mode = "overkill", seconds = 90, goal = 200000000, formula = "67000000 * (1 + 0.5 * (n - 1)), 0, 100", defeatOnClear = true } } })

quest:publish()
