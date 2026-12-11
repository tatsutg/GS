------
-- summoner.Choreo.Targeting
--
-- Action の target= に渡すターゲット指定子。
-- getTeam / getTeamUnit ループ（[06] §探索）を隠蔽する。
--
-- @example
--     AttachBuff{ ..., target = Targeting{ side="player", pick="lowestHP" } }
--     GainSP{ value = 300, target = Targeting{ side="player", pick="leader" } }
--     SetHP{ target = Targeting{ side="enemy", pick="byEnemyID", enemyID = 2064571 }, value = 0 }   -- 召喚した設置兵器を壊す
--     FixedDamage{ rate = 1, target = Targeting{ side="player", pick="leftmost" } }   -- 一番左のユニットを倒す
--     AttachBuff{ ..., target = Targeting{ pick="hit" }, weight = 100 }                -- OnHit の中で、当たった相手に付ける
--
-- pick="byEnemyID": その side のチームで、敵 ID（getEnemyID）が enemyID の最初のユニット（SpawnEnemy・Minions と同じ ID）。
--   出典: enemy/2064570.lua ほか ツァイバーZ の pileCheck（HP のトリガーでグラーシーザを setHP(0)）。
-- pick="held" / "notHeld": Hold（掴み）で掴んでいる相手の列／その side の生きている相手のうち掴んでいない相手の列（枠の順）。
--   掴んでいないときは held が空・notHeld が全員。出典: グロイツ（enemy/2004346.lua ほか）の targetList（holdStart で掴む相手）。
-- pick="random": その side の生きている相手からランダムに 1 体（summoner.Random.sample）。
--   乱数なので、ホストが決めて配る部品（HoldStart・Grab の target）で使う。各端末で解決する Action に書くと端末ごとに違う相手になる。
--   出典: unit/500841013.lua（巨大シーリア）の tryGlab（味方からランダムに 1 体を掴む）。
-- highestSP / highestHP / lowestHP のオプション:
--   absolute = true : HP を割合（getHP / getCalcHPMAX）でなく値（getHP）で比べる（出典: enemy/2004346.lua の checkTarget＝今の HP が一番高い味方）
--   ties = true     : 同じ値の相手を全員、列で返す（既定は枠の小さい 1 体。出典: unit/501771313.lua の checkTarget＝奥義ゲージ最大の全員）
------
local _NAME = 'summoner.Choreo.Targeting'
local _M = {}
local _G = _G

local Random = require('summoner.Random')

_M.MAX_INDEX = 7   -- チーム枠 0..7

local meta = {}
meta.__index = meta
meta.__choreoTargeting = true

local function teamOf(side)
    if side == 'enemy' then
        return megast.Battle:getInstance():getTeam(false)
    end
    -- 'player' 既定（プレイヤー側チーム）
    return megast.Battle:getInstance():getTeam(true)
end

------
-- 対象を解決する
-- @return TeamUnit | array of TeamUnit（pick="all" のとき）| nil
------
function meta:resolve(dispatcher, event)
    -- side 指定 × pick 省略は pick='self'(ボス)を返す典型ミス → 弾く（プレイヤー狙いのつもりが自分を返す）
    assert(self.pick ~= nil or self.side == nil or self.side == 'self',
           'Choreo: Targeting に side を指定したら pick も指定すること（pick 省略は self=ボスになる）')
    local pick = self.pick or 'self'

    -- 当たった相手（OnHit の Action の中だけ。OnHit が event.enemy に入れる）。side は見ない。
    --   出典: 2035042 の attackDamageValue（当たった event.enemy に execAddBuff）。
    --   ほかの場所（onUse・Phases など）には当たった相手がいないので nil（AttachBuff は何もしない）。
    if pick == 'hit' then
        if event ~= nil and event.name == 'OnHit' and event.enemy ~= nil and event.enemy ~= false then
            return event.enemy
        end
        return nil
    end

    if pick == 'self' or self.side == 'self' then
        return dispatcher.unit
    end

    if pick == 'hate' then
        -- 累計ダメ最大（HateTarget Component と併用）。
        -- ⚠ 自動蘇生で同じ枠が**別のユニットオブジェクトとして再登録される**実装があり、その場合
        --    engine の getHateTarget() は死亡前の実体を返し続ける（累計は枠番号で持っているので
        --    フォーカス表示は蘇生後のユニットに出たまま）。その実体に addCondition しても何も起きない。
        --    そこで**枠番号で今のユニットを取り直す**。戦闘不能なら getTeamUnit が nil を返す。
        --    死亡前の実体へのメソッド呼び出しが安全とは限らないので getIndex は pcall で包む。
        local t = dispatcher.unit:getHateTarget()
        if t == nil or t == false then
            -- engine のマークが外れている間（ボスの攻撃で相手の HP が 0 以下になった直後など。HateTarget が付け直すまで）は、
            -- HateTarget が決めた1位の枠で代用する
            local top = dispatcher._hateTargetIndex
            if top ~= nil and top >= 0 then
                return megast.Battle:getInstance():getTeam(true):getTeamUnit(top)
            end
            return nil
        end
        local ok, idx = pcall(t.getIndex, t)
        if not ok or idx == nil then
            return nil
        end
        return megast.Battle:getInstance():getTeam(true):getTeamUnit(idx)
    end

    if pick == 'hateTargets' then
        -- HateTarget のターゲット全員（count で上位 N 体にしたとき）。1位を先頭に、残りは枠の順。戦闘不能の枠は除く。
        -- HateTarget を宣言していない・まだ決まっていないときは空の列。
        local set = dispatcher._hateTargetSet
        local list = {}
        if set == nil then return list end
        local team = megast.Battle:getInstance():getTeam(true)
        local top = dispatcher._hateTargetIndex
        if top ~= nil and top >= 0 and set[top] then
            local u = team:getTeamUnit(top)
            if u ~= nil then list[#list + 1] = u end
        end
        for i = 0, _M.MAX_INDEX do
            if set[i] and i ~= top then
                local u = team:getTeamUnit(i)
                if u ~= nil then list[#list + 1] = u end
            end
        end
        return list
    end

    local team = teamOf(self.side or 'player')

    -- Hold で掴んでいる相手（held）・掴んでいない生きている相手（notHeld）。dispatcher._holdTargets は 枠番号 => true
    if pick == 'held' or pick == 'notHeld' then
        local held = dispatcher._holdTargets or {}
        local want = (pick == 'held')
        local list = {}
        for i = 0, _M.MAX_INDEX do
            local u = team:getTeamUnit(i)
            if u ~= nil and (held[i] == true) == want then
                list[#list + 1] = u
            end
        end
        return list
    end

    if pick == 'all' or pick == 'random' then
        local list = {}
        for i = 0, _M.MAX_INDEX do
            local u = team:getTeamUnit(i)
            if u ~= nil then
                table.insert(list, u)
            end
        end
        if pick == 'random' then
            return Random.sample(list)
        end
        return list
    end

    if pick == 'byBaseID' then
        for i = 0, _M.MAX_INDEX do
            local u = team:getTeamUnit(i)
            if u ~= nil and u:getBaseID3() == self.baseID then
                return u
            end
        end
        return nil
    end

    if pick == 'byEnemyID' then
        for i = 0, _M.MAX_INDEX do
            local u = team:getTeamUnit(i)
            if u ~= nil and u.getEnemyID ~= nil and u:getEnemyID() == self.enemyID then
                return u
            end
        end
        return nil
    end

    -- 生存している中で一番左のユニット（＝最小 index）。リーダーかどうかは見ない。
    --   出典: enemy/2064595.lua の startWave・2078890.lua のターゲット選び（for i = 0,6 で最初に見つかった
    --   getTeamUnit を「一番左のユニット」とする）。getTeamUnit は戦闘不能の枠に nil を返すので、
    --   倒れた枠は飛ばして次に左の生存ユニットになる。
    --   pick='leader' と違い、おためしクエストのように助っ人（枠 3）がリーダーでも枠の順で選ぶ。
    if pick == 'leftmost' then
        for i = 0, _M.MAX_INDEX do
            local u = team:getTeamUnit(i)
            if u ~= nil then
                return u
            end
        end
        return nil
    end

    -- リーダーユニット。engine の TeamUnit::getIsLeader() で判定する（TeamUnit.pkg に公開済み。
    --   実ボス慣用: enemy/2064545.lua:564 / 2078896.lua:721-732 ほか）。
    --   getTeamUnit は戦闘不能の枠に nil を返すため、
    --     ・リーダーが戦闘不能 → 生存している中で一番左（＝最小 index）へ自動でフォールバック
    --     ・蘇生 → 次の解決で自動的にリーダーへ戻る
    --   ＝追従の状態を Lua 側に持たなくてよい（評価のたびに引き直す）。
    --   フォールバックの規約は engine の Team::getLeader()（リーダー不在なら最小 index）と同じ。
    -- ⚠ マルチプレイでは getIsLeader() が **index==0 固定**になる（TeamUnit.cpp の isMultiPlay 分岐）。
    --    プレイヤーチームは全プレイヤーのユニットが1つの index 空間に入るため、
    --    全端末が同じ1体を指す（同期はズレない）が、**ゲストのリーダーは対象にならない**。
    if pick == 'leader' then
        local first = nil
        for i = 0, _M.MAX_INDEX do
            local u = team:getTeamUnit(i)
            if u ~= nil then
                if u:getIsLeader() then
                    return u
                end
                if first == nil then
                    first = u
                end
            end
        end
        return first
    end

    -- 奥義ゲージ（getBurstPoint）が最大の生存ユニット。同じ値なら index の小さい方。
    -- 出典: enemy/2004342.lua（大炎被験体γ－２）ほかの checkTarget（掴む相手＝奥義ゲージが高い者）
    -- highestSP（奥義ゲージ）・lowestHP / highestHP（HP の割合。absolute なら値）。
    -- 同じ値なら index の小さい方。ties なら同じ値の全員を列で返す。
    local lower = (pick == 'lowestHP')
    local higher = (pick == 'highestHP' or pick == 'highestSP')
    local best, bestScore, all = nil, nil, {}
    for i = 0, _M.MAX_INDEX do
        local u = team:getTeamUnit(i)
        if u ~= nil then
            local s
            if pick == 'highestSP' then
                s = u:getBurstPoint()
            elseif self.absolute then
                s = u:getHP()
            else
                s = u:getHP() / u:getCalcHPMAX()
            end
            if bestScore == nil or (lower and s < bestScore) or (higher and s > bestScore) then
                best, bestScore, all = u, s, { u }
            elseif s == bestScore then
                all[#all + 1] = u
            end
        end
    end
    if self.ties then
        return all
    end
    return best
end

setmetatable(_M, {__call = function(self, params)
    return setmetatable(params or {}, meta)
end})

_G.package.loaded[_NAME] = _M
return _M
