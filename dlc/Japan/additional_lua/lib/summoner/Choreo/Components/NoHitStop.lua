------
-- summoner.Choreo.Components.NoHitStop
--
-- ヒットストップ／時止め無効。update ごとに setReduceHitStop を呼ぶ
-- （エンジンが毎フレームリセットするため、1回では効かず update 継続が必要）。
-- 出典: 実ボス慣用（update 内 `unit:setReduceHitStop(100, 1)` ---ヒットストップ無効or時止め無効）。
--
-- ⚠ update を使うため boss version >= 1.1。
--
-- @example
--     boss:add(NoHitStop{})              -- 既定 setReduceHitStop(100, 1)（無効）
--     boss:add(NoHitStop{ value = 2 })   -- 軽減率を変える場合
--     boss:add(NoHitStop{ value = 2, rate = 0.8, modes = { 'hammer' } })   -- Mode が hammer の間だけ（ジオ＝ザグナスのハンマー中）
--
-- 設定:
--   value  number  軽減値（既定100＝無効）。C++ setReduceHitStop(level, rate) の level
--   rate   number  種別（既定1）。同じく rate。YAML では `type` が部品名と重なって書けないので rate で書く
--   type   number  rate の旧名（Lua で直接書くときだけ使える）
--   modes  table   Mode の状態名の列。書くと、その状態の間だけ効かせる（出典: unit/501031213.lua の
--                  update で WEAPON_STATES.HUMMER のときだけ setReduceHitStop(2, 0.8)）
------
local _NAME = 'summoner.Choreo.Components.NoHitStop'
local _G = _G

local Events = require('summoner.Choreo.Events')

local function NoHitStop(config)
    config = config or {}
    local value = config.value or 100
    local htype = config.rate or config.type or 1
    local modes = nil
    if config.modes ~= nil then
        modes = {}
        for _, name in ipairs(config.modes) do
            modes[name] = true
        end
    end
    local component = { name = 'NoHitStop' }

    local function onUpdate(self, event)
        if modes ~= nil and not modes[self._mode or ''] then
            return
        end
        event.unit:setReduceHitStop(value, htype)
    end

    function component.initialize(dispatcher)
        dispatcher:addEventListener(Events.OnUpdate, onUpdate)
    end

    return component
end

_G.package.loaded[_NAME] = NoHitStop
return NoHitStop
