------
-- summoner.Choreo.Components.Counter
--
-- 共有カウンタ（summoner.Choreo.Counter）を、戦闘の頭で 0 に戻す Component。
-- 共有カウンタは敵どうし・wave をまたいで見える数の表で、Action AddCounter で足し、動的値 { counter = key } で読む
-- （Defense の cap・Say の args・AttachBuff の value など）。
--
-- 出典: モキュオンチャレンジ enemy/20851101.lua の start
--       （if megast.Battle:getInstance():getWaveNum() == 1 then self:resetChallengeState() end）。
--
-- 0 に戻すのは「wave1 で、まだバトルが始まっていない（battleState が active でない）」ときの start。
--   ・同じ wave の敵が何体置いても、バトルが始まる前に 0 に戻すだけなので結果は同じ
--   ・wave1 の途中で召喚された敵（バトル中に start が走る）は戻さない
--   ・wave2 以降に出る敵は戻さない（wave をまたいで数を持つ）
-- ⚠ start（version 1.0）だけを使う。置かないと前の戦闘の数が残る（モジュールの表は戦闘をまたいで残りうる）。
--
-- @example
--     boss:add(Counter{})
--     boss:add(Defense{ { cap = { counter = 'rekyuKill', base = 9999, per = 1999.8, maxCount = 20, floor = true } } })
--     boss:add(Reraise{ times = 999999, actions = { SetHP{ rate = 1 }, AddCounter{ key = 'rekyuKill' } } })
------
local _NAME = 'summoner.Choreo.Components.Counter'
local _G = _G

local Events = require('summoner.Choreo.Events')
local Store = require('summoner.Choreo.Counter')

local function battleNotStarted(battle)
    if battle.getBattleState == nil or kBattleState_active == nil then
        return true
    end
    return battle:getBattleState() ~= kBattleState_active
end

local function Counter(config)
    local component = { name = 'Counter' }

    local function onLoad(self, event)
        local battle = megast.Battle:getInstance()
        if battle:getWaveNum() == 1 and battleNotStarted(battle) then
            Store.reset()
        end
    end

    function component.initialize(dispatcher)
        dispatcher:addEventListener(Events.OnLoad, onLoad)
    end

    return component
end

_G.package.loaded[_NAME] = Counter
return Counter
