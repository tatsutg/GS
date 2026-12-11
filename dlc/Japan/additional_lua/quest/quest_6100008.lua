-- 自動生成: echoes/floors/floor08.yaml → codegen。出典コメントを消さない。穴(TODO)は補足YAMLで埋める。
local C = require('summoner.Choreo')
local quest = C.createQuestClass{ label = "エコーズギミック08層", id = 6100008 }

-- 出典: 設計 シート1 10 行目 (2026-12-06-sheet1-r11.csv)
quest:add(C.DamageRace{ waves = { [1] = { mode = "overkill", seconds = 45, goal = 45000000, formula = "15000000 * (1 + 0.5 * (n - 1)), 0, 100", defeatOnClear = true } } })

quest:publish()
