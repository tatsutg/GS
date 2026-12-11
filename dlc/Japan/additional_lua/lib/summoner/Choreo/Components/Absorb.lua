------
-- summoner.Choreo.Components.Absorb
--
-- 吸収の技: 指定した技を出している間、ボスの攻撃の1ヒットを固定値に置き換え（相手の HP は残す）、与えた分だけボスを回復する。
-- 出典: unit/500201313.lua（猛餓獣樹ゴロンドーラ）・unit/500981313.lua（猛餓禁樹ゴールドーラ）の absorbFlg / attackDamageValue /
--   excuteAction（skill2 で absorbFlg を立て、attackDamageValue で value を 350（相手の HP が残り少なければ HP - 1）にして
--   takeHeal(value)。次の行動の頭で下ろす）。enemy/80311・200320013 ほかも同じ作り。
--
-- ⚠ attackDamageValue を使うため boss version >= 1.1。
-- ⚠ 技の予告（WARNING）には知らせない。相手の HP を残す（倒さない）吸収で、予告は技の倍率で大きめに出る（安全側）。
--    原典も、知らせの漏れの確認の allowlist（lua_gen/scripts/ops/warning_announce_allowlist.tsv の unit/500201313・500981313）に載っている。
-- ⚠ 原典どおり、回避されたヒット（value 0 で呼ばれる）も固定値に置き換える。
-- ⚠ ボス本体のヒット（attackDamageValue）だけが対象。弾（attackDamageValue_OrbitSystem）は置き換えない。
-- ⚠ 同期は要らない（attackDamageValue はその端末で当たったヒットごとに呼ばれる。原典も各端末で takeHeal）。
--
-- 設定:
--   attack  table   吸収にする通常攻撃の番号の配列（Attack の index）
--   smash   table   吸収にする奥義の番号の配列（Smash の index）
--   damage  number  1ヒットのダメージ（既定 350）
--   keepHP  number  相手に残す HP（既定 1。相手の HP が damage + keepHP 以下なら HP - keepHP だけ与える）
--   heal    number  与えたダメージに掛けて回復する率（既定 1＝等倍。0 で回復しない）
--
-- @example
--     boss:add(Absorb{ smash = { 6 } })                     -- 奥義6 の1ヒットを 350 にして 350 回復
--     boss:add(Absorb{ attack = { 2 }, damage = 1000, heal = 0.5 })
------
local _NAME = 'summoner.Choreo.Components.Absorb'
local _G = _G

local Events = require('summoner.Choreo.Events')

local function toSet(list)
    local set = {}
    for _, index in ipairs(list or {}) do
        set[index] = true
    end
    return set
end

local function Absorb(config)
    config = config or {}
    local attackSet = toSet(config.attack)
    local smashSet = toSet(config.smash)
    local damage = config.damage or 350
    local keepHP = config.keepHP or 1
    local heal = config.heal
    if heal == nil then
        heal = 1
    end

    local component = { name = 'Absorb' }

    local function onLoad(self, event)
        self._absorbing = false
    end

    local function onAttack(self, event)
        self._absorbing = attackSet[event.index] == true
    end

    local function onSmash(self, event)
        self._absorbing = smashSet[event.index] == true
    end

    local function onNextAction(self, event)
        self._absorbing = false
    end

    local function onAttackDamage(self, event)
        if not self._absorbing or event.enemy == nil then
            return
        end
        local hp = event.enemy:getHP()
        local value = damage
        if hp - damage <= keepHP then
            value = hp - keepHP
        end
        if value < 0 then
            value = 0
        end
        event.value = value
        if heal > 0 and value > 0 then
            event.unit:takeHeal(value * heal)
        end
    end

    function component.initialize(dispatcher)
        dispatcher:addEventListener(Events.OnLoad, onLoad)
        dispatcher:addEventListener(Events.OnAttackCommit, onAttack)
        dispatcher:addEventListener(Events.OnSmashCommit, onSmash)
        dispatcher:addEventListener(Events.excuteAction, onNextAction)
        dispatcher:addEventListener(Events.attackDamageValue, onAttackDamage)
    end

    return component
end

_G.package.loaded[_NAME] = Absorb
return Absorb
