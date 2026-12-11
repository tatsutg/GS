-- 自動生成: echoes/floors/floor06.yaml → codegen。出典コメントを消さない。穴(TODO)は補足YAMLで埋める。
local C = require('summoner.Choreo')
local quest = C.createQuestClass{ label = "エコーズギミック06層", id = 6400006 }

-- 出典: 設計 シート1 8 行目 (2026-12-04-sheet1-r10.csv)
quest:add(C.DamageRace{ waves = { [1] = { mode = "overkill", seconds = 45, goal = 40000000, formula = "13000000 * (1 + 0.5 * (n - 1)), 0, 100", defeatOnClear = true } } })

quest:publish()
