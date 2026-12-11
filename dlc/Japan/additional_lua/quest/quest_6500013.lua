-- 自動生成: echoes/floors/floor13.yaml → codegen。出典コメントを消さない。穴(TODO)は補足YAMLで埋める。
local C = require('summoner.Choreo')
local quest = C.createQuestClass{ label = "エコーズギミック13層", id = 6500013 }

-- 出典: 設計 シート1 15 行目 (2026-12-07-sheet1-r17.csv)
quest:add(C.DamageRace{ waves = { [1] = { mode = "overkill", seconds = 45, goal = 90000000, formula = "30000000 * (1 + 0.5 * (n - 1)), 0, 100", defeatOnClear = true } } })

quest:publish()
