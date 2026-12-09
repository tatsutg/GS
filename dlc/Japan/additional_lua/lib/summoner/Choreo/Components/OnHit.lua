------
-- summoner.Choreo.Components.OnHit
--
-- 行動（通常攻撃・奥義の index）が相手に当たった時に Action を実行するトリガー Component。
-- 「使った時」（Attack / Smash の onUse）と違い、回避された・相手が無敵だったときは実行しない。
--
-- 出典: 技を使う時に旗を立て、attackDamageValue の最初のヒットで処理して旗を下ろす定型
--       （2005440 の unitKillFLG / 1803017 の fixedDamage）。弾のヒットは attackDamageValue_OrbitSystem（2054276）。
--       当たった相手にバフを付ける形は 2035042 の attackDamageValue（execAddBuff(event.enemy, …)）。
--       C++ は BattleLogic::damageAffect が 1 ヒットごとに呼ぶ（値は最終倍率まで掛けた与ダメージ）。
--
-- ⚠ attackDamageValue_OrbitSystem を使うため boss version >= 1.9。
-- ⚠ 「当たった」と数えるのは、相手のユニット本体への、与ダメージが 0 より大きいヒット。
--     数えない: 回避（値 0）／無敵・非表示・変身中の相手（当たり判定から外れ、呼ばれない）／
--               自分の側への攻撃／相手の弾・設置物へのヒット／ダメージの取り分が 0 のヒット（DamageRate で 0 にした本体など）
--     数える  : バリアで防がれたヒット／かばうで肩代わりされたヒット（肩代わりした相手に当たった扱い）
-- ⚠ event.value は書き換えない（与ダメージは変えない。宣言順に影響しない）。
-- ⚠ どの行動のヒットかは「最後に成立した行動」（takeAttack@commit / takeSkill@commit）で決める。
--     本体のヒットは、その行動の最中（通常攻撃は kUnitState_attack、奥義は kUnitState_skill）だけ数える
--     （反射ダメージのように、行動の外で自分が攻撃側になるヒットを数えないため）。
--     弾のヒットは状態を見ない。次の行動が成立した後に着弾した弾は、次の行動のヒットとして扱う。
-- ⚠ 反射のバフを持つボスは、対象の行動の最中に攻撃されて返した反射ダメージもヒットに数える。
-- ⚠ ここの Action で味方の HP を削っても、技の予告（WARNING）とメッセージログには入らない
--     （知らせを受け付けるのは takeSkill の中だけ）。
-- ⚠ Chance は置けない（乱数の配信経路を持たない）。
--
-- 同期: 当たり判定は各端末がそれぞれ行う（協力マルチ）。当たった端末で Action を実行するだけで、配信はしない。
--       回避の判定は端末ごとの乱数なので、命中率が 100% を割る状況では端末で結果が食い違い得る。
--
-- 設定:
--   attack  table  takeAttack の index => Action|list  その通常攻撃が当たった時に実行
--   smash   table  takeSkill の index  => Action|list  その奥義が当たった時に実行
--   once    true（既定）= 1 回の使用につき、最初に当たった 1 回だけ
--           'target'   = 1 回の使用につき、当たった相手ごとに最初の 1 回（多段ヒットは 1 回・複数の相手はその数だけ）。
--                        データの状態異常と同じ数え方（BattleLogic の _AddConditionList。技 1 回で同じ相手に 1 回）
--           false      = 当たるたび（多段ヒット・複数の相手は、その数だけ）
--
-- Action に渡す event: { unit = ボス, name = 'OnHit', index, enemy = 当たった相手, value = 与ダメージ }
--   当たった相手を Action の対象にするときは target = Targeting{ pick = 'hit' }（YAML は target: hit）。
--
-- @example 奥義5 が味方に当たった時だけ、サブタンクを使う順の後ろから 2 個壊す
--     boss:add(OnHit{ smash = { [5] = { BreakSubTank{ count = 2, from = 'back' } } } })
-- @example スキル2 が当たった相手ごとに 1 回、燃焼（付与率 100%。相手の燃焼回避率・燃焼耐性が効く）
--     boss:add(OnHit{ once = 'target', attack = { [2] = {
--         AttachBuff{ target = Targeting{ pick = 'hit' }, id = 99000001, type = 97, value = 1500, time = 30, icon = 87, weight = 100 } } } })
------
local _NAME = 'summoner.Choreo.Components.OnHit'
local _G = _G

local Events = require('summoner.Choreo.Events')
local Action = require('summoner.Choreo.Action')

-- 状態のフィールド名を OnHit ごとに分けるための通し番号
-- （1 体に複数置いても、once の「もう実行した」の印を共有しない）
local hitCount = 0

local function OnHit(config)
    config = config or {}
    local tables = { attack = config.attack or {}, smash = config.smash or {} }
    local perTarget = config.once == 'target'
    local once = config.once ~= false
    local component = { name = 'OnHit' }

    hitCount = hitCount + 1
    local kindKey = '_onHit' .. hitCount .. 'Kind'     -- 最後に成立した行動の種類（'attack' / 'smash'）
    local indexKey = '_onHit' .. hitCount .. 'Index'   -- その index
    local doneKey = '_onHit' .. hitCount .. 'Done'     -- その使用でもう実行したか（once 用。'target' は相手の index の表）

    local function fresh()
        if perTarget then
            return {}
        end
        return false
    end

    -- 状態は per-instance（同じボス ID の複数体・リトライで共有しない）
    local function onLoad(self, event)
        self[kindKey] = nil
        self[indexKey] = nil
        self[doneKey] = fresh()
    end

    -- 行動が成立した回に、その種類と index を覚える
    local function tracker(kind)
        return function(self, event)
            self[kindKey] = kind
            self[indexKey] = event.index
            self[doneKey] = fresh()
        end
    end

    -- その行動の最中か（本体のヒット用）
    local function acting(unit, kind)
        local state = unit:getUnitState()
        if kind == 'smash' then
            return state == _G.kUnitState_skill
        end
        return state == _G.kUnitState_attack
    end

    -- isOrbit: 弾のヒット（attackDamageValue_OrbitSystem。event.unit は弾）
    local function hitListener(isOrbit)
        return function(self, event)
            local kind = self[kindKey]
            if kind == nil then
                return
            end
            local index = self[indexKey]
            local actions = tables[kind][index]
            if actions == nil or (once and not perTarget and self[doneKey]) then
                return
            end
            local value = event.value
            if type(value) ~= 'number' or value <= 0 then
                return
            end
            local boss = self.unit
            local target = event.enemy
            if boss == nil or boss == false or target == nil then
                return
            end
            if target:getParentTeamUnit() ~= nil or target:getisPlayer() == boss:getisPlayer() then
                return
            end
            if not isOrbit and not acting(boss, kind) then
                return
            end
            if perTarget then
                local done = self[doneKey]
                if type(done) ~= 'table' then
                    done = {}
                    self[doneKey] = done
                end
                local key = target:getIndex()
                if done[key] then
                    return
                end
                done[key] = true
            else
                self[doneKey] = true
            end
            Action.runActions(self, { unit = boss, name = 'OnHit', index = index, enemy = target, value = value }, actions)
        end
    end

    function component.initialize(dispatcher)
        dispatcher:addEventListener(Events.OnLoad, onLoad)
        dispatcher:addEventListener(Events.OnAttackCommit, tracker('attack'))
        dispatcher:addEventListener(Events.OnSmashCommit, tracker('smash'))
        dispatcher:addEventListener(Events.attackDamageValue, hitListener(false))
        dispatcher:addEventListener(Events.attackDamageValue_OrbitSystem, hitListener(true))
    end

    return component
end

_G.package.loaded[_NAME] = OnHit
return OnHit
