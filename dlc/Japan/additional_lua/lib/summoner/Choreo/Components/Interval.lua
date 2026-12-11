------
-- summoner.Choreo.Components.Interval
--
-- 画面に出ないタイマー: seconds 秒ごとに actions を実行する（ExtraTimer と違い、タイマーを表示しない）。
-- 出典: unit/500201313.lua（猛餓獣樹ゴロンドーラ）の update（summonTimer に deltaTime を貯め、30 秒ごとに summon）。
--
-- ⚠ update を使うため boss version >= 1.1。
-- ⚠ 各端末が自分の update で数える。ホストだけが行う Action（SpawnEnemy など）は Action の側でホストに限っている。
--    乱数で選ぶ Action を置くときは、その Action の同期の決まりに従う。
--
-- 設定:
--   seconds  number       間隔（秒）
--   actions  Action|list  seconds 秒たつごとに実行する
--   times    number       実行する回数の上限（省略で無制限）
--
-- @example
--     boss:add(Interval{ seconds = 30, actions = { SpawnEnemy{ enemy = 80310, max = 5 } } })
------
local _NAME = 'summoner.Choreo.Components.Interval'
local _G = _G

local Events = require('summoner.Choreo.Events')
local Action = require('summoner.Choreo.Action')

local function Interval(config)
    config = config or {}
    local seconds = config.seconds or config[1]
    assert(type(seconds) == 'number' and seconds > 0, 'Choreo: Interval の seconds は正の数')
    local actions = config.actions
    local times = config.times
    local key = {}   -- 同じボスに Interval を複数置いても状態を分ける

    local component = { name = 'Interval' }

    local function onLoad(self, event)
        self._intervals = self._intervals or {}
        self._intervals[key] = { elapsed = 0, count = 0 }
    end

    local function onUpdate(self, event)
        local state = self._intervals and self._intervals[key]
        if state == nil then
            return
        end
        if times ~= nil and state.count >= times then
            return
        end
        state.elapsed = state.elapsed + (event.deltaTime or 0)
        if state.elapsed >= seconds then
            state.elapsed = state.elapsed - seconds
            state.count = state.count + 1
            Action.runActions(self, event, actions)
        end
    end

    function component.initialize(dispatcher)
        dispatcher:addEventListener(Events.OnLoad, onLoad)
        dispatcher:addEventListener(Events.OnUpdate, onUpdate)
    end

    return component
end

_G.package.loaded[_NAME] = Interval
return Interval
