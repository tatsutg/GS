-- 自動生成: echoes/floors/floor27.yaml → codegen。出典コメントを消さない。穴(TODO)は補足YAMLで埋める。
local C = require('summoner.Choreo')
local quest = C.createQuestClass{ label = "エコーズギミック27層", id = 6500027 }

-- 出典: 設計 シート1 29 行目 (2026-12-12-sheet1-r21.csv)
quest:add(C.DamageRace{ waves = { [1] = { mode = "overkill", seconds = 45, goal = 120000000, formula = "40000000 * (1 + 0.5 * (n - 1)), 0, 100", defeatOnClear = true } } })

quest:publish()
