-- 自動生成: echoes/floors/floor15.yaml → codegen。出典コメントを消さない。穴(TODO)は補足YAMLで埋める。
local C = require('summoner.Choreo')
local quest = C.createQuestClass{ label = "エコーズギミック15層", id = 6300015 }

-- 出典: 設計 シート1 17 行目 (2026-12-02-sheet1-r8.csv)
quest:add(C.DamageRace{ waves = { [1] = { mode = "overkill", seconds = 60, goal = 130000000, formula = "43000000 * (1 + 0.5 * (n - 1)), 0, 100", defeatOnClear = true } } })

quest:publish()
