------
-- summoner.Choreo.Components.Wave
--
-- Wave 開始時に、その Wave 番号の Action 群を実行する Component。[06] パターン6-A。
-- 敵の Lua と Quest Lua のどちらにも置ける。
--   敵の Lua   … startWave（Wave が動き出した直後。その敵が出ている Wave だけ来る）
--   Quest Lua  … Wave の開始（Events.OnQuestWave。Wave が動き出す前・その Wave で 1 回だけ）
--
-- ⚠ 敵の Lua では startWave イベントを使うため boss の version は 1.2 以上が必要（[01]）。
--
-- @example
--     boss:add(Wave{
--         [1] = { AttachBuff{ id=-44, type=0, value=0, time=99999, icon=37 } },
--         [3] = Say{ "WAVE3_APPEAR" },
--     })
--     quest:add(Wave{ [1] = { Say{ text = "制限時間内にダメージを与えよう" } } })
--
-- map: Wave番号(number) => Action | function(self,event) | それらのリスト
------
local _NAME = 'summoner.Choreo.Components.Wave'
local _G = _G

local Events = require('summoner.Choreo.Events')
local Action = require('summoner.Choreo.Action')

local function Wave(map)
    local component = { name = 'Wave' }

    local function onStartWave(self, event)
        -- Wave 番号: 敵の Lua は event.waves、Quest Lua は event.wave
        local handler = map[event.waves or event.wave]
        if handler ~= nil then
            Action.runActions(self, event, handler)
        end
    end

    function component.initialize(dispatcher)
        if dispatcher.isQuest then
            dispatcher:addEventListener(Events.OnQuestWave, onStartWave)
        else
            dispatcher:addEventListener(Events.OnWave, onStartWave)   -- OnWave == 'startWave'
        end
    end

    return component
end

_G.package.loaded[_NAME] = Wave
return Wave
