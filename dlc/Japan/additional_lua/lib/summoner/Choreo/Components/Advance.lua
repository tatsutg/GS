------
-- summoner.Choreo.Components.Advance
--
-- 少しずつ前（右。味方のいる側）へ進む敵。行動の入口（excuteAction）を取り消して C++ には動かさせず、
-- update ごとに自分で持つ X を進めて書き戻す。気絶・麻痺・氷結とひるみの間は止まり、
-- attackEvery 秒ごとにその場で通常攻撃し、被弾すると下がる。
-- 出典: unit/502041311.lua（モキュキュキュオン）・unit/501441311.lua（モキュオン）の
--   excuteAction（takeFront で歩きのアニメを流し、state を none に戻して C++ の移動を止める）・
--   update（X を Lua で持って setPositionX で書き戻す・止まる状態の判定・一定間隔の takeAttack）・
--   takeDamageValue（魔法のヒットで下がる。クリティカルは多め）。
--   speedRandom・attackRange・retreat は unit/501491111.lua（レキュオン 2019）の speedControl（1 秒ごとに Random.range(0,20)）・
--   attackManager（sarchNearUnitDistance < attackRange × サイズ なら攻撃、外れなら 1 秒後）・
--   run の backStart / backEnd（BACK_DISTANCE_WHEN_ATTACK×2 ＋ 乱数 0〜同じだけ の速さで下がる。takeDamage で止める）。
--
-- ⚠ update / takeDamageValue を使うため version >= 1.1。
-- ⚠ X は Lua の小数で持つ。getPositionX は int を返すので、毎フレーム読み直すと 1 フレームぶんの前進が切り捨てられて進まない。
-- ⚠ 動き出すのは、wave が動いている（kBattleState_active）間で、登場の動き（kUnitState_in）が終わった最初の update。
--   その時点の X が起点になる。
-- ⚠ 攻撃はホストが takeAttack(1) を呼ぶだけ。番号は Attack の抽選で決まる（Attack が無ければ 1 番）。
--   通常攻撃のダメージは attack_delay（とモーションの長さの大きい方）が倍率に掛かるので、
--   攻撃を止めるつもりで SetAttackDelay を大きな値にしない。
-- ⚠ 行動の入口を取り消すので、C++ は自分から攻撃も移動もしない。行動の入口を使う部品（Stance など）と一緒に置かない。
--   満タンの奥義（ボス）は行動の入口を通らずに出る。
-- ⚠ 位置は各端末が自分で動かす。下がるのは、その端末で計算したヒット（takeDamageValue）だけなので、
--   協力マルチでは端末によって位置がずれうる（出典の作りも同じ）。
--
-- 設定:
--   speed        number  1 秒あたりに進む量（既定 5）。SetAdvanceSpeed で変えられる
--   maxX         number  進める上限の X（battlefield の座標。省略で上限なし）
--   minX         number  下がれる下限の X（省略で下限なし）。範囲の外にいるときは、それより外へは動かさない（範囲へ引き戻しはしない）
--   attackEvery  number  この秒数ごとに、その場で通常攻撃する（省略で攻撃しない）。止まっている間は数えない。
--                        攻撃・奥義の最中に時間が来たら、終わって歩きに戻ったときに撃つ
--   stopBy       table   { status = { type, ... } } この状態異常の間は止まる（既定 気絶 89・麻痺 91・氷結 96。
--                        { status = {} } で止まらない）。ひるみ（kUnitState_damage）の間はいつも止まる
--   pushBack     table   被弾で下がる量の規則の配列（上から見て最初に合う 1 つ。規則 1 つなら配列にしなくてよい）:
--                  attribute      'magic' | 'physical'（2 | 1 も可。省略で種別を問わない。物魔両方の技はどちらにも合わない）
--                  value          通常のヒットで下がる量
--                  critical       クリティカルで下がる量（省略で value）
--                  superCritical  スーパークリティカルで下がる量（省略で critical）
--                与えたダメージが 0 のヒットでは下がらない（Defense より後に置くと、Defense で 0 にしたヒットも下がらない）
--   speedRandom  table   { min, max, every } every 秒（既定 1）ごとに min〜max の整数を引き直して速さに足す（最初の every 秒は 0）。
--                        止まっている間は数えない。乱数は端末ごと（位置も端末ごとなので出典と同じ）
--   attackRange  number|動的値  attackEvery の時間が来たとき、いちばん近い味方までの距離（味方の X − 自分の X）が
--                        これより小さいときだけ攻撃する。動的値は自分の dispatcher で解決する（{ size = true, per = 150 } で Grow のサイズ×150）
--   attackRetry  number  attackRange の外だったとき、次に見るまでの秒数（既定 1）
--   retreat      table   { startEvent, endEvent, speed, random } spine のイベント startEvent〜endEvent の間（攻撃のモーション中など）、
--                        1 秒あたり speed＋乱数 0〜random の速さで下がる（minX まで）。被弾（takeDamage）と止まる状態異常で止める
--
-- 攻撃の直前の口（ほかの Component 用）:
--   dispatcher._advanceBeforeAttack = function(self, unit) … end を置くと、attackEvery で攻撃するとき（ホスト）に先に呼ぶ。
--   true を返すと takeAttack を呼ばない（Grow がサイズ最大のときに奥義へ差し替える）。
--   self:advancePushBack(x) … x だけ下げる（Grow が氷結で縮んだときに使う）
--
-- Action:
--   SetAdvanceSpeed{ value | add }   進む速さを変える（add は今の速さに足す。負も可。下限 0）
--   PushBack{ x }                    x だけ下げる（負なら前へ）。minX / maxX で止める。動き出す前は何もしない
--
-- @example
--     boss:add(Advance{ speed = 5, maxX = 300, minX = -300, attackEvery = 5,
--                       pushBack = { { attribute = 'magic', value = 2, critical = 2.5, superCritical = 3 } } })
--     boss:add(Attack{ weights = { [1] = 50, [2] = 40, [3] = 10 } })
--     boss:add(Reraise{ times = 999999, actions = { SetHP{ rate = 1 }, PushBack{ 10 } } })   -- HP 0 で満タンに戻して 10 下げる
------
local _NAME = 'summoner.Choreo.Components.Advance'
local _G = _G

local Events = require('summoner.Choreo.Events')
local Action = require('summoner.Choreo.Action')
local Actions = require('summoner.Choreo.Actions')
local Random = require('summoner.Random')

local DEFAULT_SPEED = 5
local DEFAULT_STOP_STATUS = { 89, 91, 96 }   -- 気絶・麻痺・氷結

-- 歩いている間のヒットストップを受けない時間（出典の excuteAction と同じ値）
local IGNORE_HIT_STOP_TIME = 999999

-- getDamageAffectInfo().skillAttribute の値
local ATTRIBUTES = { physical = 1, magic = 2 }

-- x を dx だけ動かす。範囲の外にいるときは、その位置より外へは動かさない（範囲へ引き戻しはしない）
local function moveX(x, dx, minX, maxX)
    local nx = x + dx
    if dx > 0 and maxX ~= nil then
        local limit = math.max(maxX, x)
        if nx > limit then nx = limit end
    elseif dx < 0 and minX ~= nil then
        local limit = math.min(minX, x)
        if nx < limit then nx = limit end
    end
    return nx
end

local function hasStatus(unit, types)
    if #types == 0 then return false end
    local cond = unit:getTeamUnitCondition()
    for i = 1, #types do
        if cond:findConditionWithType(types[i]) ~= nil then
            return true
        end
    end
    return false
end

-- pushBack の規則を配列にそろえ、attribute を番号にする（綴りの誤りは読み込み時に止める）
local function normalizeRules(pushBack)
    if pushBack == nil then return nil end
    assert(type(pushBack) == 'table', 'Choreo: Advance の pushBack は表か表の配列')
    local rules = pushBack
    if rules[1] == nil then rules = { pushBack } end
    local out = {}
    for i = 1, #rules do
        local r = rules[i]
        local want = r.attribute
        if type(want) == 'string' then
            want = ATTRIBUTES[want]
            assert(want ~= nil, "Choreo: Advance の pushBack の attribute は 'magic' か 'physical'（" .. tostring(r.attribute) .. '）')
        end
        assert(want == nil or want == 1 or want == 2, 'Choreo: Advance の pushBack の attribute は 1（物理）か 2（魔法）')
        assert(type(r.value) == 'number', 'Choreo: Advance の pushBack の規則には value（下がる量）が要る')
        local critical = r.critical or r.value
        out[i] = {
            attribute = want,
            value = r.value,
            critical = critical,
            superCritical = r.superCritical or critical,
        }
    end
    return out
end

-- min〜max の整数（両端を含む）
local function randomInt(min, max)
    if max <= min then return min end
    return Random.range(min, max + 1)
end

-- いちばん近い味方までの距離（味方の X − 自分の X。味方がいなければ nil）。出典 501491111 の sarchNearUnitDistance
local function nearestPlayerDistance(unit)
    local team = megast.Battle:getInstance():getTeam(true)
    local myX = unit:getPositionX()
    local best = nil
    for i = 0, 7 do
        local t = team:getTeamUnit(i)
        if t ~= nil then
            local d = t:getPositionX() - myX
            if best == nil or d < best then
                best = d
            end
        end
    end
    return best
end

-- このヒットで下がる量（合う規則が無ければ 0）
local function pushAmount(rules, info)
    for i = 1, #rules do
        local r = rules[i]
        if r.attribute == nil or info.skillAttribute == r.attribute then
            if info.superCritical then
                return r.superCritical
            elseif info.critical then
                return r.critical
            end
            return r.value
        end
    end
    return 0
end

local makeAdvance

local Advance = setmetatable({}, {
    __call = function(_, config) return makeAdvance(config) end
})

function makeAdvance(config)
    config = config or {}
    local speed = config.speed or DEFAULT_SPEED
    local maxX = config.maxX
    local minX = config.minX
    local attackEvery = config.attackEvery
    local stopBy = config.stopBy or {}
    local stopStatus = stopBy.status or DEFAULT_STOP_STATUS
    local rules = normalizeRules(config.pushBack)
    local speedRandom = config.speedRandom
    local attackRange = config.attackRange
    local attackRetry = config.attackRetry or 1
    local retreat = config.retreat
    assert(type(speed) == 'number' and speed >= 0, 'Choreo: Advance の speed は 0 以上の数')
    assert(attackEvery == nil or (type(attackEvery) == 'number' and attackEvery > 0),
           'Choreo: Advance の attackEvery は正の数')
    assert(maxX == nil or minX == nil or minX <= maxX, 'Choreo: Advance の minX が maxX より大きい')
    assert(speedRandom == nil or (type(speedRandom.max) == 'number' and (speedRandom.every or 1) > 0),
           'Choreo: Advance の speedRandom には max（と正の every）が要る')
    assert(type(attackRetry) == 'number' and attackRetry > 0, 'Choreo: Advance の attackRetry は正の数')
    assert(retreat == nil or (retreat.startEvent ~= nil and retreat.endEvent ~= nil and type(retreat.speed) == 'number'),
           'Choreo: Advance の retreat には startEvent・endEvent・speed が要る')

    local component = { name = 'Advance' }

    -- start: per-instance 状態を初期化（前の戦闘の位置・速さを持ち越さない）
    local function onLoad(self, event)
        self._advanceSpeed = speed
        self._advanceMinX = minX
        self._advanceMaxX = maxX
        self._advanceX = nil            -- 動き出すまで nil
        self._advanceAttackTimer = 0
        self._advanceSpeedAdd = 0       -- speedRandom の上乗せ（最初の every 秒は 0）
        self._advanceRandomTimer = 0
        self._advanceRetreatSpeed = nil -- retreat の区間の間だけ数（下がる速さ）
    end

    -- 行動の入口: 止まる状態異常の間は何もしない。それ以外は歩きのアニメ（front）を流し、
    -- state を none に戻して C++ に移動させない。どちらも C++ の続き（攻撃・移動の判断）は取り消す
    local function onAction(self, event)
        local unit = event.unit
        if not hasStatus(unit, stopStatus) then
            unit.m_IgnoreHitStopTime = IGNORE_HIT_STOP_TIME
            unit:takeFront()
            unit:setUnitState(kUnitState_none)
        end
        event:prevent()
    end

    local function onUpdate(self, event)
        local unit = event.unit
        if self._advanceX == nil then
            if megast.Battle:getInstance():getBattleState() ~= kBattleState_active then return end
            if unit:getUnitState() == kUnitState_in then return end
            self._advanceX = unit:getPositionX()
        end
        unit:getSkeleton():setPosition(0, 0)

        -- ひるみ・止まる状態異常の間は、位置を留めるだけ（攻撃の時間も数えない。攻撃中の後退も止める）
        if unit:getUnitState() == kUnitState_damage or hasStatus(unit, stopStatus) then
            self._advanceRetreatSpeed = nil
            unit:setPositionX(self._advanceX)
            return
        end

        local dt = event.deltaTime or 0
        if speedRandom ~= nil then
            local every = speedRandom.every or 1
            self._advanceRandomTimer = self._advanceRandomTimer + dt
            if self._advanceRandomTimer >= every then
                self._advanceRandomTimer = self._advanceRandomTimer - every
                self._advanceSpeedAdd = randomInt(speedRandom.min or 0, speedRandom.max)
            end
        end

        if attackEvery ~= nil then
            if self._advanceAttackTimer < attackEvery then
                self._advanceAttackTimer = self._advanceAttackTimer + dt
            end
            if self._advanceAttackTimer >= attackEvery and self.isHostPlayer
               and unit:getUnitState() == kUnitState_none then
                local inRange = true
                if attackRange ~= nil then
                    local dist = nearestPlayerDistance(unit)
                    local range = Actions.resolveValue(attackRange, self, event)
                    inRange = dist ~= nil and range ~= nil and dist < range
                end
                if inRange then
                    self._advanceAttackTimer = 0
                    local hook = self._advanceBeforeAttack
                    if not (hook ~= nil and hook(self, unit)) then
                        unit:takeAttack(1)
                    end
                else
                    self._advanceAttackTimer = attackEvery - attackRetry   -- attackRetry 秒後にもう一度見る
                end
            end
        end

        -- retreat の区間は下がる。それ以外は歩いている間（state none）だけ進む。攻撃・奥義・ブレイクの間は位置を留める
        if self._advanceRetreatSpeed ~= nil then
            self._advanceX = moveX(self._advanceX, -self._advanceRetreatSpeed * dt, self._advanceMinX, self._advanceMaxX)
        elseif unit:getUnitState() == kUnitState_none then
            self._advanceX = moveX(self._advanceX, (self._advanceSpeed + self._advanceSpeedAdd) * dt,
                                   self._advanceMinX, self._advanceMaxX)
        end
        unit:setPositionX(self._advanceX)
    end

    -- spine のイベントで攻撃中の後退を始める・終える（出典 501491111 の run の backStart / backEnd）
    local function onRun(self, event)
        if event.spineEvent == retreat.startEvent then
            self._advanceRetreatSpeed = retreat.speed + randomInt(0, retreat.random or 0)
        elseif event.spineEvent == retreat.endEvent then
            self._advanceRetreatSpeed = nil
        end
    end

    -- 被弾で攻撃中の後退を止める（出典 501491111 の takeDamage）
    local function onTakeDamage(self, event)
        self._advanceRetreatSpeed = nil
    end

    -- x だけ下げる（負なら前へ）。minX / maxX で止める。動き出す前は何もしない（ほかの Component から呼ぶ）
    component.advancePushBack = function(self, x)
        if self._advanceX == nil then return end
        self._advanceX = moveX(self._advanceX, -x, self._advanceMinX, self._advanceMaxX)
    end

    -- 被弾で下がる（ダメージは変えない）
    local function onDamage(self, event)
        if self._advanceX == nil then return end
        if (event.value or 0) <= 0 then return end
        local info = event.unit:getTeamUnitCondition():getDamageAffectInfo()
        local amount = pushAmount(rules, info)
        if amount ~= 0 then
            self._advanceX = moveX(self._advanceX, -amount, self._advanceMinX, self._advanceMaxX)
        end
    end

    function component.initialize(dispatcher)
        dispatcher:addEventListener(Events.OnLoad, onLoad)
        dispatcher:addEventListener(Events.excuteAction, onAction)
        dispatcher:addEventListener(Events.OnUpdate, onUpdate)
        if rules ~= nil then
            dispatcher:addEventListener(Events.takeDamageValue, onDamage)
        end
        if retreat ~= nil then
            dispatcher:addEventListener(Events.OnTimeline, onRun)          -- OnTimeline == 'run'
            dispatcher:addEventListener(Events.takeDamage, onTakeDamage)
        end
    end

    return component
end

-- 進む速さを変える（value で置き換え／add で足す。下限 0）
Advance.SetSpeed = Action.define('SetAdvanceSpeed', function(a, d, e)
    local v
    if a.add ~= nil then
        v = (d._advanceSpeed or 0) + a.add
    else
        v = a.value or a[1] or 0
    end
    d._advanceSpeed = v > 0 and v or 0
end)

-- x だけ下げる（負なら前へ）。minX / maxX で止める
Advance.PushBack = Action.define('PushBack', function(a, d, e)
    if d._advanceX == nil then return end
    local x = a.x or a.value or a[1] or 0
    d._advanceX = moveX(d._advanceX, -x, d._advanceMinX, d._advanceMaxX)
end)

_G.package.loaded[_NAME] = Advance
return Advance
