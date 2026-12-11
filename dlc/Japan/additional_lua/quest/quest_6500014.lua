-- 自動生成: echoes/floors/floor14.yaml → codegen。出典コメントを消さない。穴(TODO)は補足YAMLで埋める。
local C = require('summoner.Choreo')
local quest = C.createQuestClass{ label = "エコーズギミック14層", id = 6500014 }

-- 出典: 設計 シート1 16 行目 (2026-12-07-sheet1-r19.csv)
quest:add(C.DamageRace{ waves = { [1] = { mode = "overkill", seconds = 60, goal = 90000000, formula = "30000000 * (1 + 0.5 * (n - 1)), 0, 100", defeatOnClear = true } } })

quest:publish()
