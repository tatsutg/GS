local Bootstrap, Color, Random, Utility = summoner.import("Bootstrap", "Color", "Random", "Utility");
local class = summoner.Bootstrap.createUnitClass({label="超覚醒イリス", version=2.7, id=104417412});

---超奥義の演出段階ごとのアニメーション名（1=魔法 / 2=武器 / 3=宇宙）
class.SKILL5_ANIMATIONS = {
    [1] = {MAIN = "skill5",     EFFECT = "2-skill5",     TREE = "skill5_tree_Lv1"},
    [2] = {MAIN = "skill5_Lv2", EFFECT = "2-skill5_Lv2", TREE = "skill5_tree_Lv2"},
    [3] = {MAIN = "skill5_Lv3", EFFECT = "2-skill5_Lv3", TREE = "skill5_tree_Lv3"}
};

---種族IDごとのシンボルのアニメーション名（1人 2獣 3精霊 4巨人 5機械 6竜 7神 8魔）
class.RACE_SYMBOL_ANIMATIONS = {
    [1] = "skill5_EF_symbol_main8_Humans",
    [2] = "skill5_EF_symbol_main4_Beasts",
    [3] = "skill5_EF_symbol_main3_Spirits",
    [4] = "skill5_EF_symbol_main2_Giants",
    [5] = "skill5_EF_symbol_main1_Machines",
    [6] = "skill5_EF_symbol_main5_Dragons",
    [7] = "skill5_EF_symbol_main6_Gods",
    [8] = "skill5_EF_symbol_main7_Demons"
};

---シンボルは自身のイベントでZ順99に固定されるので、木はその奥・宇宙の背景はその手前に置く
class.ZORDER_TREE = 97;
class.ZORDER_MAIN_BACK = 100;

---使用済みの印を書くパラメータ名（どちらも編成全員に書き、超イリスが何体いてもパーティ全体で1度にする）
---自身が蘇生されるとLuaは作り直されるので、クエスト中に覚えておく値はパラメータで持つ
class.PARAM_REVIVE_USED = "iris_revive_used";
class.PARAM_EQUIP_READY_USED = "iris_equip_ready_used";

---蘇生は固有アビリティの効果なので、アビリティの習得レベルに達している時だけ発動する
class.REVIVE_ABILITY_LEVEL = 90;

---蘇生と一緒に味方全体へ行う効果（HP回復の割合と奥義ゲージの上昇量）
class.REVIVE_HEAL_PERCENT = 100;
class.REVIVE_ADD_SP = 300;
---回復する状態異常。データの状態異常回復（効果タイプ111）と同じく気絶は含めない（毒・麻痺・沈黙・暗闇・病気・呪い・氷結・燃焼・ナイトメア）
class.CURE_CONDITION_TYPES = {90,91,92,93,94,95,96,97,131};

---装備使用可能は装備クールタイム回復（効果タイプ166・効果値100）として扱い、データと同じくPvP補正マスタの係数を掛ける
class.EQUIP_CT_RECOVER_EFFECT_TYPE = 166;
class.EQUIP_CT_RECOVER_VALUE = 100;
---PvP補正マスタの補正対象（1=効果値）
class.PVP_CORRECTION_TARGET_VALUE = 1;
---装備使用可能を他の端末へ送る時の値（蘇生と同時なら1）
class.EQUIP_READY_WITH_REVIVE = 1;

---超奥義のスキル効果（データ）はカットインが明けた最初のフレームか次のフレームで付き、2回目のupdateでは必ず付いている
---蘇生がそれより先だと蘇生した味方にこの超奥義の効果が付くので、蘇生などの効果は2回目のupdateで出す
class.SKILL5_EFFECT_WAIT_UPDATE = 2;

---------------------------------------------------------------------------------
-- start
---------------------------------------------------------------------------------
function class:start(event)
    self.gameUnit = event.unit;
    self.skill5Level = 1;
    self.skill5Revive = false;
    self.skill5EquipReady = false;
    self.skill5EffectWait = 0;
    self.receivedRevive = false;
    self.receivedEquipReady = false;
    self.receivedEquipReadyWithRevive = false;
    return 1;
end

---------------------------------------------------------------------------------
-- update
---------------------------------------------------------------------------------
function class:update(event)
    if self.skill5EffectWait > 0 then
        self.skill5EffectWait = self.skill5EffectWait - 1;
        if self.skill5EffectWait == 0 then
            self:checkSkill5Effect(event.unit);
            self:execReceivedSkill5Effect(event.unit);
        end
    end
    return 1;
end

---------------------------------------------------------------------------------
-- takeSkill
---------------------------------------------------------------------------------
function class:takeSkill(event)
    if event.index == 5 then
        ---演出と効果がずれないよう、ここで決めた結果をupdateの効果処理でもそのまま使う
        self.skill5Revive = self:canRevive(event.unit);
        self.skill5EquipReady = self:canEquipReady(event.unit);
        self.skill5Level = self:judgeSkill5Level();
        local animations = self.SKILL5_ANIMATIONS[self.skill5Level];
        event.unit:setNextAnimationName(animations.MAIN);
        event.unit:setNextAnimationEffectName(animations.EFFECT);
        self.skill5EffectWait = self.SKILL5_EFFECT_WAIT_UPDATE;
    end
    return 1;
end

---蘇生が起きるなら3、装備使用可能が起きるなら2、それ以外は1（両方起きる時は蘇生の演出を優先）
function class:judgeSkill5Level()
    if self.skill5Revive then
        return 3;
    end
    if self.skill5EquipReady then
        return 2;
    end
    return 1;
end

function class:canRevive(unit)
    if unit:getLevel() < self.REVIVE_ABILITY_LEVEL then
        return false;
    end
    return not self:isUsedInFormation(unit,self.PARAM_REVIVE_USED) and self:hasDeadAlly(unit);
end

function class:hasDeadAlly(unit)
    local team = unit:getTeam();
    for i = 0,7 do
        local teamUnit = team:getTeamUnit(i,true);
        if teamUnit ~= nil and teamUnit:getIsDead() then
            return true;
        end
    end
    return false;
end

---編成（倒れたユニット・控えを含む）の誰かに使用済みの印があるか
function class:isUsedInFormation(unit,paramName)
    local team = unit:getTeam();
    for i = 0,team:getFormationUnitCount() - 1 do
        local teamUnit = team:getFormationUnit(i);
        if teamUnit ~= nil and teamUnit:getParameter(paramName) == "1" then
            return true;
        end
    end
    return false;
end

function class:markUsedInFormation(unit,paramName)
    local team = unit:getTeam();
    for i = 0,team:getFormationUnitCount() - 1 do
        local teamUnit = team:getFormationUnit(i);
        if teamUnit ~= nil then
            teamUnit:setParameter(paramName,"1");
        end
    end
end

---------------------------------------------------------------------------------
-- run
---------------------------------------------------------------------------------
function class:run(event)
    if event.spineEvent == "START" then
        self:startSkill5Effect(event.unit);
    end
    return 1;
end

function class:startSkill5Effect(unit)
    local level = self.skill5Level;

    self:addFixedOrbit(unit,self.SKILL5_ANIMATIONS[level].TREE,self.ZORDER_TREE);

    local races = self:getFormationRaces(unit);
    for race = 1,8 do
        if races[race] then
            ---シンボルは位置とZ順を自身のイベントで決める
            local symbol = unit:addOrbitSystem(self.RACE_SYMBOL_ANIMATIONS[race],0);
            if symbol ~= nil then
                ---オービットは基準位置を持たないので、自身の中央移動イベントで高さがずれないよう本体の位置を渡す
                symbol:setDefaultPosition(unit:getPositionX(),unit:getPositionY());
                symbol:setHitStopSync(true);
                self:keepPlayerSideDirection(unit,symbol);
            end
        end
    end

    if level == 3 then
        self:addFixedOrbit(unit,"skill5_Lv3_Main_back",self.ZORDER_MAIN_BACK);
    end
end

function class:addFixedOrbit(unit,animationName,zOrder)
    local orbit = unit:addOrbitSystem(animationName,0);
    if orbit ~= nil then
        orbit:setHitStopSync(true);
        orbit:setAutoZOrder(false);
        orbit:setZOrder(zOrder);
        self:keepPlayerSideDirection(unit,orbit);
    end
    return orbit;
end

---オービットは本体の向きを引き継ぐので、相手側（右向き）では画面中央を軸に左右反転し、紋章が反対側の節に出る
---どちらの側でも味方側と同じ配置になるよう、相手側では絵の向きを戻す
function class:keepPlayerSideDirection(unit,orbit)
    if not unit:getisPlayer() then
        orbit:getSkeleton():setScaleX(-1);
    end
end

---倒れていない編成ユニット（控え・交代済みを含む）と、この超奥義で蘇生する場の味方の種族を集める
---マルチでは他の端末のユニットはその端末が蘇生した後の同期で生き返り、この時点では倒れたままなので、蘇生を待たずに数える
function class:getFormationRaces(unit)
    local races = {};
    local team = unit:getTeam();
    for i = 0,team:getFormationUnitCount() - 1 do
        local teamUnit = team:getFormationUnit(i);
        if teamUnit ~= nil and not teamUnit:getIsDead() then
            races[teamUnit:getRaceType()] = true;
        end
    end
    if self.skill5Revive then
        for i = 0,7 do
            local teamUnit = team:getTeamUnit(i,true);
            if teamUnit ~= nil and teamUnit:getIsDead() then
                races[teamUnit:getRaceType()] = true;
            end
        end
    end
    return races;
end

---------------------------------------------------------------------------------
-- 超奥義の分岐効果（蘇生・装備使用可能）
---------------------------------------------------------------------------------
---操作している端末だけが判定し、結果を他の端末へ送る
function class:checkSkill5Effect(unit)
    if not self:getIsControll(unit) then
        return;
    end
    if self.skill5Revive then
        self:execRevive(unit);
        megast.Battle:getInstance():sendEventToLua(self.scriptID,1,0);
    end
    if self.skill5EquipReady then
        self:execEquipReady(unit,self.skill5Revive);
        local arg = self.skill5Revive and self.EQUIP_READY_WITH_REVIVE or 0;
        megast.Battle:getInstance():sendEventToLua(self.scriptID,2,arg);
    end
end

function class:getIsControll(unit)
    return unit:isMyunit() or (unit:getisPlayer() == false and megast.Battle:getInstance():isHost());
end

---戦闘不能の味方全員をHP100%で蘇生し、場の味方全員の状態異常（気絶以外）・HPを回復して奥義ゲージを上げる
function class:execRevive(unit)
    self:markUsedInFormation(unit,self.PARAM_REVIVE_USED);
    local team = unit:getTeam();
    for i = 0,7 do
        local teamUnit = team:getTeamUnit(i,true);
        if teamUnit ~= nil and teamUnit:getIsDead() then
            if self:getIsControll(teamUnit) or megast.Battle:getInstance():isPvp() then
                team:reviveUnit(teamUnit:getIndex());
                teamUnit:setReviveHP(teamUnit:getCalcHPMAX());
            end
        end
    end
    ---データのスキル効果と同じく各端末で場の全員に行う（HPと奥義ゲージは持ち主の端末の値で同期され、addSPはマルチで他のプレイヤーのユニットを飛ばす）
    ---病気で回復量が減らないよう、状態異常を先に回復する
    for i = 0,7 do
        local teamUnit = team:getTeamUnit(i);
        if teamUnit ~= nil then
            self:cureConditions(teamUnit);
            teamUnit:takeHeal(teamUnit:getCalcHPMAX() * self.REVIVE_HEAL_PERCENT / 100);
            teamUnit:addSPWithPvpCorrection(self.REVIVE_ADD_SP);
        end
    end
    megast.Battle:getInstance():updateConditionView();
end

---データの状態異常回復と同じく、種類ごとに付いている状態異常を外す
function class:cureConditions(teamUnit)
    local condition = teamUnit:getTeamUnitCondition();
    for _, conditionType in ipairs(self.CURE_CONDITION_TYPES) do
        local cond = condition:findConditionWithType(conditionType);
        if cond ~= nil then
            condition:removeCondition(cond);
        end
    end
end

---最終Waveで、編成の誰にも使用済みの印が無い時だけ発動できる
function class:canEquipReady(unit)
    local battle = megast.Battle:getInstance();
    if battle:getWaveNum() ~= battle:getWaveMax() then
        return false;
    end
    return not self:isUsedInFormation(unit,self.PARAM_EQUIP_READY_USED);
end

---場にいる味方全員の装備のクールタイムを回復する（通常は0にする。PvP・アリーナは補正係数の分だけ減らす）
---蘇生と同時の時は倒れている味方も含める
---（マルチで他の端末のユニットは、その端末が蘇生した後の同期で生き返るのでこの時点では倒れたまま。装備のクールタイムは同期されないので、ここで回復しておく）
function class:execEquipReady(unit,withRevive)
    self:markUsedInFormation(unit,self.PARAM_EQUIP_READY_USED);
    local team = unit:getTeam();
    local recoverValue = self:getEquipCoolTimeRecoverValue();
    for i = 0,7 do
        local teamUnit = team:getTeamUnit(i,true);
        if teamUnit ~= nil and (withRevive or not teamUnit:getIsDead()) then
            for slot = 0,2 do
                local itemSkill = teamUnit:getItemSkill(slot);
                if itemSkill ~= nil then
                    itemSkill:setCoolTimer(self:getRecoveredCoolTime(itemSkill:getCoolTimer(),recoverValue));
                end
            end
        end
    end
end

---装備クールタイム回復の効果値（%）。PvP・アリーナ以外は補正係数が1
function class:getEquipCoolTimeRecoverValue()
    local rate = megast.Battle:getInstance():getPvpCorrectionValue(self.EQUIP_CT_RECOVER_EFFECT_TYPE,self.PVP_CORRECTION_TARGET_VALUE);
    return self.EQUIP_CT_RECOVER_VALUE * rate;
end

---データの装備クールタイム回復と同じく、残りのクールタイムを効果値（%）の分だけ減らす（100以上は0）
function class:getRecoveredCoolTime(coolTime,recoverValue)
    if recoverValue >= 100 then
        return 0;
    end
    return coolTime * (1 - recoverValue / 100);
end

---他の端末から届いた蘇生と装備使用可能。蘇生した味方にも装備使用可能が効くよう、蘇生→装備使用可能の順に出す
---この端末で超奥義のスキル効果がまだ付いていなければ、付いた後のupdateまで待つ
function class:receive1(args)
    self.receivedRevive = true;
    self:execReceivedSkill5Effect(self.gameUnit);
    return 1;
end

function class:receive2(args)
    self.receivedEquipReady = true;
    self.receivedEquipReadyWithRevive = args.arg == self.EQUIP_READY_WITH_REVIVE;
    self:execReceivedSkill5Effect(self.gameUnit);
    return 1;
end

function class:execReceivedSkill5Effect(unit)
    if self.skill5EffectWait > 0 then
        return;
    end
    if self.receivedRevive then
        self.receivedRevive = false;
        self:execRevive(unit);
    end
    if self.receivedEquipReady then
        self.receivedEquipReady = false;
        self:execEquipReady(unit,self.receivedEquipReadyWithRevive);
    end
end

class:publish();

return class;
