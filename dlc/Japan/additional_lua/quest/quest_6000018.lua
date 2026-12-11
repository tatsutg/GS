-- 自動生成: echoes/floors/floor18.yaml → codegen。出典コメントを消さない。穴(TODO)は補足YAMLで埋める。
local C = require('summoner.Choreo')
local quest = C.createQuestClass{ label = "エコーズギミック18層", id = 6000018 }

-- 出典: 設計 シート1 20 行目 (2026-12-02-sheet1-r2.csv)
quest:add(C.DamageRace{ waves = { [1] = { mode = "overkill", seconds = 45, goal = 70000000, formula = "23000000 * (1 + 0.5 * (n - 1)), 0, 100", defeatOnClear = true } } })

quest:publish()
