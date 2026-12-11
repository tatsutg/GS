-- 自動生成: echoes/floors/floor42.yaml → codegen。出典コメントを消さない。穴(TODO)は補足YAMLで埋める。
local C = require('summoner.Choreo')
local quest = C.createQuestClass{ label = "エコーズギミック42層", id = 6400042 }

-- 出典: 設計 シート1 44 行目 (2026-12-03-sheet1-r9.csv)
quest:add(C.DamageRace{ waves = { [1] = { mode = "overkill", seconds = 90, goal = 175000000, formula = "58000000 * (1 + 0.5 * (n - 1)), 0, 100", defeatOnClear = true } } })

quest:publish()
