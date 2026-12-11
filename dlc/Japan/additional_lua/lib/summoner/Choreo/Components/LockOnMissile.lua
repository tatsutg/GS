------
-- summoner.Choreo.Components.LockOnMissile
--
-- 照準のミサイル: 待機のたびに照準のレーザー（本体のトラック 1 のアニメ）を流し、その spine の lock イベントで、ボスから近い順に
-- 味方を照準する。照準（target の弾）は相手の MAIN に付いて動き、照準の spine の missile イベントごとに、ボスからホーミングの
-- ミサイルを撃つ。照準から撃ったミサイルが全部消えたら、照準を閉じる（targetend）。
-- 出典: unit/500211013.lua（魔導生壁イード）の takeIdle（防衛 Lv の idle_Nlaser をトラック 1）・takeAttack（attack1 で idle_1laser）・
--   lock / lock2 / lock3 → lockLogic（近い順の何番目かを照準）・missile・missileControll（ホーミング）・lockOnControll（照準の追従と閉じる）・
--   onDestroyLock・onDestroyMissile・missileSueside（倒れたときにすべて消す）。
--
-- 設定（省略時は原典の値）:
--   laser   table  照準のレーザー:
--                    track   トラック（既定 1）
--                    idle    待機のたびに流すアニメ。文字列ならいつも、表なら Mode の状態名 → アニメ名（default キーは状態が表に無いとき）。
--                            バトルが動いている（kBattleState_active）ときだけ流す（原典は update が始まってから）
--                    attack  通常攻撃の番号 → その攻撃が出たときに流すアニメ名
--   lock    table  spine のイベント名 → ボスから近い順の何番目を照準するか（既定 { lock = 1, lock2 = 2, lock3 = 3 }）。
--                  近さは味方の x − ボスの x（ボスより前にいる味方だけ）。原典 lockLogic と同じく、n 番目がいなければ見つかった最後の味方を照準する
--   marker  table  照準の弾: anim（既定 'target'）・orbitType（既定 0）・endAnim（既定 'targetend'）・bone（追う相手のボーン。既定 'MAIN'）・
--                  fireEvent（ミサイルを撃つ照準の spine イベント。既定 'missile'）・destroyEvent（既定 'onDestroyLock'）・
--                  minFrames（照準を閉じてよい最短の update の回数。既定 30）
--   missile table  ミサイル: anim（既定 'missile'）・orbitType（既定 1）・endAnim（既定 'explotion2'）・destroyEvent（既定 'onDestroyMissile'）・
--                  skill（ダメージの ActiveSkill 番号。既定 1）・hitType（既定 2）・hitCountMax（既定 1）・particle（既定 'smoke'。false で付けない）・
--                  x / y（ボスの位置からのずれ。既定 40 / 175）・angle（最初の向き。既定 45。±15 の乱数を足す）・
--                  byMode（Mode の状態名 → { x, y, angle } で上書き。原典は防衛 Lv2・3 で -10 / 430・-10）
--
-- Action:
--   ClearLockOns{}  照準とミサイルをすべて閉じる（照準は marker.endAnim、ミサイルは missile.endAnim を流す。原典 missileSueside）
--
-- 同期: 照準する相手はホストが決め、Sync で配る（枠番号）。照準・ミサイルの弾は各端末で作る（照準の spine のイベントは全端末で同じ）。
--   ミサイルの曲がり方の乱数は端末ごと（見た目だけ。原典と同じ）。
-- ⚠ update を使うため boss version >= 1.1。ボスが倒れたらすべて閉じ、以後は照準もミサイルも出さない。
--   HP の本数（Lives）が残っているうちは倒れたとみなさない。次の本へ進むときに閉じるなら、Lives の onNext に ClearLockOns を書く
--   （Lives を前に宣言すると dead が取り消され、この部品の dead は走らないため）。
-- ⚠ 照準・ミサイル・消えたときの spine のイベントは、弾からもボスの run に届く（event.unit が弾）。本体の missile イベント（attack1 など）は
--   照準ではないので撃たない（原典と同じ）。
--
-- @example 魔導生壁イード
--     boss:add(LockOnMissile{
--         laser = { idle = { lv1 = 'idle_1laser', lv2 = 'idle_2laser', lv3 = 'idle_3laser' }, attack = { [1] = 'idle_1laser' } },
--         missile = { byMode = { lv2 = { x = -10, y = 430, angle = -10 }, lv3 = { x = -10, y = 430, angle = -10 } } } })
------
local _NAME = 'summoner.Choreo.Components.LockOnMissile'
local _G = _G

local Events = require('summoner.Choreo.Events')
local Action = require('summoner.Choreo.Action')
local Targeting = require('summoner.Choreo.Targeting')
local Sync = require('summoner.Choreo.Components.Sync')

local CHANNEL = 'lockOn'
local MAX_INDEX = Targeting.MAX_INDEX
local PI = 3.14    -- 原典の degToRad / radToDeg と同じ値

local makeLockOnMissile

local LockOnMissile = setmetatable({}, {
    __call = function(_, config) return makeLockOnMissile(config) end
})

local function battle()
    return megast.Battle:getInstance()
end

local function rand(min, max)
    if LuaUtilities ~= nil and LuaUtilities.rand ~= nil then
        return LuaUtilities.rand(min, max)
    end
    return math.random(min, max - 1)
end

-- ボスから近い順の nth 番目の味方の枠（原典 lockLogic。見つからなければ見つかった最後、誰もいなければ -1）
local function pickIndex(boss, nth)
    local team = battle():getTeam(true)
    local bx = boss:getPositionX()
    local index = -1
    local finalDistance = 0
    for _ = 1, nth do
        local mostClose = 99999
        for i = 0, MAX_INDEX do
            local u = team:getTeamUnit(i)
            if u ~= nil then
                local xdir = u:getPositionX() - bx
                if xdir < mostClose and xdir > finalDistance then
                    index = u:getIndex()
                    mostClose = xdir
                end
            end
        end
        finalDistance = mostClose
    end
    return index
end

-- ミサイルを 1 フレーム分動かす（原典 missileControll。k は 60fps のフレームに直した経過）
local function steer(m, target, endAnim, k)
    local framecnt = m.frame
    local orbit = m.orbit
    local sp = 15
    local r = rand(0, 30) - 15
    m.angle = m.angle % 360
    if m.angle < 0 then
        m.angle = 360 + m.angle
    end
    if framecnt == 0 then
        sp = 20
        m.posx = orbit:getPositionX()
        m.posy = orbit:getPositionY()
        m.angle = m.baseAngle + r
        m.otherParam = r
    end
    m.frame = m.frame + k
    local op = m.otherParam
    local half = math.abs(op / 2)
    if framecnt < 15 and m.angle < 70 then
        m.angle = m.angle + 3
    elseif framecnt > 15 + half and framecnt < 30 + half then
        m.angle = m.angle - (op / 2 - 7) * k
    elseif framecnt > 30 + half and framecnt < 45 + half then
        -- まっすぐ進む
    elseif framecnt >= 45 + half and framecnt < 400 then
        if target ~= nil then
            local ta = math.atan2(target:getAnimationPositionY() - orbit:getPositionY(),
                                  target:getAnimationPositionX() - orbit:getPositionX()) * 180 / PI
            if ta < 0 then
                ta = 360 + ta
            end
            local dir = ta - m.angle
            if dir > 180 then
                dir = -(360 - dir)
            end
            if dir < -180 then
                dir = 360 - dir
            end
            if dir ~= 0 then
                local maxdir = 10 * k
                if dir > maxdir then
                    dir = maxdir
                elseif dir < -maxdir then
                    dir = -maxdir
                end
                m.angle = m.angle + dir
            end
        else
            orbit:takeAnimation(0, endAnim, false)
        end
    end
    orbit:setRotation(360 - m.angle)
    local rad = m.angle * PI / 180
    local dx = math.cos(rad) * sp * k
    local dy = math.sin(rad) * sp * k
    orbit:setPosition(m.posx + dx, m.posy + dy)
    m.posx = m.posx + dx
    m.posy = m.posy + dy
end

function makeLockOnMissile(config)
    config = config or {}
    local laser = config.laser or {}
    local laserTrack = laser.track or 1
    local laserIdle = laser.idle
    local laserAttack = laser.attack or {}
    local lockEvents = config.lock or { lock = 1, lock2 = 2, lock3 = 3 }
    local marker = config.marker or {}
    local markerAnim = marker.anim or 'target'
    local markerType = marker.orbitType or 0
    local markerEnd = marker.endAnim or 'targetend'
    local markerBone = marker.bone or 'MAIN'
    local fireEvent = marker.fireEvent or 'missile'
    local markerDestroy = marker.destroyEvent or 'onDestroyLock'
    local minFrames = marker.minFrames or 30
    local missile = config.missile or {}
    local missileAnim = missile.anim or 'missile'
    local missileType = missile.orbitType or 1
    local missileEnd = missile.endAnim or 'explotion2'
    local missileDestroy = missile.destroyEvent or 'onDestroyMissile'
    local skill = missile.skill
    if skill == nil then
        skill = 1
    end
    local hitType = missile.hitType or 2
    local hitCountMax = missile.hitCountMax or 1
    local particle = missile.particle
    if particle == nil then
        particle = 'smoke'
    end
    local baseX = missile.x or 40
    local baseY = missile.y or 175
    local baseAngle = missile.angle or 45
    local byMode = missile.byMode or {}

    local component = { name = 'LockOnMissile' }

    local function onLoad(self, event)
        self._lockOns = {}
        self._lockOnDead = false
        self._lockOnMarkerEnd = markerEnd
        self._lockOnMissileEnd = missileEnd
    end

    -- 照準を作る（ホストは決めたその場で、ゲストは受信で）
    local function addLockOn(self, index)
        local t = battle():getTeam(true):getTeamUnit(index)
        if t == nil or self._lockOnDead then
            return
        end
        local orbit = self.unit:addOrbitSystem(markerAnim, markerType)
        orbit:setPosition(t:getPositionX(), t:getPositionY())
        table.insert(self._lockOns, { orbit = orbit, index = index, frame = 0, missiles = {}, open = true })
    end

    -- 照準 L からミサイルを 1 発撃つ（原典 missile）
    local function fire(self, L)
        local boss = self.unit
        local m = boss:addOrbitSystem(missileAnim, missileType)
        m:setHitCountMax(hitCountMax)
        m:setEndAnimationName(missileEnd)
        local t = battle():getTeam(true):getTeamUnit(L.index)
        if t ~= nil then
            m:setTargetUnit(t)
        end
        m:setHitType(hitType)
        if skill ~= false then
            m:setActiveSkill(skill)
        end
        local o = byMode[self._mode or ''] or {}
        m:setPosition(boss:getPositionX() + (o.x or baseX), boss:getPositionY() + (o.y or baseY))
        if particle then
            m:addParticleSystem(particle)
        end
        table.insert(L.missiles, { orbit = m, frame = 0, angle = 0, posx = 0, posy = 0, otherParam = 0,
                                   baseAngle = o.angle or baseAngle })
    end

    local function onRun(self, event)
        local ev = event.spineEvent
        local nth = lockEvents[ev]
        if nth ~= nil then
            if not self.isHostPlayer or self._lockOnDead then
                return
            end
            local index = pickIndex(event.unit or self.unit, nth)
            if index < 0 then
                return
            end
            addLockOn(self, index)
            self:broadcast(CHANNEL, index)
            return
        end
        local list = self._lockOns
        if ev == fireEvent then
            if self._lockOnDead then
                return
            end
            for i = 1, #list do
                if list[i].orbit == event.unit then
                    fire(self, list[i])
                end
            end
        elseif ev == missileDestroy then
            for i = 1, #list do
                local ms = list[i].missiles
                for j = #ms, 1, -1 do
                    if ms[j].orbit == event.unit then
                        table.remove(ms, j)
                    end
                end
            end
        elseif ev == markerDestroy then
            for i = #list, 1, -1 do
                if list[i].orbit == event.unit then
                    table.remove(list, i)
                end
            end
        end
    end

    -- 照準を相手に付けて動かし、ミサイルを曲げる。ミサイルが全部消えたら照準を閉じる（原典 lockOnControll）
    local function onUpdate(self, event)
        local list = self._lockOns
        if list == nil or #list == 0 then
            return
        end
        local k = (event.deltaTime or 0) / 0.016666667
        local team = battle():getTeam(true)
        for i = 1, #list do
            local L = list[i]
            L.frame = L.frame + 1
            local t = team:getTeamUnit(L.index)
            if t ~= nil then
                local sk = t:getSkeleton()
                L.orbit:setPosition(t:getPositionX() + sk:getBoneWorldPositionX(markerBone),
                                    t:getPositionY() + sk:getBoneWorldPositionY(markerBone))
                for j = 1, #L.missiles do
                    steer(L.missiles[j], t, missileEnd, k)
                end
                if #L.missiles <= 0 and L.frame > minFrames and L.open then
                    L.open = false
                    L.orbit:takeAnimation(0, markerEnd, false)
                end
            end
        end
    end

    -- 待機のたびに照準のレーザーを流す（原典 takeIdle）
    local function onIdle(self, event)
        if laserIdle == nil or self._lockOnDead then
            return
        end
        if battle():getBattleState() ~= kBattleState_active then
            return
        end
        local name = laserIdle
        if type(laserIdle) == 'table' then
            name = laserIdle[self._mode or ''] or laserIdle.default
        end
        if name ~= nil then
            (event.unit or self.unit):takeAnimation(laserTrack, name, false)
        end
    end

    -- その番号の通常攻撃で照準のレーザーを流す（原典 takeAttack の attack1）
    local function onAttack(self, event)
        local name = laserAttack[event.index]
        if name ~= nil and not self._lockOnDead then
            (event.unit or self.unit):takeAnimation(laserTrack, name, false)
        end
    end

    -- 倒れた: すべて閉じる。HP の本数（Lives）が残っていれば次の本へ進むので、倒れたとはみなさない（宣言の順に関係なく）
    local function onDead(self, event)
        LockOnMissile.clear(self)
        if self._livesIndex ~= nil and self._livesCount ~= nil and self._livesIndex < self._livesCount then
            return
        end
        self._lockOnDead = true
    end

    function component.initialize(dispatcher)
        if not dispatcher:hasComponent('Sync') then
            dispatcher:add(Sync.create())
        end
        dispatcher:openChannel(CHANNEL, function(self, value)
            addLockOn(self, tonumber(value))
        end)
        dispatcher:addEventListener(Events.OnLoad, onLoad)
        dispatcher:addEventListener(Events.OnTimeline, onRun)
        dispatcher:addEventListener(Events.OnUpdate, onUpdate)
        dispatcher:addEventListener(Events.takeIdle, onIdle)
        dispatcher:addEventListener(Events.OnAttackCommit, onAttack)
        dispatcher:addEventListener(Events.OnDrop, onDead)
    end

    return component
end

-- 照準とミサイルをすべて閉じる（消えたときの spine のイベントで一覧から外れる）
function LockOnMissile.clear(d)
    local list = d._lockOns
    if list == nil then
        return
    end
    for i = 1, #list do
        local L = list[i]
        L.open = false
        L.orbit:takeAnimation(0, d._lockOnMarkerEnd, false)
        for j = 1, #L.missiles do
            L.missiles[j].orbit:takeAnimation(0, d._lockOnMissileEnd, false)
        end
    end
end

-- ClearLockOns: 照準とミサイルをすべて閉じる（原典 missileSueside）
LockOnMissile.Clear = Action.define('ClearLockOns', function(a, d, e)
    LockOnMissile.clear(d)
end)

_G.package.loaded[_NAME] = LockOnMissile
return LockOnMissile
