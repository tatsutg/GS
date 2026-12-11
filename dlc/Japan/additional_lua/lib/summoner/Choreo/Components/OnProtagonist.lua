------
-- summoner.Choreo.Components.OnProtagonist
--
-- 相手チーム（既定＝プレイヤー）に「主人公化中のユニット」がいるかを監視し、いない → いる の立ち上がりで
-- `onEnter`、いる → いない の立ち下がりで `onExit` のアクションを流す（MEGA_D-9982）。
-- 例: 「主人公化ユニットがいるとクリティカル率ダウン」＝ onEnter でボスにクリティカル率のマイナスを付け、onExit で外す。
--
-- アクションは Action.runActions 経由なのでバフに限らない（メッセージ・Mode 遷移・エスケープ関数なども書ける）。
-- event.unit は**ボス自身**（AttachBuff などの対象を省略するとボスに付く）。event.protagonist は主人公化中のユニット
--（onExit では立ち下がる直前のフレームまで見えていたユニットではなく nil。TeamUnit を持ち越さないため）。
--
-- ⚠ update を使うため boss version >= 1.1。
--
-- 主人公化の仕様（develop-v4.5.0。調べは Backlog MEGA_D-9982）:
--   - 主人公化中のユニットは 1 チームに 1 体だけ（Team::_ProtagonistUnit）。別タイプが発動すると入れ替わる
--   - 解けるのは死亡（Team::deadUnit）とクロスバトルの交代（CrossBattleControl::replaceTeamUnit）だけ。時間・ウェーブでは解けない
--   - 開始・終了のイベントは engine から来ないので update で毎フレーム見る（Team:getProtagonistUnit）
--
-- 同期: 主人公化の状態は engine が全端末へ配る（協力はホストが裁定して PROTAGONIST_RESULT）。
--   付ける condition も端末ローカルで決まるので host 分岐しない（全端末で同じ判定 → 同じ付与。[[PlayerStatus]] と同じ方針）。
--   ゲストの端末は主人公化の反映が通信の分だけ遅れる（その間は付け外しも遅れる）。⚠ 実機マルチ未検証。
--
-- ⚠ 主人公化の API（Team:getProtagonistUnit・getProtagonistType）が無いアプリでは何もしない（古いアプリで DLC の Lua が動いても落とさない）。
-- ⚠ 前のユニットを TeamUnit のまま覚えない（レイドの入れ替えで片付けられる・クロスでは控えに戻る）。覚えるのは「いるか」とタイプだけ。
--
-- @example 主人公化ユニットがいるとクリティカル率ダウン（いる間は付いたまま。解除されても付け直す）
--     boss:add(OnProtagonist{
--         buffs = { { id = 99820001, type = 22, value = -30, icon = 12, group = -1 } },
--     })
--
-- @example 立ち上がり・立ち下がりで 1 回だけ流すアクション（メッセージなど。ここで付けたバフは解除されても付け直さない）
--     boss:add(OnProtagonist{
--         onEnter = { Say{ key = 'PROTAGONIST_MESSAGE1', text = '主人公化ユニットがいるとクリティカル率ダウン' } },
--     })
--
-- @example 終焉（タイプ 5）と進撃（タイプ 7）の主人公化のときだけ
--     boss:add(OnProtagonist{ protagonistType = { 5, 7 }, onEnter = { ... }, onExit = { ... } })
--
-- 設定:
--   buffs            table        いる間ずっとボスに付けておくバフの列（{ id, type, value, icon, group, priority, time }）。
--                                  いる → 付ける・消えていたら付け直す（プレイヤーの解除など。kReapplySec ごとに確かめる）・
--                                  いない → 外す。id は付け外しに使うので必須・ほかのバフと重ならない値にする。
--                                  付け方は HateTarget の targetBuff と同じ（生の addCondition。group 省略で type）
--   onEnter          Action|list  いない → いる の立ち上がりで 1 回
--   onExit           Action|list  いる → いない の立ち下がりで 1 回（タイプで絞っているときは、絞りに合わなくなったときも）
--   protagonistType  number|table  主人公化のタイプ（Team:getProtagonistType。1 覇道・4 天命・5 終焉・6 破壊・7 進撃）。
--                                  省略でどのタイプでも。リストはいずれか一致
--   side             string       監視するチーム 'player'(既定) | 'enemy'
--   key              string       複数の OnProtagonist を併用するとき状態キーを分ける（任意）
------
local _NAME = 'summoner.Choreo.Components.OnProtagonist'
local _G = _G

local Events = require('summoner.Choreo.Events')
local Action = require('summoner.Choreo.Action')

-- buffs が消えていないかを確かめる間隔（秒）。付けられない状態（無効化など）で毎フレーム addCondition を叩かないため
local kReapplySec = 0.5

-- バフを付ける・外す（生の addCondition / removeCondition。HateTarget の attachBuff / detachBuff と同じ形。
-- Buff モジュールの __call は使わない〔takeDamageValue の最中の実機クラッシュの前例〕）
local function attachBuff(unit, cfg)
    local c = unit:getTeamUnitCondition():addCondition(cfg.id, cfg.type, cfg.value or 0, cfg.time or 99999, cfg.icon or 0)
    if c ~= nil then
        c:setGroupID(cfg.group or cfg.type)
        c:setPriority(cfg.priority or cfg.value or 0)
    end
    return c
end

local function detachBuff(unit, id)
    local cond = unit:getTeamUnitCondition()
    local old = cond:findConditionWithID(id)
    if old ~= nil then cond:removeCondition(old) end
end

-- チームに（タイプの絞りに合う）主人公化中のユニットがいれば、そのユニットを返す（いなければ nil）。
-- Defense の protagonistPresent と同じ判定（Component どうしの依存を増やさないため小さく複製する）
local function findProtagonist(team, wantTypes)
    if team == nil or team.getProtagonistUnit == nil then
        return nil
    end
    local u = team:getProtagonistUnit()
    if u == nil or u == false then
        return nil
    end
    if wantTypes ~= nil then
        local t = team.getProtagonistType ~= nil and team:getProtagonistType() or 0
        for i = 1, #wantTypes do
            if t == wantTypes[i] then
                return u
            end
        end
        return nil
    end
    return u
end

local function OnProtagonist(config)
    config = config or {}
    local isPlayerSide = config.side ~= 'enemy'
    local flagKey = '_onProtagonist' .. (config.key or '')
    local wantTypes = config.protagonistType
    if type(wantTypes) == 'number' then
        wantTypes = { wantTypes }
    end
    local buffs = config.buffs or {}
    for i = 1, #buffs do
        assert(type(buffs[i].id) == 'number' and type(buffs[i].type) == 'number',
            'Choreo.OnProtagonist: buffs は id と type（数値）が必須（id は付け外しに使う）')
    end
    local timerKey = flagKey .. 'Timer'
    local component = { name = 'OnProtagonist' }

    -- 状態は per-instance（規約 §6-3）
    local function onLoad(self, event)
        self[flagKey] = false
        self[timerKey] = 0
    end

    -- いる間: buffs を付けておく（消えていたら付け直す）
    local function keepBuffs(boss)
        local cond = boss:getTeamUnitCondition()
        local changed = false
        for i = 1, #buffs do
            if cond:findConditionWithID(buffs[i].id) == nil then
                attachBuff(boss, buffs[i])
                changed = true
            end
        end
        if changed then
            megast.Battle:getInstance():updateConditionView()
        end
    end

    local function removeBuffs(boss)
        for i = 1, #buffs do
            detachBuff(boss, buffs[i].id)
        end
        if #buffs > 0 then
            megast.Battle:getInstance():updateConditionView()
        end
    end

    local function onUpdate(self, event)
        local was = self[flagKey]
        if was == nil then return end
        local team = megast.Battle:getInstance():getTeam(isPlayerSide)
        local p = findProtagonist(team, wantTypes)
        local now = p ~= nil
        local boss = event.unit or self.unit
        if now == was then
            -- いる間は buffs を確かめて、消えていたら付け直す（間隔は kReapplySec）
            if now and #buffs > 0 then
                self[timerKey] = (self[timerKey] or 0) + (event.deltaTime or 0)
                if self[timerKey] >= kReapplySec then
                    self[timerKey] = 0
                    keepBuffs(boss)
                end
            end
            return
        end
        self[flagKey] = now
        self[timerKey] = 0
        if now then
            keepBuffs(boss)
        else
            removeBuffs(boss)
        end
        local actions
        if now then
            actions = config.onEnter
        else
            actions = config.onExit
        end
        if actions ~= nil then
            Action.runActions(self, {
                unit = boss, boss = boss, protagonist = p,
                name = now and 'OnProtagonistEnter' or 'OnProtagonistExit',
            }, actions)
        end
    end

    function component.initialize(dispatcher)
        dispatcher:addEventListener(Events.OnLoad, onLoad)
        dispatcher:addEventListener(Events.OnUpdate, onUpdate)
    end

    return component
end

_G.package.loaded[_NAME] = OnProtagonist
return OnProtagonist
