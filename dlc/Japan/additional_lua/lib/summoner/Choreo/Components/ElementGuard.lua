------
-- summoner.Choreo.Components.ElementGuard
--
-- 属性で有利な攻撃（属性倍率が 1 より大きい）と無属性の技だけを通し、ほかの攻撃は属性倍率を 0 にする Component。
-- 出典: unit/501191413.lua（崩天神マールゼクス）の takeElementRate
--   （倍率が 1 以下なら、攻撃した技の属性が無属性のときだけ倍率そのまま・それ以外は 0。技が取れないときも 0）。
--   形態ごとにボスの属性を変え（SetElement）、INFO「水・無属性以外無効」などで知らせる作り。
--
-- C++: BattleLogic の属性の計算で、攻撃側の技（getActiveBattleSkill。無ければユニット）の属性とボスの属性から
--   倍率を出したあと、ボスの takeElementRate(unit, enemy, value) の戻り値を倍率にする（0 ならダメージ 0）。
--
-- @example
--     boss:add(ElementGuard{})                          -- 有利な属性と無属性の技だけ通す
--     boss:add(ElementGuard{ allowNone = false })       -- 有利な属性だけ通す
--     boss:add(ElementGuard{ modes = { 'fire', 'ice' } })  -- Mode が fire・ice の間だけ
--
-- 設定:
--   allowNone  bool          無属性の技を通す（既定 true）
--   modes      string|table  Mode の状態名（の列）。書くとその状態の間だけ効かせる（既定はいつも）
--
-- ⚠ takeElementRate を使うため boss version >= 1.5。
-- 同期不要（倍率は攻撃した端末で決まり、ダメージの値で届く）。
------
local _NAME = 'summoner.Choreo.Components.ElementGuard'
local _G = _G

local Events = require('summoner.Choreo.Events')

-- 無属性（C++ の kElementType_none）
local ELEMENT_NONE = 0

local function ElementGuard(config)
    config = config or {}
    local allowNone = config.allowNone ~= false
    local modes = config.modes
    if type(modes) == 'string' then modes = { modes } end

    local component = { name = 'ElementGuard' }

    -- いま効かせるか（modes を書いたときは、その Mode の間だけ）
    local function active(self)
        if modes == nil then
            return true
        end
        if self._mode == nil then
            return false
        end
        for i = 1, #modes do
            if self._mode == modes[i] then
                return true
            end
        end
        return false
    end

    local function onElementRate(self, event)
        if not active(self) then
            return
        end
        if event.value > 1 then
            return                                    -- 有利な属性はそのまま
        end
        if allowNone and event.enemy ~= nil then
            local skill = event.enemy:getActiveBattleSkill()
            if skill ~= nil and skill:getElementType() == ELEMENT_NONE then
                return                                -- 無属性の技はそのまま
            end
        end
        event.value = 0
    end

    function component.initialize(dispatcher)
        dispatcher:addEventListener(Events.takeElementRate, onElementRate)
    end

    return component
end

_G.package.loaded[_NAME] = ElementGuard
return ElementGuard
