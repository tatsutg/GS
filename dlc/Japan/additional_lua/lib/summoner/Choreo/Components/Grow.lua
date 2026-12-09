------
-- summoner.Choreo.Components.Grow
--
-- 大きさ（サイズ）を持ち、時間と被弾で大きくなり、指定の状態異常を付けられると小さくなる敵（レキュオン）。
-- 毎フレーム spine の setScale にサイズを入れる。サイズは動的値 { size = true, per = N } で読める
-- （サイズ比例のバフ・Advance の attackRange など）。攻撃・奥義のたびに onAttack を走らせ（バフの掛け直し）、
-- サイズが最大のときは Advance の攻撃の時間に、通常攻撃の代わりに atMax を走らせる（奥義など）。
-- 出典: unit/501491111.lua（レキュオン 2019）
--   start の getSkeleton():setScale(1)・setAutoZoder(false)・setLocalZOrder(9000 + index)／
--   update の growthWithTime（GROWTH_RATE_PAR_SEC × deltaTime・最大 MAX_SIZE）と getSkeleton():setScale(サイズ)／
--   takeDamageValue（氷結でなければ GROWTH_RATE_BY_ATTACK）／
--   takeFreeze（サイズ × SHRINK_RATE_BY_FREEZE・最小 1。KNOCK_BACK_DISTANCE_BY_FREEZE × サイズ ÷ MAX_SIZE ＋ 乱数 0〜その 2 倍だけ下げる・
--   攻撃中の後退を止める）／attackManager の攻撃の前の addBuffs（値 = 500 × サイズ ÷ MAX_SIZE）。
--
-- ⚠ update / takeDamageValue / takeAttack@commit / takeSkill@commit を使うため version >= 1.1。
-- ⚠ 下げる・最大のときの差し替えは Advance と一緒に置いたときだけ効く（位置と攻撃の時間は Advance が持つ）。
-- ⚠ サイズは端末ごとに数える（被弾は各端末の takeDamageValue）。協力マルチでは端末で大きさがずれうる（出典と同じ）。
--
-- 設定:
--   max         number  最大サイズ（既定 8）。最初は 1
--   perSecond   number  1 秒ごとに増える量（既定 0）。バトルが動いている（kBattleState_active）間だけ増える
--   timeStopBy  table   { type, ... } この状態異常の間は時間で増えない（既定 なし＝出典どおり氷結中も増える）
--   perHit      number  被弾 1 回ごとに増える量（既定 0）。回避（isMiss）は数えない
--   hitStopBy   table   { type, ... } この状態異常の間は被弾で増えない（既定 氷結 96）
--   shrink      table   { status, rate, min, pushBack }
--                 status    状態異常 type か配列（既定 96）。付いた瞬間に縮む（付いている間は 1 回だけ）
--                 rate      掛ける率（既定 0.7）
--                 min       これより小さくしない（既定 1）
--                 pushBack  { perSize, randomRate } 縮んだ後のサイズ × perSize ＋ 乱数 0〜その randomRate 倍だけ下げる（Advance）
--   onAttack    Action 列  通常攻撃・奥義のたび（takeAttack@commit / takeSkill@commit・全端末）に走る（サイズ比例のバフの掛け直し）
--   atMax       Action 列  サイズが最大のとき、Advance の攻撃の時間（ホスト）に通常攻撃の代わりに走る（UseSkill など）
--   zOrder      number  （任意）localZOrder を zOrder ＋ index にして手前に描く（出典 9000）
--
-- @example
--     boss:add(Grow{ max = 8, perSecond = 7 / 120, perHit = 0.05,
--                    shrink = { status = 96, rate = 0.7, pushBack = { perSize = 150 / 8, randomRate = 2 } },
--                    onAttack = { AttachBuff{ id = 501491, type = 17, value = { size = true, per = 100 }, time = 9999999, icon = 26 } },
--                    atMax = { UseSkill{ index = 3 } } })
--     boss:add(Advance{ speed = 5, maxX = 300, minX = -300, attackEvery = 5, attackRange = { size = true, per = 150 } })
------
local _NAME = 'summoner.Choreo.Components.Grow'
local _G = _G

local Events = require('summoner.Choreo.Events')
local Action = require('summoner.Choreo.Action')
local Random = require('summoner.Random')

local DEFAULT_MAX = 8
local DEFAULT_HIT_STOP = { 96 }      -- 氷結
local DEFAULT_SHRINK_STATUS = { 96 }

local function asList(v, default)
    if v == nil then return default end
    if type(v) == 'number' then return { v } end
    return v
end

local function hasStatus(unit, types)
    if types == nil or #types == 0 then return false end
    local cond = unit:getTeamUnitCondition()
    for i = 1, #types do
        if cond:findConditionWithType(types[i]) ~= nil then
            return true
        end
    end
    return false
end

local function Grow(config)
    config = config or {}
    local max = config.max or DEFAULT_MAX
    local perSecond = config.perSecond or 0
    local timeStopBy = asList(config.timeStopBy, {})
    local perHit = config.perHit or 0
    local hitStopBy = asList(config.hitStopBy, DEFAULT_HIT_STOP)
    local shrink = config.shrink
    local shrinkStatus = shrink ~= nil and asList(shrink.status, DEFAULT_SHRINK_STATUS) or nil
    local onAttack = config.onAttack
    local atMax = config.atMax
    local zOrder = config.zOrder
    assert(type(max) == 'number' and max >= 1, 'Choreo: Grow の max は 1 以上の数')

    local component = { name = 'Grow' }

    local function setSize(self, s)
        if s > max then s = max end
        if s < 1 then s = 1 end
        self._growSize = s
    end

    local function onLoad(self, event)
        local unit = event.unit or self.unit
        self._growSize = 1
        self._growShrunk = false
        unit:getSkeleton():setScale(1)
        if zOrder ~= nil then
            unit:setAutoZoder(false)
            unit:setLocalZOrder(zOrder + unit:getIndex())
        end
    end

    -- 縮む: サイズ × rate（min まで）。pushBack があれば Advance の位置を下げる。攻撃中の後退は止める
    local function shrinkNow(self)
        local s = self._growSize * (shrink.rate or 0.7)
        local floor = shrink.min or 1
        if s < floor then s = floor end
        setSize(self, s)
        local pb = shrink.pushBack
        if pb ~= nil and self.advancePushBack ~= nil then
            local dist = (pb.perSize or 0) * self._growSize
            local extra = 0
            local rate = pb.randomRate or 0
            if dist > 0 and rate > 0 then
                extra = Random.range(0, math.floor(dist * rate) + 1)
            end
            self:advancePushBack(dist + extra)
        end
        self._advanceRetreatSpeed = nil
    end

    local function onUpdate(self, event)
        local unit = event.unit
        local dt = event.deltaTime or 0
        if perSecond ~= 0 and megast.Battle:getInstance():getBattleState() == kBattleState_active
           and not hasStatus(unit, timeStopBy) then
            setSize(self, self._growSize + perSecond * dt)
        end
        if shrinkStatus ~= nil then
            local on = hasStatus(unit, shrinkStatus)
            if on and not self._growShrunk then
                self._growShrunk = true
                shrinkNow(self)
            elseif not on then
                self._growShrunk = false
            end
        end
        if zOrder ~= nil then
            unit:setLocalZOrder(zOrder + unit:getIndex())
        end
        unit:getSkeleton():setScale(self._growSize)
    end

    -- 被弾で大きくなる（回避と hitStopBy の間は数えない。ダメージは変えない）
    local function onDamage(self, event)
        if event.isMiss then return end
        if hasStatus(event.unit, hitStopBy) then return end
        setSize(self, self._growSize + perHit)
    end

    local function onCommit(self, event)
        Action.runActions(self, event, onAttack)
    end

    -- Advance の攻撃の時間（ホスト）に呼ばれる。最大なら atMax を走らせて通常攻撃を取りやめる
    component._advanceBeforeAttack = function(self, unit)
        if atMax == nil then return false end
        if (self._growSize or 1) < max - 0.000001 then return false end
        Action.runActions(self, { unit = unit }, atMax)
        return true
    end

    function component.initialize(dispatcher)
        dispatcher:addEventListener(Events.OnLoad, onLoad)
        dispatcher:addEventListener(Events.OnUpdate, onUpdate)
        if perHit ~= 0 then
            dispatcher:addEventListener(Events.takeDamageValue, onDamage)
        end
        if onAttack ~= nil then
            dispatcher:addEventListener(Events.OnAttackCommit, onCommit)
            dispatcher:addEventListener(Events.OnSmashCommit, onCommit)
        end
    end

    return component
end

_G.package.loaded[_NAME] = Grow
return Grow
