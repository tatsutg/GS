-- 自動生成: echoes/floors/floor04.yaml → codegen。出典コメントを消さない。穴(TODO)は補足YAMLで埋める。
local C = require('summoner.Choreo')
local quest = C.createQuestClass{ label = "エコーズギミック04層", id = 6200004 }

-- 出典: 設計 シート1 6 行目 (2026-12-02-sheet1-r4.csv)
quest:add(C.DamageRace{ waves = { [1] = { mode = "simple", seconds = 75, goal = 50000000, defeatOnClear = true } } })

quest:publish()
