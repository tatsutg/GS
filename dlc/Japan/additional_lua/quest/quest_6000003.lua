-- 自動生成: echoes/floors/floor03.yaml → codegen。出典コメントを消さない。穴(TODO)は補足YAMLで埋める。
local C = require('summoner.Choreo')
local quest = C.createQuestClass{ label = "エコーズギミック03層", id = 6000003 }

-- 出典: 設計 シート1 5 行目 (2026-12-02-sheet1-r3.csv)
quest:add(C.DamageRace{ waves = { [1] = { mode = "simple", seconds = 60, goal = 20000000, defeatOnClear = true } } })

quest:publish()
