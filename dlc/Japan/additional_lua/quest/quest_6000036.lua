-- 自動生成: echoes/floors/floor36.yaml → codegen。出典コメントを消さない。穴(TODO)は補足YAMLで埋める。
local C = require('summoner.Choreo')
local quest = C.createQuestClass{ label = "エコーズギミック36層", id = 6000036 }

-- 出典: 設計 シート1 38 行目 (2026-12-16-sheet1-r32.csv)
quest:add(C.DamageRace{ waves = { [1] = { mode = "overkill", seconds = 90, goal = 200000000, formula = "67000000 * (1 + 0.5 * (n - 1)), 0, 100", defeatOnClear = true } } })

quest:publish()
