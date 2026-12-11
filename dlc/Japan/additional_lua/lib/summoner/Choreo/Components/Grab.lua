------
-- summoner.Choreo.Components.Grab
--
-- 掴み投げ: spine イベントで相手1体を掴み、ボスのボーンに相手の MAIN を合わせて持ち上げ続け、
-- 次の spine イベントで相手の足元に着弾のオービットを出して投げる（放す）。
-- 出典: enemy/2004342.lua（大炎被験体γ－２）の tryGlab / execGlab / updateGlab / glabEnd / takeDamage。
--   4001217・5040915・gb_505601（被験体γ－２）、mine_5024・600000116（被験体φ－２）も同じ作り。
--   相手の動かし方は OrdeusDeathScene の掴みと同じ（相手の MAIN を目標の座標に合わせる）。
--
-- ⚠ update と takeBreake を使うため boss version >= 1.3。
-- ⚠ spine 側の前提: 掴むアニメに runScript-tryGlab（掴む）と runScript-glabEnd（投げる）、ボスに bone のボーン、
--    エフェクト spine に throw.anim。被験体γ－２・φ－２は attack4（γ－２は attack6 も）と R_hand_attack4・GrowndHit。
-- ⚠ 相手はホストが決め、Sync チャンネルで配る。ホストはその場で掴み、ゲストは受信して掴む（プレイヤーへの
--    condition の付け外しを hostDecide の handler で行わない）。持ち上げと投げは各端末で行う（spine イベントは全端末で同じ）。
-- ⚠ 放した相手は engine の重力（TeamUnit::updateGravity）で地面へ落ち、自分の次の行動で元の位置へ戻る
--    （原作と同じ。位置は Lua で戻さない）。
-- ⚠ 次のときも放す: ボスが怯んだ（takeDamage）・ブレイクした・倒れた・次の行動（通常攻撃・奥義・装備）に移った・
--    待機に戻った・相手が倒れた・掴んでから hold.time 秒（hold が false なら 14 秒）たった・
--    ボスに行動できない状態異常（気絶・麻痺・氷結・宝箱化。summoner.Choreo.Status）が付いているのを update で見つけた
--    （氷結は C++ の TeamUnit::takeDamage が先頭で戻るので Lua の takeDamage が来ず、投げる spine のイベントも来ない。投げずに放す）。
--
-- 巨人型（checkEvent を書く）: 出典 unit/500031113.lua（焔巨砦ゴルマーグ）・unit/501031213.lua（氷城塞ジオ＝ザグナス）の
--   glab / attackDamageValue / checkGlabSucsess / throw / throwEnd / update。
--   grabEvent（glab）で掴みに行き、checkEvent（checkGlabSucsess）で掴めたかを決める。掴めたら success のアニメ
--   （skill1_throw）、掴めなかったら miss のアニメ（skill1_miss）へ、いま流れている行動のアニメを差し替える。
--   byHit = true なら、掴みに行ってから当たった相手を掴む（ボスの攻撃対象に当たればそれ、無ければ最初に当たった相手）。
--   ⚠ byHit は attackDamageValue を使う（version >= 1.1。Grab は 1.3 なので足りる）。ホストのヒットだけで決める。
--
-- 設定:
--   bone         string     相手の MAIN を合わせるボスのボーン（既定 'R_hand_attack4'）
--   target       Targeting  掴む相手（既定 Targeting{ side = 'player', pick = 'highestSP' }＝奥義ゲージ最大。原作 checkTarget）
--   byHit        bool       true で target を使わず、掴みに行ってから当たった相手を掴む（巨人型）
--   grabEvent    string     掴む spine イベント（既定 'tryGlab'）。checkEvent があるときは「掴みに行く」イベント
--   checkEvent   string     掴めたかを決める spine イベント（既定 nil＝grabEvent でその場で掴む）
--   success      string     checkEvent で掴めたときに差し替える本体アニメ（setAnimation(0, ...)。省略で差し替えない）
--   miss         string     checkEvent で掴めなかったときに差し替える本体アニメ（同上）
--   releaseEvent string     投げる spine イベント（既定 'glabEnd'）
--   boneEvents   table      { [spine イベント] = ボーン名 }。そのイベントで、相手を合わせるボーンを持ち替える
--                           （巨人型は throw で 'L_arm3_hand_4' → 'Glab'）。掴むたびに bone へ戻る
--   align        string     'main'（既定）＝相手の MAIN をボーンに合わせる / 'origin'＝相手の足元（原点）をボーン＋offset に合わせる
--   offset       table      { x, y }。align = 'origin' のときボーンからずらす量（巨人型は y = -50）
--   zAbove       bool       true で、掴んでいる間、相手の描画順を毎フレーム ボス＋1 にする（巨人型の setZOrder）
--   hold         table|false  掴んでいる間、相手に付ける condition（放すと外す）。
--                           既定 { id = -10, type = 89(気絶), value = 100, time = 14, icon = 0 }。false で付けない
--   selfBuff     table|false  掴んだときボスに付ける condition。
--                           既定 { id = -11, type = 113(状態異常回避), value = 500, time = 2, icon = 0 }（原作 GLAB_SELF_BUFF_ARGS）。false で付けない
--   throw        table|false  投げ。相手の足元（MAIN の高さ）にオービットを出して相手だけに当てる。false で出さない
--                  anim      オービットのアニメ（既定 'GrowndHit'）
--                  orbitType addOrbitSystem の type（既定 0）
--                  skill     ダメージ計算に使う ActiveSkill 番号（省略時は setActiveSkill しない）
--                  hitType   setHitType（既定 2）
--                  hitStop   ボスの takeHitStop 秒（既定 0.5）
--                  at        'main'（既定）＝相手のノードの x・相手の MAIN の高さ / 'node'＝相手のノードの位置（巨人型。地面）
--   interrupt    string     怯み・ブレイク・次の行動・待機で放すときの放し方。
--                           'throw'＝投げる（既定。原作 takeDamage → glabEnd）/ 'drop'＝投げずに放す。
--                           ボスが倒れたとき・相手が倒れたとき・時間切れは常に投げない
--   onGrab       Action|list  掴んだとき（全端末。event.grabbedUnit に相手）
--   onRelease    Action|list  放したとき（全端末。event.grabbedUnit に相手（倒れていれば nil）、event.thrown は投げたら true）
--
-- @example
--     boss:add(Grab{ throw = { skill = 8 } })
--     boss:add(Grab{ target = Targeting{ side = 'player', pick = 'highestHP' }, interrupt = 'drop',
--         throw = { skill = 8 }, onRelease = { AttachBuff{ target = ..., ... } } })
--
-- @example 巨人型（attack5 で掴みに行き、当たった相手を掴んで skill1_throw で投げる）
--     boss:add(Grab{ byHit = true, grabEvent = 'glab', checkEvent = 'checkGlabSucsess', releaseEvent = 'throwEnd',
--         success = 'skill1_throw', miss = 'skill1_miss',
--         bone = 'L_arm3_hand_4', boneEvents = { throw = 'Glab' }, align = 'origin', offset = { y = -50 }, zAbove = true,
--         hold = { id = 89, type = 89, value = 100, time = 4.5 }, selfBuff = false, interrupt = 'drop',
--         throw = { skill = 12, at = 'node' } })
------
local _NAME = 'summoner.Choreo.Components.Grab'
local _G = _G

local Events = require('summoner.Choreo.Events')
local Action = require('summoner.Choreo.Action')
local Sync = require('summoner.Choreo.Components.Sync')
local Targeting = require('summoner.Choreo.Targeting')
local Status = require('summoner.Choreo.Status')

local CHANNEL = 'grabPick'
local DEFAULT_HOLD = { id = -10, type = 89, value = 100, time = 14, icon = 0 }     -- 気絶（掴んでいる間）
local DEFAULT_SELF_BUFF = { id = -11, type = 113, value = 500, time = 2, icon = 0 }  -- 状態異常回避
local DEFAULT_MAX_HOLD = 14

local function battle()
    return megast.Battle:getInstance()
end

local function playerUnit(index)
    if index == nil then
        return nil
    end
    return battle():getTeam(true):getTeamUnit(index)
end

local function addCondition(unit, c)
    unit:getTeamUnitCondition():addCondition(c.id, c.type, c.value or 0, c.time or 99999, c.icon or 0)
end

local function removeByID(unit, id)
    local cond = unit:getTeamUnitCondition()
    local c = cond:findConditionWithID(id)
    local guard = 0
    while c ~= nil and guard < 10 do
        cond:removeCondition(c)
        c = cond:findConditionWithID(id)
        guard = guard + 1
    end
end

local function Grab(config)
    config = config or {}
    local bone = config.bone or 'R_hand_attack4'
    local target = config.target or Targeting{ side = 'player', pick = 'highestSP' }
    local grabEvent = config.grabEvent or 'tryGlab'
    local releaseEvent = config.releaseEvent or 'glabEnd'
    local hold = config.hold
    if hold == nil then
        hold = DEFAULT_HOLD
    end
    local selfBuff = config.selfBuff
    if selfBuff == nil then
        selfBuff = DEFAULT_SELF_BUFF
    end
    local throw = config.throw
    if throw == nil then
        throw = {}
    end
    local interruptThrows = config.interrupt ~= 'drop'
    local maxHold = (hold and hold.time) or DEFAULT_MAX_HOLD
    local byHit = config.byHit == true
    local checkEvent = config.checkEvent
    local boneEvents = config.boneEvents
    local alignOrigin = config.align == 'origin'
    local offset = config.offset or {}
    local offsetX = offset.x or offset[1] or 0
    local offsetY = offset.y or offset[2] or 0

    local component = { name = 'Grab' }

    local function onLoad(self, event)
        self._grabIndex = nil
        self._grabTime = 0
        self._grabBone = bone
        self._grabTrying = false
        self._grabHit = nil
    end

    -- 相手をボスのボーンの位置に合わせる（原作 updateGlab）。
    -- 横は相手のノード、高さは相手のスケルトンをずらす（ノードの高さは地面のまま）。
    -- 'main' は相手の MAIN を、'origin' は相手の足元（スケルトンの原点）をボーン＋offset に合わせる
    local function follow(self, t)
        local unit = self.unit
        local skeleton = unit:getSkeleton()
        local b = self._grabBone or bone
        local x = skeleton:getBoneWorldPositionX(b) + unit:getPositionX()
        local y = skeleton:getBoneWorldPositionY(b) + unit:getPositionY()
        local ts = t:getSkeleton()
        if alignOrigin then
            t:setPosition(x + offsetX, t:getPositionY())
            ts:setPosition(0, y + offsetY - t:getPositionY())
        else
            local mainX = ts:getBoneWorldPositionX('MAIN')
            local mainY = ts:getBoneWorldPositionY('MAIN')
            t:setPosition(x - mainX, t:getPositionY())
            ts:setPosition(0, y - t:getPositionY() - mainY)
        end
        if config.zAbove then
            t:setZOrder(unit:getZOrder() + 1)
        end
    end

    -- 掴む（ホストは決めたその場で、ゲストは受信で）
    local function grab(self, index)
        local t = playerUnit(index)
        if t == nil then
            return
        end
        self._grabIndex = index
        self._grabTime = 0
        self._grabBone = bone
        if hold then
            addCondition(t, hold)
        end
        if selfBuff then
            addCondition(self.unit, selfBuff)
        end
        follow(self, t)
        local e = { unit = self.unit, grabbedUnit = t }
        Action.runActions(self, e, config.onGrab)
    end

    -- 相手の足元に投げのオービットを出す（原作 glabEnd・巨人型の throwEnd）
    local function spawnThrow(self, t)
        local unit = self.unit
        local orbit = unit:addOrbitSystem(throw.anim or 'GrowndHit', throw.orbitType or 0)
        unit:takeHitStop(throw.hitStop or 0.5)
        if throw.at == 'node' then
            orbit:setPosition(t:getPositionX(), t:getPositionY())
        else
            orbit:setPosition(t:getPositionX(), t:getPositionY() + t:getSkeleton():getBoneWorldPositionY('MAIN'))
        end
        orbit:setTargetUnit(t)
        orbit:setHitType(throw.hitType or 2)
        if throw.skill ~= nil then
            orbit:setActiveSkill(throw.skill)
        end
    end

    -- 放す。doThrow が true なら投げる
    local function release(self, doThrow)
        local index = self._grabIndex
        if index == nil then
            return
        end
        self._grabIndex = nil
        self._grabTime = 0
        local t = playerUnit(index)
        local thrown = false
        if t ~= nil then
            if doThrow and throw then
                spawnThrow(self, t)
                thrown = true
            end
            if hold then
                removeByID(t, hold.id)
            end
        end
        local e = { unit = self.unit, grabbedUnit = t, thrown = thrown }
        Action.runActions(self, e, config.onRelease)
    end

    -- 掴めたかの結果を全端末で同じに反映する（index >= 0 ＝ その相手を掴む / 負 ＝ 掴めなかった）。
    -- checkEvent があるときは、いま流れている行動のアニメを success / miss へ差し替える（原作 setAnimation(0, ...)）
    local function decide(self, index)
        if index ~= nil and index >= 0 then
            if self._grabIndex ~= nil then
                return
            end
            grab(self, index)
            if checkEvent ~= nil and config.success ~= nil and self._grabIndex ~= nil then
                self.unit:setAnimation(0, config.success, false)
            end
        elseif checkEvent ~= nil and config.miss ~= nil then
            self.unit:setAnimation(0, config.miss, false)
        end
    end

    -- 掴む相手を決める（ホスト）。byHit は当たった相手、それ以外は target。決められなければ nil
    local function pickIndex(self, event)
        if byHit then
            return self._grabHit
        end
        local t = target:resolve(self, event)
        if t ~= nil and t.getIndex == nil then
            t = t[1]   -- pick = 'all' のときは先頭
        end
        if t == nil then
            return nil
        end
        return t:getIndex()
    end

    local function onRun(self, event)
        local ev = event.spineEvent
        if boneEvents ~= nil and boneEvents[ev] ~= nil and self._grabIndex ~= nil then
            self._grabBone = boneEvents[ev]
        end
        if ev == grabEvent then
            if not self.isHostPlayer or self._grabIndex ~= nil then
                return
            end
            if checkEvent ~= nil or byHit then
                -- 掴みに行く: 当たった相手の記録を始める（checkEvent か、checkEvent が無ければ最初のヒットで決める）
                self._grabTrying = true
                self._grabHit = nil
                return
            end
            local index = pickIndex(self, event)
            if index == nil then
                return
            end
            decide(self, index)
            self:broadcast(CHANNEL, index)
        elseif checkEvent ~= nil and ev == checkEvent then
            if not self.isHostPlayer or not self._grabTrying or self._grabIndex ~= nil then
                return
            end
            self._grabTrying = false
            local index = pickIndex(self, event)
            if index == nil then
                index = -1
            end
            decide(self, index)
            self:broadcast(CHANNEL, index)
        elseif ev == releaseEvent then
            release(self, true)
        end
    end

    -- 掴みに行っている間に当たった相手を覚える（ホスト。ボスの攻撃対象に当たればそれ、無ければ最初の相手）
    local function onHit(self, event)
        if not self._grabTrying or not self.isHostPlayer then
            return
        end
        local e = event.enemy
        if e == nil or e.getIndex == nil then
            return
        end
        local index = e:getIndex()
        local unit = self.unit
        local tu = unit.getTargetUnit ~= nil and unit:getTargetUnit() or nil
        if self._grabHit == nil or (tu ~= nil and tu == e) then
            self._grabHit = index
        end
        if checkEvent == nil then
            -- checkEvent が無いときは最初のヒットでその場で掴む
            self._grabTrying = false
            decide(self, index)
            self:broadcast(CHANNEL, index)
        end
    end

    local function onInterrupt(self, event)
        self._grabTrying = false
        release(self, interruptThrows)
    end

    local function onDead(self, event)
        self._grabTrying = false
        release(self, false)
    end

    local function onUpdate(self, event)
        if self._grabIndex == nil and not self._grabTrying then
            return
        end
        if Status.isStopped(event.unit or self.unit) then
            self._grabTrying = false
            release(self, false)    -- 行動できない状態異常（氷結など）。投げずに放す
            return
        end
        if self._grabIndex == nil then
            return
        end
        local t = playerUnit(self._grabIndex)
        if t == nil then
            release(self, false)    -- 相手が倒れた
            return
        end
        self._grabTime = self._grabTime + (event.deltaTime or 0)
        if self._grabTime > maxHold then
            release(self, false)
            return
        end
        follow(self, t)
    end

    function component.initialize(dispatcher)
        if not dispatcher:hasComponent('Sync') then
            dispatcher:add(Sync.create())
        end
        dispatcher:openChannel(CHANNEL, function(self, index)
            decide(self, tonumber(index))
        end)
        dispatcher:addEventListener(Events.OnLoad, onLoad)
        dispatcher:addEventListener(Events.OnTimeline, onRun)
        if byHit then
            dispatcher:addEventListener(Events.attackDamageValue, onHit)
        end
        dispatcher:addEventListener(Events.OnUpdate, onUpdate)
        dispatcher:addEventListener(Events.takeDamage, onInterrupt)
        dispatcher:addEventListener(Events.takeBreake, onInterrupt)
        dispatcher:addEventListener(Events.takeIdle, onInterrupt)
        dispatcher:addEventListener(Events.takeCastItem, onInterrupt)
        dispatcher:addEventListener(Events.OnAttackCommit, onInterrupt)
        dispatcher:addEventListener(Events.OnSmashCommit, onInterrupt)
        dispatcher:addEventListener(Events.OnDrop, onDead)
    end

    return component
end

_G.package.loaded[_NAME] = Grab
return Grab
