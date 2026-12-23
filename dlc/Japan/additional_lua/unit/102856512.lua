local Bootstrap, Color, Random, Utility = summoner.import("Bootstrap", "Color", "Random", "Utility")
local class = summoner.Bootstrap.createUnitClass({label="シュリ", version=1.8, id=102856512});

function class:setSurfaceBoxList()
   self.beforeMD = 0
   self.afterMD = 1
   self.SURFACE_BOX_LIST = {
      [self.beforeMD] = {
         ACTIVE_SKILL = 3,
         VOICE = "VOICE_FULLARTS_CUTIN_B_01",
         SKILL_NAME = self.TEXT.BEFORE_MD or "カイガン",
         SE = "SE_BATTLE_012_FULLARTS_SHOOT2"
      },
      [self.afterMD] = {
         ACTIVE_SKILL = 3,
         VOICE = "VOICE_FULLARTS_CUTIN_B_02",
         SKILL_NAME = self.TEXT.AFTER_MD or "餓凰凶撃「鳳翔烈破」",
         SE = "SE_BATTLE_040_UNIT_CALL"
      }
   }
end

function class:setBuffBoxList(duration)
   self.BUFF_BOX_LIST = {
     [1] = {
      ID = 1028565121,
      BUFF_ID = 4001, -- カイガン
      VALUE = 0,
      DURATION = duration or self.AURA_INTERVAL,
      ICON = 0
    }
   }

   self.KAIGAN_BUFF_BOX_LIST = {
     [1] = {
      ID = -1028565121,
      BUFF_ID = 17, -- ダメージ
      VALUE = 50,
      DURATION = duration or self.AURA_INTERVAL,
      ICON = 26
    }
   }
end

---------------------------------------------------------------------------------
-- start 
---------------------------------------------------------------------------------
function class:start(event)
   self.isAura = false
   self.timer = 0
   self.gameUnit = event.unit
   self.AURA_INTERVAL = 120
   self:setSurfaceBoxList()
    self.loopStart1FLG = false---MD1オーラが出なかった場合のフラグ
   event.unit:setCutinVoice2(self.SURFACE_BOX_LIST[self.beforeMD].VOICE)

   self.kaiganBuffIconList = {checked = false,conds = {}}
   self.kaiganScriptIDList = {18,171}
   self.isKilled = false
   self:searchUnitEffect(event.unit,self.kaiganScriptIDList,4001,0)
   self:setBuffBoxList()

    ---紫電一閃関係
    self.damage = 0
    self.spGainTime = math.floor(event.unit:getCalcHPMAX() * 0.01)
   return 1
end

---------------------------------------------------------------------------------
-- firstIn
---------------------------------------------------------------------------------
function class:firstIn(event)
   if not self.kaiganBuffIconList.checked then
      self:searchUnitEffect(event.unit,self.kaiganScriptIDList,4001,0)
   end
   return 1
end

---------------------------------------------------------------------------------
-- startWave
---------------------------------------------------------------------------------
function class:startWave(event)
   if not self.isAura then
      self:searchUnitEffect(event.unit,self.kaiganScriptIDList,4001,0)
      event.unit:setCutinVoice2(self.SURFACE_BOX_LIST[self.beforeMD].VOICE)
   end
   return 1
end

---------------------------------------------------------------------------------
-- dead
---------------------------------------------------------------------------------
function class:dead(event)
   for i,v in ipairs(self.kaiganBuffIconList.conds) do
      self:searchUnitEffect(event.unit,self.kaiganScriptIDList,4001,v)
   end
   if not self.isAura then
      self.kaiganBuffIconList.checked = false
      self.isKilled = false
   end   
   return 1
end

---紫電一閃(カイガン時のみ闘争心)
function class:takeDamageValue(event)
    if event.unit:getTeamUnitCondition():findConditionWithType(98) == nil and self.isAura then
        self.damage = self.damage + event.value
        event.unit:addSPWithPvpCorrection((math.floor(self.damage/self.spGainTime)) * self:getCalcRate(event.unit))
        self.damage = self.damage % self.spGainTime
    end
    return event.value
end

function class:getCalcRate(unit)
    if unit:getLevel() < 70 then
        return 0;
    else
        return 3;
    end
end

---------------------------------------------------------------------------------
-- update
---------------------------------------------------------------------------------
function class:update(event)
   if not self.kaiganBuffIconList.checked then
      self:searchUnitEffect(event.unit,self.kaiganScriptIDList,4001,0)
   end

   self:auraPosition(event.unit)
   self:auraTimer(event.deltaTime,event.unit)
   return 1
end

function class:auraPosition(unit)
   if self.aura == nil then
      return
   end

   local vec = unit:getisPlayer() and 1 or -1
   local targetx = unit:getPositionX() + unit:getSkeleton():getBoneWorldPositionX("MAIN") * vec;
   local targety = unit:getPositionY() + unit:getSkeleton():getBoneWorldPositionY("MAIN");
   self.aura:setPosition(targetx,targety);
   self.aura:getSkeleton():setPosition(0,unit:getSkeleton():getPositionY())
   self.aura:setZOrder(unit:getZOrder() + 1)
end

function class:auraTimer(deltaTime,unit)
   self.auraTimerUnit = unit
   if self.isAura and megast.Battle:getInstance():getBattleState() == kBattleState_active then
      if self.AURA_INTERVAL < self.timer and self:isAuraTimerOwner(unit) then
         self:endAuraByTimer(unit)
      else
         self.timer = self.timer + deltaTime
      end
   end
end

-- マルチでは操作端末だけが時間切れを判定し、他端末へ通知する
function class:isAuraTimerOwner(unit)
   if not megast.Battle:getInstance():isMultiPlay() then
      return true
   end
   return unit:isMyunit()
end

function class:endAuraByTimer(unit)
   self:endAura(unit)
   if megast.Battle:getInstance():isMultiPlay() then
      megast.Battle:getInstance():sendEventToLua(self.scriptID,1,0)
   end
end

-- 時間切れによる解除
function class:endAura(unit)
   self.isAura = false
   self.timer = 0
   self:setBuffBoxList()
   -- self:setSurface(unit,self.SURFACE_BOX_LIST[self.beforeMD])
   self:removeCondition(unit,self.BUFF_BOX_LIST[1].ID)
   self:removeConditionAll(unit,self.KAIGAN_BUFF_BOX_LIST[1].ID)
   self:searchUnitEffect(unit,self.kaiganScriptIDList,4001,0)
   unit:setCutinVoice2(self.SURFACE_BOX_LIST[self.beforeMD].VOICE)
   self.aura:takeAnimation(0,"empty",true);
end

---------------------------------------------------------------------------------
-- receive1 操作端末からの解除通知
---------------------------------------------------------------------------------
function class:receive1(args)
   if self.isAura and self.auraTimerUnit ~= nil then
      self:endAura(self.auraTimerUnit)
   end
   return 1
end

---------------------------------------------------------------------------------
-- run
---------------------------------------------------------------------------------
function class:run(event)

   if event.spineEvent == "md6Start" then
      self:setAura(event.unit)
   end
   if event.spineEvent == "loopStart" then
      self.aura:takeAnimation(0,"Kaigan_loop",true);
   end
   return 1
end

function class:findWeapon(unit,weaponId)
  local buff = unit:getTeamUnitCondition():findConditionWithID(weaponId);
  return buff
end

function class:setAura(unit)
    if self:findWeapon(self.gameUnit,50225200) then
        self.gameUnit:addSPWithPvpCorrection(80)
    end
   if self.aura ~= nil then
      self.aura:takeAnimation(0,"Kaigan_in",true);
       self.loopStart1FLG = false---MD1オーラが出なかった場合のフラグ
      return 
   end
   self.aura = unit:addOrbitSystemWithFile("Kaigan5","Kaigan_in");
    self.aura:setOrbitType(4)
   self.aura:takeAnimation(0,"Kaigan_in",true);
   self:auraPosition(unit)
    self.loopStart1FLG = false---MD1オーラが出なかった場合のフラグ
end

---------------------------------------------------------------------------------
-- takeAttack
---------------------------------------------------------------------------------
function class:takeAttack(event)
    self:loopStart1(event.unit)---MD1オーラ失敗時に動く
    return 1
end
---------------------------------------------------------------------------------
-- takeIdle
---------------------------------------------------------------------------------
function class:takeIdle(event)
    self:loopStart1(event.unit)---MD1オーラ失敗時に動く
    return 1;
end
---------------------------------------------------------------------------------
-- takeCast
---------------------------------------------------------------------------------
function class:takeCast(event)
    self:loopStart1(event.unit)---MD1オーラ失敗時に動く
    return 1;
end

---MD1オーラ
function class:loopStart1(unit)
    if self.loopStart1FLG then
        self:setAura(unit)
    end
end

---------------------------------------------------------------------------------
-- takeSkill 
---------------------------------------------------------------------------------
function class:takeSkill(event)

   if event.index == 3 then
      if not self.isAura then
         self:setSurface(event.unit,self.SURFACE_BOX_LIST[self.beforeMD])
          self.loopStart1FLG = true---オーラを出すためのフラグ
         self.isAura = true
         self.timer = 0
         self.isBeforeSkill = true
          self:showMDTimer(event.unit,self.BUFF_BOX_LIST[1].ID)---マギアドライブタイマー表示
          self:addBuff(event.unit,self.BUFF_BOX_LIST)
          event.unit:setCutinVoice2(self.SURFACE_BOX_LIST[self.afterMD].VOICE)
         for i,v in ipairs(self.kaiganBuffIconList.conds) do
            self:searchUnitEffect(event.unit,self.kaiganScriptIDList,4001,v)
         end
      else
         event.unit:setNextAnimationName("skill3_2")
         event.unit:setNextAnimationEffectName("2-skill3_2")
         self:addBuff(event.unit,self.KAIGAN_BUFF_BOX_LIST)
         self:setSurface(event.unit,self.SURFACE_BOX_LIST[self.afterMD])
      end
   end
   return 1
end

function class:setSurface(unit,surfaceBox)
   unit:setActiveSkill(surfaceBox.ACTIVE_SKILL);
   unit:getActiveBattleSkill():setSkillname(surfaceBox.SKILL_NAME);
   -- unit:setCutinVoice2(surfaceBox.VOICE);
   --unit:setCutinSE2(surfaceBox.SE);
end

function class:showMDTimer(unit,buffId)
    unit:createBattleStatusChangeTimeCount(3,1,"battle_kaigan_time_gray.png","battle_kaigan_time.png",0,"unit/battle_trans_skill/frame_kaigan.plist")
    unit:setTimerConditionId(buffId)
    unit:setBattleStatusTimerAutoInvisible(true)
end

--===================================================================================================================
-- バフ関係
--===================================================================================================================
-- バフ指定実行。indexがない時はバフボックスの中身を全部実行
function class:addBuff(unit,buffBoxList,index)
    if index == nil then 
        self:addBuffAll(unit,buffBoxList)
        return
    end
    self:addBuffSelector(unit,buffBoxList[index])
end

-- startからfinishまでのバフを実行する
function class:addBuffRange(unit,buffBoxList,start,finish)
    for i = start,finish do
        self:addBuffSelector(unit,buffBoxList[i])
    end
end

function class:addBuffAll(unit,buffBoxList)
   for i,buffBox in ipairs(buffBoxList) do
      self:addBuffSelector(unit,buffBox)
   end
end

function class:addBuffSelector(unit,buffBox)
   if buffBox.BUFF_TYPE == nil or buffBox.BUFF_TYPE == "mine" then
      self:execAddBuff(unit,buffBox)
   end

   if buffBox.BUFF_TYPE == "all" then
      for i = 0,6 do
         local teamUnit = megast.Battle:getInstance():getTeam(unit:getisPlayer()):getTeamUnit(i)
         if teamUnit ~= nil then
            self:addBuff(teamUnit,buffBox)
         end
      end
   end

   if buffBox.BUFF_TYPE == "other" then
      for i = 0,6 do
         local teamUnit = megast.Battle:getInstance():getTeam(unit:getisPlayer()):getTeamUnit(i)
         if teamUnit ~= nil and teamUnit ~= unit then
            self:addBuff(teamUnit,buffBox)
         end
      end
   end

end

-- バフ処理実行
function class:execAddBuff(unit,buffBox)
    local buff  = nil;
    if buffBox.EFFECT ~= nil then
        buff = unit:getTeamUnitCondition():addCondition(buffBox.ID,buffBox.BUFF_ID,buffBox.VALUE,buffBox.DURATION,buffBox.ICON,buffBox.EFFECT);
    else
        buff = unit:getTeamUnitCondition():addCondition(buffBox.ID,buffBox.BUFF_ID,buffBox.VALUE,buffBox.DURATION,buffBox.ICON);
    end
    if buffBox.SCRIPT ~= nil then
       buff:setScriptID(buffBox.SCRIPT.SCRIPT_ID)
       if buffBox.SCRIPT.VALUE1 ~= nil then buff:setValue1(buffBox.SCRIPT.VALUE1) end
       if buffBox.SCRIPT.VALUE2 ~= nil then buff:setValue2(buffBox.SCRIPT.VALUE2) end
       if buffBox.SCRIPT.VALUE3 ~= nil then buff:setValue3(buffBox.SCRIPT.VALUE3) end
       if buffBox.SCRIPT.VALUE4 ~= nil then buff:setValue4(buffBox.SCRIPT.VALUE4) end
       if buffBox.SCRIPT.VALUE5 ~= nil then buff:setValue5(buffBox.SCRIPT.VALUE5) end
    end

end

-- バフ削除
function class:removeCondition(unit,buffId)
    if unit:getTeamUnitCondition():findConditionWithID(buffId) ~= nil then
      unit:getTeamUnitCondition():removeCondition(unit:getTeamUnitCondition():findConditionWithID(buffId))
      unit:resumeUnit()
    end  
end

function class:removeConditionAll(unit,buffId)
     while unit:getTeamUnitCondition():findConditionWithID(buffId) ~= nil do
      unit:getTeamUnitCondition():removeCondition(unit:getTeamUnitCondition():findConditionWithID(buffId))
      unit:resumeUnit()
    end  
end

-- カイガンユニットについたバフアイコンを探したり変えたりする
function class:searchUnitEffect(unit,scriptidList,value1,afterIconID)
  local conditionSize = unit:getTeamUnitCondition():getAllConditionsSize();
  if conditionSize == 0 then
     return 
  end

  for i = 0,(conditionSize - 1) do
      local cond = unit:getTeamUnitCondition():getAllConditionsAt(i);
      if cond == nil then
         return
      end
      for _,id in ipairs(scriptidList) do
         if cond:getScriptID() == id and cond:getValue1() == value1 then
            --初回起動時にデフォルトのアイコンIDを保存する
            if not self.kaiganBuffIconList.checked then
               self.isKilled = true
              table.insert(self.kaiganBuffIconList.conds,cond:getThumbnailID())
            end
            if afterIconID == 0 then
              self:switchBuffIcon(cond,afterIconID)        
            elseif afterIconID ~= nil and cond:getThumbnailID() == 0 then
              self:switchBuffIcon(cond,afterIconID)
              return
            end
         end
      end
  end
  if self.isKilled then
     self.kaiganBuffIconList.checked = true
  end
end

-- バフアイコン設定
function class:switchBuffIcon(cond,iconId)
   cond:setThumbnailID(iconId)
   megast.Battle:getInstance():updateConditionView()
end


class:publish();

return class;