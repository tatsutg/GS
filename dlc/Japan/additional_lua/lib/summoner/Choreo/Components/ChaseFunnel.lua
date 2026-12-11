------
-- summoner.Choreo.Components.ChaseFunnel
--
-- 追うファンネル: ボスが被ダメージを受けたとき、interval 秒に 1 回、攻撃してきた相手を狙うファンネル（耐久のある弾）を count 基出す。
-- ファンネルは扇に広がって出たあと、相手との横の距離で、前へ出る・下がる・うろつく・攻撃する（attackAnim）を切り替える。
-- 相手が倒れたら消える（deadAnim）。味方の攻撃で壊せる（耐久 hp）。
-- 出典: unit/500211013.lua（魔導生壁イード）の funnelSpawnByDamage（防衛 Lv3 で 30 秒に 1 回、被ダメージの相手へ 8 基）・funnnelSpawn・
--   bulletControll・innerFunnelStateEnd・funnelFirstAction / funnelIdle / funnelFront / funnelBack・funnelStateEnd・onDestroy。
--
-- 設定（省略時は原典の値）:
--   modes          list    この Mode の状態の間だけ出す（省略でいつでも）
--   interval       number  出してから次に出せるまでの秒（既定 30。バトルが動いている間だけ減る）。最初は条件がそろった最初の被ダメージで出す
--   count          number  1 回に出す数（既定 8）
--   delay          number  1 基ごとの間隔（秒。既定 0.1）
--   anim           string  出るとき・下がるときなどのアニメ（既定 'funnel_idle'。ループ）
--   frontAnim      string  前へ出る・うろつくアニメ（既定 'funnel_flont'。ループ）
--   attackAnim     string  攻撃（既定 'funnel_attack'。ループ）。この spine の stateEndEvent で次の動きを決める
--   deadAnim       string  消えるとき（既定 'funnel_bom'。弾の終わりのアニメにも設定）
--   orbitType      number  addOrbitSystem の type（既定 2＝味方が壊せる）
--   hitCountMax    number  （既定 3）
--   hp             number  耐久（既定 8000）
--   x / y          number  出る位置（ボスの位置からのずれ。既定 -80 / 400）
--   skill          number  ダメージの ActiveSkill 番号（既定なし＝setActiveSkill しない。原典と同じ）
--   stateEndEvent  string  攻撃の終わりの spine のイベント（既定 'funnelStateEnd'）
--   destroyEvent   string  消えたときの spine のイベント（既定 'onDestroy'）
--
-- 同期: 出すか・狙う相手はホストが決め、Sync で配る（枠番号）。ファンネルは各端末で作って動かす（うろつく向きの乱数は端末ごと＝原典と同じ）。
-- ⚠ update・takeDamageValue を使うため boss version >= 1.1。動きは update の回数で進む（原典と同じく、1 回の update で 1 フレーム）。
-- ⚠ 狙うのは攻撃してきた相手（召喚体なら親）。ファンネルとその spine のイベントは、弾からもボスの run に届く（event.unit が弾）。
--
-- @example 魔導生壁イード（防衛 Lv3 の間だけ）
--     boss:add(ChaseFunnel{ modes = { 'lv3', 'countdown' } })
------
local _NAME = 'summoner.Choreo.Components.ChaseFunnel'
local _G = _G

local Events = require('summoner.Choreo.Events')
local Sync = require('summoner.Choreo.Components.Sync')

local CHANNEL = 'funnel'
local PI = 3.14    -- 原典の degToRad / radToDeg と同じ値

local function battle()
    return megast.Battle:getInstance()
end

local function rand(min, max)
    if LuaUtilities ~= nil and LuaUtilities.rand ~= nil then
        return LuaUtilities.rand(min, max)
    end
    return math.random(min, max - 1)
end

local function move(f, sp)
    local rad = f.angle * PI / 180
    local dx = math.cos(rad) * sp
    local dy = math.sin(rad) * sp
    f.orbit:setPosition(f.posx + dx, f.posy + dy)
    f.posx = f.posx + dx
    f.posy = f.posy + dy
end

local function ChaseFunnel(config)
    config = config or {}
    local modes = config.modes
    local interval = config.interval or 30
    local count = config.count or 8
    local delay = config.delay or 0.1
    local idleAnim = config.anim or 'funnel_idle'
    local frontAnim = config.frontAnim or 'funnel_flont'
    local attackAnim = config.attackAnim or 'funnel_attack'
    local deadAnim = config.deadAnim or 'funnel_bom'
    local orbitType = config.orbitType or 2
    local hitCountMax = config.hitCountMax or 3
    local hp = config.hp or 8000
    local offsetX = config.x or -80
    local offsetY = config.y or 400
    local skill = config.skill
    local stateEndEvent = config.stateEndEvent or 'funnelStateEnd'
    local destroyEvent = config.destroyEvent or 'onDestroy'

    local component = { name = 'ChaseFunnel' }

    local function inModes(self)
        if modes == nil then
            return true
        end
        for i = 1, #modes do
            if self._mode == modes[i] then
                return true
            end
        end
        return false
    end

    local function onLoad(self, event)
        self._funnels = {}
        self._funnelQueue = {}
        self._funnelCooldown = 0
        self._funnelIndex = 8
    end

    -- 状態を切り替える（原典 innerFunnelStateEnd。0 出る / 1 うろつく / 2 前へ / 3 下がる / 4 攻撃 / 5 消える）
    local function stateEnd(f)
        local t = battle():getTeam(true):getTeamUnit(f.target)
        f.frame = 0
        if t == nil then
            f.state = 5
            f.orbit:takeAnimation(0, deadAnim, false)
            return
        end
        local dx = t:getPositionX() - f.orbit:getPositionX()
        if f.state == 0 then
            if dx < 100 then
                f.state = 3
                f.orbit:takeAnimation(0, idleAnim, true)
            else
                f.state = 1
                f.orbit:takeAnimation(0, frontAnim, true)
            end
        elseif f.state == 1 then
            if dx > 100 then
                f.state = 2
                f.orbit:takeAnimation(0, frontAnim, true)
            else
                f.state = 4
                f.orbit:takeAnimation(0, attackAnim, true)
            end
        elseif f.state == 2 then
            if dx < 100 then
                if dx < 0 then
                    f.state = 3
                    f.orbit:takeAnimation(0, idleAnim, true)
                else
                    local dy = t:getPositionY() - f.orbit:getPositionY()
                    if math.abs(dy) > 100 then
                        f.state = 2
                        f.orbit:takeAnimation(0, frontAnim, true)
                    else
                        f.state = 4
                        f.orbit:takeAnimation(0, attackAnim, true)
                    end
                end
            else
                f.state = 2
                f.orbit:takeAnimation(0, frontAnim, true)
            end
        elseif f.state == 3 then
            if dx < 100 then
                f.state = 3
            else
                f.state = 1
            end
            f.orbit:takeAnimation(0, idleAnim, true)
        elseif f.state == 4 then
            if dx < 100 then
                f.state = 3
                f.orbit:takeAnimation(0, idleAnim, true)
            else
                f.state = 2
                f.orbit:takeAnimation(0, frontAnim, true)
            end
        end
    end

    -- 1 フレーム分動かす（原典 bulletControll と funnelFirstAction / funnelIdle / funnelFront / funnelBack）
    local function control(f)
        local t = battle():getTeam(true):getTeamUnit(f.target)
        if t == nil and f.state ~= 5 then
            f.state = 5
            f.orbit:takeAnimation(0, deadAnim, false)
        end
        local o = f.orbit
        if f.state == 0 then
            f.frame = f.frame + 1
            local sp = 1
            if f.frame <= f.param * 2 then
                f.angle = 40 - f.param * 15
                f.posx = o:getPositionX()
                f.posy = o:getPositionY()
            elseif f.frame < 46 then
                sp = 1 + math.abs(46 - f.frame) / 46 * 10
            elseif f.frame == 46 then
                stateEnd(f)
            end
            if f.frame > f.param * 2 then
                move(f, sp)
            end
        elseif f.state == 1 then
            f.frame = f.frame + 1
            local sp = 1
            if f.frame % 30 == 1 then
                f.posx = o:getPositionX()
                f.posy = o:getPositionY()
                if f.posy < 200 then
                    f.angle = rand(0, 180)
                else
                    f.angle = rand(0, 180) * -1
                end
            elseif f.frame < 100 then
                sp = 1 + math.abs(30 - f.frame % 30) / 30 * 6
            elseif f.frame == 100 then
                stateEnd(f)
            end
            move(f, sp)
        elseif f.state == 2 then
            f.frame = f.frame + 1
            local sp = 10
            if f.frame <= 1 then
                sp = 2
                f.posx = o:getPositionX()
                f.posy = o:getPositionY()
                f.angle = math.atan2(t:getPositionY() - f.posy, t:getPositionX() - f.posx) * 180 / PI
            elseif f.frame < 20 then
                sp = 1 + math.abs(10 - f.frame) / 10 * 10
            elseif f.frame == 20 then
                stateEnd(f)
            end
            move(f, sp)
        elseif f.state == 3 then
            f.frame = f.frame + 1
            local sp = 1
            if f.frame <= 1 then
                sp = 2
                f.posx = o:getPositionX()
                f.posy = o:getPositionY()
                if f.posy < 200 then
                    f.angle = 135
                else
                    f.angle = 170
                end
            elseif f.frame < 10 then
                sp = 1 + math.abs(10 - f.frame) / 10 * 10
            elseif f.frame == 10 then
                stateEnd(f)
            end
            move(f, sp)
        end
    end

    -- 1 基出す（原典 funnnelSpawn）
    local function spawn(self, target)
        if self._funnelIndex > 1 then
            self._funnelIndex = self._funnelIndex - 1
        else
            self._funnelIndex = 9
        end
        local boss = self.unit
        local o = boss:addOrbitSystem(idleAnim, orbitType)
        o:setHitCountMax(hitCountMax)
        o:setEndAnimationName(deadAnim)
        o:takeAnimation(0, idleAnim, true)
        o:setPosition(boss:getPositionX() + offsetX, boss:getPositionY() + offsetY)
        o:setBaseHP(hp)
        o:setHP(hp)
        if skill ~= nil then
            o:setActiveSkill(skill)
        end
        table.insert(self._funnels, { orbit = o, target = target, param = self._funnelIndex,
                                      frame = 0, angle = 0, posx = 0, posy = 0, state = 0 })
    end

    -- count 基を delay 秒ごとに出す予定を積む（ホストは決めたその場で、ゲストは受信で）
    local function schedule(self, target)
        for i = 1, count do
            table.insert(self._funnelQueue, { target = target, wait = delay * i })
        end
    end

    -- 被ダメージ（ホスト）: 条件がそろっていれば、攻撃してきた相手を狙って出す（原典 funnelSpawnByDamage）。値は変えない
    local function onDamage(self, event)
        if not self.isHostPlayer or self._funnelCooldown > 0 or not inModes(self) then
            return
        end
        local e = event.enemy
        if e == nil or e == false then
            return
        end
        local p = e.getParentTeamUnit ~= nil and e:getParentTeamUnit() or nil
        if p ~= nil and p ~= false then
            e = p
        end
        if e.getIndex == nil then
            return
        end
        local target = e:getIndex()
        self._funnelCooldown = interval
        schedule(self, target)
        self:broadcast(CHANNEL, target)
    end

    local function onUpdate(self, event)
        local dt = event.deltaTime or 0
        if self._funnelCooldown > 0 and battle():getBattleState() == kBattleState_active then
            self._funnelCooldown = self._funnelCooldown - dt
        end
        local q = self._funnelQueue
        for i = #q, 1, -1 do
            q[i].wait = q[i].wait - dt
        end
        local i = 1
        while i <= #q do
            if q[i].wait <= 0 then
                local item = table.remove(q, i)
                spawn(self, item.target)
            else
                i = i + 1
            end
        end
        local list = self._funnels
        for j = 1, #list do
            control(list[j])
        end
    end

    local function onRun(self, event)
        local ev = event.spineEvent
        local list = self._funnels
        if ev == stateEndEvent then
            for i = 1, #list do
                if list[i].orbit == event.unit then
                    stateEnd(list[i])
                end
            end
        elseif ev == destroyEvent then
            for i = #list, 1, -1 do
                if list[i].orbit == event.unit then
                    table.remove(list, i)
                end
            end
        end
    end

    function component.initialize(dispatcher)
        if not dispatcher:hasComponent('Sync') then
            dispatcher:add(Sync.create())
        end
        dispatcher:openChannel(CHANNEL, function(self, value)
            schedule(self, tonumber(value))
        end)
        dispatcher:addEventListener(Events.OnLoad, onLoad)
        dispatcher:addEventListener(Events.takeDamageValue, onDamage)
        dispatcher:addEventListener(Events.OnUpdate, onUpdate)
        dispatcher:addEventListener(Events.OnTimeline, onRun)
    end

    return component
end

_G.package.loaded[_NAME] = ChaseFunnel
return ChaseFunnel
