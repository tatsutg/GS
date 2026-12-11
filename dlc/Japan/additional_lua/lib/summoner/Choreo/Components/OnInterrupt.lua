------
-- summoner.Choreo.Components.OnInterrupt
--
-- 行動が途中で止まったとき: 指定した通常攻撃・奥義が出てから撃ち終わるまでの間に、ボスが怯む（気絶・麻痺もここ）・
-- 行動できない状態異常（氷結など）になる・ブレイクする・倒れると、actions を 1 回実行する。
-- 技の途中で味方に付けた状態異常（掴む前の気絶など）を、技が止まったときに外す用。
-- 出典: unit/500841013.lua（巨大シーリア）の takeDamage → glabEnd（技が止まったら掴んだ相手の気絶を外す）。
--   C++: 気絶・麻痺・宝箱化が付くと TeamUnit::takeDamage（Lua の takeDamage）が来る。氷結は TeamUnit::takeDamage が先頭で戻り、
--   Lua には何も来ない（TeamUnitCondition の付与時の処理）ので、update で summoner.Choreo.Status を見る。
--
-- 設定:
--   attack   list         見る通常攻撃の番号（Attack・ForceAttack の番号）
--   smash    list         見る奥義の番号（Smash・UseSkill の番号）
--   actions  Action|list  止まったときに 1 回（全端末）。event = { unit, name = 'OnInterrupt', kind = 'attack' | 'smash', index,
--                         reason = 'damage' | 'status' | 'break' | 'dead' }
--
-- 窓: その行動が成立した（takeAttack@commit / takeSkill@commit）ときに開き、次の待機・戻り・行動（takeIdle・takeBack・
--   takeAttack・takeSkill）で閉じる（撃ち終わった）。閉じる前に止まったら actions を実行して閉じる。
--   待機などが来たときにボスが行動できない状態異常なら、止まったとみなす。
-- ⚠ update を使うため boss version >= 1.1。
-- ⚠ 各端末で行う（怯み・状態異常・ブレイクは全端末で同じ）。1 体に何個でも置ける（窓の状態は OnInterrupt ごと）。
--
-- @example グロイツの刺す奥義（7）: 技が止まったら、stun のイベントで味方全員に付けた気絶を外す
--     boss:add(OnInterrupt{ smash = { 7 }, actions = {
--         RemoveBuff{ target = Targeting{ side = 'player', pick = 'all' }, id = 501771313 } } })
------
local _NAME = 'summoner.Choreo.Components.OnInterrupt'
local _G = _G

local Events = require('summoner.Choreo.Events')
local Action = require('summoner.Choreo.Action')
local Status = require('summoner.Choreo.Status')

local seq = 0

local function toSet(list)
    local set = {}
    if type(list) == 'number' then
        set[list] = true
        return set
    end
    for _, v in ipairs(list or {}) do
        set[v] = true
    end
    return set
end

local function OnInterrupt(config)
    config = config or {}
    local attacks = toSet(config.attack)
    local smashes = toSet(config.smash)
    local actions = config.actions
    seq = seq + 1
    local key = '_onInterrupt' .. seq    -- 窓（{ kind, index }。閉じていれば nil）

    local component = { name = 'OnInterrupt' }

    local function onLoad(self, event)
        self[key] = nil
    end

    local function interrupt(self, reason)
        local w = self[key]
        if w == nil then
            return
        end
        self[key] = nil
        if actions ~= nil then
            Action.runActions(self, { unit = self.unit, name = 'OnInterrupt', kind = w.kind, index = w.index, reason = reason },
                              actions)
        end
    end

    -- 次の待機・戻り・行動が来た: 撃ち終わった（ボスが行動できない状態異常なら止まった）
    local function onNext(self, event)
        if self[key] == nil then
            return
        end
        if Status.isStopped(event.unit or self.unit) then
            interrupt(self, 'status')
            return
        end
        self[key] = nil
    end

    local function onAttackCommit(self, event)
        if attacks[event.index] then
            self[key] = { kind = 'attack', index = event.index }
        end
    end

    local function onSmashCommit(self, event)
        if smashes[event.index] then
            self[key] = { kind = 'smash', index = event.index }
        end
    end

    local function onUpdate(self, event)
        if self[key] ~= nil and Status.isStopped(event.unit or self.unit) then
            interrupt(self, 'status')
        end
    end

    local function interruptOn(reason)
        return function(self, event)
            interrupt(self, reason)
        end
    end

    function component.initialize(dispatcher)
        dispatcher:addEventListener(Events.OnLoad, onLoad)
        dispatcher:addEventListener(Events.OnAttack, onNext)
        dispatcher:addEventListener(Events.OnSmash, onNext)
        dispatcher:addEventListener(Events.takeIdle, onNext)
        dispatcher:addEventListener(Events.takeBack, onNext)
        dispatcher:addEventListener(Events.OnAttackCommit, onAttackCommit)
        dispatcher:addEventListener(Events.OnSmashCommit, onSmashCommit)
        dispatcher:addEventListener(Events.OnUpdate, onUpdate)
        dispatcher:addEventListener(Events.takeDamage, interruptOn('damage'))
        dispatcher:addEventListener(Events.takeBreake, interruptOn('break'))
        dispatcher:addEventListener(Events.OnDrop, interruptOn('dead'))
    end

    return component
end

_G.package.loaded[_NAME] = OnInterrupt
return OnInterrupt
