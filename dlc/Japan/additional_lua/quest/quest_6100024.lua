-- 自動生成: echoes/floors/floor24.yaml → codegen。出典コメントを消さない。穴(TODO)は補足YAMLで埋める。
local C = require('summoner.Choreo')
local quest = C.createQuestClass{ label = "エコーズギミック24層", id = 6100024 }

-- 出典: 設計 シート1 26 行目 (2026-12-11-sheet1-r20.csv)
quest:add(C.DamageRace{ waves = { [1] = { mode = "overkill", seconds = 60, goal = 180000000, formula = "60000000 * (1 + 0.5 * (n - 1)), 0, 100", defeatOnClear = true } } })

quest:publish()
