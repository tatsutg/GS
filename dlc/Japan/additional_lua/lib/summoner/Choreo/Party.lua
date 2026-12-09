------
-- summoner.Choreo.Party
--
-- プレイヤー編成の「distinct 数」を数える共有ヘルパ（属性数 / 種族数）。
-- Defense の byCount 条件（countParty）と、Action の動的 value（countParty）が
-- 同じ数え方を共有するための唯一の実装。
-- プレイヤーの強化を種類ごとに数える countBuffKinds（Smash の byPartyStatus・Stance の count）もここに置く。
--
-- ⚠ engine の Team::getTeamUnit(i) は死亡ユニットに NULL を返す（force=false 既定）ため、
--    ここで数えられるのは常に「生存ユニット」。死亡で数は自然に減る。
-- 同期不要: 全端末が同じチーム状態から同じ数を得る決定的処理。
------
local _NAME = 'summoner.Choreo.Party'
local _M = {}
local _G = _G

_M.SLOTS = 8   -- 走査するチーム枠数（engine の最大枠）

------
-- プレイヤー側チームの distinct な属性数 / 種族数を数える。
--
-- @param string by  'race' で種族（getRaceType）、'mainElement' で主属性だけ（getElementType。副属性は数えない）、
--                   それ以外は属性（getElementType。副属性 getSubElementType も 1 種類として数える。MEGA_D-9936 D24）
--                   'mainElement' は副属性を数えないと決めたボス用（D40: 色泥棒オニキス）
-- @return number    生存ユニットの distinct 数
------
function _M.countDistinct(by)
    local team = megast.Battle:getInstance():getTeam(true)
    local seen = {}
    local c = 0
    for i = 0, _M.SLOTS - 1 do
        local u = team:getTeamUnit(i)
        if u ~= nil then
            local keys
            if by == 'race' then
                keys = { u:getRaceType() }
            elseif by == 'mainElement' then
                keys = { u:getElementType() }
            else
                keys = { u:getElementType() }
                local sub = u:getSubElementType()
                if sub > 0 then keys[2] = sub end
            end
            for _, key in ipairs(keys) do
                if not seen[key] then
                    seen[key] = true
                    c = c + 1
                end
            end
        end
    end
    return c
end

------
-- プレイヤーの強化を「種類ごと」に数える（Smash の byPartyStatus・Stance の count・DispelBuffs が使う）。
--
-- 走査するのは戦闘に出ているプレイヤーユニット（0〜3 番）の生存ユニット。
------
_M.BUFF_SLOTS = 4

------
-- 0〜slots-1 番の生存プレイヤーユニットを配列で返す。
--
-- @param number slots  走査する枠数（既定 BUFF_SLOTS＝4）
-- @return table
------
function _M.playerUnits(slots)
    local team = megast.Battle:getInstance():getTeam(true)
    local units = {}
    for i = 0, (slots or _M.BUFF_SLOTS) - 1 do
        local u = team:getTeamUnit(i)
        if u ~= nil then
            units[#units + 1] = u
        end
    end
    return units
end

------
-- 効果時間つきの強化か（アビリティ・装備の常時効果でなく、永続でもない）。
-- 全体化アビリティ（skill_effect の target 8）の効果は、受ける側に「パッシブでない」condition として入り
-- （C++ TeamUnit::update が値の変わるたびに作り直す）、効果時間を持たない（-1＝永続）。消しても次のフレームで戻るので、ここで除く。
-- 効果時間が 0 以下まで減ったもの（解除済み・消える直前）も除く。
--
-- @param Condition c
-- @return boolean
------
function _M.isTimedBuff(c)
    return not c:getIsPassive() and c:getTimeMax() > 0 and c:getTime() > 0
end

------
-- unit が types のどれかの condition（値が正）を持つか。
--
-- @param TeamUnit unit
-- @param table types            condition type の配列
-- @param boolean includePassive true でアビリティ・装備の常時効果・全体化の効果も含める。
--                               false は効果時間つきの強化だけ（isTimedBuff）
-- @return boolean
------
function _M.hasBuff(unit, types, includePassive)
    local cond = unit:getTeamUnitCondition()
    local size = cond:getAllConditionsSize()
    for i = 0, size - 1 do
        local c = cond:getAllConditionsAt(i)
        if c ~= nil and c:getValue() > 0 and (includePassive or _M.isTimedBuff(c)) then
            local t = c:getConditionTypeAsInt()
            for j = 1, #types do
                if t == types[j] then
                    return true
                end
            end
        end
    end
    return false
end

------
-- 強化の種類を持っているユニットの数を、種類ごとに足した数を返す。
-- 1 ユニットにつき 1 種類 1 まで（同じ種類の強化を2つ持っていても 1）。
--
-- @param table kinds            種類の配列。1 種類＝condition type の配列（例 { {1, 2}, {10, 146, 237}, {98} }）
-- @param boolean includePassive true でアビリティ・装備の常時効果・全体化の効果も数える（false は効果時間つきだけ）
-- @param number slots           走査する枠数（既定 BUFF_SLOTS）
-- @return number
------
function _M.countBuffKinds(kinds, includePassive, slots)
    local n = 0
    local units = _M.playerUnits(slots)
    for i = 1, #units do
        for k = 1, #kinds do
            if _M.hasBuff(units[i], kinds[k], includePassive) then
                n = n + 1
            end
        end
    end
    return n
end

_G.package.loaded[_NAME] = _M
return _M
