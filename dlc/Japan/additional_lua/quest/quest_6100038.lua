-- 自動生成: echoes/floors/floor38.yaml → codegen。出典コメントを消さない。穴(TODO)は補足YAMLで埋める。
local C = require('summoner.Choreo')
local quest = C.createQuestClass{ label = "エコーズギミック38層", id = 6100038 }

-- 出典: 設計 シート1 40 行目 (2026-12-03-sheet1-r9.csv)
quest:add(C.DamageRace{ waves = { [1] = { mode = "overkill", seconds = 90, goal = 250000000, formula = "83000000 * (1 + 0.5 * (n - 1)), 0, 100", defeatOnClear = true } } })

quest:publish()
