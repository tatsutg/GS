------
-- summoner.Choreo.Components.TimeStop
--
-- 時間停止: 奥義の spine の run で、時を止めるオービットを出し（show）、相手の全員を止め（stop）、動き出させる（restart）Component。
-- 出典: unit/500861413.lua（フォンギオン）の showStopOrbit・stop・theWorld・canselled・restart
--   （フォンギオンの skill1 の runScript-showStopOrbit で本体のエフェクト spine の skill1orbit を出し、
--    そのオービットの runScript-stop（3.33 秒）で止め、runScript-reStart（16.50 秒）で動き出させる）。
--   止めている間にボスの攻撃が当たった相手は灰色にする（theWorld）。ボスがひるむ（takeDamage）と、
--   オービットに取り消しのアニメを流して動き出させる（canselled）。オービットの runScript もボスと同じ uniqueID なのでボスの run に届く。
--
-- ⚠ 各端末で自分の画面の相手に付ける（spine のイベントは全端末で鳴る。原典も同期しない）。
-- ⚠ version ≥ 1.1（attackDamageValue。grayOnHit を使うとき）。takeDamage・run は 1.0。
-- ⚠ 新しい敵 Lua（2004556 ほか）は、ひるみでの取り消しと当たった相手の灰色を外している。外すなら cancelOnDamage / grayOnHit を false にする。
--
-- 設定:
--   orbit           出すオービット（本体のエフェクト spine のアニメ。既定 'skill1orbit'）
--   zOrder          オービットの描画順（既定 2）
--   cancelAnim      ひるみで取り消すときにオービットへ流すアニメ（既定 'skill1orbitCansel'。false で流さない）
--   status          止めている間の状態異常 { id, type, value, time, icon }（既定 { id = -12, type = 92, value = 100, time = 13, icon = 0 }。false で付けない）
--   grayScale       止めた相手・当たった相手の色（既定 0.1。takeGrayScale の値で 1 に近いほど元の色）
--   restoreGray     動き出したときの色（既定 0.99）
--   hitStop         止めた相手のヒットストップの秒（既定 13。0 で掛けない）
--   grayOnHit       止めている間に当たった相手を灰色にする（既定 true）
--   cancelOnDamage  ボスのひるみ（takeDamage）で取り消す（既定 true）
--   events          run イベントの名前 { show = 'showStopOrbit', stop = 'stop', restart = 'reStart' }
--
-- @example
--   boss:add(TimeStop{})    -- フォンギオンの既定（skill1orbit・状態異常 92 を 13 秒・灰色 0.1・ヒットストップ 13 秒）
------
local _NAME = 'summoner.Choreo.Components.TimeStop'
local _G = _G

local Events = require('summoner.Choreo.Events')

local KEY = '_timeStop'   -- per-instance: { orbit, stopped }
local TEAM_SLOTS = 6      -- 相手の枠 0〜6（原典と同じ）

local DEFAULT_STATUS = { id = -12, type = 92, value = 100, time = 13, icon = 0 }

-- 相手（プレイヤー側）のユニットごとに fn(unit)
local function eachTarget(fn)
    local team = megast.Battle:getInstance():getTeam(true)
    if team == nil then return end
    for i = 0, TEAM_SLOTS do
        local u = team:getTeamUnit(i, true)
        if u ~= nil then fn(u) end
    end
end

local function TimeStop(config)
    config = config or {}
    local orbitAnim = config.orbit or 'skill1orbit'
    local zOrder = config.zOrder or 2
    local cancelAnim = config.cancelAnim
    if cancelAnim == nil then cancelAnim = 'skill1orbitCansel' end
    local status = config.status
    if status == nil then status = DEFAULT_STATUS end
    local grayScale = config.grayScale or 0.1
    local restoreGray = config.restoreGray or 0.99
    local hitStop = config.hitStop
    if hitStop == nil then hitStop = 13 end
    local grayOnHit = config.grayOnHit ~= false
    local cancelOnDamage = config.cancelOnDamage ~= false
    local names = config.events or {}
    local showEvent = names.show or 'showStopOrbit'
    local stopEvent = names.stop or 'stop'
    local restartEvent = names.restart or 'reStart'

    local component = { name = 'TimeStop' }

    local function restart(self)
        local s = self[KEY]
        s.orbit = nil
        s.stopped = false
        eachTarget(function(u) u:takeGrayScale(restoreGray) end)
    end

    local function onLoad(self, event)
        self[KEY] = { orbit = nil, stopped = false }
    end

    local function onRun(self, event)
        local s = self[KEY]
        if s == nil then return end
        local name = event.spineEvent
        if name == showEvent then
            local unit = self.unit or event.unit
            local orbit = unit:addOrbitSystem(orbitAnim, 0)
            if orbit ~= nil then orbit:setZOrder(zOrder) end
            s.orbit = orbit
        elseif name == stopEvent then
            s.stopped = true
            eachTarget(function(u)
                if status then
                    u:getTeamUnitCondition():addCondition(status.id or -12, status.type, status.value or 0,
                                                          status.time or 0, status.icon or 0)
                end
                u:takeGrayScale(grayScale)
                if hitStop > 0 then u:takeHitStop(hitStop) end
            end)
        elseif name == restartEvent then
            restart(self)
        end
    end

    -- ひるみ: オービットに取り消しのアニメを流して動き出させる
    local function onDamage(self, event)
        local s = self[KEY]
        if s == nil then return end
        s.stopped = false
        if s.orbit ~= nil and cancelAnim then
            s.orbit:takeAnimation(0, cancelAnim, false)
        end
        restart(self)
    end

    -- 止めている間に当たった相手を灰色にする（ダメージの値は変えない）
    local function onAttackDamage(self, event)
        local s = self[KEY]
        if s == nil or not s.stopped then return end
        local target = event.enemy
        if target ~= nil then target:takeGrayScale(grayScale) end
    end

    function component.initialize(dispatcher)
        dispatcher:addEventListener(Events.OnLoad, onLoad)
        dispatcher:addEventListener(Events.OnTimeline, onRun)
        if cancelOnDamage then dispatcher:addEventListener(Events.takeDamage, onDamage) end
        if grayOnHit then dispatcher:addEventListener(Events.attackDamageValue, onAttackDamage) end
    end

    return component
end

_G.package.loaded[_NAME] = TimeStop
return TimeStop
