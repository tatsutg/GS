------
-- summoner.Choreo.Components.PhantasmLock
--
-- 天魔帥ゼ＝レムナ（unit 500851513）の「ファンタズム・ロック」: 味方を1体ずつロックし、全員ロックされたら全滅させる。
--   ロック: 気絶（無期限）＋継続ダメージ（最大HPの2%／秒）＋グレー表示。ボスの前（x+480・y を中心に ±50）へ移して留め、
--           毎フレーム 奥義ゲージを0・通常スキルと装備のクールタイムを戻す。ロックしたとき味方全員の庇う（128）を外す。
--   解除: ボスのブレイク（releaseOn）か ReleaseLocks（SubGauge の onBreak などに置く）で、全員まとめて解く。
--         戦闘不能になった枠・ユニットが入れ替わった枠は、その枠だけ外れる。ボスが倒れたら全員解く。
--   全滅: 奥義の後の最初の通常攻撃の入口で、生きている味方が全員ロックされていたら、その行動を待機に差し替えて
--         onAllLocked（既定 WipeParty＝全滅）を実行する。
-- 出典: enemy/600000085.lua（レイド）・2004014.lua（メイン）・4001416.lua（紋章宮）・2104015.lua（21章HARD）・2064535.lua（魔族の遺跡）の
--   phantasmLock / phantasmLockBuff / lockPosition / phantasmLockUpdate / initPhantasmLock / allDead と、takeAttack の全員ロック判定。
--   ブレイクで解くのは紋章宮の takeBreake。相手の選び方は レイド・紋章宮（庇われている味方 → 編成の右側3体からランダム → 枠0）、
--   21章HARD（ターゲットと同じ種族）、魔族の遺跡（ターゲットと同じ属性）。
--
-- ⚠ update を使うため boss version >= 1.1。
-- ⚠ ロックする相手はホストが決める。ホストはその場でロックしてから Sync で配り、ゲストは受信でロックする
--   （味方の condition を hostDecide の handler で付けない）。ボスの前のずらし幅も一緒に配る。
-- ⚠ 維持・解除・全員ロックの判定は全端末で行う（ブレイクは engine が同期し、ロックの一覧は配信で揃う）。
-- ⚠ Reraise と併用するときは Reraise より後に宣言する（死亡を取り消したときにロックを解かないため）。
--
-- 設定:
--   pick        'rightFirst'（既定）: 庇われている味方 → prefer の枠からランダム → 残りを枠の順
--               'hate': HateTarget のターゲット（engine のヘイト対象。無ければ HateTarget の累計が最大の味方。どちらも無ければ rightFirst）
--               'slot': 決まった枠（slot。編成の枠 0 が一番左）。その枠が戦闘不能（またはロック済み）なら、生きている味方からランダム
--   slot        pick 'slot' の枠（既定 0）。LockTarget{ slot = n } と書けば pick は 'slot' になる
--   prefer      rightFirst で優先する枠（既定 { 1, 2, 3 }＝編成の右側3体。原典 LuaUtilities.rand(1,4)）
--   with        'race' | 'element'（任意）: 選んだ相手と同じ種族／属性の味方もまとめてロックする
--   stun        { id, icon }（既定 { id = 500851, icon = 79 }）: ロック中の気絶（type 89・値 100・無期限）。外れたら付け直す
--   dot         { id, value, icon, script }（既定 { id = 500852, value = 2, icon = 180, script = 228 }＝最大HPの2%／秒）。外れたら付け直す。
--               false で付けない
--   buffs       ロック中に付ける condition の列 {{ id, type, value, time?, icon? }}（ロックしたとき付け、解くとき外す。例 命中率ダウン）
--   grayScale   ロック中の色（既定 0.1。takeGrayScale の値で 1 が元の色）
--   position    { x, y, spread }（既定 { x = 480, y = 0, spread = 50 }）: ボスの位置から x・y ずらした所へ移す。
--               spread はさらに足すランダムなずらし幅（±spread）。false で動かさない
--   hold        'fixed'（既定）: 移した位置へ毎フレーム戻す / 'front': ボスの x+100 より手前へ来させない / 'none'
--   freeze      true（既定）: 毎フレーム 奥義ゲージを0・通常スキルと装備のクールタイムを戻す
--   removeCover true（既定）: ロックしたとき味方全員の庇う（type 128）を外す
--   releaseOnSwap true（既定）: 枠のユニットが入れ替わったら（getUnitID が変わったら）その枠を外す
--   releaseOn   { 'break' }: ボスがブレイクしたら全員のロックを解く
--   onLock      ロックしたとき（1体ごと）の Action 列。event.unit = ロックした味方（Say の name: true でその名前を頭に付ける）・
--               event.boss = ボス・event.index = 枠
--   onRelease   ロックを1体以上解いたとき（releaseOn・ReleaseLocks）の Action 列。event.releasedUnits = 解いた味方の列
--   onReleaseUnit 解いた味方 1体ごとの Action 列（releaseOn・ReleaseLocks のとき。event.unit = 解いた味方〔Say の name: true〕・
--               event.boss = ボス・event.index = 枠）
--   onAllLocked 全員ロックされたときの Action 列（既定 { WipeParty{} }＝全滅）。false で全員ロックの判定そのものをしない
--               （行動の差し替え・解除・全滅のどれもしない。ロックを常に 1体までにするギミック向け）
--   defeatMotion { anim, effect }（既定 { anim = 'idle', effect = '1-skill2' }）: 全員ロックのとき、その通常攻撃のアニメを差し替える。
--               false で差し替えない
--
-- Action:
--   LockTarget{ pick?, with?, slot? }  ロックする（ホストが相手を決める。Smash の onUse などに置く。pick・with は設定の上書き。
--                               slot を書くと pick は 'slot'）
--   ReleaseLocks{ slot?, resetGauge? }  ロックを解く（1体以上解いたら onRelease・onReleaseUnit）。slot を書くとその枠だけ・
--                               resetGauge = true で解いた味方の奥義ゲージを 0 にする（20 層のゼ＝レムナ）
--
-- @example
--     boss:add(PhantasmLock{
--         releaseOn = { 'break' },
--         onLock = { Say{ key = 'LOCK_MESSAGE1', text = 'をロック：ブレイクで解除', color = Color.red, name = true } },
--         onRelease = { Say{ key = 'BREAK_MESSAGE1', text = 'ブレイクでロック状態を解除！', color = Color.red } },
--     })
--     boss:add(Smash{ weights = { [8] = 100 }, onUse = { [8] = { LockTarget{} } } })
------
local _NAME = 'summoner.Choreo.Components.PhantasmLock'
local _G = _G

local Events = require('summoner.Choreo.Events')
local Action = require('summoner.Choreo.Action')
local Actions = require('summoner.Choreo.Actions')
local Targeting = require('summoner.Choreo.Targeting')
local Sync = require('summoner.Choreo.Components.Sync')
local Random = require('summoner.Random')

local CHANNEL = 'phantasmLock'
local INDEFINITE = 99999
local STUN = 89                 -- 気絶
local DOT = 129                 -- 継続ダメージ
local COVER = 128               -- 庇う（ダメージ肩代わり）
local MAX_INDEX = 7             -- チーム枠 0..7
local SLOTS = MAX_INDEX + 1
local FRONT_GAP = 100           -- hold = 'front' のとき、ボスの x からこれより手前へ来させない

local function battle()
    return megast.Battle:getInstance()
end

local function playerTeam()
    return battle():getTeam(true)
end

local function removeByID(cond, id)
    local c = cond:findConditionWithID(id)
    local guard = 0
    while c ~= nil and guard < 10 do
        cond:removeCondition(c)
        c = cond:findConditionWithID(id)
        guard = guard + 1
    end
end

local function removeAllOfType(cond, t)
    local c = cond:findConditionWithType(t)
    local guard = 0
    while c ~= nil and guard < 50 do
        cond:removeCondition(c)
        c = cond:findConditionWithType(t)
        guard = guard + 1
    end
end

local makePhantasmLock

local PhantasmLock = setmetatable({}, {
    __call = function(_, config) return makePhantasmLock(config) end
})

function makePhantasmLock(config)
    config = config or {}
    local pick = config.pick or 'rightFirst'
    assert(pick == 'rightFirst' or pick == 'hate' or pick == 'slot', "Choreo: PhantasmLock の pick は 'rightFirst' / 'hate' / 'slot'")
    local slot = config.slot or 0
    local with = config.with
    assert(with == nil or with == 'race' or with == 'element', "Choreo: PhantasmLock の with は 'race' か 'element'")
    local prefer = config.prefer or { 1, 2, 3 }
    local stun = config.stun or {}
    local stunID = stun.id or 500851
    local stunIcon = stun.icon or 79
    local dotID, dotValue, dotIcon, dotScript
    if config.dot ~= false then
        local dot = config.dot or {}
        dotID = dot.id or 500852
        dotValue = dot.value or 2
        dotIcon = dot.icon or 180
        dotScript = dot.script
        if dotScript == nil then dotScript = 228 end   -- skill_effect id_228: 最大HPの value% を毎秒
    end
    local buffs = config.buffs or {}
    local grayScale = config.grayScale or 0.1
    local posX, posY, spread = nil, nil, 0
    if config.position ~= false then
        local position = config.position or {}
        posX = position.x or 480
        posY = position.y or 0
        spread = position.spread or 50
    end
    local width = 2 * spread + 1
    local hold = config.hold or 'fixed'
    assert(hold == 'fixed' or hold == 'front' or hold == 'none', "Choreo: PhantasmLock の hold は 'fixed' / 'front' / 'none'")
    local freeze = config.freeze ~= false
    local removeCover = config.removeCover ~= false
    local releaseOnSwap = config.releaseOnSwap ~= false
    local releaseOnBreak = false
    for _, r in ipairs(config.releaseOn or {}) do
        assert(r == 'break', "Choreo: PhantasmLock の releaseOn に書けるのは 'break' だけ")
        releaseOnBreak = true
    end
    local onAllLocked = config.onAllLocked
    if onAllLocked == nil then
        onAllLocked = { Actions.WipeParty{} }
    end
    local defeatMotion = config.defeatMotion
    if defeatMotion == nil then
        defeatMotion = { anim = 'idle', effect = '1-skill2' }
    end

    local component = { name = 'PhantasmLock' }

    -- 配信の値: 枠 ＋ ずらし幅（x, y）を1つの数にする
    local function encode(index, dx, dy)
        return index + SLOTS * ((dx + spread) + width * (dy + spread))
    end

    local function decode(value)
        local v = math.floor(value + 0.5)
        local index = v % SLOTS
        local rest = math.floor(v / SLOTS)
        local dx = rest % width - spread
        local dy = math.floor(rest / width) - spread
        return index, dx, dy
    end

    -- 気絶と継続ダメージ（無ければ付ける。回復で消されても付け直す）
    local function lockConditions(u)
        local cond = u:getTeamUnitCondition()
        if cond:findConditionWithID(stunID) == nil then
            cond:addCondition(stunID, STUN, 100, INDEFINITE, stunIcon)
        end
        if dotID ~= nil and cond:findConditionWithID(dotID) == nil then
            local c = cond:addCondition(dotID, DOT, dotValue, INDEFINITE, dotIcon)
            if c ~= nil and dotScript ~= false then
                c:setScriptID(dotScript)
            end
        end
    end

    -- 奥義ゲージ0・通常スキルと装備のクールタイムを戻す（原典 phantasmLockUpdate の itemCtReset / resetCooltime / setBurstPoint(0)）
    local function freezeUnit(u)
        u:setBurstPoint(0)
        local skill = u:getNormalSkill()
        if skill ~= nil then
            skill:resetCooltime()
        end
        for n = 0, 2 do
            local item = u:getItemSkill(n)
            if item ~= nil then
                item:resetCooltime()
            end
        end
    end

    local function removeCoverAll()
        local team = playerTeam()
        for i = 0, MAX_INDEX do
            local u = team:getTeamUnit(i)
            if u ~= nil then
                removeAllOfType(u:getTeamUnitCondition(), COVER)
            end
        end
    end

    -- 枠 i の味方 u からロックの condition と色を外す
    local function clearLock(self, i, u)
        local cond = u:getTeamUnitCondition()
        removeByID(cond, stunID)
        if dotID ~= nil then
            removeByID(cond, dotID)
        end
        for k = 1, #buffs do
            if buffs[k].id ~= nil then
                removeByID(cond, buffs[k].id)
            end
        end
        u:takeGrayScale(1)
        self._plGray[i] = nil
    end

    -- 枠 index をロックする（ホストは決めたとき、ゲストは受信したとき）。
    -- 位置は condition を付けた後に置く（原典 phantasmLockBuff と同じ順。気絶を付けると engine が x を少し動かすことがある）
    local function applyLock(self, index, dx, dy)
        if self._plLocked == nil or self._plLocked[index] ~= nil then
            return nil
        end
        local u = playerTeam():getTeamUnit(index)
        if u == nil then
            return nil
        end
        u:takeGrayScale(grayScale)
        lockConditions(u)
        local cond = u:getTeamUnitCondition()
        for k = 1, #buffs do
            local b = buffs[k]
            cond:addCondition(b.id, b.type, b.value or 0, b.time or INDEFINITE, b.icon or 0)
        end
        if removeCover then
            removeCoverAll()
        end
        if freeze then
            freezeUnit(u)
        end
        battle():updateConditionView()
        local x, y
        if posX ~= nil then
            x = self.unit:getPositionX() + posX + dx
            y = self.unit:getPositionY() + posY + dy
            u:setPosition(x, y)
        else
            x, y = u:getPositionX(), u:getPositionY()
        end
        self._plLocked[index] = { unitID = u:getUnitID(), x = x, y = y }
        self._plGray[index] = true
        Action.runActions(self, { unit = u, boss = self.unit, index = index, name = 'OnLock' }, config.onLock)
        return u
    end

    local function lockable(self, i)
        return self._plLocked[i] == nil and playerTeam():getTeamUnit(i) ~= nil
    end

    -- 庇われている味方 → prefer の枠からランダム → 残りを枠の順（原典 phantasmLock）
    local function pickRightFirst(self)
        local team = playerTeam()
        for i = 0, MAX_INDEX do
            local u = team:getTeamUnit(i)
            if u ~= nil then
                local c = u:getTeamUnitCondition():findConditionWithType(COVER)
                if c ~= nil then
                    local p = c:getProtectTarget()
                    if p ~= nil and p >= 0 and p <= MAX_INDEX and lockable(self, p) then
                        return p
                    end
                end
            end
        end
        local cands = {}
        for k = 1, #prefer do
            if lockable(self, prefer[k]) then
                cands[#cands + 1] = prefer[k]
            end
        end
        if #cands > 0 then
            return cands[Random.range(0, #cands) + 1]
        end
        for i = 0, MAX_INDEX do
            if lockable(self, i) then
                return i
            end
        end
        return nil
    end

    -- pick 'slot' の候補: lockable（ロック済みでない・getTeamUnit が nil でない＝戦闘不能でない）に加えて HP > 0。
    -- HP 0 で倒れる途中（getIsDead がまだ false）の味方は選ばない（20 層の決まり。test_phantasmlock §11）。
    -- ⚠ lockable そのものには HP を足さない（rightFirst・hate・with の既存のボスの動きを変えないため）
    local function slotLockable(self, i)
        if not lockable(self, i) then
            return false
        end
        return playerTeam():getTeamUnit(i):getHP() > 0
    end

    -- 決まった枠（編成の枠 0 が一番左）。戦闘不能・ロック済みなら、生きていてロックされていない味方からランダム
    local function pickSlot(self, s)
        if slotLockable(self, s) then
            return s
        end
        local cands = {}
        for i = 0, MAX_INDEX do
            if slotLockable(self, i) then
                cands[#cands + 1] = i
            end
        end
        if #cands == 0 then
            return nil
        end
        return cands[Random.range(0, #cands) + 1]
    end

    -- HateTarget のターゲット（engine のヘイト対象。無ければ HateTarget の累計が最大の生存ユニット）
    local function hateUnit(self)
        local u = Targeting{ pick = 'hate' }:resolve(self, {})
        if u ~= nil then
            return u
        end
        local totals = self._hateTotals
        if totals == nil then
            return nil
        end
        local team = playerTeam()
        local best, bestValue = nil, 0
        for i = 0, MAX_INDEX do
            local v = totals[i]
            if v ~= nil and v > bestValue then
                local w = team:getTeamUnit(i)
                if w ~= nil then
                    best, bestValue = w, v
                end
            end
        end
        return best
    end

    -- ロックする枠の列（先頭が選んだ相手。with ならその後ろに同じ種族／属性の味方）
    local function decideTargets(self, pickMode, withMode, slotIndex)
        local primary = nil
        if pickMode == 'slot' then
            primary = pickSlot(self, slotIndex)
            if primary == nil then
                return {}
            end
        elseif pickMode == 'hate' then
            local u = hateUnit(self)
            if u ~= nil then
                primary = u:getIndex()
            end
        end
        if primary == nil then
            primary = pickRightFirst(self)
        end
        if primary == nil then
            return {}
        end
        local list = {}
        if lockable(self, primary) then
            list[1] = primary
        end
        if withMode ~= nil then
            local team = playerTeam()
            local p = team:getTeamUnit(primary)
            if p ~= nil then
                local key = (withMode == 'race') and p:getRaceType() or p:getElementType()
                for i = 0, MAX_INDEX do
                    if i ~= primary and lockable(self, i) then
                        local u = team:getTeamUnit(i)
                        local k = (withMode == 'race') and u:getRaceType() or u:getElementType()
                        if k == key then
                            list[#list + 1] = i
                        end
                    end
                end
            end
        end
        return list
    end

    -- LockTarget の本体（ホストだけが決める）
    local function lockTargets(self, a, e)
        if not self.isHostPlayer or self._plLocked == nil then
            return
        end
        a = a or {}
        local pickMode = a.pick or ((a.slot ~= nil) and 'slot') or pick
        local withMode = a.with or with
        assert(pickMode == 'rightFirst' or pickMode == 'hate' or pickMode == 'slot',
               "Choreo: LockTarget の pick は 'rightFirst' / 'hate' / 'slot'")
        assert(withMode == nil or withMode == 'race' or withMode == 'element', "Choreo: LockTarget の with は 'race' か 'element'")
        local list = decideTargets(self, pickMode, withMode, a.slot or slot)
        for k = 1, #list do
            local index = list[k]
            local dx, dy = 0, 0
            if spread > 0 then
                dx = Random.range(-spread, spread + 1)
                dy = Random.range(-spread, spread + 1)
            end
            if applyLock(self, index, dx, dy) ~= nil then
                self:broadcast(CHANNEL, encode(index, dx, dy))
            end
        end
    end

    -- ロックを解く（notify で onRelease・onReleaseUnit）。opts.slot でその枠だけ・opts.resetGauge で解いた味方の奥義ゲージを 0
    local function releaseAll(self, event, notify, opts)
        if self._plLocked == nil then
            return 0
        end
        opts = opts or {}
        local released, releasedIndex = {}, {}
        local team = playerTeam()
        for i = 0, MAX_INDEX do
            if self._plLocked[i] ~= nil and (opts.slot == nil or opts.slot == i) then
                self._plLocked[i] = nil
                local u = team:getTeamUnit(i)
                if u ~= nil then
                    clearLock(self, i, u)
                    if opts.resetGauge then
                        u:setBurstPoint(0)
                    end
                    released[#released + 1] = u
                    releasedIndex[#released] = i
                end
            end
        end
        if #released > 0 then
            battle():updateConditionView()
            if notify then
                Action.runActions(self, { unit = self.unit, name = 'OnRelease', releasedUnits = released }, config.onRelease)
                if config.onReleaseUnit ~= nil then
                    for k = 1, #released do
                        Action.runActions(self, { unit = released[k], boss = self.unit, index = releasedIndex[k], name = 'OnReleaseUnit' },
                                          config.onReleaseUnit)
                    end
                end
            end
        end
        return #released
    end

    local function allLocked(self)
        local team = playerTeam()
        local alive = 0
        for i = 0, MAX_INDEX do
            if team:getTeamUnit(i) ~= nil then
                alive = alive + 1
                if self._plLocked[i] == nil then
                    return false
                end
            end
        end
        return alive > 0
    end

    local function onLoad(self, event)
        self._plLocked = {}      -- 枠 => { unitID, x, y }
        self._plGray = {}        -- 枠 => true（色を変えた枠。戻ってきたら元へ戻す）
        self._plWasBreak = false
        self._plArmed = false    -- 奥義の後、最初の通常攻撃で全員ロックを見る
    end

    local function onReceive(self, value)
        local index, dx, dy = decode(value)
        applyLock(self, index, dx, dy)
    end

    local function onUpdate(self, event)
        if self._plLocked == nil then
            return
        end
        if releaseOnBreak then
            local broken = self.unit:isBreak()
            if broken and not self._plWasBreak then
                releaseAll(self, event, true)
            end
            self._plWasBreak = broken
        end
        local team = playerTeam()
        local bossX = self.unit:getPositionX()
        for i = 0, MAX_INDEX do
            local u = team:getTeamUnit(i)
            local lock = self._plLocked[i]
            if u == nil then
                if lock ~= nil then
                    self._plLocked[i] = nil     -- 戦闘不能で外れる（色は戻ってきたときに戻す）
                end
            else
                if lock ~= nil and releaseOnSwap and u:getUnitID() ~= lock.unitID then
                    self._plLocked[i] = nil
                    clearLock(self, i, u)
                    lock = nil
                end
                if lock ~= nil then
                    lockConditions(u)
                    if freeze then
                        freezeUnit(u)
                    end
                    if hold == 'fixed' then
                        u:setPosition(lock.x, lock.y)
                    elseif hold == 'front' and u:getPositionX() < bossX + FRONT_GAP then
                        u:setPositionX(bossX + FRONT_GAP)
                    end
                elseif self._plGray[i] then
                    clearLock(self, i, u)       -- 戦闘不能から戻った枠の色と condition を戻す
                end
            end
        end
    end

    local function onSmashCommit(self, event)
        self._plArmed = true
    end

    -- 奥義の後の最初の通常攻撃: 生きている味方が全員ロックされていたら、行動を待機に差し替えて onAllLocked（原典 takeAttack の allDead）
    local function onAttackCommit(self, event)
        if onAllLocked == false or not self._plArmed or self._plLocked == nil then
            return
        end
        self._plArmed = false
        if not allLocked(self) then
            return
        end
        local unit = event.unit or self.unit
        if defeatMotion ~= false then
            if defeatMotion.anim ~= nil then
                unit:setNextAnimationName(defeatMotion.anim)
            end
            if defeatMotion.effect ~= nil then
                unit:setNextAnimationEffectName(defeatMotion.effect)
            end
        end
        releaseAll(self, event, false)
        Action.runActions(self, { unit = self.unit, name = 'OnAllLocked' }, onAllLocked)
    end

    local function onDead(self, event)
        releaseAll(self, event, false)
    end

    component._plLock = lockTargets
    component._plRelease = releaseAll

    function component.initialize(dispatcher)
        local cnt = 0
        for _, n in ipairs(dispatcher.components) do
            if n == 'PhantasmLock' then cnt = cnt + 1 end
        end
        assert(cnt <= 1, 'Choreo: PhantasmLock を2回 add しています（1つにまとめる）')
        if not dispatcher:hasComponent('Sync') then
            dispatcher:add(Sync.create())
        end
        dispatcher:openChannel(CHANNEL, onReceive)
        dispatcher:addEventListener(Events.OnLoad, onLoad)
        dispatcher:addEventListener(Events.OnUpdate, onUpdate)
        dispatcher:addEventListener(Events.OnSmashCommit, onSmashCommit)
        dispatcher:addEventListener(Events.OnAttackCommit, onAttackCommit)
        dispatcher:addEventListener(Events.OnDrop, onDead)
    end

    return component
end

------
-- LockTarget: ロックする（ホストが相手を決めて全端末へ配る。ゲストでは何もしない）
--   pick / with  （任意）PhantasmLock の設定をこの1回だけ上書きする
------
PhantasmLock.Lock = Action.define('LockTarget', function(a, d, e)
    assert(d._plLock ~= nil, 'Choreo: LockTarget は PhantasmLock を宣言したボスで使う')
    d:_plLock(a, e)
end)

------
-- ReleaseLocks: ロックを解く（1体以上解いたら PhantasmLock の onRelease・onReleaseUnit）。全端末で走らせる
--   slot        （任意）その枠だけ解く（書かなければ全員）
--   resetGauge  （任意）true で解いた味方の奥義ゲージを 0 にする
------
PhantasmLock.Release = Action.define('ReleaseLocks', function(a, d, e)
    assert(d._plRelease ~= nil, 'Choreo: ReleaseLocks は PhantasmLock を宣言したボスで使う')
    d:_plRelease(e, true, { slot = a.slot, resetGauge = a.resetGauge })
end)

_G.package.loaded[_NAME] = PhantasmLock
return PhantasmLock
