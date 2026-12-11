-- 自動生成: echoes/floors/floor11.yaml → codegen。出典コメントを消さない。穴(TODO)は補足YAMLで埋める。
local C = require('summoner.Choreo')
local quest = C.createQuestClass{ label = "エコーズギミック11層", id = 6300011 }

-- 出典: 設計 シート1 13 行目 (2026-12-07-sheet1-r14.csv)
quest:add(C.DamageRace{ waves = { [1] = { mode = "overkill", seconds = 45, goal = 80000000, formula = "27000000 * (1 + 0.5 * (n - 1)), 0, 100", defeatOnClear = true } } })

quest:publish()
