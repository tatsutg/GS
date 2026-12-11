-- 自動生成: echoes/floors/floor10.yaml → codegen。出典コメントを消さない。穴(TODO)は補足YAMLで埋める。
local C = require('summoner.Choreo')
local quest = C.createQuestClass{ label = "エコーズギミック10層", id = 6100010 }

-- 出典: 設計 シート1 12 行目 (2026-12-04-sheet1-r10.csv)
quest:add(C.DamageRace{ waves = { [1] = { mode = "overkill", seconds = 45, goal = 47000000, formula = "16000000 * (1 + 0.5 * (n - 1)), 0, 100", defeatOnClear = true } } })

quest:publish()
