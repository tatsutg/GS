------
-- summoner.Choreo.Components.NoRevive
--
-- 味方（プレイヤー）の蘇生を無効にする（すべての蘇生無効）。
--   1. 自動蘇生（condition type 83）を、生きている味方全員から毎フレーム外す。
--   2. 戦闘不能から蘇生した味方を、見つけた update ですぐ倒し直す
--      （スキル・装備の蘇生＝効果 82、ユニットの Lua の蘇生、BattleControl:revive など）。
-- engine には蘇生を止める口も、蘇生をボスの Lua に知らせるイベントも無いので、update で味方の枠を見て判定する。
--
-- 出典: enemy/2080290.lua（MSH7 ジエン 真EX・極）の autoReviveRefresh と即死の処理
--   （自動蘇生 83 を全部外してから setHP(0) と Team:deadUnit）。[[WipeParty]]（ゼ＝レムナの allDead）と同じ倒し方。
--   枠の見張りは enemy/2084710.lua の checkPartyWipe（[[OnPartyWipe]]）と同じく、戦闘不能の枠を getTeamUnit の nil で見る。
--
-- 蘇生の判定: 前の update で戦闘不能（getTeamUnit が nil）だった枠に、そのとき枠にいたのと同じユニット
--   （getTeamUnit(i, true) の getUniqueID が同じ）が戻ったら蘇生とみなす。C++ の Team::reviveUnit は同じ TeamUnit を枠に戻す。
-- 倒し直さないもの:
--   - 前の update で生きている味方が 1 体もいなかったとき（全滅の後のコンティニュー。Team::reviveAllContinue で全員が戻る）
--   - 枠に別のユニットが入ったとき（getUniqueID が違う。交代で空いた枠に入る場合など）・空いていた枠に入ったとき
--   - 戦闘不能にならずに持ちこたえたとき（根性・死亡時スキル〈デッドスキル〉は戦闘不能を経ないので蘇生ではない）
-- 自動蘇生は倒れずにその場で起き直す（Team::deadUnit の中で処理され、枠は nil にならない）ので 2 では拾えない。1 で外して止める。
--
-- ⚠ update を使うため boss version >= 1.1。
-- ⚠ 自動蘇生が付いたのと同じフレームのうちに倒れると、外す前に発動しうる（1 フレームの隙間）。
-- ⚠ 倒し直しは setHP(0) → Team:deadUnit。死亡時スキルは Team::update 側の処理なので通らない。
--    サブタンク（ダメージレース）が残っていると deadUnit で 1 個使われて助かる（Lua の deadUnit には強制の指定を渡せない）。
-- ⚠ 起き上がる絵が一瞬出てから倒れ直す。蘇生に使ったスキル・装備は使われたまま。
--
-- 同期: 判定は各端末が同じチームの状態を見て行う（host 分岐しない）。自動蘇生の condition は端末ローカルなので全端末が外す。
--   倒し直すのは自分のユニット（isMyunit）だけ。マルチでは持ち主の端末で倒れて同期される
--   （ほかの端末で HP を 0 にすると、その端末だけで死亡時スキルなどが走りうる）。onRevive は見つけた端末で走る。⚠ マルチは実機未検証。
--
-- 設定:
--   onRevive  Action|list  蘇生した味方を倒し直す前に実行する（event.unit = その味方 / event.index = 枠番号 / event.boss = ボス）。INFO など
--   slots     number       見る味方の枠数（既定 8）
--
-- @example
--     boss:add(NoRevive{})
--     boss:add(NoRevive{ onRevive = { Say{ key = "REVIVE_MESSAGE1", text = "蘇生無効", color = Color.red, side = 'player' } } })
------
local _NAME = 'summoner.Choreo.Components.NoRevive'
local _G = _G

local Events = require('summoner.Choreo.Events')
local Action = require('summoner.Choreo.Action')

local AUTO_REVIVE = 83   -- 自動蘇生（ConditionType::REVIVE_AUTO）

-- 同じ type の condition を全部外す（無限ループ防止つき）
local function removeAllOfType(cond, t)
    local c = cond:findConditionWithType(t)
    local guard = 0
    while c ~= nil and guard < 50 do
        cond:removeCondition(c)
        c = cond:findConditionWithType(t)
        guard = guard + 1
    end
end

local function NoRevive(config)
    config = config or {}
    local slots = config.slots or 8
    local onRevive = config.onRevive
    local component = { name = 'NoRevive' }

    -- 状態は per-instance（docs/13 §6-3）。最初の update は前の状態が無いので、枠を覚えるだけ。
    local function onLoad(self, event)
        self._noReviveAlive = nil   -- 枠番号 => 前の update で生きていたか
        self._noReviveIDs = nil     -- 枠番号 => 前の update で枠にいたユニットの getUniqueID（戦闘不能でも。空き枠は nil）
    end

    local function onUpdate(self, event)
        local team = megast.Battle:getInstance():getTeam(true)
        if team == nil then return end
        local boss = event.unit or self.unit
        local wasAlive, wasIDs = self._noReviveAlive, self._noReviveIDs

        -- 前の update で生きている味方がいたか（いなければ全滅の後なので、戻ってきても倒さない）
        local anyAlive = false
        if wasAlive ~= nil then
            for i = 0, slots - 1 do
                if wasAlive[i] then
                    anyAlive = true
                    break
                end
            end
        end

        local alive, ids = {}, {}
        for i = 0, slots - 1 do
            local u = team:getTeamUnit(i)                    -- 戦闘不能の枠は nil
            if u ~= nil then
                removeAllOfType(u:getTeamUnitCondition(), AUTO_REVIVE)
                local id = u:getUniqueID()
                ids[i] = id
                alive[i] = true
                if anyAlive and wasAlive[i] == false and wasIDs[i] == id then
                    Action.runActions(self, { unit = u, index = i, boss = boss, name = 'OnRevive' }, onRevive)
                    if u:isMyunit() then
                        u:setHP(0)
                        team:deadUnit(i)
                    end
                    alive[i] = team:getTeamUnit(i) ~= nil   -- 倒れていれば、また戻ったときも蘇生として扱う
                end
            else
                local dead = team:getTeamUnit(i, true)       -- 戦闘不能でも枠にいるユニット（空き枠は nil）
                if dead ~= nil then
                    ids[i] = dead:getUniqueID()
                end
                alive[i] = false
            end
        end
        self._noReviveAlive = alive
        self._noReviveIDs = ids
    end

    function component.initialize(dispatcher)
        dispatcher:addEventListener(Events.OnLoad, onLoad)
        dispatcher:addEventListener(Events.OnUpdate, onUpdate)
    end

    return component
end

_G.package.loaded[_NAME] = NoRevive
return NoRevive
