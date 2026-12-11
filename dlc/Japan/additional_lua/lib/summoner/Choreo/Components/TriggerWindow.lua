------
-- summoner.Choreo.Components.TriggerWindow
--
-- HPトリガーの奥義の「窓」: Action OpenTriggerWindow を実行してから、そのあとに撃つ奥義を撃ち終わるまで、
-- 被ダメージと被ブレイク値を 0 にする（仕様書の「発動から奥義を撃ち終わるまで無敵・発動中は怯まない：被ブレイク値0」）。
--   開く: OpenTriggerWindow。ブレイク中（ブレイク値が 0 以下）なら、ブレイク値を満タンへ戻す（「発動時にブレイク値を満タン」）。
--   閉じる: 開いたあとに奥義が発動（takeSkill）し、その奥義のあとの通常攻撃・待機・戻りのモーションに入ったとき
--           （SkillFinishWatch と同じ撃ち終わりの見方）。
-- 出典: サマナーエコーズ 21〜30 層の HPトリガー。SkillFinishWatch の arm・active と Defense の when・
--   takeBreakeDamageValue の escape の組でも書けるが、これ1つで済む。
--
-- ⚠ 開くのは UseSkill より前に置く（窓は「開いたあとに発動した奥義」の撃ち終わりで閉じる）。
-- ⚠ 被ダメージを 0 にする順番は宣言順。HateTarget より後に宣言すると、窓の間の被弾も累計に入る（入れないなら前に宣言する）。
-- ⚠ マルチの他の端末のダメージ（takeMultiDamageValue）も、この端末の窓の間は 0 にする。届く値は、攻撃した端末で
--   このボスの takeDamageValue を通った後の値なので、攻撃した端末の窓の間に与えたダメージはもともと 0。
--   窓の開け閉めは端末ごとに少しずれるので、受け側でも 0 にする（0 は重ねても変わらない）。
--   倍率の補正（Defense の mult など）は受け側で掛け直さない（届く値に掛かり済みで、二重になる）。
-- ⚠ version >= 2.4（takeMultiDamageValue。takeBreakeDamageValue は 1.3）。
--
-- 設定: なし
--
-- Action:
--   OpenTriggerWindow{ refillBreak? }  窓を開く。refillBreak = false でブレイク値を戻さない（既定 true）
--
-- @example
--     boss:add(TriggerWindow{})
--     boss:add(Phases{ { at = 50, stop = true, deferWhileSkill = true, actions = {
--         CureStatus{}, OpenTriggerWindow{}, UseSkill{ index = 5, cutin = Choreo.Cutin.TrueArts, keepGauge = true } } } })
------
local _NAME = 'summoner.Choreo.Components.TriggerWindow'
local _G = _G

local Events = require('summoner.Choreo.Events')
local Action = require('summoner.Choreo.Action')

local makeTriggerWindow

local TriggerWindow = setmetatable({}, {
    __call = function(_, config) return makeTriggerWindow(config) end
})

function makeTriggerWindow(config)
    local component = { name = 'TriggerWindow' }

    local function onLoad(self, event)
        self._twActive = false
        self._twPending = false
        self._twSeen = false
    end

    local function onDamage(self, event)
        if self._twActive then
            event.value = 0
        end
    end

    local function onBreakDamage(self, event)
        if self._twActive then
            event.value = 0
        end
    end

    -- マルチの他の端末から届いたダメージ
    local function onMultiDamage(self, event)
        if self._twActive then
            event.value = 0
        end
    end

    -- 開いたあとに発動した奥義を「待つ奥義」にする
    local function onSmashCommit(self, event)
        if self._twPending then
            self._twPending = false
            self._twSeen = true
        end
    end

    -- 待つ奥義のあとの通常攻撃・待機・戻りで閉じる
    local function onReturn(self, event)
        if self._twSeen then
            self._twSeen = false
            self._twActive = false
        end
    end

    local function open(self, refillBreak)
        self._twActive = true
        self._twPending = true
        self._twSeen = false
        if refillBreak ~= false then
            local unit = self.unit
            if unit ~= nil and unit:getBreakPoint() <= 0 then
                unit:setBreakPoint(unit:getBaseBreakCapacity())
            end
        end
    end

    component._twOpen = open

    function component.initialize(dispatcher)
        local cnt = 0
        for _, n in ipairs(dispatcher.components) do
            if n == 'TriggerWindow' then cnt = cnt + 1 end
        end
        assert(cnt <= 1, 'Choreo: TriggerWindow を2回 add しています（1つにまとめる）')
        dispatcher:addEventListener(Events.OnLoad, onLoad)
        dispatcher:addEventListener(Events.takeDamageValue, onDamage)
        dispatcher:addEventListener(Events.takeBreakeDamageValue, onBreakDamage)
        dispatcher:addEventListener(Events.takeMultiDamageValue, onMultiDamage)
        dispatcher:addEventListener(Events.OnSmashCommit, onSmashCommit)
        dispatcher:addEventListener(Events.OnAttackCommit, onReturn)
        dispatcher:addEventListener(Events.takeIdle, onReturn)
        dispatcher:addEventListener(Events.takeBack, onReturn)
    end

    return component
end

------
-- OpenTriggerWindow: 窓を開く（全端末で走らせる。Phases の actions に置く）
--   refillBreak  （任意）false でブレイク値を戻さない（既定: ブレイク中なら満タンへ戻す）
------
TriggerWindow.Open = Action.define('OpenTriggerWindow', function(a, d, e)
    assert(d._twOpen ~= nil, 'Choreo: OpenTriggerWindow は TriggerWindow を宣言したボスで使う')
    d:_twOpen(a.refillBreak)
end)

_G.package.loaded[_NAME] = TriggerWindow
return TriggerWindow
