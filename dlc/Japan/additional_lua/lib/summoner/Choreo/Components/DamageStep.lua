------
-- summoner.Choreo.Components.DamageStep
--
-- 自分のパーティがボスに N ダメージ与えるごとに、Action 列を実行する（レイドの「N 万ダメージ毎に奥義を発動」）。
-- 届いた一撃は N で止め、発動するまでに当たったダメージは 1 にする（1 発で何回分も進まない）。
--
-- レイドのボスの HP は参加者全員の分が引かれるので、HP を見る [[Phases]] はほかの人のダメージでも発動する。
-- この部品は HP を見ず、自分のパーティが与えたダメージだけを数える。
--
-- 出典: enemy/600000145.lua（レイド）の adjustOnePunch（takeDamageValue で数えて止める）・
--   onePunchCheck（update で発動する）・onePunchBarControll（次の発動までの残りのバー）。
--
-- 数え方:
--   - ダメージ無効化（condition type 98）が受ける分を除いて、HP に届く分だけを数える。
--     攻撃した側が無効化解除（type 132）を持つときは、エンジンが先に無効化を外すので全部数える。
--   - 無敵中のヒットは数えない。毒・燃焼などの継続ダメージは takeDamageValue を通らないので数えない。
--   - 発動したら 0 から数え直す。出撃（start）したときも 0 から。
--
-- ⚠ update / takeDamageValue を使うため boss version >= 1.1。
-- ⚠ Defense・Break より後に宣言する（補正した後のダメージで数える）。
--    takeDamageValue の後に掛かる補正（フィールド効果の Lua など）は数に入らない。
-- ⚠ レイド・ソロ用。マルチではホストの端末だけが数えて止める（ゲストのダメージは数えず、止めもしない）。
-- ⚠ 1 体に 1 つだけ。
--
-- 設定:
--   every            number       何ダメージごとに発動するか
--   actions          Action|list  毎回実行する
--   steps            table        { [n] = Action 列 } … n 回目だけ実行する（actions の後）
--   otherwise        Action|list  steps に無い回に実行する（actions の後。steps が 1〜4 なら 5 回目以降）
--   deferWhileBreak  bool         ブレイク中は発動を待ち、明けてから発動する（既定 false）
--   deferWhileSkill  bool         奥義中は発動を待ち、撃ち終わってから発動する（既定 false）
--   gauge            bool|table   次の発動までの残りをバーで出す（任意）。true か、[[SubGauge]] の見た目の設定
--                                 （color・offsetY・pos・bone・width・height など）。key は 'damageStep'
--
-- 発動の event は { unit, name = 'OnDamageStep', useCount = 何回目か }。Action 列の中で IfUseCount・perUse が使える。
-- UseSkill で強制した奥義がまだ出ていない間は、発動を待つ（重ねて強制すると、先の奥義が出なくなるため）。
--
-- @example
--     boss:add(DamageStep{
--         every = 50000000, deferWhileBreak = true, deferWhileSkill = true,
--         actions = { CureStatus{}, UseSkill{ index = 6, invincible = 99, keepGauge = true } },
--         steps = {
--             [1] = { AttachBuff{...}, Say{"状態異常耐性アップ"} },
--             [2] = { SetSpineSPGain{ 35 }, Say{"奥義ゲージ上昇量アップ"} },
--         },
--         otherwise = { StackBuff{...} },          -- 3 回目以降は毎回
--         gauge = { color = { 80, 160, 255 } },
--     })
------
local _NAME = 'summoner.Choreo.Components.DamageStep'
local _G = _G

local Events = require('summoner.Choreo.Events')
local Action = require('summoner.Choreo.Action')
local Sync = require('summoner.Choreo.Components.Sync')
local SubGauge = require('summoner.Choreo.Components.SubGauge')

local BARRIER = 98         -- ダメージ無効化（固定値。ConditionType::BARRIER）
local ANTI_BARRIER = 132   -- 相手の無効化を外す（ConditionType::ANTI_BARRIER）
local CHANNEL = 'damageStep'

local function conditionValue(unit, conditionType)
    return unit:getTeamUnitCondition():findConditionValue(conditionType) or 0
end

-- このヒットのうち、ダメージ無効化が受ける量
local function barrierLeft(unit, attacker)
    if attacker ~= nil and conditionValue(attacker, ANTI_BARRIER) ~= 0 then
        return 0
    end
    return conditionValue(unit, BARRIER)
end

local function DamageStep(config)
    local every = config.every
    assert(type(every) == 'number' and every > 0, 'Choreo.DamageStep: every（何ダメージごとか）は 0 より大きい数値')
    local steps = config.steps or {}

    local component = { name = 'DamageStep' }

    local function onLoad(self, event)
        self._damageStepTaken = 0   -- 前の発動から与えたダメージ
        self._damageStepCount = 0   -- 発動した回数
    end

    -- 数える。届いた一撃は残りの分で止め、発動するまでは 1 にする
    local function onDamageValue(self, event)
        local unit = event.unit
        if not self.isHostPlayer or unit:getInvincibleTime() > 0 then
            return
        end
        local rest = every - self._damageStepTaken
        if rest <= 0 then
            event.value = math.min(event.value, 1)
            return
        end
        local barrier = barrierLeft(unit, event.enemy)
        local damage = math.ceil(event.value - barrier)   -- エンジンは HP を減らすときに端数を切り上げる
        if damage <= 0 then
            return
        end
        if damage >= rest then
            damage = rest
            event.value = barrier + rest
            self._breakSkip = true                        -- 届いた一撃の被ブレイクを 0 にする（Break。Phases と同じ）
        end
        self._damageStepTaken = self._damageStepTaken + damage
    end

    -- 発動（ホストが決めて全端末で実行）
    local function fire(self, count)
        self._damageStepTaken = 0
        self._damageStepCount = count
        local event = { unit = self.unit, name = 'OnDamageStep', useCount = count }
        Action.runActions(self, event, config.actions)
        Action.runActions(self, event, steps[count] or config.otherwise)
    end

    local function onUpdate(self, event)
        if not self.isHostPlayer or self._damageStepTaken < every then
            return
        end
        local unit = event.unit
        if config.deferWhileBreak and unit.m_breaktime > 0 then
            return
        end
        if config.deferWhileSkill and unit:getUnitState() == kUnitState_skill then
            return
        end
        if self.forcedSmash ~= nil and self:forcedSmash() ~= nil then
            return
        end
        self:hostDecide(CHANNEL, self._damageStepCount + 1)
    end

    -- 次の発動までの残りのバー（SubGauge の表示専用モードに映す）
    local function addGauge(dispatcher)
        local gauge = {}
        if type(config.gauge) == 'table' then
            for k, v in pairs(config.gauge) do
                gauge[k] = v
            end
        end
        gauge.key = 'damageStep'
        gauge.active = true
        gauge.interval = gauge.interval or 0              -- 毎フレーム（ボスの動きについていく）
        gauge.mirror = { value = function(self) return every - self._damageStepTaken, every end }
        dispatcher:add(SubGauge(gauge))
        dispatcher:addEventListener(Events.OnDrop, function(self, event)
            self._subGauges[gauge.key].bar:setVisible(false)
        end)
    end

    function component.initialize(dispatcher)
        -- 同じ敵が 1 つの戦闘に 2 体いると、同じクラスの表でもう一度ここを通る。
        -- そのとき作り直される components で数える（自分の名前はもう入っている）
        local placed = 0
        for _, name in ipairs(dispatcher.components) do
            if name == 'DamageStep' then
                placed = placed + 1
            end
        end
        assert(placed == 1, 'Choreo.DamageStep: 1 体に 1 つだけ')
        if not dispatcher:hasComponent('Sync') then
            dispatcher:add(Sync.create())
        end
        dispatcher:openChannel(CHANNEL, fire)
        -- Action 列の中の Chance を、全端末で同じ順に開いておく（actions → steps の番号順 → otherwise）
        Action.preregisterChances(dispatcher, config.actions)
        local counts = {}
        for n in pairs(steps) do
            counts[#counts + 1] = n
        end
        table.sort(counts)
        for i = 1, #counts do
            Action.preregisterChances(dispatcher, steps[counts[i]])
        end
        Action.preregisterChances(dispatcher, config.otherwise)
        dispatcher:addEventListener(Events.OnLoad, onLoad)
        dispatcher:addEventListener(Events.takeDamageValue, onDamageValue)
        dispatcher:addEventListener(Events.OnUpdate, onUpdate)
        if config.gauge then
            addGauge(dispatcher)
        end
    end

    return component
end

_G.package.loaded[_NAME] = DamageStep
return DamageStep
