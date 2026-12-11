------
-- summoner.Choreo.Components.Down
--
-- ダウン: ボスに状態異常（氷結など）が付いた瞬間にダウン時間を足し、ダウン時間が残っている間は伏せたアニメで過ごす。
--   ダウンに入る: セットアップを idle にし、本体とエフェクトのトラック0で enter を流して onDown を実行する。
--   ダウン中: 待機は idle、被ダメージは damage のアニメにする。idleEvent の spine イベント（enter の終わり）で idle を流し直す。
--             ダウン時間はダウン中だけ減る。
--   明ける: ダウン時間が 0 になったら、セットアップを戻し、トラック0で exit を流して onRecover を実行する。
-- 出典: 双頭魔獣ジンガルムの敵 Lua（2018429 ほか）・unit/501411113.lua・501641113.lua の
--   checkFreeze / addDownTime / checkDown / takeDown / downEnd / countDownDownDuration、
--   takeIdle・takeDamage の sp_idle、run の spInCompleat。
--
-- ⚠ update を使うため boss version >= 1.1。
-- ⚠ ダウン時間を足すのはホスト。ホストは自分で足してから Sync で配り、ゲストは受信で足す。
--   ダウンに入る・明けるのは、各端末が自分のダウン時間で決める。
-- ⚠ ダウン中の行動や奥義ゲージは、onDown・onRecover で Mode を切り替えて Attack の byMode・SetAttackSPGain で書く。
--
-- 設定:
--   status     number | list（任意）このボスに付いた瞬間（立ち上がり）にダウン時間を足す condition type（氷結は 96）。
--              省略すると自動では足さない（Action AddDownTime で足す）
--   add        1回に足す秒数（既定 10）
--   max        ダウン時間の上限（既定 20）
--   enter      ダウンに入るアニメ（本体とエフェクトのトラック0。既定 'sp_in'）
--   idle       ダウン中の待機とセットアップ（既定 'sp_idle'）
--   damage     ダウン中の被ダメージのアニメ（既定は idle と同じ）
--   exit       明けたときのアニメ（本体のトラック0。既定 'sp_return2'）
--   idleEvent  この spine イベントで idle を流し直す（既定 'spInCompleat'）。false で流し直さない
--   afterFirstAttack  true（既定）: 最初の通常攻撃を出すまではダウンに入らない
--   onDown     ダウンに入ったときの Action 列（全端末）
--   onRecover  明けたときの Action 列（全端末）
--
-- Action:
--   AddDownTime{ seconds? }  ダウン時間を足す（ホストが足して配る。seconds の既定は add）
--
-- @example
--     boss:add(Mode{ initial = 'normal', states = {
--         normal = { onEnter = { SetAttackSPGain{ 20 } } },
--         down = { onEnter = { SetAttackSPGain{ 0 } } } } })
--     boss:add(Attack{ byMode = { normal = { weights = { [1] = 50, [2] = 50 } }, down = { skill = 7 } } })
--     boss:add(Down{ status = 96,
--         onDown = { SetMode{ 'down' } }, onRecover = { SetMode{ 'normal' } } })
------
local _NAME = 'summoner.Choreo.Components.Down'
local _G = _G

local Events = require('summoner.Choreo.Events')
local Action = require('summoner.Choreo.Action')
local Sync = require('summoner.Choreo.Components.Sync')

local CHANNEL = 'down'

local makeDown

local Down = setmetatable({}, {
    __call = function(_, config) return makeDown(config) end
})

function makeDown(config)
    config = config or {}
    local statuses = config.status
    if type(statuses) == 'number' then
        statuses = { statuses }
    end
    local add = config.add or 10
    local max = config.max or 20
    assert(add > 0 and max > 0, 'Choreo: Down の add・max は正の数')
    local enterAnim = config.enter or 'sp_in'
    local idleAnim = config.idle or 'sp_idle'
    local damageAnim = config.damage or idleAnim
    local exitAnim = config.exit or 'sp_return2'
    local idleEvent = config.idleEvent
    if idleEvent == nil then idleEvent = 'spInCompleat' end
    local afterFirstAttack = config.afterFirstAttack ~= false
    local onDown = config.onDown
    local onRecover = config.onRecover
    local component = { name = 'Down' }

    local function addTime(self, seconds)
        local t = (self._downTimer or 0) + seconds
        if t > max then t = max end
        self._downTimer = t
    end

    local function statusOn(unit)
        local cond = unit:getTeamUnitCondition()
        for i = 1, #statuses do
            if cond:findConditionWithType(statuses[i]) ~= nil then
                return true
            end
        end
        return false
    end

    local function enterDown(self, event)
        local unit = self.unit
        self._isDown = true
        unit:setSetupAnimationName(idleAnim)
        unit:setAnimation(0, enterAnim, false)
        unit:takeAnimationEffect(0, enterAnim, false)
        Action.runActions(self, { unit = unit, name = 'OnDown' }, onDown)
    end

    local function recover(self, event)
        local unit = self.unit
        self._isDown = false
        self._downTimer = 0
        unit:setSetupAnimationName('')
        unit:takeAnimation(0, exitAnim, false)
        Action.runActions(self, { unit = unit, name = 'OnRecover' }, onRecover)
    end

    -- ホストが足して配る（ゲストは何もしない。受信で足す）
    local function hostAdd(self, seconds)
        if not self.isHostPlayer then
            return
        end
        addTime(self, seconds)
        self:broadcast(CHANNEL, seconds)
    end

    local function onLoad(self, event)
        self._downTimer = 0
        self._isDown = false
        self._downArmed = not afterFirstAttack
        self._downStatusOn = false
    end

    local function onReceive(self, value)
        addTime(self, tonumber(value) or 0)
    end

    local function onUpdate(self, event)
        if self._downTimer == nil then
            return
        end
        if self._isDown then
            self._downTimer = self._downTimer - (event.deltaTime or 0)
            if self._downTimer <= 0 then
                recover(self, event)
            end
        end
        if statuses ~= nil and self.isHostPlayer then
            local on = statusOn(self.unit)
            if on and not self._downStatusOn then
                hostAdd(self, add)
            end
            self._downStatusOn = on
        end
        if self._downArmed and not self._isDown and self._downTimer > 0 then
            enterDown(self, event)
        end
    end

    local function onAttackCommit(self, event)
        self._downArmed = true
    end

    local function onIdle(self, event)
        if self._isDown then
            event.unit:setNextAnimationName(idleAnim)
        end
    end

    local function onDamage(self, event)
        if self._isDown then
            event.unit:setNextAnimationName(damageAnim)
        end
    end

    local function onTimeline(self, event)
        if self._isDown and event.spineEvent == idleEvent then
            event.unit:setAnimation(0, idleAnim, false)
        end
    end

    component._downAdd = hostAdd
    component._downAddDefault = add

    function component.initialize(dispatcher)
        local cnt = 0
        for _, n in ipairs(dispatcher.components) do
            if n == 'Down' then cnt = cnt + 1 end
        end
        assert(cnt <= 1, 'Choreo: Down を2回 add しています（1つにまとめる）')
        if not dispatcher:hasComponent('Sync') then
            dispatcher:add(Sync.create())
        end
        dispatcher:openChannel(CHANNEL, onReceive)
        dispatcher:addEventListener(Events.OnLoad, onLoad)
        dispatcher:addEventListener(Events.OnUpdate, onUpdate)
        dispatcher:addEventListener(Events.OnAttackCommit, onAttackCommit)
        dispatcher:addEventListener(Events.takeIdle, onIdle)
        dispatcher:addEventListener(Events.takeDamage, onDamage)
        if idleEvent then
            dispatcher:addEventListener(Events.OnTimeline, onTimeline)
        end
    end

    return component
end

------
-- AddDownTime: ダウン時間を足す（ホストが足して全端末へ配る。ゲストでは何もしない）
--   seconds  （任意）足す秒数（位置引数も可）。既定は Down の add
------
Down.Add = Action.define('AddDownTime', function(a, d, e)
    assert(d._downAdd ~= nil, 'Choreo: AddDownTime は Down を宣言したボスで使う')
    local seconds = a.seconds or a[1]
    if seconds == nil then
        seconds = d._downAddDefault or 10
    end
    d:_downAdd(seconds)
end)

_G.package.loaded[_NAME] = Down
return Down
