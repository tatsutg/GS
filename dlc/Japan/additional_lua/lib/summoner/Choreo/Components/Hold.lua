------
-- summoner.Choreo.Components.Hold
--
-- 掴み: HoldStart Action で相手を決めて掴み、掴んでいる間は毎 update で相手をボスのボーンの位置に置き続け、
-- HoldEnd Action で放す。掴んでいる相手は Targeting の pick: held、掴んでいない相手は pick: notHeld で選べるので、
-- spine のイベントごと（注入 1 回ごと）に、掴んでいる相手へ好きな Action を書ける。
-- 出典: enemy/2004346.lua（大炎の遺跡 第15層）・unit/501771313.lua ほか グロイツの checkTarget / holdStart / holdKeep / holdEnd、
--       unit/500841013.lua（巨大シーリア）の tryGlab / execGlab / updateGlab / glabEnd / takeDamage。
--
-- @example グロイツ（何体でも掴み、原典の式で置く）
--     boss:add(Hold{ bone = 'HOOK' })
--     boss:add(Timeline{
--         holdStart = { HoldStart{}, RemoveBuff{ target = Targeting{ side = 'player', pick = 'notHeld' }, id = 501771313 } },
--         first     = { FixedDamage{ rate = 0.03, target = Targeting{ side = 'player', pick = 'held' }, log = true } },
--         holdEnd   = { HoldEnd{} },
--     })
-- @example 巨大シーリア（ランダムな 1 体に気絶を付けて持ち、相手の MAIN を DAMAGEAREA に合わせる）
--     boss:add(Hold{ bone = 'DAMAGEAREA', align = 'main', zOrder = 10000,
--         target = Targeting{ side = 'player', pick = 'random' },
--         hold = { id = -10, type = 89, value = 1, time = 14, icon = 0 } })
--     boss:add(Timeline{ glabStart = { HoldStart{} }, glabEnd = { HoldEnd{} } })
--
-- 設定:
--   bone      string     相手を置くボスのボーン（既定 'HOOK'）
--   align     string     置き方。'formula'（既定）＝ボスの位置 ＋ ボーンのワールド位置（x は xRate 倍）＋ 枠番号 × step（原典 holdKeep）／
--                        'main'＝相手の MAIN をボーンに合わせる。横は相手のノード、高さは相手のスケルトンをずらす（原典 updateGlab。Grab と同じ）
--   xRate     number     align = 'formula' のとき、ボーンの x に掛ける値（既定 0.5。原典の xb/2）
--   step      number     align = 'formula' のとき、枠番号 × step だけ x・y をずらす（既定 5。原典の 5*i）
--   zOrder    number     掴んでいる間、毎 update でボスの描画順をこの値にし、相手をボス＋1 にする（原典 updateGlab の setZOrder(10000)）。
--                        省略で変えない（放した後はエンジンの自動の描画順に戻る）
--   target    Targeting  掴む相手（既定 { side = 'player', pick = 'highestHP', absolute = true }＝今の HP が一番高い味方。原典 2004346 の checkTarget）。
--                        列を返す Targeting（ties・all など）なら全員を掴む。HoldStart の target で、その回だけ変えられる
--   hold      table|false  掴んでいる間、相手に付ける condition（{ id, type, value, time, icon }）。掴んだときに付け、放すと外す（各端末）。
--                        既定 false（付けない）
--   onRelease Action|list  放したとき（全端末）。放す前に走るので pick: held は掴んでいた相手。event.reason は
--                        'end'（HoldEnd）/ 'damage'（怯み。気絶・麻痺もここ）/ 'status'（行動できない状態異常。氷結など）/
--                        'break' / 'idle'（待機）/ 'action'（次の通常攻撃・奥義）/ 'item'（装備）/ 'dead'
--
-- 同期: 掴む相手はホストが HoldStart で決め、Sync チャンネルで配る（枠番号のビットの和）。ゲストは受信して掴む。
--   hold の condition は、ホストは決めたその場で、ゲストは受信したときに付ける。相手を置くのは各端末（spine のイベントとボーンは全端末で同じ）。
-- 放す: HoldEnd のほか、ボスの次の行動（通常攻撃・奥義・装備）・待機・怯み・ブレイク・倒れたとき、
--   ボスに行動できない状態異常（気絶・麻痺・氷結・宝箱化。summoner.Choreo.Status）が付いているのを update で見つけたとき。
--   原典は holdEnd・glabEnd・takeDamage などだけで、技が途中で止まると掴んだまま・気絶させたままになることがある。
--   氷結は C++ の TeamUnit::takeDamage が先頭で戻るので Lua の takeDamage が来ず、放す spine のイベントも来ないため、update で見つける。
--   放すと hold の condition を外す。放した相手の位置は Lua で戻さない（engine が相手の次の行動で元の位置へ戻す。
--   align = 'main' でずらしたスケルトンは engine の重力で地面へ落ちる）。
-- ⚠ update と takeBreake を使うため version >= 1.3。
-- ⚠ ゲストは配信が届くまで掴んでいない（held が空）。HoldStart と同じイベントに書いた held / notHeld の Action は、ゲストでは配信の前に走る。
--   掴んだ相手にすぐ付けたいものは hold に書く（ゲストでも受信したときに付く）。
------
local _NAME = 'summoner.Choreo.Components.Hold'
local _G = _G

local Events = require('summoner.Choreo.Events')
local Action = require('summoner.Choreo.Action')
local Targeting = require('summoner.Choreo.Targeting')
local Status = require('summoner.Choreo.Status')
local Sync = require('summoner.Choreo.Components.Sync')

local CHANNEL = 'holdPick'
local MAX_INDEX = Targeting.MAX_INDEX

local makeHold

local Hold = setmetatable({}, {
    __call = function(_, config) return makeHold(config) end
})

local function battle()
    return megast.Battle:getInstance()
end

-- 枠番号の集合（枠番号 => true）を、ビットの和にして配る
local function encode(set)
    local v = 0
    for i = 0, MAX_INDEX do
        if set[i] then
            v = v + 2 ^ i
        end
    end
    return v
end

local function decode(value)
    local set = {}
    local v = math.floor(tonumber(value) or 0)
    for i = 0, MAX_INDEX do
        if v % 2 == 1 then
            set[i] = true
        end
        v = math.floor(v / 2)
    end
    return set
end

local function removeByID(unit, id)
    local cond = unit:getTeamUnitCondition()
    local c = cond:findConditionWithID(id)
    local guard = 0
    while c ~= nil and guard < 10 do
        cond:removeCondition(c)
        c = cond:findConditionWithID(id)
        guard = guard + 1
    end
end

-- 掴んでいる相手で、生きているもの（枠の順）
local function heldUnits(self)
    local list = {}
    local team = battle():getTeam(true)
    for i = 0, MAX_INDEX do
        if self._holdTargets[i] then
            local u = team:getTeamUnit(i)
            if u ~= nil then
                list[#list + 1] = u
            end
        end
    end
    return list
end

-- 放す: onRelease を走らせ（pick: held は掴んでいた相手）、hold の condition を外す
local function release(self, reason)
    if not self._holding then
        return
    end
    if self._holdOnRelease ~= nil then
        Action.runActions(self, { unit = self.unit, name = 'OnHoldRelease', reason = reason }, self._holdOnRelease)
    end
    local c = self._holdCondition
    if c then
        local list = heldUnits(self)
        for i = 1, #list do
            removeByID(list[i], c.id)
        end
    end
    self._holdTargets = {}
    self._holding = false
end

-- 掴む（ホストは決めたその場で、ゲストは受信で）。掴んでいたら先に放す。hold の condition を付ける
local function grab(self, set)
    if self._holding then
        release(self, 'end')
    end
    self._holdTargets = set
    self._holding = true
    local c = self._holdCondition
    if c then
        local list = heldUnits(self)
        for i = 1, #list do
            list[i]:getTeamUnitCondition():addCondition(c.id, c.type, c.value or 0, c.time or 99999, c.icon or 0)
        end
    end
end

function makeHold(config)
    config = config or {}
    local bone = config.bone or 'HOOK'
    local alignMain = config.align == 'main'
    local xRate = config.xRate or 0.5
    local step = config.step or 5
    local zOrder = config.zOrder
    local target = config.target or { side = 'player', pick = 'highestHP', absolute = true }
    if type(target) == 'table' and target.__choreoTargeting ~= true then
        target = Targeting(target)
    end
    local hold = config.hold
    if hold == false then
        hold = nil
    end
    local component = { name = 'Hold' }

    local function onLoad(self, event)
        self._holdTargetSpec = target
        self._holdCondition = hold
        self._holdOnRelease = config.onRelease
        self._holdTargets = {}
        self._holding = false
    end

    -- 掴んでいる相手をボーンの位置に置く（原典 holdKeep / updateGlab）。ボスが行動できない状態異常なら放す
    local function onUpdate(self, event)
        if not self._holding then
            return
        end
        local unit = event.unit or self.unit
        if unit == nil or unit == false then
            return
        end
        if Status.isStopped(unit) then
            release(self, 'status')
            return
        end
        local sk = unit:getSkeleton()
        local bx = sk:getBoneWorldPositionX(bone)
        local by = sk:getBoneWorldPositionY(bone)
        if zOrder ~= nil then
            unit:setZOrder(zOrder)
        end
        local team = battle():getTeam(true)
        for i = 0, MAX_INDEX do
            if self._holdTargets[i] then
                local u = team:getTeamUnit(i)
                if u ~= nil then
                    if alignMain then
                        local ts = u:getSkeleton()
                        u:setPosition(unit:getPositionX() + bx - ts:getBoneWorldPositionX('MAIN'), u:getPositionY())
                        ts:setPosition(0, unit:getPositionY() + by - u:getPositionY() - ts:getBoneWorldPositionY('MAIN'))
                    else
                        u:setPosition(unit:getPositionX() + bx * xRate + step * i, unit:getPositionY() + by + step * i)
                    end
                    if zOrder ~= nil then
                        u:setZOrder(zOrder + 1)
                    end
                end
            end
        end
    end

    local function releaseOn(reason)
        return function(self, event)
            release(self, reason)
        end
    end

    function component.initialize(dispatcher)
        if not dispatcher:hasComponent('Sync') then
            dispatcher:add(Sync.create())
        end
        dispatcher:openChannel(CHANNEL, function(self, value)
            grab(self, decode(value))
        end)
        dispatcher:addEventListener(Events.OnLoad, onLoad)
        dispatcher:addEventListener(Events.OnUpdate, onUpdate)
        dispatcher:addEventListener(Events.takeDamage, releaseOn('damage'))
        dispatcher:addEventListener(Events.takeBreake, releaseOn('break'))
        dispatcher:addEventListener(Events.takeIdle, releaseOn('idle'))
        dispatcher:addEventListener(Events.takeCastItem, releaseOn('item'))
        dispatcher:addEventListener(Events.OnAttackCommit, releaseOn('action'))
        dispatcher:addEventListener(Events.OnSmashCommit, releaseOn('action'))
        dispatcher:addEventListener(Events.OnDrop, releaseOn('dead'))
    end

    return component
end

-- HoldStart: 掴む相手を決めて掴む（ホストが決めて配る。ゲストは受信を待つ）
--   target: その回だけの掴む相手（既定は Hold の target）
Hold.Start = Action.define('HoldStart', function(a, d, e)
    if not d.isHostPlayer then
        return
    end
    local spec = a.target or d._holdTargetSpec
    if spec == nil then
        return
    end
    local t = spec:resolve(d, e)
    local set = {}
    if t ~= nil then
        if type(t) == 'table' and t.getIndex == nil then
            for i = 1, #t do
                set[t[i]:getIndex()] = true
            end
        else
            set[t:getIndex()] = true
        end
    end
    grab(d, set)
    d:broadcast(CHANNEL, encode(set))
end)

-- HoldEnd: 放す（全端末。spine のイベントは全端末で同じ）
Hold.End = Action.define('HoldEnd', function(a, d, e)
    release(d, 'end')
end)

_G.package.loaded[_NAME] = Hold
return Hold
