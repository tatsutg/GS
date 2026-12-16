-- 自動生成: echoes/floors/floor28.yaml → codegen。出典コメントを消さない。穴(TODO)は補足YAMLで埋める。
local C = require('summoner.Choreo')
local quest = C.createQuestClass{ label = "エコーズギミック28層", id = 6000028 }

-- 出典: 設計 シート1 30 行目 (2026-12-14-sheet1-r23.csv)
quest:add(C.DamageRace{ waves = { [1] = { mode = "overkill", seconds = 45, goal = 140000000, formula = "47000000 * (1 + 0.5 * (n - 1)), 0, 100", defeatOnClear = true } } })

quest:publish()
