------
-- summoner.Choreo.Status
--
-- ボス自身の状態異常の判定（部品から使う）。
--   isStopped(unit) … 行動できない状態異常（気絶 89・麻痺 91・氷結 96・宝箱化 135・上位の麻痺 202・上位の氷結 207）が
--                     付いているか。値の合計が 0 より大きい種類が 1 つでもあれば true。
-- 出典: C++ TeamUnitCondition の付与時の処理（これらが付くと TeamUnit::takeDamage を呼び、本体のトラック 0 を消して行動を止める）と
--   TeamUnit::excuteAction（これらの間は行動しない。findConditionValue で判定）。
--   ⚠ 氷結は TeamUnit::takeDamage が先頭で戻るので、Lua の takeDamage が来ない。止まった技の spine のイベントも来ない。
--      技が止まったことを知るには、update でこの判定を見る。
------
local _NAME = 'summoner.Choreo.Status'
local _M = {}
local _G = _G

_M.STOP_TYPES = { 89, 91, 96, 135, 202, 207 }

function _M.isStopped(unit)
    if unit == nil or unit == false or unit.getTeamUnitCondition == nil then
        return false
    end
    local cond = unit:getTeamUnitCondition()
    if cond == nil or cond.findConditionValue == nil then
        return false
    end
    for i = 1, #_M.STOP_TYPES do
        local v = cond:findConditionValue(_M.STOP_TYPES[i])
        if v ~= nil and v > 0 then
            return true
        end
    end
    return false
end

_G.package.loaded[_NAME] = _M
return _M
