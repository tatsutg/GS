------
-- summoner.Choreo.Components.DauntBlock
--
-- プレイヤーのアビリティ「威圧」（skill 40084000「バトル開始時に大型ボスのブレイク値を半分にする(重複なし)」）を、
-- このボスのウェーブでは効かせない（MEGA_D-9989 20 層 天魔帥ゼ＝レムナ「威圧返し」。佐々木 2026-12-09）。
--
-- 威圧の作り（マスタに効果の行は無く、持ち主のユニットの Lua だけ。エスト 101144211〜101146211・デューク 102525512/102526512・
-- 幻聖プラチナ 104046412/104047412）:
--   startWave で、大型ボス（getSize()==3）なら味方の誰かが目印のバフ 1040499 を持っているかを見る。
--   持っていれば何もしない（重複なし）。持っていなければ全員に目印を付け、ボスのブレイク値を半分にして「威圧効果発動」を出す。
--   endWave で全員の目印を外す。
--
-- 止め方:
--   1. OnLoad（敵を作ったとき。味方の startWave より前に走る〔Battle::waveReset → TeamUnit の start、
--      そのあと Battle::finishWaveRun が味方チーム → 敵チームの順に startWave〕）で、味方の全員に目印 1040499 を付ける
--      → 味方の威圧は「もう使った」と見て何もしない（ブレイク値は半分にならず、「威圧効果発動」も出ない）
--   2. 保険: OnWave（味方の startWave の後に走る）で、ブレイク値が OnLoad のときより少なければ戻す
--      （この時点ではまだ誰も攻撃していないので、減っていれば威圧の分）
--   威圧は startWave でしか動かないので、蘇生・ガッツ・サブタンクで起き上がっても動かない（目印が消えても困らない）。
--   次のウェーブ（W3 など）があるなら、そのボスにもこの部品が要る（味方の endWave が目印を外すため）。
--
-- ⚠ 威圧を持つユニットからのダメージ・ブレイクを下げるのは、この部品ではなく Defense（attackerBaseID・on = 'break'）。
--
-- @example
--     boss:add(DauntBlock{})
--
-- 設定:
--   flagId  number  威圧の目印のバフ ID（既定 1040499。7 体とも同じ）
--   slots   number  付ける味方の枠数（既定 8）
------
local _NAME = 'summoner.Choreo.Components.DauntBlock'
local _G = _G

local Events = require('summoner.Choreo.Events')

local kFlagId = 1040499
local kTime = 999999

local function DauntBlock(config)
    config = config or {}
    local flagId = config.flagId or kFlagId
    local slots = config.slots or 8
    local component = { name = 'DauntBlock' }

    local function playerTeam()
        local battle = megast.Battle:getInstance()
        if battle == nil then return nil end
        return battle:getTeam(true)
    end

    -- 味方の全員に目印を付ける（もう持っていれば触らない）。付けた数を返す
    local function markPlayers()
        local team = playerTeam()
        if team == nil then return 0 end
        local n = 0
        for i = 0, slots - 1 do
            local u = team:getTeamUnit(i, true)
            if u ~= nil then
                local cond = u:getTeamUnitCondition()
                if cond:findConditionWithID(flagId) == nil then
                    local c = cond:addCondition(flagId, 0, 0, kTime, 0)
                    if c ~= nil then
                        c:setGroupID(-1)   -- type 0 は group の既定 0 でほかの type 0 とぶつかる（MinionIcons と同じ）
                        n = n + 1
                    end
                end
            end
        end
        return n
    end

    -- 状態は per-instance（規約 §6-3）
    local function onLoad(self, event)
        local unit = event.unit or self.unit
        self._dauntBreakPoint = unit ~= nil and unit:getBreakPoint() or nil
        local n = markPlayers()
        print('[DauntBlock] load mark=' .. tostring(n) .. ' bp=' .. tostring(self._dauntBreakPoint))
    end

    local function onWave(self, event)
        local unit = event.unit or self.unit
        if unit == nil then return end
        local before = self._dauntBreakPoint
        local now = unit:getBreakPoint()
        if before ~= nil and now < before then
            unit:setBreakPoint(before)
            print('[DauntBlock] restore bp ' .. tostring(now) .. ' -> ' .. tostring(before))
        else
            print('[DauntBlock] wave bp=' .. tostring(now))
        end
    end

    function component.initialize(dispatcher)
        dispatcher:addEventListener(Events.OnLoad, onLoad)
        dispatcher:addEventListener(Events.OnWave, onWave)
    end

    return component
end

_G.package.loaded[_NAME] = DauntBlock
return DauntBlock
