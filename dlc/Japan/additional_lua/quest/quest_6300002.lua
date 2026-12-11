-- 自動生成: echoes/floors/floor02.yaml → codegen。出典コメントを消さない。穴(TODO)は補足YAMLで埋める。
local C = require('summoner.Choreo')
local quest = C.createQuestClass{ label = "エコーズギミック02層", id = 6300002 }

-- 出典: 設計 シート1 4 行目 (2026-12-02-sheet1-r3.csv)
quest:add(C.DamageRace{ waves = { [1] = { mode = "simple", seconds = 45, goal = 10000000, defeatOnClear = true } } })

quest:publish()
