------
-- summoner.Choreo.Components.Lob
--
-- 投げ物: ボスのボーン（巨人の背中のゴブリン）から、放物線で相手へ弾を投げる。
-- 投げるモーション（track 1 の goblin_attack など）は Action ThrowLob で流し、そのモーションの spine イベントごとに
-- 弾を1つ出す（イベントごとに投げる物を選ぶ）。
-- 出典: unit/501031213.lua（氷城塞ジオ＝ザグナス）の grenadeCheck / takePoizonGrenadeAnimation / takeOtherAnimation /
--   lunchPoisonGrenade / lunchOther / lunch（10 秒ごとに 50% で毒瓶、残りで斧・骨・鉄球）、
--   unit/500031113.lua（焔巨砦ゴルマーグ）の excuteAction / goblinAttack / bulletControll / onDestroy / suesideShot
--   （行動のたびに 10% で goblin_drop、90% で goblin_attack。4 種を投げ、着地したら消える）。
--
-- ⚠ update（着地の判定）と endWave を使うため boss version >= 1.2。
-- ⚠ 投げるモーション・投げる物・相手はホストが決め、種（乱数の元）を Sync チャンネルで配る。各端末はその種から
--    同じ順に投げる物を選ぶ（原典は投げる物を端末ごとの乱数で選んでいて、マルチで食い違う）。
-- ⚠ ThrowLob はホストだけが動く（Interval・OnAction のどちらから呼んでもよい）。ゲストは配信を受けてモーションを流す。
-- ⚠ land: true は、生きている弾を一覧に持って毎フレーム高さを見る（原典 bulletControll）。弾が当たって消えるときは
--    end アニメの runScript-onDestroy（destroyEvent）で一覧から外す。end アニメに onDestroy が無い弾で land を使わない
--    （消えた弾に触ると実機で落ちる）。ボスが倒れたら、残っている弾を着地のアニメにする（原典 suesideShot）。
-- ⚠ 弾の当たり判定（DAMAGEAREA）とダメージは、弾のアニメと skill の技（ActiveSkill）が持つ。
--
-- 設定:
--   bone        string  弾を出すボスのボーン（既定 'gobul_top'）
--   flight      table   { time = 秒（既定 3）, height = 高さ（既定 400）, jumps = 回数（既定 1） }（LuaUtilities.runJumpTo）
--   pick        string  相手の選び方。'rotate'（既定）＝味方の枠 0〜3 を順番に（ジオ＝ザグナス）/
--                       'lastTarget'＝モーションを流したときのボスの攻撃対象（直前の行動の相手。ゴルマーグ）
--   aim         string  狙う位置。'body'（既定）＝相手の getAnimationPosition（ジオ＝ザグナス）/ 'feet'＝相手の位置（ゴルマーグ）
--   orbitType   number  addOrbitSystem の type（既定 1）
--   loop        bool    弾の飛ぶアニメをループさせる（既定 false。アニメが飛ぶ時間より短いゴルマーグは true）
--   land        bool    相手の高さ＋10 まで降りたら items の land のアニメにする（既定 false。ゴルマーグは true）
--   condition   table   弾に付ける condition { id, type, value, time, icon }（任意。ゴルマーグは -12, 35, 0, 25, 0）
--   items       table   { [名前] = { anim = 飛ぶアニメ, hitEnd = 当たったときのアニメ（setEndAnimationName）,
--                         land = 着地のアニメ, skill = ActiveSkill 番号, hits = 当たる数（既定 1） } }
--   events      table   { [spine イベント] = { 投げる物の名前, ... } }。そのイベントで、並べた中から1つを選んで投げる
--   motions     table   ThrowLob が選ぶモーション { { anim = アニメ, weight = 重み（既定 1）, track = トラック（既定 1）,
--                       needTarget = true で、相手がいないときは流さない（pick = 'lastTarget'） }, ... }
--   destroyEvent string 弾が消えるときの spine イベント（既定 'onDestroy'。land の一覧から外す）
--
-- Action:
--   ThrowLob{}                     motions から重みで1つ選んで流す（ホストが決めて配る）
--   ThrowLob{ motion = 'goblin_attack' }  そのモーションに決めて流す
--
-- @example ジオ＝ザグナス（10 秒ごとに、毒瓶 50% ／ 斧・骨・鉄球 50%）
--     boss:add(Lob{
--         items = { ax = { anim = 'goblin_ax', hitEnd = 'goblin_axEnd', skill = 7 },
--                   poison = { anim = 'goblin_poison', hitEnd = 'goblin_poison_dusty', skill = 8 } },
--         events = { lunchPoisonGrenade = { 'poison' }, lunchOther = { 'ax' } },
--         motions = { { anim = 'goblin_attack', weight = 50 }, { anim = 'goblin_attack2', weight = 50 } },
--     })
--     boss:add(Interval{ seconds = 10, actions = { ThrowLob{} } })
------
local _NAME = 'summoner.Choreo.Components.Lob'
local _G = _G

local Events = require('summoner.Choreo.Events')
local Action = require('summoner.Choreo.Action')
local Sync = require('summoner.Choreo.Components.Sync')
local Random = require('summoner.Random')

local CHANNEL = 'lob'
local LCG_MOD = 2147483647          -- Park-Miller（倍精度の整数演算で端末によらず同じ値になる範囲）
local LCG_MUL = 16807
local SEED_MAX = 9999

local function playerUnit(index)
    if index == nil or index < 0 then
        return nil
    end
    return megast.Battle:getInstance():getTeam(true):getTeamUnit(index)
end

-- 配る値: 種 * 100 + (相手の枠 + 1) * 10 + (モーションの番号 - 1)。相手なしは枠 -1
local function pack(seed, targetIndex, motionIndex)
    return seed * 100 + ((targetIndex or -1) + 1) * 10 + (motionIndex - 1)
end

local function unpack3(value)
    value = math.floor(tonumber(value) or 0)
    local motionIndex = value % 10 + 1
    local targetIndex = math.floor(value / 10) % 10 - 1
    local seed = math.floor(value / 100)
    return seed, targetIndex, motionIndex
end

-- 種から次の値を出す（全端末で同じ順に同じ値）
local function nextRandom(self)
    local s = self._lobRand or 1
    s = (s * LCG_MUL) % LCG_MOD
    if s == 0 then
        s = 1
    end
    self._lobRand = s
    return s
end

local makeLob

local Lob = setmetatable({}, {
    __call = function(_, config) return makeLob(config) end
})

function makeLob(config)
    config = config or {}
    local bone = config.bone or 'gobul_top'
    local flight = config.flight or {}
    local flightTime = flight.time or 3
    local flightHeight = flight.height or 400
    local flightJumps = flight.jumps or 1
    local pickMode = config.pick or 'rotate'
    local aim = config.aim or 'body'
    local orbitType = config.orbitType or 1
    local items = config.items or {}
    local events = config.events or {}
    local motions = config.motions or {}
    local destroyEvent = config.destroyEvent or 'onDestroy'

    local component = { name = 'Lob' }

    local function onLoad(self, event)
        self._lob = config
        self._lobRand = 1
        self._lobTarget = -1
        self._lobRotate = 0
        self._lobLastTarget = -1
        self._lobFlying = {}
    end

    -- モーションを流す（ホストは決めたその場で、ゲストは受信で）
    local function start(self, value)
        local seed, targetIndex, motionIndex = unpack3(value)
        local m = motions[motionIndex]
        if m == nil then
            return
        end
        self._lobRand = seed > 0 and seed or 1
        self._lobTarget = targetIndex
        self.unit:takeAnimation(m.track or 1, m.anim, false)
    end

    local function resolveTarget(self)
        if pickMode == 'lastTarget' then
            return playerUnit(self._lobTarget)
        end
        -- rotate: 枠 0〜3 を順番に。空き枠は飛ばす（4 枠とも空なら投げない）
        local t = nil
        local tries = 0
        while tries < 4 and t == nil do
            t = playerUnit(self._lobRotate % 4)
            self._lobRotate = self._lobRotate + 1
            tries = tries + 1
        end
        return t
    end

    local function spawn(self, item)
        local t = resolveTarget(self)
        if t == nil then
            return
        end
        local unit = self.unit
        local orbit = unit:addOrbitSystem(item.anim, orbitType)
        if orbit == nil then
            return
        end
        if config.loop then
            orbit:takeAnimation(0, item.anim, true)
        end
        orbit:setHitCountMax(item.hits or 1)
        orbit:setEndAnimationName(item.hitEnd or '')
        local c = config.condition
        if c ~= nil then
            orbit:getTeamUnitCondition():addCondition(c.id, c.type, c.value or 0, c.time or 99999, c.icon or 0)
        end
        if item.skill ~= nil then
            orbit:setActiveSkill(item.skill)
        end
        local sk = unit:getSkeleton()
        orbit:setPosition(unit:getPositionX() + sk:getBoneWorldPositionX(bone),
                          unit:getPositionY() + sk:getBoneWorldPositionY(bone))
        local tx, ty
        if aim == 'feet' then
            tx, ty = t:getPositionX(), t:getPositionY()
        else
            tx, ty = t:getAnimationPositionX(), t:getAnimationPositionY()
        end
        LuaUtilities.runJumpTo(orbit, flightTime, tx, ty, flightHeight, flightJumps)
        if config.land and item.land ~= nil then
            table.insert(self._lobFlying, { orbit = orbit, landY = ty + 10, anim = item.land, frame = 0 })
        end
    end

    local function onRun(self, event)
        local ev = event.spineEvent
        if ev == destroyEvent then
            -- 消える弾を一覧から外す（event.unit は弾）
            local flying = self._lobFlying
            if flying ~= nil then
                for i = #flying, 1, -1 do
                    if flying[i].orbit == event.unit then
                        table.remove(flying, i)
                    end
                end
            end
            return
        end
        local names = events[ev]
        if names == nil then
            return
        end
        if type(names) == 'string' then
            names = { names }
        end
        if #names == 0 then
            return
        end
        local name = names[(nextRandom(self) % #names) + 1]
        local item = items[name]
        if item ~= nil then
            spawn(self, item)
        end
    end

    -- 着地（相手の高さ＋10 まで降りた）で着地のアニメにする（原典 bulletControll。最初のフレームは見ない）
    local function onUpdate(self, event)
        local flying = self._lobFlying
        if flying == nil or #flying == 0 then
            return
        end
        for i = #flying, 1, -1 do
            local f = flying[i]
            f.frame = f.frame + 1
            if f.frame > 1 and f.orbit:getPositionY() <= f.landY then
                table.remove(flying, i)
                f.orbit:takeAnimation(0, f.anim, false)
            end
        end
    end

    -- 直前の行動の相手を覚える（pick = 'lastTarget'。原典 BeforetargetUnitIndex）
    local function onAction(self, event)
        local unit = event.unit or self.unit
        local t = unit.getTargetUnit ~= nil and unit:getTargetUnit() or nil
        if t ~= nil then
            self._lobLastTarget = t:getIndex()
        end
    end

    -- ボスが倒れたら、残っている弾を着地のアニメにする（原典 suesideShot）
    local function onDead(self, event)
        local flying = self._lobFlying
        self._lobFlying = {}
        if flying == nil then
            return
        end
        for i = 1, #flying do
            local f = flying[i]
            f.orbit:stopAllActions()
            f.orbit:takeAnimation(0, f.anim, false)
        end
    end

    local function onWaveEnd(self, event)
        self._lobFlying = {}
    end

    function component.initialize(dispatcher)
        local cnt = 0
        for _, n in ipairs(dispatcher.components) do
            if n == 'Lob' then cnt = cnt + 1 end
        end
        assert(cnt <= 1, 'Choreo: Lob を2回 add しています（items・events・motions は1つにまとめる）')
        if not dispatcher:hasComponent('Sync') then
            dispatcher:add(Sync.create())
        end
        dispatcher:openChannel(CHANNEL, start)
        dispatcher:addEventListener(Events.OnLoad, onLoad)
        dispatcher:addEventListener(Events.OnTimeline, onRun)
        dispatcher:addEventListener(Events.OnUpdate, onUpdate)
        dispatcher:addEventListener(Events.OnAttackCommit, onAction)
        dispatcher:addEventListener(Events.OnSmashCommit, onAction)
        dispatcher:addEventListener(Events.OnDrop, onDead)
        dispatcher:addEventListener(Events.OnWaveEnd, onWaveEnd)
    end

    return component
end

------
-- ThrowLob: 投げるモーションを流す（ホストが決めて全端末へ配る）
--   motion  string  (任意) motions の anim。省略時は motions から重みで選ぶ
-- ⚠ ホストだけが動く。Lob が無いときは何もしない。
------
Lob.Throw = Action.define('ThrowLob', function(a, d, e)
    if not d.isHostPlayer then
        return
    end
    local config = d._lob
    if config == nil then
        return
    end
    local motions = config.motions or {}
    if #motions == 0 then
        return
    end
    local index = nil
    local wanted = a.motion or a[1]
    if wanted ~= nil then
        for i = 1, #motions do
            if motions[i].anim == wanted then
                index = i
                break
            end
        end
    else
        local weights = {}
        for i = 1, #motions do
            weights[i] = motions[i].weight or 1
        end
        index = Random.sampleWeighted(weights)
    end
    if index == nil or index > 10 then
        return
    end
    local targetIndex = -1
    if (config.pick or 'rotate') == 'lastTarget' then
        targetIndex = d._lobLastTarget or -1
        if targetIndex >= 0 and playerUnit(targetIndex) == nil then
            targetIndex = -1
        end
    end
    if motions[index].needTarget and targetIndex < 0 and (config.pick or 'rotate') == 'lastTarget' then
        return
    end
    local seed = Random.range(1, SEED_MAX + 1)
    d:hostDecide(CHANNEL, pack(seed, targetIndex, index))
end)

_G.package.loaded[_NAME] = Lob
return Lob
