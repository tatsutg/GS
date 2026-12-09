------
-- summoner.Choreo.Components.StatusModeSwap
--
-- 奥義ゲージが満タンになった時点で自分が status のどれかなら、onStatus（状態異常の回復など）を実行し、
-- その奥義（smash）を撃った後、次の行動を選ぶ前に Mode を swap の表で入れ替える（onSwap）。
-- 満タンの時点で状態異常でなければ何もしない（モードはそのまま）。
-- 出典: 草案 メイン39章HARD クオ・ヴァディスの「奥義の選び方」（奥義ゲージが100になった時点でボスが毒・燃焼・気絶・麻痺なら、
--   状態異常を回復して今のモードの奥義を使い、吸収を経てモード変化）。
--   C++ TeamUnit::checkEnemySkill（ゲージが満タンになった同じフレームで奥義を出す。沈黙・麻痺・気絶・氷結・箱の間は出さない）。
--
-- 判定はホスト（決めたら全端末へ配る）:
--   - 奥義の抽選の直前（Selector の pass1。_beforePickHooks）: 強制（UseSkill）でなければ status を見る
--     （毒・燃焼は奥義を止めないので、満タンと同じフレームに奥義が出る）
--   - update: ゲージが満タンのまま奥義が出ていない（気絶・麻痺で止まっている）間に status を見る
--   - 決めた後に smash の奥義が出たら（takeSkill@commit）、次の抽選（Attack / Smash。強制は除く）の直前に入れ替える。
--     奥義の後の構え（Stance）の間は行動しないので、入れ替わるのは構えの後になる
--
-- ⚠ update / takeSkill を使うため boss version >= 1.2。Mode と、byMode を持つ Attack / Smash と組む。
-- ⚠ onStatus / onSwap は、ホストはその場で、ゲストは受信したときに実行する（全端末）。
-- ⚠ 1 体に 1 つだけ置く（状態のフィールド名と Sync のチャンネル名を固定で持つ）。
--
-- 設定:
--   status   table        見る状態異常の condition type（いずれか。必須）
--   smash    table        入れ替えのもとになる奥義の index の配列（必須。HP トリガーで強制する奥義は入れない）
--   swap     table        { 今のモード = 入れ替え先 }（必須）
--   onStatus Action|list  満タンの時点で状態異常だったとき（例 CureStatus）
--   onSwap   table        { 入れ替え先のモード = Action|list }（入れ替えたとき。INFO など）
--
-- @example 状態異常のまま奥義を使えるようになったら、回復して今のモードの奥義を撃ち、その後 A と B を入れ替える
--     boss:add(Mode{ initial = 'A', states = { A = {}, B = {} } })
--     boss:add(StatusModeSwap{ status = { 90, 97, 89, 91 }, smash = { 5, 6 }, swap = { A = 'B', B = 'A' },
--         onStatus = { CureStatus{} },
--         onSwap = { B = { Say{ text = '魔法の殻を割る奥義に変化' } }, A = { Say{ text = '物理の殻を割る奥義に変化' } } } })
--     boss:add(Attack{ byMode = { A = { sets = { {1}, {1, 2}, {2} }, restart = true },
--                                 B = { sets = { {3}, {3, 4}, {4} }, restart = true } } })
--     boss:add(Smash{ byMode = { A = { skill = 5 }, B = { skill = 6 } } })
------
local _NAME = 'summoner.Choreo.Components.StatusModeSwap'
local _G = _G

local Events = require('summoner.Choreo.Events')
local Action = require('summoner.Choreo.Action')
local Sync = require('summoner.Choreo.Components.Sync')
local Mode = require('summoner.Choreo.Components.Mode')

local CHANNEL = 'statusModeSwap'

-- 配る値 = 種別 + 10 × 入れ替え先の番号
local MSG_STATUS = 1    -- 満タンの時点で状態異常だった
local MSG_SWAP = 2      -- 入れ替える

-- ホストが持つ状態
local ARMED = 1         -- 満タンの時点で状態異常だった（smash の奥義を待つ）
local READY = 2         -- smash の奥義が出た（次の抽選の直前に入れ替える）

local STATE_KEY = '_statusModeSwapState'

local function StatusModeSwap(config)
    config = config or {}
    local status = config.status or {}
    assert(#status > 0, 'StatusModeSwap: status（見る状態異常の type の配列）が必要')
    assert(type(config.smash) == 'table' and #config.smash > 0, 'StatusModeSwap: smash（奥義の index の配列）が必要')
    assert(type(config.swap) == 'table', 'StatusModeSwap: swap（{ 今のモード = 入れ替え先 }）が必要')
    local smash = {}
    for i = 1, #config.smash do
        smash[config.smash[i]] = true
    end
    local swap = config.swap
    local onSwap = config.onSwap or {}

    -- 入れ替え先に番号を振る（配る値に使う。名前で並べて全端末で同じ番号にする）
    local targets, seen = {}, {}
    for _, to in pairs(swap) do
        if not seen[to] then
            seen[to] = true
            targets[#targets + 1] = to
        end
    end
    table.sort(targets)
    local targetIndex = {}
    for i = 1, #targets do
        targetIndex[targets[i]] = i
    end

    local component = { name = 'StatusModeSwap' }

    local function hasStatus(unit)
        local cond = unit:getTeamUnitCondition()
        for i = 1, #status do
            if cond:findConditionWithType(status[i]) ~= nil then
                return true
            end
        end
        return false
    end

    -- 全端末で同じことをする（ホストはその場で、ゲストは受信したときに）
    local function apply(self, code, idx)
        local event = { unit = self.unit }
        if code == MSG_STATUS then
            Action.runActions(self, event, config.onStatus)
        elseif code == MSG_SWAP then
            local to = targets[idx]
            if to == nil then
                return
            end
            Mode.transition(self, event, to)
            if onSwap[to] ~= nil then
                Action.runActions(self, event, onSwap[to])
            end
        end
    end

    -- ホスト: 満タンの時点で状態異常だった
    local function decideStatus(self)
        self[STATE_KEY] = ARMED
        apply(self, MSG_STATUS, 0)
        self:broadcast(CHANNEL, MSG_STATUS)
    end

    -- ホスト: 今のモードを入れ替え先へ
    local function swapNow(self)
        self[STATE_KEY] = nil
        local to = swap[self._mode]
        local idx = to ~= nil and targetIndex[to] or nil
        if idx == nil then
            return
        end
        apply(self, MSG_SWAP, idx)
        self:broadcast(CHANNEL, MSG_SWAP + 10 * idx)
    end

    -- start: per-instance 状態を初期化（規約 §6-3。前回の戦闘の予約を持ち越さない）
    local function onLoad(self, event)
        self[STATE_KEY] = nil
    end

    -- 抽選の直前（ホストの pass1）: 予約があれば入れ替え、奥義なら満タンの時点の状態異常を見る。強制（HP トリガー）は見ない
    local function beforePick(self, name, forced)
        if forced then
            return
        end
        if self[STATE_KEY] == READY then
            swapNow(self)
        end
        if name == 'Smash' and self[STATE_KEY] == nil and hasStatus(self.unit) then
            decideStatus(self)
        end
    end

    -- ゲージが満タンのまま奥義が止まっている（気絶・麻痺など）間に状態異常を見る（ホスト）
    local function onUpdate(self, event)
        if not self.isHostPlayer then
            return
        end
        local unit = event.unit or self.unit
        if unit:getHP() <= 0 or unit:getBurstPoint() < unit:getNeedSP() then
            return
        end
        if self.forcedSmash ~= nil and self:forcedSmash() ~= nil then
            return   -- HP トリガーなどの強制奥義を待っている
        end
        if self[STATE_KEY] == ARMED or not hasStatus(unit) then
            return
        end
        if self[STATE_KEY] == READY then
            swapNow(self)   -- 前の奥義の入れ替えを済ませてから、今回の分を決める
        end
        decideStatus(self)
    end

    -- smash の奥義が出た（全端末に来る。状態はホストだけが持つ）
    local function onSmashCommit(self, event)
        if not self.isHostPlayer then
            return
        end
        if self[STATE_KEY] == ARMED and event.index ~= nil and smash[event.index] then
            self[STATE_KEY] = READY
        end
    end

    function component.initialize(dispatcher)
        if not dispatcher:hasComponent('Sync') then
            dispatcher:add(Sync.create())
        end
        dispatcher:openChannel(CHANNEL, function(self, value)
            value = tonumber(value) or 0
            apply(self, value % 10, math.floor(value / 10))
        end)
        dispatcher._beforePickHooks = dispatcher._beforePickHooks or {}
        table.insert(dispatcher._beforePickHooks, beforePick)
        dispatcher:addEventListener(Events.OnLoad, onLoad)
        dispatcher:addEventListener(Events.OnUpdate, onUpdate)
        dispatcher:addEventListener(Events.OnSmashCommit, onSmashCommit)
    end

    return component
end

_G.package.loaded[_NAME] = StatusModeSwap
return StatusModeSwap
