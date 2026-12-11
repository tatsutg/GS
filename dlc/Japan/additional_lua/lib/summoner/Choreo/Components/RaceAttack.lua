------
-- summoner.Choreo.Components.RaceAttack
--
-- 種族の攻撃: interval 秒たつと、その間にボスへいちばんダメージを与えた種族に対応する通常攻撃を、次の通常攻撃で 1 回出す。
-- 出た攻撃の種族を「選んだ種族」として onPick の Action 列を実行し、lockSkillCT なら次の interval 秒のあいだ、
-- その種族の味方のスキル CT を毎 update で戻す。数えたダメージは選ぶたびに 0 へ戻す（1 位の種族は次に抜かれるまで残す）。
-- 出典: unit/500841013.lua（巨大シーリア）の takeDamageValue（攻撃してきた相手〔召喚体は親〕の種族ごとに足し、最大の種族を覚える）・
--   updateSpecial（INTERVAL 20 秒。その間は選んだ種族の resetSkillCoolTime）・attackBranch（isSpecial なら current_race.attack）・
--   setRace / initSpecial（メッセージ・数え直し）。
--
-- 設定:
--   attacks      table   種族 → 通常攻撃の番号（必須）。種族は getRaceType（1 人・2 獣・3 精霊・4 巨人・5 機・6 竜・7 神・8 魔）。
--                        書いた種族のダメージだけを数える
--   interval     number  秒（既定 20）。バトルが動いている（kBattleState_active）間だけ数える
--   first        number  まだ誰もダメージを与えていないときの種族（既定 1＝人。原典の current_race の初期値）
--   lockSkillCT  bool    true で、選んだ種族の味方のスキル CT を次の interval 秒のあいだ回さない
--                        （毎 update で通常スキルの resetCooltime。原典の resetSkillCoolTime と同じ。既定 false）
--   onPick       table   種族 → Action 列。その種族の攻撃が出たとき（takeAttack@commit。全端末）。event.race に種族
--
-- 決め方: ホストが通常攻撃の抽選の直前（Selector の _beforePickHooks）に、interval 秒たっていて、ほかの強制（ForceAttack）を
--   待っていなければ、そのときの 1 位の種族の番号を強制する（決めた番号は Attack の二段発火で全端末へ配られる）。
--   選んだ種族の処理は、attacks の番号の通常攻撃が成立したとき（全端末）に、その番号の種族で行う
--   （attacks の番号を Attack の weights・sets にも入れると、抽選で出たときも種族を選んだことになる）。
-- ⚠ update・takeDamageValue を使うため boss version >= 1.1。Attack と一緒に使う（強制は Attack の forceAttack）。
-- ⚠ ダメージは各端末で数えるが、1 位で番号を決めるのはホストだけ（ゲストの数がずれても、出る攻撃は同じ）。
-- ⚠ ダメージを変える部品（Defense など）より前に宣言すると、変える前のダメージで数える（原典は変える前）。
--
-- @example 巨大シーリア（20 秒ごと。人 12・獣 7・精霊 10・巨人 6・機 11・竜 5・神 9・魔 8）
--     boss:add(RaceAttack{ interval = 20, lockSkillCT = true,
--         attacks = { [1] = 12, [2] = 7, [3] = 10, [4] = 6, [5] = 11, [6] = 5, [7] = 9, [8] = 8 },
--         onPick = { [1] = { Say{ 'RACE1_MESSAGE1', text = '人族の奥義ゲージ増加速度ダウン' } } } })
------
local _NAME = 'summoner.Choreo.Components.RaceAttack'
local _G = _G

local Events = require('summoner.Choreo.Events')
local Action = require('summoner.Choreo.Action')
local Targeting = require('summoner.Choreo.Targeting')

local MAX_INDEX = Targeting.MAX_INDEX

local function RaceAttack(config)
    config = config or {}
    local attacks = config.attacks
    assert(type(attacks) == 'table', 'Choreo: RaceAttack には attacks（種族 → 通常攻撃の番号）が要ります')
    local interval = config.interval or 20
    local first = config.first or 1
    local lockSkillCT = config.lockSkillCT == true
    local onPick = config.onPick or {}
    local raceOf = {}    -- 通常攻撃の番号 → 種族
    for race, index in pairs(attacks) do
        raceOf[index] = race
    end

    local component = { name = 'RaceAttack' }

    local function onLoad(self, event)
        self._raceDamage = {}
        self._raceTop = first
        self._raceTimer = 0
        self._racePending = false
        self._raceLock = 0
    end

    -- 攻撃してきた相手（召喚体は親）の種族ごとにダメージを足し、1 位を覚える（値は変えない）
    local function onDamage(self, event)
        local e = event.enemy
        if e == nil or e == false then
            return
        end
        local p = e.getParentTeamUnit ~= nil and e:getParentTeamUnit() or nil
        local race
        if p ~= nil and p ~= false then
            race = p:getRaceType()
        else
            race = e:getRaceType()
        end
        if attacks[race] == nil then
            return
        end
        local acc = self._raceDamage
        acc[race] = (acc[race] or 0) + (event.value or 0)
        if race ~= self._raceTop and acc[race] > (acc[self._raceTop] or 0) then
            self._raceTop = race
        end
    end

    -- 選んだ種族の味方のスキル CT を戻す（通常スキルの無いユニットは飛ばす）
    local function lockCT(self)
        local race = self._raceLock
        if race == 0 then
            return
        end
        local team = megast.Battle:getInstance():getTeam(true)
        for i = 0, MAX_INDEX do
            local u = team:getTeamUnit(i)
            if u ~= nil and u:getRaceType() == race then
                local s = u:getNormalSkill()
                if s ~= nil then
                    s:resetCooltime()
                end
            end
        end
    end

    local function onUpdate(self, event)
        if self._racePending then
            return
        end
        if megast.Battle:getInstance():getBattleState() ~= kBattleState_active then
            return
        end
        if self._raceTimer < interval then
            self._raceTimer = self._raceTimer + (event.deltaTime or 0)
            if lockSkillCT then
                lockCT(self)
            end
        else
            self._racePending = true
            self._raceLock = 0
        end
    end

    -- 通常攻撃の抽選の直前（ホスト）: 時間がたっていれば、1 位の種族の番号を強制する
    local function beforePick(self, name, forced)
        if name ~= 'Attack' or forced or not self._racePending then
            return
        end
        local index = attacks[self._raceTop]
        if index ~= nil and self.forceAttack ~= nil then
            self:forceAttack(index)
        end
    end

    -- 種族の攻撃が出た（全端末）: その種族を選ぶ
    local function onAttackCommit(self, event)
        local race = raceOf[event.index]
        if race == nil then
            return
        end
        self._raceLock = lockSkillCT and race or 0
        self._raceDamage = {}
        self._raceTimer = 0
        self._racePending = false
        local list = onPick[race]
        if list ~= nil then
            Action.runActions(self, { unit = event.unit or self.unit, name = 'OnRacePick', race = race, index = event.index }, list)
        end
    end

    function component.initialize(dispatcher)
        dispatcher._beforePickHooks = dispatcher._beforePickHooks or {}
        table.insert(dispatcher._beforePickHooks, beforePick)
        dispatcher:addEventListener(Events.OnLoad, onLoad)
        dispatcher:addEventListener(Events.takeDamageValue, onDamage)
        dispatcher:addEventListener(Events.OnUpdate, onUpdate)
        dispatcher:addEventListener(Events.OnAttackCommit, onAttackCommit)
    end

    return component
end

_G.package.loaded[_NAME] = RaceAttack
return RaceAttack
