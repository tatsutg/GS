------
-- summoner.Choreo.Components.OnAction
--
-- 行動のたびに: ボスが次の行動を始めるとき（excuteAction）に actions を実行する。every で「N 行動ごと」にもできる。
-- 出典: unit/500031113.lua（焔巨砦ゴルマーグ）の excuteAction（行動のたびに背中のゴブリンが投げるか手下を落とす。
--   10 行動目に手下を出し、そのあと 2〜7 行動ごとに出す＝nextSummonCounter）。
--
-- ⚠ excuteAction を使う（version 1.0）。行動を取り消さない（excuteAction の戻り値は変えない）。
-- ⚠ ホストだけで動く（ゲストは行動の決め方が違い、excuteAction の呼ばれ方がホストと同じにならないため）。
--    全端末で同じことをさせたいときは、ホストが決めて配る Action（ThrowLob など）か、engine が同期する Action
--    （SpawnEnemy）を置く。AttachBuff など各端末で動かす Action を置くとゲストに付かない。
--
-- 設定:
--   actions  Action|list  実行する Action 列
--   every    number|table 省略＝行動のたび / 数値 N＝N 行動ごと（N, 2N, …回目）/
--                         { first = 最初の回, min = 次までの最小, max = 次までの最大 }＝first 回目に実行し、
--                         そのあと min〜max 回（ランダム）ごと
--
-- @example
--     boss:add(OnAction{ actions = { ThrowLob{} } })
--     boss:add(OnAction{ every = { first = 10, min = 2, max = 7 }, actions = { SpawnEnemy{ enemy = 100161010 } } })
------
local _NAME = 'summoner.Choreo.Components.OnAction'
local _G = _G

local Events = require('summoner.Choreo.Events')
local Action = require('summoner.Choreo.Action')
local Random = require('summoner.Random')

local function OnAction(config)
    config = config or {}
    local actions = config.actions
    local every = config.every
    local key = {}   -- 同じボスに OnAction を複数置いても状態を分ける

    if type(every) == 'number' then
        assert(every >= 1, 'Choreo: OnAction の every は 1 以上')
    elseif type(every) == 'table' then
        assert(type(every.first or every.min) == 'number', 'Choreo: OnAction の every には first か min が要る')
    end

    local component = { name = 'OnAction' }

    local function nextGap()
        local lo = every.min or 1
        local hi = every.max or lo
        if hi < lo then
            hi = lo
        end
        return Random.range(lo, hi + 1)
    end

    local function onLoad(self, event)
        self._onActions = self._onActions or {}
        local next = nil
        if type(every) == 'table' then
            next = every.first or every.min
        end
        self._onActions[key] = { count = 0, next = next }
    end

    local function onExecute(self, event)
        if not self.isHostPlayer then
            return
        end
        local state = self._onActions and self._onActions[key]
        if state == nil then
            return
        end
        state.count = state.count + 1
        local fire = false
        if every == nil then
            fire = true
        elseif type(every) == 'number' then
            fire = (state.count % every) == 0
        elseif state.next ~= nil and state.count >= state.next then
            fire = true
            state.next = state.count + nextGap()
        end
        if fire then
            Action.runActions(self, event, actions)
        end
    end

    function component.initialize(dispatcher)
        dispatcher:addEventListener(Events.OnLoad, onLoad)
        dispatcher:addEventListener(Events.excuteAction, onExecute)
    end

    return component
end

_G.package.loaded[_NAME] = OnAction
return OnAction
