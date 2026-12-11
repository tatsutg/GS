------
-- summoner.Choreo.Components.Items
--
-- 装備（アイテムスキル）: 開幕に装備をセットし、Action UseItem で使う。使うときのモーションも決められる。
-- 出典: enemy/2004342.lua（大炎被験体γ－２）の setItemSkill(0, 108531501) / takeItemSkill(0) / setCoolTimer(0) /
--   takeAnimation(0, "attack5")。setItemSkill は敵 Lua 66 本、takeItemSkill は 61 本が使う。
--   モーションの差し替えは C++ TeamUnit::takeCast が呼ぶ takeCastItem で setNextAnimationName（既定は cast）。
--
-- ⚠ takeCastItem を使うため boss version >= 2.7。
-- ⚠ 装備の素材は enemy Lua の先頭の --@additionalItem で配信に載せる（makeAll が読む）。codegen が slots から自動で出す。
--    無いと本番で装備のエフェクトが端末に落ちない。
-- ⚠ engine は敵の装備を自分では使わない。使うのは UseItem だけ。UseItem は置いた場所で各端末が実行する
--    （Phases・Timeline・onUse は全端末で同じときに走るので同期は要らない。原作も各端末で takeItemSkill）。
-- ⚠ 使うと engine は今の行動を止めて装備のモーションに入る（TeamUnit::takeCast の resetPosition・resetStates）。
--    エフェクト spine のアニメは消える（装備自身のエフェクトは装備の spine で出る）。
-- ⚠ spine に cast の無いボスは anim を必ず指定する（無い名前のアニメを流すことになる）。被験体φ－２は attack5。
--
-- 設定:
--   slots  table   枠 → 装備ID（{ [0] = 108531501 }。枠は 0〜2）
--   anim   string  装備を使うモーション（省略時は engine 既定の cast）
--
-- Action:
--   UseItem{ slot = 0, resetCT = true }  枠 slot の装備を使う。セットしていない枠・ボスの HP が 0 なら何もしない。
--                                        resetCT（既定 true＝原作）で使った後に装備の CT を 0 に戻す
--
-- @example
--     boss:add(Items{ slots = { [0] = 108531501 }, anim = 'attack5' })
--     boss:add(Phases{ { at = 60, actions = { UseItem{ slot = 0 } } } })
------
local _NAME = 'summoner.Choreo.Components.Items'
local _G = _G

local Events = require('summoner.Choreo.Events')
local Action = require('summoner.Choreo.Action')

local makeItems
local Items = setmetatable({}, { __call = function(_, config) return makeItems(config) end })

makeItems = function(config)
    config = config or {}
    local slots = config.slots or {}
    local anim = config.anim

    local component = { name = 'Items' }

    local function onLoad(self, event)
        self._items = {}
        for slot, id in pairs(slots) do
            local index = tonumber(slot)
            self._items[index] = event.unit:setItemSkill(index, id)
        end
    end

    local function onCast(self, event)
        if anim ~= nil then
            event.unit:setNextAnimationName(anim)
        end
    end

    function component.initialize(dispatcher)
        dispatcher:addEventListener(Events.OnLoad, onLoad)
        dispatcher:addEventListener(Events.takeCastItem, onCast)
    end

    return component
end

Items.Use = Action.define('UseItem', function(a, d, e)
    local slot = a.slot or a[1] or 0
    local items = d._items
    local item = items and items[slot]
    local unit = d.unit
    if item == nil or not unit or unit:getHP() <= 0 then
        return
    end
    unit:takeItemSkill(slot)
    if a.resetCT ~= false then
        item:setCoolTimer(0)
    end
end)

_G.package.loaded[_NAME] = Items
return Items
