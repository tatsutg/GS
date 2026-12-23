-- 自動生成: echoes/floors/floor39.yaml → codegen。出典コメントを消さない。穴(TODO)は補足YAMLで埋める。
local C = require('summoner.Choreo')
local quest = C.createQuestClass{ label = "エコーズギミック39層", id = 6100039 }

-- 出典: 設計 シート1 41 行目 (2026-12-16-sheet1-r31.csv)
quest:add(C.DamageRace{ waves = { [1] = { mode = "overkill", seconds = 90, goal = 190000000, formula = "63000000 * (1 + 0.5 * (n - 1)), 0, 100", defeatOnClear = true } } })

quest:publish()
