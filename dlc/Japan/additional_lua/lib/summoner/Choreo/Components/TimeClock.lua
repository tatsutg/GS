------
-- summoner.Choreo.Components.TimeClock
--
-- 背後の時計（別ファイルの spine のオービット）を開幕に出し、針を 1 時間ずつ進める（または戻す）Component。
-- 出典: unit/500861413.lua（フォンギオン）の createClock・tick・takeBaseAnimation・setVector（フォンギオンの敵 Lua 13 本も同じ作り）。
--   針はトラック 1 の「<今>to<次>」（0〜11。12 時間で一周）を流し、そのアニメの終わりの runScript-tickEnd で次の針へ進む
--   （進むアニメは 1 秒・戻るアニメは 0.5 秒）。セットアップのアニメも同じ名前にして、針の位置を保つ。
--   トラック 0 は待機（base・ループ）。PlayClock で attack3・skill3・skill4 などを流し、そのアニメの runScript-clockActionEnd で base に戻る。
--   時計の runScript もボスと同じ uniqueID なのでボスの run に届く。
--
-- ⚠ 各端末で自分の時計を動かす（spine のイベントは全端末で鳴る。原典も同期しない）。version ≥ 1.0（start / run）。
-- ⚠ 時計は開幕（start）に出し、戦闘の終わりまで消さない（原典と同じ）。
--
-- 設定:
--   file       時計の spine（dlc/unit/animation/<file>.json。必須）
--   base       待機のアニメ（既定 'base'）
--   at         { x, y } 置く位置（バトルの座標。既定 { x = -260, y = -30 }）
--   zOrder     描画順（既定 3）
--   hours      一周の数（既定 12）
--   tickEvent  針が進み終えた run イベント（既定 'tickEnd'）
--   endEvent   PlayClock のアニメが終わった run イベント（既定 'clockActionEnd'）
--
-- Action:
--   PlayClock{ 'attack3' }       トラック 0 で時計のアニメを流す（既定はループ。endEvent で base に戻る）
--   SetClockDirection{ -1 }      針の向き（1 = 進む・-1 = 戻る）
--
-- @example
--   boss:add(TimeClock{ file = '50086Clock', at = { x = -260, y = -30 }, zOrder = 3 })
--   boss:add(Timeline{ clockAttack = PlayClock{ 'attack3' },
--                      reverce = { SetClockDirection{ -1 }, PlayClock{ 'skill4' } },
--                      reverceEnd = SetClockDirection{ 1 } })
------
local _NAME = 'summoner.Choreo.Components.TimeClock'
local _G = _G

local Events = require('summoner.Choreo.Events')
local Action = require('summoner.Choreo.Action')

local KEY = '_timeClock'   -- per-instance: { object, base, vector, count, hours }

-- 針を 1 つ進める（vector が -1 なら戻す）。名前は「<今>to<次>」（0〜hours-1）
local function tick(c)
    local from = c.count % c.hours
    local to = (c.count + c.vector) % c.hours
    local name = tostring(from) .. 'to' .. tostring(to)
    c.object:setSetupAnimationName(name)
    c.object:takeAnimation(1, name, false)
    c.count = c.count + c.vector
end

local makeTimeClock   -- 前方宣言

local TimeClock = setmetatable({}, {
    __call = function(_, config) return makeTimeClock(config) end,
})

makeTimeClock = function(config)
    config = config or {}
    local file = config.file
    assert(type(file) == 'string' and file ~= '', 'Choreo: TimeClock には file（時計の spine）が要る')
    local base = config.base or 'base'
    local at = config.at or { x = -260, y = -30 }
    local zOrder = config.zOrder or 3
    local hours = config.hours or 12
    assert(type(hours) == 'number' and hours >= 2, 'Choreo: TimeClock の hours は 2 以上の数')
    local tickEvent = config.tickEvent or 'tickEnd'
    local endEvent = config.endEvent or 'clockActionEnd'

    local component = { name = 'TimeClock' }

    -- start: 時計を出して最初の針を流す
    local function onLoad(self, event)
        self[KEY] = nil
        local unit = event.unit or self.unit
        local object = unit:addOrbitSystemWithFile(file, base)
        if object == nil then
            return   -- 素材が無い（C++ が CheatWindow に警告を出す）
        end
        local c = { object = object, base = base, vector = 1, count = 0, hours = hours }
        object:takeAnimation(0, base, true)
        object:setZOrder(zOrder)
        object:setPosition(at.x or 0, at.y or 0)
        self[KEY] = c
        tick(c)
    end

    -- run: 針が進み終えたら次の針・時計のアニメが終わったら待機へ
    local function onRun(self, event)
        local c = self[KEY]
        if c == nil then return end
        if event.spineEvent == tickEvent then
            tick(c)
        elseif event.spineEvent == endEvent then
            c.object:takeAnimation(0, c.base, true)
        end
    end

    function component.initialize(dispatcher)
        dispatcher:addEventListener(Events.OnLoad, onLoad)
        dispatcher:addEventListener(Events.OnTimeline, onRun)
    end

    return component
end

------
-- PlayClock{ anim | [1], loop = true } — トラック 0 で時計のアニメを流す（endEvent で base に戻る）
------
TimeClock.Play = Action.define('PlayClock', function(a, d, e)
    local c = d[KEY]
    if c == nil then return end
    local anim = a.anim or a[1]
    assert(type(anim) == 'string' and anim ~= '', 'Choreo: PlayClock にはアニメ名が要る')
    c.object:takeAnimation(0, anim, a.loop ~= false)
end)

------
-- SetClockDirection{ 1 | -1 } — 針の向き（1 = 進む・-1 = 戻る。次の針から効く）
------
TimeClock.SetDirection = Action.define('SetClockDirection', function(a, d, e)
    local c = d[KEY]
    if c == nil then return end
    local v = a.value or a[1] or 1
    c.vector = (v < 0) and -1 or 1
end)

_G.package.loaded[_NAME] = TimeClock
return TimeClock
