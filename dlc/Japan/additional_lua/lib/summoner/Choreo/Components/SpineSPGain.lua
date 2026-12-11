------
-- summoner.Choreo.Components.SpineSPGain
--
-- 大型ボス定型: 奥義ゲージの自然上昇を止め、spine の addSP イベント（攻撃モーション内の
-- 特定フレーム）に同期してゲージを加算する。内部は SPGain{0} + Timeline{addSP=…} の合成。
-- 出典: 大型ボス最頻出の run+addSP 慣用（docs/06 §4-A。enemy/ 326ファイル）。
--
-- 加算量は SetSpineSPGain アクションで実行時に変更できる（HPフェーズで「Add SP = 25」へ上げる 等。
-- Regen/SetRegen・SPGain/SetSPGain・AttackSPGain/SetAttackSPGain と同じ setter Action 規約）。
-- 出典: gb_104601（熾紅フロガスピサ）が HPトリガーで self.spValue を GD.HP30addSP に差し替える慣用。
--
-- 行動ごとの量（byIndex）: 1つの行動の中で addSP が何度も鳴るアニメ（チャージのように通常攻撃1回でゲージを満たす作り）は、
-- 行動（YAML の skills の枠番号＝Attack・Smash の番号）ごとに 1 回の量を変える。量は、いま撃っている行動
-- （確定した通常攻撃・奥義。全端末で同じ番号）で引き、書いていない行動は value。待機・戻りに入ったら行動の番号を外す。
-- 出典: enemy/2025449.lua の ATTACK_INFO[n].sp（行動ごとに spValue を差し替える）。魔神帥オージュ（500221413）の
--   attack1・attack2 は addSP が 5 回・attack3 は 10 回・attack4 は 11 回鳴る。
--
-- ⚠ spine 側に runScript-addSP イベントが打たれているボス専用。無い spine で使うと
--    ゲージが一切上がらないボスになる（ユニットボスは AttackSPGain を使うこと）。
--    ⚠ アニメごとに有無が違う。例: 熾紅フロガスピサ(500071113) は attack1-5 / skill2 にはあるが
--       attack6 / skill1 / skill3 / skill4 には無い＝その行動中はゲージが伸びない（原典どおり）。
-- ⚠ ゲージが満タンになると、ボスは行動の途中でも打ち切って奥義に入る（TeamUnit.cpp の checkEnemySkill）。
--    addSP が何度も鳴るアニメは、満タンになる回が最後のほうに来るよう byIndex で量を下げる。
-- ⚠ 加算はホストのみ（addSP はホスト権限操作）。
--
-- 設定:
--   value    number  addSP イベント1回のゲージ加算量（既定 20）。SetSpineSPGain で実行時に変更可。
--   byIndex  table   行動の番号 → addSP イベント1回の量（例 { [3] = 10, [4] = 10 }）。書かない行動は value。
--
-- SetSpineSPGain 引数:
--   value / 位置引数  絶対値セット ／ add  現在値からの相対（負も可・下限0）
--   index             書くとその行動の量だけを変える（byIndex に無い行動は、いまの value から add する）
--
-- @example
--     boss:add(SpineSPGain{ value = 20 })
--     boss:add(Phases{ { at = 75, actions = { SetSpineSPGain{ 25 } } } })   -- HP75% で Add SP=25
--     boss:add(SpineSPGain{ value = 20, byIndex = { [3] = 10, [4] = 10 } })  -- attack3・4 は 1 回 10
--     boss:add(Phases{ { at = 50, actions = { SetSpineSPGain{ index = 3, value = 12 } } } })
------
local _NAME = 'summoner.Choreo.Components.SpineSPGain'
local _G = _G

local Events = require('summoner.Choreo.Events')
local Action = require('summoner.Choreo.Action')
local SPGain = require('summoner.Choreo.Components.SPGain')
local Timeline = require('summoner.Choreo.Components.Timeline')

local makeSpineSPGain

local SpineSPGain = setmetatable({}, {
    __call = function(_, config) return makeSpineSPGain(config) end
})

function makeSpineSPGain(config)
    config = config or {}
    local value = config.value or config[1] or 20
    local byIndex = config.byIndex
    if byIndex ~= nil then
        assert(type(byIndex) == 'table', 'Choreo.SpineSPGain: byIndex は { 行動の番号 = 量 }')
        for k, v in pairs(byIndex) do
            assert(type(k) == 'number' and type(v) == 'number' and v >= 0,
                'Choreo.SpineSPGain: byIndex は { 行動の番号 = 0 以上の数 }')
        end
    end
    local component = { name = 'SpineSPGain' }

    function component.initialize(dispatcher)
        dispatcher:add(SPGain{ value = 0 })   -- 自然上昇オフ（加算は spine イベント同期のみ）
        dispatcher:add(Timeline{
            -- 加算量は per-instance に持つ（宣言値が初期値。SetSpineSPGain で実行時に変更する）。
            -- クロージャ変数に持つと同じボスIDの複数体・リトライで状態を共有する（docs/13 §6-3）。
            addSP = function(self, event)
                if not self.isHostPlayer then return end
                local v = nil
                local idx = self._spineSPGainIndex
                if idx ~= nil and self._spineSPGainByIndex ~= nil then
                    v = self._spineSPGainByIndex[idx]
                end
                if v == nil then v = self._spineSPGainValue end
                if v == nil then v = value end
                local unit = event.unit or self.unit
                unit:addSP(v)
            end,
        })
        dispatcher:addEventListener(Events.OnLoad, function(self, event)
            self._spineSPGainValue = value
            self._spineSPGainIndex = nil
            local t = {}
            if byIndex ~= nil then
                for k, v in pairs(byIndex) do t[k] = v end
            end
            self._spineSPGainByIndex = t
        end)
        -- いま撃っている行動の番号（確定した発火だけ。抽選の 1 回目は来ない）
        dispatcher:addEventListener(Events.OnAttackCommit, function(self, event)
            self._spineSPGainIndex = event.index
        end)
        dispatcher:addEventListener(Events.OnSmashCommit, function(self, event)
            self._spineSPGainIndex = event.index
        end)
        -- 行動が終わったら外す（登場・変身などの行動でないアニメの addSP は value）
        dispatcher:addEventListener(Events.takeIdle, function(self, event)
            self._spineSPGainIndex = nil
        end)
        dispatcher:addEventListener(Events.takeBack, function(self, event)
            self._spineSPGainIndex = nil
        end)
    end

    return component
end

-- 加算量を実行時に変更（HPフェーズ / Mode の onEnter 等から）。add で現在値からの相対指定。
-- index を書くと、その行動の量だけを変える。
SpineSPGain.Set = Action.define('SetSpineSPGain', function(a, d, e)
    local idx = a.index
    if idx ~= nil then
        local t = d._spineSPGainByIndex
        if t == nil then
            t = {}
            d._spineSPGainByIndex = t
        end
        if a.add then
            local cur = t[idx]
            if cur == nil then cur = d._spineSPGainValue or 0 end
            local v = cur + a.add
            t[idx] = v > 0 and v or 0
        else
            t[idx] = a.value or a[1] or 0
        end
        return
    end
    if a.add then
        local v = (d._spineSPGainValue or 0) + a.add
        d._spineSPGainValue = v > 0 and v or 0    -- 下限0（負の加算量を作らない）
    else
        d._spineSPGainValue = a.value or a[1] or 0
    end
end)

_G.package.loaded[_NAME] = SpineSPGain
return SpineSPGain
