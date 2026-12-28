------
-- summoner.Choreo.Components.OnPartySmash
--
-- 味方が奥義を使うたびに、自分に付いたバフの段数（アイコンの数字）を減らし、0 になったら onZero を実行する
-- （「奥義を N 回使うと解除」のような、残り回数のある状態）。
--
-- 残り回数は stack のバフの段数そのもの。バフが付いている間だけ減らす。
--   始める … StackBuff で残り回数ぶん積む（stacks = 残り回数）
--   戻す   … RemoveBuff で外してから積み直す
--   やめる … RemoveBuff で外す
-- 0 になったときは、この部品がバフを外してから onZero を実行する。
--
-- 出典: enemy/2064015.lua の checkPlayerSkill（update で味方の getBurstState が kBurstState_active に
--       なったのを数える）。
--
-- 数え方:
--   奥義・真奥義・超奥義とつなげたら、1 つずつ別々に数える（真奥義まで出したら 2 回、超奥義までなら 3 回）。
--   つなぎの技は前の技のカットイン中にだけ出せて、カットイン中は update が来ない。ボスから見えるのは最後に出た技だけ
--   なので、「その技までに何回使ったか」（counts）で数える。途中の技が見えたときは、増えた分だけ足す。
--
--     counts のキー  技                                    既定
--     arts           奥義                                  1
--     trueArts       真奥義（変身も）                      2
--     protagonist    主人公化                              2
--     superArts      超奥義                                3
--     phantom        ファントムバレット                    3
--     superPhantom   超奥義からのファントムバレット        4
--     albion         アルビオンブレイズ                    4
--     link           連携奥義（2 体がそれぞれ数えられる）  3
--
--   通常スキルと装備は数えない。バフが付いた時点でもう出ている奥義も数えない。
--
-- ⚠ update を使うため boss version >= 1.1。
-- ⚠ stack のバフは StackBuff で付ける（AttachBuff には段数が無い）。
-- ⚠ 減らすのは段数だけで、バフの効果量は変わらない。段数で効果を変えるなら Defense の countStack を使う。
-- ⚠ 残りが 10 以上なら、StackBuff に残りより大きい max も書く（書かないと、9 になるまでアイコンは MAX）。
--
-- 数えるのはホストだけ。減らした後の残りを全端末へ配るので、マルチでも同じ回数になる（ゲストの奥義も数える）。
--
-- 設定:
--   stack   number        残り回数を持つバフの id
--   onZero  Action|list   残りが 0 になったときに実行する（バフを外した後）
--   counts  number|table  技ごとの回数（任意）。数値ならどの技も同じ（1 なら、つなげても 1 回）。
--                         表なら書いた技だけ変える（例 { link = 2 }）。0 にした技は数えない
--
-- @example
--     boss:add(Mode{ initial = "pride", states = {
--         pride = { onEnter = { StackBuff{ id = 990001, type = 15, value = 0, offset = 200, stacks = 4, icon = 5, group = -1 } } },
--         free = {},
--     } })
--     boss:add(OnPartySmash{ stack = 990001, onZero = { SetMode{ "free" }, Say{ "慢心解除" } } })
------
local _NAME = 'summoner.Choreo.Components.OnPartySmash'
local _G = _G

local Events = require('summoner.Choreo.Events')
local Action = require('summoner.Choreo.Action')
local Sync = require('summoner.Choreo.Components.Sync')

-- その技までに奥義を使った回数
local COUNTS = {
    arts = 1,
    trueArts = 2,
    protagonist = 2,
    superArts = 3,
    phantom = 3,
    superPhantom = 4,
    albion = 4,
    link = 3,
}

-- 奥義の状態のユニットが、いま出している技（COUNTS のキー）
local function kindOf(unit)
    local skill = unit:getActiveBattleSkill()
    if skill == nil then   -- 主人公化と変身は、使用中の技が空になる
        return unit:getIsProtagonistMode() and 'protagonist' or 'trueArts'
    end
    if skill:isLinkSkill() then return 'link' end
    if skill:isAlbionBlaze() then return 'albion' end
    if skill:isSuperPhantomBullet() then return 'superPhantom' end
    if skill:isPhantomBullet() then return 'phantom' end
    if skill:isBurst3() then return 'superArts' end
    if skill:isBurst2() then return 'trueArts' end
    return 'arts'
end

-- 設定の counts を、全部の技の表にする
local function resolveCounts(config)
    local counts = {}
    for kind, n in pairs(COUNTS) do
        counts[kind] = type(config) == 'number' and config or n
    end
    if type(config) == 'table' then
        for kind, n in pairs(config) do
            assert(COUNTS[kind] ~= nil, 'Choreo.OnPartySmash: counts に無い技 ' .. tostring(kind))
            counts[kind] = n
        end
    end
    return counts
end

-- 段数（アイコンの数字）を書き換える。
-- 2 桁の数字は十の位が別の画像で、1 桁になっても消えずに残る。そのときはアイコンを一度消して作り直す
local function setStacks(cond, left)
    local battle = megast.Battle:getInstance()
    if cond:getNumber() > 9 and left <= 9 then
        local icon = cond:getThumbnailID()
        cond:setThumbnailID(0)
        battle:updateConditionView()
        cond:setThumbnailID(icon)
    end
    cond:setNumber(left)
    battle:updateConditionView()
end

local function OnPartySmash(config)
    local stack = config.stack
    assert(type(stack) == 'number', 'Choreo.OnPartySmash: stack（残り回数を持つバフの id）は数値')
    local counts = resolveCounts(config.counts)
    -- 1 体に複数置けるように、状態と同期の名前を stack ごとに分ける
    local CHANNEL = 'partySmash' .. stack
    local SEEN = '_partySmashSeen' .. stack

    local component = { name = 'OnPartySmash' }

    local function findStack(self)
        return self.unit:getTeamUnitCondition():findConditionWithID(stack)
    end

    local function onLoad(self, event)
        self[SEEN] = nil   -- 枠ごとの、いま続いている奥義で数え終わった回数
    end

    -- 前の update から、味方が奥義を使った回数
    local function countUsed(self)
        local seen = self[SEEN]
        local first = seen == nil   -- 最初の update は覚えるだけ（前の Wave から続いている奥義を数えない）
        if first then
            seen = {}
            self[SEEN] = seen
        end
        local team = megast.Battle:getInstance():getTeam(true)
        local used = 0
        for i = 0, 7 do
            local u = team:getTeamUnit(i)
            if u ~= nil and u:getBurstState() == kBurstState_active then
                local before, now = seen[i] or 0, counts[kindOf(u)]
                if now > before then
                    used = used + now - before
                    seen[i] = now
                end
            else
                seen[i] = 0
            end
        end
        return first and 0 or used
    end

    local function onUpdate(self, event)
        if not self.isHostPlayer then
            return
        end
        local used = countUsed(self)   -- バフが無い間も見続ける（付いた時点で出ている奥義を数えないため）
        if used == 0 then
            return
        end
        local cond = findStack(self)
        if cond ~= nil then
            self:hostDecide(CHANNEL, math.max(cond:getNumber() - used, 0))
        end
    end

    -- 残り回数を受け取る（全端末）
    local function apply(self, left)
        local cond = findStack(self)
        if left > 0 then
            if cond ~= nil then
                setStacks(cond, left)
            end
            return
        end
        if cond ~= nil then
            self.unit:getTeamUnitCondition():removeCondition(cond)
        end
        Action.runActions(self, { unit = self.unit, name = 'OnPartySmash' }, config.onZero)
    end

    function component.initialize(dispatcher)
        if not dispatcher:hasComponent('Sync') then
            dispatcher:add(Sync.create())
        end
        dispatcher:openChannel(CHANNEL, apply)
        Action.preregisterChances(dispatcher, config.onZero)
        dispatcher:addEventListener(Events.OnLoad, onLoad)
        dispatcher:addEventListener(Events.OnUpdate, onUpdate)
    end

    return component
end

_G.package.loaded[_NAME] = OnPartySmash
return OnPartySmash
