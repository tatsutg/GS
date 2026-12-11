-- 自動生成: echoes/floors/floor01.yaml → codegen。出典コメントを消さない。穴(TODO)は補足YAMLで埋める。
local C = require('summoner.Choreo')
local quest = C.createQuestClass{ label = "エコーズギミック01層", id = 6400001 }

-- 出典: 設計 シート1 3 行目 (2026-12-02-sheet1-r2.csv)
quest:add(C.DamageRace{ waves = { [1] = { mode = "simple", seconds = 30, goal = 5000000, defeatOnClear = true } } })

quest:publish()
