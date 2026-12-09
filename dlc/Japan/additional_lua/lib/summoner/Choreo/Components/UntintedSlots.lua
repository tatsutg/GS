------
-- summoner.Choreo.Components.UntintedSlots
--
-- 状態異常の色を付けたくないスロット（大型ボスの Spine に含まれる足場など）を、色が付いている間だけ、
-- 同じ Spine のコピー（オービット）で描く。
-- 状態異常の色は C++ の TeamUnit::checkConditionColor がスケルトン全体のシェーダー（color_v4。加算）に入れるので、
-- スロットごとには外せない（スロットの色は乗算で、加算の分は打ち消せない）。そこで色が付いている間は、
-- 本体のそのスロットを消し、そのスロットだけを残したコピーを本体のすぐ後ろ（z を本体の z − 1）に出す。
-- 色が消えたら本体のスロットを戻し、コピーを隠す（コピーは最初に色が付いたときに作り、以後は出し入れする）。
-- 出典: メイン39章HARD クオ・ヴァディス（白亜の巨神 501601013 の足場 scaffold_* が、気絶で本体と一緒にオレンジになる）。
--
-- ⚠ 色が付いている間は、コピーが本体の後ろに描かれる（元の Spine では本体の一部より手前・一部より後ろにある）。
--    色が付く状態異常（気絶・麻痺・氷結など）の間はボスが行動しないので、重なり順が変わるのは待機の姿勢の分だけ。
-- ⚠ 本体のスロットは毎フレーム消す（C++ はアニメを切り替えるたびにスロットを初期の色へ戻すため）。
--    戻すときは setSlotColor(名前, 1, 1, 1, 1)（setSlotEnabled(名前, 1) は α に 255 を入れて表示が壊れる）。
-- ⚠ コピーは anim をループで回す（チェーンを使わない＝ループのたびに初期の姿勢へ戻さない）。anim はスロットの色・絵を
--    動かさないアニメにする（白亜の巨神の idle はスロットのタイムラインを持たない）。
-- ⚠ hide はコピーで消すスロット（初期で絵のあるスロットから slots を除いたもの）。Lua からスロットを列挙できないため一覧で渡す。
--    当たりの DAMAGEAREA は初期で絵が無いので要らない。コピーは当たりを持たない常駐の絵（orbitType aura・取り分 0）。
-- ⚠ update / dead を使うため boss version >= 1.1。
-- 同期: 状態異常は全端末で同じものが見えるので、各端末が自分で出し入れする（配信は要らない）。
--
-- 設定:
--   file   string  コピーに使う Spine（本体と同じもの。拡張子・パス無しの素の名前）
--   anim   string  コピーで回すアニメ（既定 'idle'）
--   slots  table   色を付けないスロット名の配列
--   hide   table   コピーで消すスロット名の配列
--   types  table   色が付く状態異常の type（既定 C++ checkConditionColor の一覧）
--
-- @example 白亜の巨神の足場（実際は KindWhiteGiant が一覧ごと組む）
--     boss:add(UntintedSlots{ file = '501601013', slots = { 'scaffold_down', 'scaffold_up', 'scaffold_up_b' }, hide = { 'tail', ... } })
------
local _NAME = 'summoner.Choreo.Components.UntintedSlots'
local _G = _G

local Events = require('summoner.Choreo.Events')

-- C++ TeamUnit::checkConditionColor が加算色を付ける状態異常（気絶・毒・麻痺・沈黙・暗闇・病気・呪い・氷結・燃焼・悪夢、
-- その上位、麻痺・氷結の後遺症）
local COLOR_TYPES = { 89, 90, 91, 92, 93, 94, 95, 96, 97, 131, 201, 202, 203, 204, 205, 206, 207, 208, 233, 234 }

local ORBIT_TYPE_AURA = 4

-- 同じボスに複数置いても状態を分ける通し番号
local count = 0

local function UntintedSlots(config)
    config = config or {}
    assert(type(config.file) == 'string', 'UntintedSlots: file（コピーに使う Spine）が必要')
    assert(type(config.slots) == 'table' and #config.slots > 0, 'UntintedSlots: slots（色を付けないスロット）が必要')
    local file = config.file
    local anim = config.anim or 'idle'
    local slots = config.slots
    local hide = config.hide or {}
    local types = config.types or COLOR_TYPES
    local component = { name = 'UntintedSlots' }

    count = count + 1
    local copyKey = '_untintedSlots' .. count .. 'Copy'       -- コピーのオービット
    local activeKey = '_untintedSlots' .. count .. 'Active'   -- コピーに切り替えている

    -- 色が付く状態異常を持っているか
    local function tinted(unit)
        local cond = unit:getTeamUnitCondition()
        for i = 1, #types do
            local c = cond:findConditionWithType(types[i])
            if c ~= nil and c:getValue() ~= 0 then
                return true
            end
        end
        return false
    end

    -- コピーを作る（最初に色が付いたとき）。slots 以外のスロットを消す
    local function ensureCopy(self, unit)
        local o = self[copyKey]
        if o ~= nil then
            return o
        end
        o = unit:addOrbitSystemWithFile(file, anim)
        if o == nil then
            return nil
        end
        o:setOrbitType(ORBIT_TYPE_AURA)
        o:setDamageRateOffset(0)
        o:setBreakRate(0)
        o:takeAnimation(0, anim, true)
        local sk = o:getSkeleton()
        for i = 1, #hide do
            sk:setSlotEnabled(hide[i], 0)
        end
        self[copyKey] = o
        return o
    end

    -- コピーを本体と同じ位置・向きにし、本体のすぐ後ろへ
    local function place(o, unit)
        cc.Node.setPosition(o, cc.Node.getPositionX(unit), cc.Node.getPositionY(unit))
        cc.Node.setScaleX(o, cc.Node.getScaleX(unit))
        cc.Node.setScaleY(o, cc.Node.getScaleY(unit))
        cc.Node.setLocalZOrder(o, cc.Node.getLocalZOrder(unit) - 1)
    end

    local function setBodySlots(unit, visible)
        local sk = unit:getSkeleton()
        for i = 1, #slots do
            if visible then
                sk:setSlotColor(slots[i], 1, 1, 1, 1)
            else
                sk:setSlotEnabled(slots[i], 0)
            end
        end
    end

    -- 本体のスロットを戻し、コピーを隠す
    local function restore(self, unit)
        self[activeKey] = false
        setBodySlots(unit, true)
        local o = self[copyKey]
        if o ~= nil then
            cc.Node.setVisible(o, false)
        end
    end

    local function onLoad(self, event)
        self[copyKey] = nil
        self[activeKey] = false
    end

    local function onUpdate(self, event)
        local unit = event.unit or self.unit
        if unit:getHP() > 0 and tinted(unit) then
            local o = ensureCopy(self, unit)
            if o == nil then
                return
            end
            setBodySlots(unit, false)
            place(o, unit)
            if not self[activeKey] then
                self[activeKey] = true
                cc.Node.setVisible(o, true)
            end
        elseif self[activeKey] then
            restore(self, unit)
        end
    end

    local function onDead(self, event)
        if self[activeKey] then
            restore(self, event.unit or self.unit)
        end
    end

    function component.initialize(dispatcher)
        dispatcher:addEventListener(Events.OnLoad, onLoad)
        dispatcher:addEventListener(Events.OnUpdate, onUpdate)
        dispatcher:addEventListener(Events.OnDrop, onDead)
    end

    return component
end

_G.package.loaded[_NAME] = UntintedSlots
return UntintedSlots
