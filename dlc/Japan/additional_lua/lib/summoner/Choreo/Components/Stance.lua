------
-- summoner.Choreo.Components.Stance
--
-- 奥義の後の「構え」: after の奥義を撃ち終わったら seconds 秒その場で構え（行動しない）、
-- 止められなければ onSuccess、状態異常・ブレイクで止められたら onStatus / onBreak を実行する。
-- 出典: enemy/1305015.lua（13章HARD エミー）の modeChange（奥義の後 6 秒の窓。気絶・麻痺・氷結で中止し、
--   6 秒たつと奥義ゲージ・自然回復を奪う）と takeBreake（ブレイクで中止）。
--   草案 メイン39章HARD クオ・ヴァディスの「吸収」（奥義5・6 の後 6 秒の構え。止められなければ強化を奪う）。
--
-- 流れ（決めるのはホスト。開始・中止・成功を Sync で全端末へ配る）:
--   1. after の奥義が出る（takeSkill@commit）→ 撃ち終わり待ち
--   2. 撃ち終わり → 構え開始（buff のアイコン・onStart）。撃ち終わりは、奥義の後の最初の excuteAction
--      （奥義のアニメが終わると C++ が呼ぶ）か、奥義中を見た後に update で奥義中でなくなったのを見たとき
--      （奥義の終わりに気絶などしていると excuteAction の Lua を通らないため）。
--      撃ち終わりの時点で奥義ゲージが満タン（HP トリガーの UseSkill がすぐ出る）か倒れていれば構えない。
--   3. 構えている間は行動しない。excuteAction で攻撃タイマーを残り秒（切り上げ）に入れ直し、C++ に待たせる
--      （attack_delay の後の待ちと同じ道を通る。行動の連なりは切らない）。攻撃タイマーは整数秒なので、
--      残りが END_SLACK 秒以内の excuteAction では、その場で成功にしてそのまま行動させる（構えが 1 秒延びないように）。
--   4. stopBy の状態異常を持つ → 中止（onStatus）／ブレイク → 中止（onBreak）／
--      別の奥義が出た・StopStance → 黙って中止（HP トリガーを優先する）
--   5. seconds 秒たった → 成功。count があれば相手の強化の種類を数え（Party.countBuffKinds。効果時間つきだけ＝パッシブ・全体化は数えない）、
--      event.stacks / event.count に入れて onSuccess。count を指定して数が 0 なら onSuccess は実行しない
--
-- ⚠ excuteAction / update / takeSkill / takeBreake を使うため boss version >= 1.3。
-- ⚠ 数はホストが数えて配る（バフは端末ごとにあり、各端末で数えるとずれることがある）。
--   onStart / onStatus / onBreak / onSuccess は、ホストはその場で、ゲストは受信したときに実行する
--   （プレイヤーのバフの付け外しを hostDecide の handler の中で行わない）。
-- ⚠ ゲストのボスはホストの行動に合わせるだけなので、構えの判定と待たせる処理はホストだけが行う。
--
-- 設定:
--   key        string        識別名（Sync のチャンネル名と StopStance の指定に使う。既定 'stance'）
--   after      table         構えに入る奥義（Smash の index）の配列（必須）
--   seconds    number        構えの長さ（秒。既定 6）
--   buff       table         構えている間のアイコン { id =, icon = }（type 0・グループ -1 で付け、終わりで外す。任意）
--   stopBy     table         止める条件 { status = { type, ... }, breaking = true }（どちらも任意）
--   count      table         { kinds = { {type, ...}, ... } } 成功時に数える相手の強化の種類（1 ユニット・1 種類につき 1。効果時間つきだけ）
--   onStart    Action|list   構えに入ったとき
--   onSuccess  Action|list   止められずに seconds 秒たったとき（event.stacks / event.count = 数えた数）
--   onStatus   Action|list   状態異常で止められたとき
--   onBreak    Action|list   ブレイクで止められたとき
--
-- @example 奥義5・6 の後 6 秒の吸収（気絶・麻痺・氷結・ブレイクで中止。奪った数だけクリティカル率アップ）
--     boss:add(Stance{ key = 'absorb', after = { 5, 6 }, seconds = 6, buff = { id = 390503230, icon = 19 },
--         stopBy = { status = { 89, 91, 96 }, breaking = true },
--         count = { kinds = { { 1, 2 }, { 10, 146, 237 }, { 98 } } },
--         onStart = { Say{ ... } },
--         onSuccess = { DispelBuffs{ types = { 1, 2, 10, 146, 237, 98 } },
--                       StackBuff{ id = 390503240, type = 22, value = 5, max = 20, icon = 11 } },
--         onStatus = { Say{ ... } }, onBreak = { Say{ ... } } })
--     boss:add(Phases{ { at = 70, stop = true, actions = { StopStance{ key = 'absorb' }, UseSkill{ ... } } } })
------
local _NAME = 'summoner.Choreo.Components.Stance'
local _G = _G

local Events = require('summoner.Choreo.Events')
local Action = require('summoner.Choreo.Action')
local Sync = require('summoner.Choreo.Components.Sync')
local Party = require('summoner.Choreo.Party')

-- 配る値 = 種別 + 10 × 数
local MSG_START = 1     -- 構え開始
local MSG_STATUS = 2    -- 状態異常で中止
local MSG_BREAK = 3     -- ブレイクで中止
local MSG_QUIET = 4     -- 黙って中止（別の奥義が出た・StopStance）
local MSG_SUCCESS = 5   -- 成功（数を乗せる）

-- 構えの終わり際とみなす残り秒（この秒数以内に来た excuteAction で成功にする）
local END_SLACK = 0.5

local makeStance   -- 前方宣言（下で定義）

local Stance = setmetatable({}, {
    __call = function(_, config) return makeStance(config) end
})

function makeStance(config)
    config = config or {}
    assert(type(config.after) == 'table' and #config.after > 0,
           'Stance: after（構えに入る奥義の index の配列）が必要')
    local key = config.key or 'stance'
    local channel = 'stance:' .. key
    local after = {}
    for i = 1, #config.after do
        after[config.after[i]] = true
    end
    local seconds = config.seconds or 6
    local buff = config.buff
    local stopBy = config.stopBy or {}
    local stopStatus = stopBy.status or {}
    local stopBreak = stopBy.breaking == true
    local kinds = config.count ~= nil and config.count.kinds or nil

    -- per-instance のフィールド名（同じボスに Stance を複数置いても混ざらない）
    local prefix = '_stance_' .. key .. '_'
    local armedKey = prefix .. 'armed'     -- after の奥義が出て、撃ち終わりを待っている
    local seenKey = prefix .. 'seen'       -- その奥義中（kUnitState_skill）を update で見た
    local activeKey = prefix .. 'active'   -- 構えている
    local leftKey = prefix .. 'left'       -- 構えの残り秒（ホストが減らす）

    local component = { name = 'Stance' }

    -- 構えのアイコン（type 0。グループ -1 で、ほかのアイコン用のバフと消し合わない）
    local function showBuff(unit)
        if buff == nil or buff.id == nil then return end
        local c = unit:getTeamUnitCondition():addCondition(buff.id, 0, 0, seconds + 1, buff.icon or 0)
        if c ~= nil then
            c:setGroupID(-1)
        end
        megast.Battle:getInstance():updateConditionView()
    end

    local function hideBuff(unit)
        if buff == nil or buff.id == nil then return end
        local cond = unit:getTeamUnitCondition()
        local c = cond:findConditionWithID(buff.id)
        if c ~= nil then
            cond:removeCondition(c)
            megast.Battle:getInstance():updateConditionView()
        end
    end

    -- 全端末で同じことをする（ホストは decide の中で、ゲストは受信したときに）
    local function apply(self, code, count)
        local unit = self.unit
        if code == MSG_START then
            self[armedKey] = false
            self[seenKey] = false
            self[activeKey] = true
            self[leftKey] = seconds
            showBuff(unit)
            Action.runActions(self, { unit = unit }, config.onStart)
            return
        end
        if not self[activeKey] then
            return   -- 構えていない（終わりの二重の知らせは無視する）
        end
        self[activeKey] = false
        self[leftKey] = 0
        hideBuff(unit)
        if code == MSG_STATUS then
            Action.runActions(self, { unit = unit }, config.onStatus)
        elseif code == MSG_BREAK then
            Action.runActions(self, { unit = unit }, config.onBreak)
        elseif code == MSG_SUCCESS then
            if kinds == nil or count > 0 then
                Action.runActions(self, { unit = unit, stacks = count, count = count }, config.onSuccess)
            end
        end
    end

    -- ホストだけ: その場で行い、ゲストへ配る
    local function decide(self, code, count)
        if not self.isHostPlayer then
            return
        end
        count = count or 0
        apply(self, code, count)
        self:broadcast(channel, code + 10 * count)
    end

    -- 止める条件（ホスト）: 倒れた・ブレイク・状態異常。止めたら true
    local function checkStop(self, unit)
        if unit:getHP() <= 0 then
            decide(self, MSG_QUIET)
            return true
        end
        if stopBreak and unit:isBreak() then
            decide(self, MSG_BREAK)
            return true
        end
        if #stopStatus > 0 then
            local cond = unit:getTeamUnitCondition()
            for i = 1, #stopStatus do
                if cond:findConditionWithType(stopStatus[i]) ~= nil then
                    decide(self, MSG_STATUS)
                    return true
                end
            end
        end
        return false
    end

    -- 成功（ホスト）: 相手の強化の種類を数えて配る
    local function succeed(self)
        local count = 0
        if kinds ~= nil then
            count = Party.countBuffKinds(kinds, false)
        end
        decide(self, MSG_SUCCESS, count)
    end

    -- 撃ち終わり（ホスト）: 構えに入る。すぐ奥義が出る（ゲージ満タン）・倒れているときは構えない
    local function tryStart(self, unit)
        self[armedKey] = false
        self[seenKey] = false
        if unit:getHP() <= 0 then
            return
        end
        if unit:getBurstPoint() >= unit:getNeedSP() then
            return
        end
        decide(self, MSG_START)
    end

    -- start: per-instance 状態を初期化（規約 §6-3。前回の戦闘の構えを持ち越さない）
    local function onLoad(self, event)
        self[armedKey] = false
        self[seenKey] = false
        self[activeKey] = false
        self[leftKey] = 0
    end

    -- 奥義が出た（全端末。takeSkill@commit）。構えている間に出たら黙って中止（ホスト）。after の奥義なら撃ち終わり待ちへ
    local function onSmashCommit(self, event)
        if self[activeKey] then
            decide(self, MSG_QUIET)
        end
        if event.index ~= nil and after[event.index] then
            self[armedKey] = true
            self[seenKey] = false
        end
    end

    -- 行動の入口（ホスト）: 撃ち終わりなら構えに入る。構えている間は残り秒だけ C++ に待たせる。
    -- 終わり際（残り END_SLACK 秒以内）なら、その場で成功にしてそのまま行動させる
    local function onAction(self, event)
        if not self.isHostPlayer then
            return
        end
        local unit = event.unit or self.unit
        if self[armedKey] and self[seenKey] then
            tryStart(self, unit)
        end
        if self[activeKey] then
            if checkStop(self, unit) then
                return
            end
            local left = self[leftKey] or 0
            if left <= END_SLACK then
                succeed(self)
            else
                unit:setAttackTimer(math.ceil(left))
            end
        end
    end

    local function onUpdate(self, event)
        local unit = event.unit or self.unit
        -- 撃ち終わり待ち: 奥義中を見てから、奥義中でなくなったら構える（ホスト）
        if self[armedKey] then
            if unit:getUnitState() == kUnitState_skill then
                self[seenKey] = true
            elseif self[seenKey] and self.isHostPlayer then
                tryStart(self, unit)
            end
        end
        if not (self[activeKey] and self.isHostPlayer) then
            return
        end
        if checkStop(self, unit) then
            return
        end
        self[leftKey] = (self[leftKey] or 0) - (event.deltaTime or 0)
        if self[leftKey] <= 0 then
            succeed(self)
        end
    end

    -- ブレイクした（奥義がブレイクで切れたときは撃ち終わっていないので構えない）
    local function onBreakEvent(self, event)
        self[armedKey] = false
        self[seenKey] = false
        if stopBreak and self[activeKey] then
            decide(self, MSG_BREAK)
        end
    end

    function component.initialize(dispatcher)
        if not dispatcher:hasComponent('Sync') then
            dispatcher:add(Sync.create())
        end
        dispatcher:openChannel(channel, function(self, value)
            value = tonumber(value) or 0
            apply(self, value % 10, math.floor(value / 10))
        end)
        -- StopStance から key で呼ぶ（クラスに置き、個体は __index で引く）
        dispatcher._stanceStop = dispatcher._stanceStop or {}
        dispatcher._stanceStop[key] = function(self)
            self[armedKey] = false
            self[seenKey] = false
            if self[activeKey] then
                decide(self, MSG_QUIET)
            end
        end
        dispatcher:addEventListener(Events.OnLoad, onLoad)
        dispatcher:addEventListener(Events.OnSmashCommit, onSmashCommit)
        dispatcher:addEventListener(Events.excuteAction, onAction)
        dispatcher:addEventListener(Events.OnUpdate, onUpdate)
        dispatcher:addEventListener(Events.takeBreake, onBreakEvent)
    end

    return component
end

------
-- StopStance — 構えを黙って止める（撃ち終わり待ちも取り消す）。HP トリガーで構えより奥義を優先するときに Phases へ置く。
--   key  Stance の key（既定 'stance'。位置引数可）
--   全端末で実行してよい（止めて配るのはホストだけ。ゲストはホストの知らせで止まる）。
------
Stance.Stop = Action.define('StopStance', function(a, d, e)
    local key = a.key or a[1] or 'stance'
    local stops = d._stanceStop
    local stop = stops ~= nil and stops[key] or nil
    if stop == nil then
        print('[Choreo] StopStance: key=' .. tostring(key) .. ' の Stance がありません')
        return
    end
    stop(d)
end)

_G.package.loaded[_NAME] = Stance
return Stance
