------
-- summoner.Choreo.Components.Smash
--
-- 奥義（スキル）の行動抽選 Component。Selector 基底 + takeSkill。
-- 実行時に Burst（奥義）状態へ移行する。マルチ同期は内部の Sync が自動処理。
--
-- カットイン: cutin = { [index] = 種別 }（通常発動でも強制発動でも index 紐付けで使用）
--   種別: Choreo.Cutin.Arts(0=奥義) / Choreo.Cutin.TrueArts(1=真奥義) / 無指定=カットインなし
--
-- 任意奥義の強制発動: UseSkill Action（フェーズ等から）。
--
-- @example
--     boss:add(Smash{
--         weights = { [1]=50, [2]=50 }, activeSkills = { [1]=7, [2]=8 },
--         cutin   = { [2] = Choreo.Cutin.ShinOugi },     -- 奥義2は真奥義カットイン
--     })
--     boss:add(Phases{ { at=60, actions = {
--         UseSkill{ index = 2, invincible = 5, keepGauge = true },  -- 奥義2を強制発動
--     } } })
--     -- 開幕 20 秒のタイマーで奥義4を強制し、その奥義が出たときだけ INFO と一番左のユニットの死亡
--     boss:add(ExtraTimer{ key = 'leftDeath', maxTime = 20, loopLimit = 1, onRound = {
--         UseSkill{ index = 4, keepGauge = true, onUse = {
--             Say{ 'LEFT_DEAD_MESSAGE1', color = Choreo.Color.red },
--             FixedDamage{ rate = 1, target = Targeting{ side = 'player', pick = 'leftmost' } },
--         } },
--         ExtraTimer.Remove{ key = 'leftDeath' },
--     } })
--
-- ⚠ keepGauge を使う場合は update を使うため boss version >= 1.1。
------
local _NAME = 'summoner.Choreo.Components.Smash'
local _G = _G

local Events = require('summoner.Choreo.Events')
local Selector = require('summoner.Choreo.Components.Selector')
local Action = require('summoner.Choreo.Action')

-- keepGauge 復元: 強制奥義が skill 状態を抜けたら saveBP を戻す（実ボス「奥義後に addSP(saveBP)」相当）
local function restoreUpdate(self, event)
    if not self._SmashRestorePending then
        return
    end
    if self.unit:getUnitState() == kUnitState_skill then
        self._SmashRestoreSaw = true                       -- 奥義中を確認
    elseif self._SmashRestoreSaw then
        self.unit:addSP(self._SmashRestoreSaveBP or 0)     -- 奥義を抜けた → ゲージ復元
        self._SmashRestorePending = nil
        self._SmashRestoreSaw = nil
        self._SmashRestoreSaveBP = nil
    end
end

local makeSmash   -- 前方宣言

local Smash = setmetatable({}, {
    __call = function(_, config) return makeSmash(config) end
})

function makeSmash(config)
    local component = Selector.makeComponent({
        name = 'Smash',
        event = Events.OnSmash,
        channel = 'skill',
        animBase = 'skill',    -- C++ 既定アニメ名（takeSkill → "skill<N>"）
        trigger = function(unit, index, cutin)
            if cutin ~= nil then
                unit:takeSkillWithCutin(index, cutin)   -- カットイン付き発動
            else
                unit:takeSkill(index)
            end
        end,
        onExecute = function(self, unit, index)
            unit:setBurstState(kBurstState_active)       -- 奥義状態へ
            if self._SmashRestoreArmed then              -- keepGauge: 強制奥義が出たら復元待ちへ
                self._SmashRestoreArmed = nil
                self._SmashRestorePending = true
                self._SmashRestoreSaw = nil
            end
            -- UseSkill{ onUse }: 強制した奥義が出たときだけ走らせる（通常ローテの同じ index では走らない）
            local forced = self._SmashForcedOnUse
            if forced ~= nil and forced.index == index then
                self._SmashForcedOnUse = nil
                Action.runActions(self, { unit = unit, name = 'OnUse', index = index, forced = true },
                                  forced.actions)
            end
        end,
        config = config,
    })

    -- 強制発動の onUse はインスタンスごとに戦闘の頭で消す（リトライで前の戦闘の待ちを持ち越さない）
    local function onLoad(self, event)
        self._SmashForcedOnUse = nil
    end

    -- keepGauge 復元用に update を追加
    local baseInit = component.initialize
    component.initialize = function(dispatcher)
        baseInit(dispatcher)
        dispatcher:addEventListener(Events.OnLoad, onLoad)
        dispatcher:addEventListener(Events.OnUpdate, restoreUpdate)
    end

    -- ゲージ保存（UseSkill{keepGauge=true} 用）
    component.armSmashGauge = function(self)
        self._SmashRestoreSaveBP = self.unit:getBurstPoint()
        self._SmashRestoreArmed = true
    end

    return component
end

------
-- UseSkill Action: 任意奥義を強制発動する（フェーズ等から）
--   index      number  強制発動する奥義インデックス
--   invincible number  (任意) 発動中の無敵秒数（setInvincibleTime）
--   keepGauge  bool    (任意) 発動前のゲージを保存し、奥義後に復元（ボスの本来ゲージを消費しない）
--   cutin      number  (任意) **この発動だけ**のカットイン種別（Choreo.Cutin.*。1回限りの上書き）
--   now        bool    (任意) true でゲージを使わず、その場で takeSkill(index) を呼んで出す（ホストだけ。ゲストへは二段発火で配る）。
--                      ボスでない敵や、Advance で行動の入口を取り消している敵は、ゲージを満タンにしても奥義が出ないため
--                      （出典: unit/501491111.lua の attackBranch は takeSkill を直接呼ぶ）。攻撃・奥義の最中には呼ばない
--   onUse      list    (任意) **この強制発動が出たときだけ**走らせる Action 列（通常ローテの同 index では走らない）。
--                      奥義が実際に出た時点（二段発火の pass2・全端末）で1回。気絶・ブレイク中などで奥義が遅れれば一緒に遅れる。
--                      後から別の UseSkill を呼ぶと、強制する index と一緒にこちらも差し替わる（onUse 無しなら消える）。
-- 常時のカットインは Smash の cutin[index]（index 紐付け）。cutin 指定はそれより優先され、
-- 通常ローテの同 index には影響しない（出典: 実ボス慣用＝発動ごとに takeSkillWithCutin を出し分け）。
-- onUse の出典: 実ボスのトリガー奥義の慣用（トリガーで強制した奥義が出たときにだけ INFO などを出す。
-- 例 enemy/2064595.lua は HP トリガーで奥義4を強制し、takeSkill で立てたフラグで奥義の後に INFO を出す）。
-- ⚠ onUse の中の Chance は事前登録されない（Smash の onUse と違い同期の口が無い）ので使わない。
--   event に useCount は載らない（perUse は 0 回・IfUseCount は何もしない）。
------
Smash.UseSkill = Action.define('UseSkill', function(a, d, e)
    local index = a.index or a[1]
    if a.keepGauge then
        d:armSmashGauge()                  -- ゲージ保存（復元は奥義後）
    end
    d:forceSmash(index, a.cutin)           -- 次の奥義抽選を強制 index に（cutin=この発動だけの上書き）
    if a.onUse ~= nil then
        d._SmashForcedOnUse = { index = index, actions = a.onUse }
    else
        d._SmashForcedOnUse = nil
    end
    if a.now then
        if d.isHostPlayer then
            d.unit:takeSkill(index)         -- その場で出す（pass1 → 強制 index → 二段発火）
        end
    else
        d.unit:addSP(100)                   -- ゲージ満タン → エンジンが奥義発動
    end
    if a.invincible ~= nil then
        d.unit:setInvincibleTime(a.invincible)
    end
end)

_G.package.loaded[_NAME] = Smash
return Smash
