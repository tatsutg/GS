------
-- summoner.Choreo.Components.NoAction
--
-- 自分からは行動しない敵にする（サンドバッグ）。通常攻撃もスキルも選ばず、移動もせず、待機のまま殴られ続ける。
-- ダメージレースの敵（制限時間いっぱい殴られる役）などに使う。
-- 出典: 実ボス慣用。enemy/2015749.lua（start で setSPGainValue(0)、takeAttack で takeIdle() → return 0）、
--   enemy/mine_5013.lua（excuteAction で return 0＝その間は行動しない）、
--   enemy/100151201.lua（修行の間のサンドバッグ。待機以外の状態なら takeIdle() で待機に戻す）。
--
-- 止め方:
--   - 行動の入口（excuteAction）を取り消す。C++ はここで 0 が返ると、攻撃も移動も選ばずに戻る。
--     ひるみ・ブレイク・登場の直後は待機以外の状態なので、待機（takeIdle）に戻してから取り消す。
--   - 通常攻撃（takeAttack）が来たら、待機に戻して取り消す。
--   - 開始時に奥義ゲージの上昇量を 0 にする（setSPGainValue(0)）。敵のゲージは時間で増え、ボスは満タンになると
--     行動の入口を通らずに奥義を出すため。
--
-- ⚠ 止めるのは「自分から選ぶ行動」。Lua から明示的に出す奥義（Smash ＋ UseSkill。Phases などから）は止めない。
--    出した後は待機に戻る。UseSkill はゲージを満タンにして出す仕組みなので、出せるのはボス（is_boss）だけ
--    （ボスでない敵の奥義の判定は、通常攻撃の中にある）。
-- ⚠ SetSPGain などで奥義ゲージの上昇量を戻すと、ボスは満タンで奥義を出す。
-- ⚠ ひるみ・ブレイク・状態異常・死亡は変えない（倒れないようにするのは Reraise）。
-- ⚠ Attack / AttackSPGain / 0 以外の SPGain とは併用しない（通常攻撃をしないので効かない。codegen が止める）。
-- ⚠ start / excuteAction / takeAttack を使う（version 1.0）。
-- 同期: 各端末が同じ入力で同じことをする（決定的）。配信は要らない。
--
-- @example
--     boss:add(NoAction{})                            -- 行動しない
--     boss:add(Reraise{ times = 999999, hp = 1 })     -- 倒れない（オーバーキルのダメージレースの敵）
--     boss:add(NoAction{ idle = false, flinch = false })   -- 待機にも戻さず、ひるまない（設置兵器）
--
-- 設定:
--   idle    false で待機に戻さない。行動の入口・通常攻撃を取り消すだけにし、C++ の takeIdle も取り消す
--           （今のアニメ＝登場やループの待機をそのまま流し続ける）。既定 true（待機に戻す）
--   flinch  false でひるまない（C++ の takeDamage を取り消す。ひるみのアニメを流さない）。既定 true
--   出典: enemy/2064571.lua ほか グラーシーザ（設置兵器）の takeIdle・takeDamage（どちらも return 0）。
------
local _NAME = 'summoner.Choreo.Components.NoAction'
local _G = _G

local Events = require('summoner.Choreo.Events')

local function NoAction(config)
    config = config or {}
    local toIdle = config.idle ~= false      -- 待機に戻す（既定）
    local flinch = config.flinch ~= false    -- ひるむ（既定）
    local component = { name = 'NoAction' }

    local function onLoad(self, event)
        event.unit:setSPGainValue(0)
    end

    local function onExecute(self, event)
        local unit = event.unit
        if toIdle and unit:getUnitState() ~= _G.kUnitState_idle then
            unit:takeIdle()
        end
        event:prevent()
    end

    local function onAttack(self, event)
        if toIdle then
            event.unit:takeIdle()
        end
        event:prevent()
    end

    local function cancel(self, event)
        event:prevent()
    end

    function component.initialize(dispatcher)
        dispatcher:addEventListener(Events.OnLoad, onLoad)
        dispatcher:addEventListener(Events.excuteAction, onExecute)
        dispatcher:addEventListener(Events.OnAttack, onAttack)
        if not toIdle then
            dispatcher:addEventListener(Events.takeIdle, cancel)
        end
        if not flinch then
            dispatcher:addEventListener(Events.takeDamage, cancel)
        end
    end

    return component
end

_G.package.loaded[_NAME] = NoAction
return NoAction
