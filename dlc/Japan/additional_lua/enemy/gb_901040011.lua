--@additionalEnemy,901040012, 901040013, 901040014
local Bootstrap, Color, Random, Utility = summoner.import("Bootstrap", "Color", "Random", "Utility")
local class = summoner.Bootstrap.createEnemyClass({label="グランドバトル_EXボス_星15_ツァイバーZ", version=2.0, id="gb_901040011"});
class:inheritFromUnit("unitBossBase");

--使用する通常攻撃とその確率
class.ATTACK_SET_LIST = {
    DEFAULT = {
        { ATTACK1 = 50 },
        { ATTACK2 = 50, ATTACK3 = 50 },
        { ATTACK1 = 50 },
        { ATTACK2 = 50, ATTACK3 = 50 }
    }
}

--使用する奥義とその確率
class.SKILL_SET_LIST  = {
    DEFAULT = {
        { SKILL2 = 50 },
        { SKILL3 = 50 }
    }
}

class.ACTIVE_SKILLS = {
    ATTACK1 = 1,
    ATTACK2 = 2,
    ATTACK3 = 3,
    SKILL1 = 4,
    SKILL2 = 5,
    SKILL3 = 6
}

class.cutInSkill = {
    --[3] = 1
}

--------[[バフ]]--------
function class:setBuffBoxList()
    ---ボスギミック
    self.BUFF_BOX_LIST = {
        [1] = {
            ID = 9014111,
            BUFF_ID = 60,  --燃焼耐性
            VALUE = self.GD.buffValue_60,
            DURATION = 9999999,
            ICON = 66
        },
        [2] = {
            ID = 9014112,
            BUFF_ID = 109,  --燃焼回避率
            VALUE = self.GD.buffValue_60,
            DURATION = 9999999,
            ICON = 0
        },
        [3] = {
            ID = 9014113,
            BUFF_ID = 89,  --気絶効果
            VALUE = 100,
            DURATION = self.GD.buffTime_89,
            ICON = 79
        }
    }
    self.TARGET_BUFF = {
        [1] = {
            ID = 9014114,
            BUFF_ID = 23,  --クリティカル率
            VALUE = 30,
            DURATION = 999999,
            ICON = 13
        },
        [2] = {
            ID = 9014114,
            BUFF_ID = 0,
            VALUE = 0,
            DURATION = 1,
            ICON = 0
        }
    }
    self.STUN_BUFF_LIST = {
        ID = 9014115,
        BUFF_ID = 89,
        VALUE = 100,
        DURATION = 99999,
        ICON = 79
    }
    self.HP_BUFF_BOX = {
        [1] = {
            ID = 9014116,
            BUFF_ID = 60,  --燃焼耐性
            VALUE = self.GD.hpBuffValue_60,
            DURATION = 9999999,
            ICON = 66
        },
        [2] = {
            ID = 9014117,
            BUFF_ID = 109,  --燃焼回避率
            VALUE = self.GD.hpBuffValue_60,
            DURATION = 9999999,
            ICON = 66
        }
    }
    self.SUMMON_BUFF_LIST = {
        [1] = {
            ID = 90141500,
            BUFF_ID = 0,
            VALUE = 0,  --SX-602型Limited召喚回数
            DURATION = 9999999,
            ICON = 0
        },
        [2] = {
            ID = 90141600,
            BUFF_ID = 0,
            VALUE = 0,  --グランガロード召喚回数
            DURATION = 9999999,
            ICON = 0
        }
    }
end

--------[[メッセージ]]--------
-- MESSAGE以外だいたい同じなので自動で設定する
function class:setMessageInfo(messageBox)
    local message = {
        MESSAGE = messageBox.MESSAGE or "メッセージ",
        COLOR = messageBox.COLOR or Color.yellow,
        DURATION = messageBox.DURATION or 7,
        isPlayer = messageBox.isPlayer or false
    }
    return message
end

function class:setMessageBoxList()
    self.START_MESSAGE_LIST = {
        self:setMessageInfo({MESSAGE = self.TEXT.START_MESSAGE1 or "反射・HP吸収・奥義ゲージ低下耐性", COLOR = Color.yellow}),
        self:setMessageInfo({MESSAGE = self.TEXT.START_MESSAGE2 or "与ダメージの大きい者へのダメージアップ", COLOR = Color.yellow}),
        self:setMessageInfo({MESSAGE = self.TEXT.START_MESSAGE3 or "与ダメージの大きい者をターゲット", COLOR = Color.yellow}),
        self:setMessageInfo({MESSAGE = self.TEXT.START_MESSAGE4 or "ターゲットへのクリティカル率アップ", COLOR = Color.yellow}),
        self:setMessageInfo({MESSAGE = self.TEXT.START_MESSAGE5 or "燃焼状態のとき、被ダメージアップ・行動速度ダウン", COLOR = Color.yellow})
    }
    self.PILE_SET_MESSAGE_LIST = {
        self:setMessageInfo({MESSAGE = self.TEXT.PILE_SET_MESSAGE1 or "%sをロック：グラーシーザを破壊して解除", COLOR = Color.red}),
        self:setMessageInfo({MESSAGE = self.TEXT.PILE_SET_MESSAGE2 or "グラーシーザ：%s属性耐性", COLOR = Color.red}),
        self:setMessageInfo({MESSAGE = self.TEXT.PILE_SET_MESSAGE3 or "グラーシーザ：病気状態のとき被ダメージアップ", COLOR = Color.red}),
        self:setMessageInfo({MESSAGE = self.TEXT.PILE_SET_MESSAGE4 or "燃焼耐性・奥義上昇量アップ・被ダメージ軽減", COLOR = Color.yellow}),
    }
    self.PILE_DESTROY_MESSAGE_LIST = {
        self:setMessageInfo({MESSAGE = self.TEXT.PILE_DESTROY_MESSAGE1 or "グラーシーザ破壊成功！", COLOR = Color.red})
    }
    self.SKILL_MESSAGE_LIST = {
        self:setMessageInfo({MESSAGE = self.TEXT.SKILL_MESSAGE1 or "カールスナウト：ダメージ無効化無効", COLOR = Color.red})
    }
    self.SUMMON1_MESSAGE_LIST = {
        self:setMessageInfo({MESSAGE = self.TEXT.SUMMON1_MESSAGE1 or "SX-602型Limited：物理・クリティカル耐性", COLOR = Color.magenta}),
        self:setMessageInfo({MESSAGE = self.TEXT.SUMMON1_MESSAGE2 or "SX-602型Limitedの数が多いほどボスの回避率アップ", COLOR = Color.magenta}),
    }
    self.SUMMON2_MESSAGE_LIST = {
        self:setMessageInfo({MESSAGE = self.TEXT.SUMMON2_MESSAGE1 or "グランガロード：魔法・クリティカル耐性", COLOR = Color.green}),
        self:setMessageInfo({MESSAGE = self.TEXT.SUMMON2_MESSAGE2 or "グランガロードの数が多いほどボスのHPを自然回復", COLOR = Color.green}),
    }
    self.HP50_MESSAGE_LIST = {
        self:setMessageInfo({MESSAGE = self.TEXT.HP50_MESSAGE1 or "燃焼耐性アップ", COLOR = Color.yellow})
    }
    self.ELEMENT_MESSAGE_LIST = {
        [0] = self:setMessageInfo({MESSAGE = self.TEXT.ELEMENT_MESSAGE1 or "無", COLOR = Color.red}),
        [1] = self:setMessageInfo({MESSAGE = self.TEXT.ELEMENT_MESSAGE2 or "炎", COLOR = Color.red}),
        [2] = self:setMessageInfo({MESSAGE = self.TEXT.ELEMENT_MESSAGE3 or "水", COLOR = Color.red}),
        [3] = self:setMessageInfo({MESSAGE = self.TEXT.ELEMENT_MESSAGE4 or "樹", COLOR = Color.red}),
        [4] = self:setMessageInfo({MESSAGE = self.TEXT.ELEMENT_MESSAGE5 or "光", COLOR = Color.red}),
        [5] = self:setMessageInfo({MESSAGE = self.TEXT.ELEMENT_MESSAGE6 or "闇", COLOR = Color.red})
    }
end

--------[[特殊行動]]--------
function class:setTriggerList()
    self.TRIGGERS = {
        [1] = {
            tag = "HP_FLG",
            action = function (status) self:hp50(status) end,
            HP = 50,
            used = false,
            isEnableSkip = false
        }
    }
    self.HP_TRIGGERS = {}
    self.hpMarkers = {}
    for index,trigger in pairs(self.TRIGGERS) do
        if trigger.tag == "HP_FLG" then
            self.HP_TRIGGERS[index] = trigger
            self.hpMarkers[self.TRIGGERS[index].HP] = self.gameUnit:addNumHpMarker(self.TRIGGERS[index].HP * 0.01)
            if self.TRIGGERS[index].isEnableSkip then
                self.gameUnit:changeHpMarkerColor(self.hpMarkers[self.TRIGGERS[index].HP],0,255,255)
                self.gameUnit:changeHpMarkerTexture(self.hpMarkers[self.TRIGGERS[index].HP],"battle_marker_hp_marker_white_1.png","battle_marker_hp_marker_white_2.png","unit/animation/battle_marker_white.plist")
            end
        end
    end
end

function class:hp50(status)
    if status == "use3" then
        self.stateName = "FURY"
        if megast.Battle:getInstance():isHost() then
            self.hpSkill = 3
            self.saveBP = self.gameUnit:getBurstPoint()
            self.gameUnit:addSP(100)
        end
        self.cutInFLG = true
        self.gameUnit:setInvincibleTime(30)
        self:showMessage(self.HP50_MESSAGE_LIST)
        self:execAddBuff(self.gameUnit,self.HP_BUFF_BOX[1])  --燃焼耐性
        --self:execAddBuff(self.gameUnit,self.HP_BUFF_BOX[2])  --燃焼回避
        self:findFriend()
        self:friendSummonCheck(self.friendCount,100)
    end
end

---------------------------------------------------------------------------------
-- start
---------------------------------------------------------------------------------
function class:start(event)
    self.GD = summoner.Utility.getGimmickJsonData(event.unit, {
        addSP = 30,
        startAddSP = 70,
        attackDelay = 1,
        hitStop = 100,

        difficultyLevel = 15,
        hateGimmickRate = 1.5,
        hateGimmickBase = 50,
        SPBonusRate = 500,

        barnBuffAttackDelay = 8,
        barnBuffDmgVal = 2.0,
        pileDmgVal = 0.1,

        pileHP1 = 30,
        pileHP2 = 2,

        buffValue_60 = 100,
        buffTime_89 = 3,
        hpBuffValue_60 = 30,
        buffValueBox_31 = {
            30,
            70,
            120,
            170,
            220,
            270
        },
        buffValueBox_7 = {
            0.03,
            0.03,
            0.1,
            0.15,
            0.25,
            0.5
        }
    })
    self:dump(self.GD)

    self.fromHost = false;
    self.gameUnit = event.unit;
    --------------------------------
    self.spValue = self.GD.addSP;---addSPの量
    if self.GD.attackDelay > 0 then
        event.unit:setAttackDelay(self.GD.attackDelay);---アタックディレイ
    end
    event.unit:addSP(self.GD.startAddSP)---戦闘開始時の奥義ゲージ量
    --------------------------------
    self.attackCheckFlg = false;
    self.skillCheckFlg = false;
    self.afterSkillFLG = false;
    self.cutInFLG = false;

    event.unit:setSPGainValue(0);
    event.unit:setSkillInvocationWeight(0);

    self.isRage = false
    self.isFury = false

    self:setMessageBoxList()
    self:setTriggerList()
    self:setBuffBoxList()

    self:initAttackWeight({DEFAULT = 100})
    self:initSkillWeight({DEFAULT = 100})

    self:showMessage(self.START_MESSAGE_LIST,1)
    self:showMessage(self.START_MESSAGE_LIST,2)
    self:showMessage(self.START_MESSAGE_LIST,3)
    if self.GD.difficultyLevel >= 12 then
        self:showMessage(self.START_MESSAGE_LIST,4)
    end
    self:showMessage(self.START_MESSAGE_LIST,5)

    self.stateName = "NORMAL"
    self.breakSkip = true
    self.hpSkill = 0
    self.saveBP = 0

    ---ボスギミック
    self.targetUnit = nil
    self.skill1FLG = false
    self.barnBuffFlg = false
    self.friendCount = 0
    self.friend1Count = 0  --SX-602型Limitedの数
    self.friend2Count = 0  --グランガロードの数
    self.friend1SummonCount = 0  --SX-602型Limitedの召喚数
    self.friend2SummonCount = 0  --グランガロードの召喚数
    self.targetUnitIndex = 0
    self.summonEnemyID1 = 901040013  --SX-602型LimitedのID
    self.summonEnemyID2 = 901040014  --グランガロードのID
    self.badStatusList = { 89,90,91,92,93,94,95,96 }

    ---蒼機士ギミック
    self.pileFLG = false
    self.pileEnemyID = 901040012
    self.pileDamageRate = 0.3
    self.count = 0
    self.posX = 0
    self.posY = 0
    --event.unit:setIsPlayFocus(false)

    --グランドバトル
    self.gbAreaNumber = megast.Battle:getInstance():getCurrentGrandBattleFloor();
    ---ヘイトギミック
    event.unit:setEnableGBHate(true);
    ---グランドバトルEXボス
    megast.Battle:getInstance():setGBExBossSPBonusRate(self.GD.SPBonusRate);

    self:setIDs()
    return 1
end

function class:setIDs()
    self.pileEnemyID = 901040012
    self.summonEnemyID1 = 901040013  --SX-602型LimitedのID
    self.summonEnemyID2 = 901040014  --グランガロードのID
end

---------------------------------------------------------------------------------
-- update
---------------------------------------------------------------------------------
function class:update(event)
    if event.unit:getUnitState() ~= kUnitState_skill then
        self:hpTriggersCheck(event.unit)
    end
    event.unit:setReduceHitStop(self.GD.hitStop,1)---ヒットストップ無効or時止め無効

    ---燃焼バフ管理
    self:findBarnBuff(event.unit,97,self.barnBuffFlg)
    ---ヘイトギミック
    self:gbHateTargetCheck(event.unit)
    ---召喚ギミック
    self:findFriend()
    self:addFriendBuff(event.unit,self.friend1Count,self.friend2Count)

    ---蒼機士ギミック
    local pile = self:findUnit(event.unit,501851250)
    local cond = event.unit:getTeamUnitCondition():findConditionWithID(self.BUFF_BOX_LIST[1].ID)
    if pile ~= nil then
        if cond == nil then
            self:execAddBuff(event.unit,self.BUFF_BOX_LIST[1])  --燃焼耐性
            self:execAddBuff(event.unit,self.BUFF_BOX_LIST[2])  --燃焼回避
        end
        pile:setPosition(self.posX,self.posY)
        self.pileFLG = false
    else
        if cond ~= nil then
            event.unit:getTeamUnitCondition():removeConditionWithID(self.BUFF_BOX_LIST[1].ID)
            event.unit:getTeamUnitCondition():removeConditionWithID(self.BUFF_BOX_LIST[2].ID)
            self:removeStun(event.unit)
            self:execAddBuff(event.unit,self.BUFF_BOX_LIST[3])  --気絶
            --event.unit:setBurstPoint(0)
            self:showMessage(self.PILE_DESTROY_MESSAGE_LIST)
        end
        --パイルが無いかつ奥義発動後
        if self.pileFLG then
            self.pileFLG = false
            self.hpSkill = 1
            event.unit:addSP(100)
        end
    end
    return 1
end

function class:findUnit(unit,id)
    local targetTeam = unit:getTeam()
    for i = 0,6 do
        local myTeamUnit = targetTeam:getTeamUnit(i)
        if myTeamUnit ~= nil then
            if myTeamUnit:getUnitID() == id and myTeamUnit:getHP() > 0 then
                return myTeamUnit
            end
        end
    end
    return nil
end

function class:findBarnBuff(unit,buffType,isBarn)
    local barn = unit:getTeamUnitCondition():findConditionWithType(buffType);
    if barn ~= nil then
        self.barnBuffFlg = true;
    else
        self.barnBuffFlg = false;
    end

    if self.barnBuffFlg ~= isBarn then
        if self.barnBuffFlg then
            unit:setAttackDelay(self.GD.barnBuffAttackDelay);
        else
            unit:setAttackDelay(self.GD.attackDelay);
        end
    end
end

function class:gbHateTargetCheck(unit)
    local maxHatePar = 0
    local myTeam = megast.Battle:getInstance():getTeam(true);
    for i = 0, 3 do
        local myTeamUnit = myTeam:getTeamUnit(i)
        if myTeamUnit ~= nil then
            if maxHatePar < unit:getGBHate(myTeamUnit:getIndex()) then
                maxHatePar = unit:getGBHate(myTeamUnit:getIndex())
                self.targetUnitIndex = myTeamUnit:getIndex()
                self.targetUnit = myTeamUnit
            end
        end
    end

    if self.GD.difficultyLevel >= 12 then
        for i = 0, 3 do
            local myTeamUnit = myTeam:getTeamUnit(i)
            if myTeamUnit ~= nil then
                if self.targetUnitIndex == myTeamUnit:getIndex() then
                    self:execAddBuff(myTeamUnit,self.TARGET_BUFF[1])
                else
                    self:execAddBuff(myTeamUnit,self.TARGET_BUFF[2])
                end
            end
        end
    end
end

function class:removeStun(unit)
    local myTeam = megast.Battle:getInstance():getTeam(true);
    for i = 0,6 do
        local myTeamUnit = myTeam:getTeamUnit(i)
        if myTeamUnit ~= nil then
            myTeamUnit:getTeamUnitCondition():addCondition(self.STUN_BUFF_LIST.ID,0,0,0,0);
        end
    end
    return 1
end

function class:findFriend()   --雑魚の監視
    self.friendCount = 0
    self.friend1Count = 0
    self.friend2Count = 0
    local myTeam = megast.Battle:getInstance():getTeam(false);
    for i = 0, 6 do
        local myTeamUnit = myTeam:getTeamUnit(i)
        if myTeamUnit ~= nil then
            if myTeamUnit:getUnitID() == 100253511 then   --SX-602型Limitedの数
                self.friend1Count = self.friend1Count + 1
            elseif myTeamUnit:getUnitID() == 100484312 then   --グランガロードの数
                self.friend2Count = self.friend2Count + 1
            end
        end
    end
    self.friendCount = self.friend1Count + self.friend2Count
end

function class:addFriendBuff(unit,buffCount1,buffCount2)
    self:setFriendBuffBoxList(buffCount1,buffCount2)
    if self.FRIEND_BUFF_BOX_LIST[1].VALUE == 0 then
        local cond1 = unit:getTeamUnitCondition():findConditionWithID(self.FRIEND_BUFF_BOX_LIST[1].ID)
        if cond1 ~= nil then
            unit:getTeamUnitCondition():removeConditionWithID(self.FRIEND_BUFF_BOX_LIST[1].ID)
        end
    else
        self:execAddBuff2(unit,self.FRIEND_BUFF_BOX_LIST[1])
    end

    if self.FRIEND_BUFF_BOX_LIST[2].VALUE == 0 then
        local cond2 = unit:getTeamUnitCondition():findConditionWithID(self.FRIEND_BUFF_BOX_LIST[2].ID)
        if cond2 ~= nil then
            unit:getTeamUnitCondition():removeConditionWithID(self.FRIEND_BUFF_BOX_LIST[2].ID)
        end
    else
        self:execAddBuff2(unit,self.FRIEND_BUFF_BOX_LIST[2])
    end
end

function class:setFriendBuffBoxList(buffCount1,buffCount2)
    local buffValue1 = 0
    local buffValue2 = 0
    if buffCount1 > 0 then
        buffValue1 = self.GD.buffValueBox_31[buffCount1]
    end

    if buffCount2 > 0 then
        buffValue2 = self.GD.buffValueBox_7[buffCount2]
    end

    self.FRIEND_BUFF_BOX_LIST = {
        [1] = {
            ID = 90141110,
            BUFF_ID = 31,  --回避率
            VALUE = buffValue1,
            DURATION = 9999999,
            ICON = 16,
            COUNT = buffCount1,
            MAX = 6
        },
        [2] = {
            ID = 90141120,
            BUFF_ID = 7,  --自然回復
            VALUE = buffValue2,
            DURATION = 9999999,
            ICON = 35,
            COUNT = buffCount2,
            MAX = 6,
            SCRIPT = {
                SCRIPT_ID = 238, ---割合
                VALUE1 = 0
            }
        }
    }
end

---------------------------------------------------------------------------------
-- run
---------------------------------------------------------------------------------
function class:run(event)
    if event.spineEvent == "addSP" then return self:addSP(event.unit) end

    ---蒼機士ギミック
    if event.spineEvent == "pileSet" then
        self:stun(event.unit)
        local pile = self:pileSummon(event.unit,self.pileEnemyID)
        self.posX = event.unit:getPositionX() + 180
        self.posY = event.unit:getPositionY()
        pile:setDefaultPosition(self.posX,self.posY)
        self.count = self.count + 1
        local hp = (event.unit:getCalcHPMAX() * (self.GD.pileHP1 + self.GD.pileHP2 * self.count)) / 100
        pile:setBaseHP(hp)
        pile:setHP(hp)
    end
    if event.spineEvent == "disk1" then
        local disk = event.unit:addOrbitSystem("disk_1",0)
        disk:setDamageRateOffset(1/2)
        disk:setBreakRate(1/2)
    end
    if event.spineEvent == "disk2" then
        local disk = event.unit:addOrbitSystem("disk_2",0)
        disk:setDamageRateOffset(1/2)
        disk:setBreakRate(1/2)
    end
    if event.spineEvent == "defaultPos" then
        event.unit:setPositionX(event.unit:getPositionX() + 100);
    end
    return 1;
end

---ユニット気絶,初期位置移動
function class:stun(unit)
    local x = unit:getPositionX();
    local y = unit:getPositionY();
    local myTeam = megast.Battle:getInstance():getTeam(true);
    for i = 0, 6 do
        local myTeamUnit = myTeam:getTeamUnit(i)
        if myTeamUnit ~= nil then
            self:execAddBuff(myTeamUnit,self.STUN_BUFF_LIST)
            myTeamUnit:setPosition((x + 480 + math.random(-50,50)),(y + math.random(-50,50)))
        end
    end
    return 1
end

---------------------------------------------------------------------------------
-- takeAttack
---------------------------------------------------------------------------------
function class:takeAttack(event)
    if not self.attackCheckFlg and megast.Battle:getInstance():isHost() then
        self.attackCheckFlg = true;
        return self:attackReroll(event.unit);
    end

    self.attackCheckFlg = false;
    if not megast.Battle:getInstance():isHost() and not self.fromHost then
        event.unit:takeIdle();
        return 0;
    end

    self.fromHost = false;
    if self.afterSkillFLG then
        self:refresh(self.gameUnit) ---停止系状態異常除去(状態異常のまま動いてしまう場合があり、その対策)
        self.gameUnit:setInvincibleTime(0)
        self.afterSkillFLG = false
        event.unit:addSP(self.saveBP)
        self.saveBP = 0
        if self.skill1FLG then
            self.skill1FLG = false
            self:stun2(event.unit)
        end
    end

    self:attackActiveSkillSetter(event.unit,event.index);
    return 1
end

function class:attackReroll(unit)
    local attackIndex = self:getAttackIndex()
    if self.bugCheckFLG then summoner.Utility.messageByEnemy(self.STATE_ATTACK.actCount); end
    self:movePatternState(self.ATTACK_SET_LIST,self.STATE_ATTACK)
    unit:takeAttack(attackIndex);
    megast.Battle:getInstance():sendEventToLua(self.scriptID,1,attackIndex);
    return 0;
end

function class:addSP(unit)
    unit:addSP(self.spValue);
    return 1;
end

---一体のみ永続気絶
function class:stun2(unit)
    local targetElement = 0
    local myTeam = megast.Battle:getInstance():getTeam(true);
    for i = 0,6 do
        local myTeamUnit = myTeam:getTeamUnit(i)
        if myTeamUnit ~= nil then
            if myTeamUnit:getIndex() == self.targetUnitIndex then
                targetElement = myTeamUnit:getElementType()
            else
                myTeamUnit:getTeamUnitCondition():addCondition(self.STUN_BUFF_LIST.ID,0,0,0,0);
            end
        end
    end
    ---属性情報を設置兵器に与える
    local pile = self:findUnit(unit,501851250)
    if pile ~= nil then
        pile:getTeamUnitCondition():addCondition(90141100,0,targetElement,99999,0);
    end
    return 1
end

---------------------------------------------------------------------------------
-- takeSkill
---------------------------------------------------------------------------------
function class:takeSkill(event)
    if not self.skillCheckFlg and megast.Battle:getInstance():isHost() then
        self.skillCheckFlg = true;
        return self:skillReroll(event.unit);
    end

    if not megast.Battle:getInstance():isHost() and not self.fromHost then
        event.unit:takeIdle();
        return 0;
    end

    if self.cutInFLG then
        self.cutInFLG = false
        event.unit:takeSkillWithCutin(event.index,1);
        return 0
    end

    if event.index == 1 then
        self.skill1FLG = true
        self:deBuffRefresh(event.unit)
        event.unit:setInvincibleTime(30)
        self:findFriend()
        if self.GD.difficultyLevel >= 6 then
            self:friendSummonCheck(self.friendCount,100)
        end
        self:gbHateTargetCheck(event.unit)
        if self.targetUnit ~= nil then
            self:showFormatMessage(self.PILE_SET_MESSAGE_LIST[1],self.targetUnit:getUnitName())
            self:showFormatMessage(self.PILE_SET_MESSAGE_LIST[2],self.ELEMENT_MESSAGE_LIST[self.targetUnit:getElementType()].MESSAGE)
        end
        self:execShowMessage(self.PILE_SET_MESSAGE_LIST[3])
        self:execShowMessage(self.PILE_SET_MESSAGE_LIST[4])
    elseif event.index == 2 or event.index == 3 then
        self.pileFLG = true
        self:findFriend()
        if self.GD.difficultyLevel >= 6 then
            self:friendSummonCheck(self.friendCount,70)
        end
    end

    if event.index == 3 then
        if self.GD.difficultyLevel >= 9 then
            self:showMessage(self.SKILL_MESSAGE_LIST)
        end
    end

    self.skillCheckFlg = false;
    self.afterSkillFLG = true;
    self.fromHost = false;
    self:skillActiveSkillSetter(event.unit,event.index);
    -- 【MEGA_D-9761】ボスの技の予告に、attackDamageValue の GB のヘイトの割合の倍率（(割合 × hateGimmickRate + hateGimmickBase) ÷ 100。弾も同じ）を入れる（表示専用。予測のたびに今の割合で出す。係数が数のときだけ呼ぶ。古いアプリには無いので確かめてから呼ぶ）
    do local gd = self.GD; if event.unit.announceSkillRateBy and gd and type(gd.hateGimmickRate) == "number" and type(gd.hateGimmickBase) == "number" then event.unit:announceSkillRateBy(3, gd.hateGimmickRate, gd.hateGimmickBase) end end
    return 1
end

function class:skillReroll(unit)
    local skillIndex = self:getSkillIndex()
    if self.hpSkill ~= 0 then
        skillIndex = self.hpSkill
        self.hpSkill = 0
    else
        self:movePatternState(self.SKILL_SET_LIST,self.STATE_SKILL)
    end

    if self.cutInSkill[skillIndex] ~= nil then
        unit:takeSkillWithCutin(tonumber(skillIndex),self.cutInSkill[skillIndex]);
    else
        unit:takeSkill(tonumber(skillIndex));
    end

    megast.Battle:getInstance():sendEventToLua(self.scriptID,2,tonumber(skillIndex));
    return 0;
end

function class:takeSkillFromHost(unit,index)
    self.fromHost = true;
    if self.cutInSkill[index] ~= nil then
        unit:takeSkillWithCutin(index,self.cutInSkill[index]);
    else
        unit:takeSkill(index);
    end
end

function class:deBuffRefresh(unit)
    for k,v in pairs(self.badStatusList) do
        if unit:getTeamUnitCondition():findConditionValue(v) > 0 then
            local cond = unit:getTeamUnitCondition():findConditionWithType(v);
            cond:setValue(0)
            cond:setTime(0)
            cond:setThumbnailID(0)
        end
    end
    megast.Battle:getInstance():updateConditionView();
end

function class:friendSummonCheck(friendCount,percent)   --雑魚の監視召喚
    local rand = math.random(0,100)
    if friendCount >= 5 then  --何もしない
    else
        if rand <= percent then  --確率で1体召喚
            self:enemySummon(1)
        end
    end
end

---召喚系
function class:enemySummon(Num)   --召喚回数
    for i = 1,Num do
        local rand = math.random(1,2)
        if self.GD.difficultyLevel == 6 then
            rand = 2
        end

        if rand == 1 then
            self.friend1SummonCount = self.friend1SummonCount + 1  --SX-602型Limitedの召喚数
            self:MultipleSummon(self.gameUnit,self.summonEnemyID1,1)   --SX-602型Limited召喚
            self:showMessage(self.SUMMON1_MESSAGE_LIST)
        else
            self.friend2SummonCount = self.friend2SummonCount + 1  --グランガロードの召喚数
            self:MultipleSummon(self.gameUnit,self.summonEnemyID2,1)   --グランガロード召喚
            self:showMessage(self.SUMMON2_MESSAGE_LIST)
        end
    end
    self:friendAddBuff()
end

function class:friendAddBuff()   --召喚されたやつにバフをかける
    local myTeam = megast.Battle:getInstance():getTeam(false);
    for i = 0, 6 do
        local myTeamUnit = myTeam:getTeamUnit(i)
        if myTeamUnit ~= nil then
            local cond1 = myTeamUnit:getTeamUnitCondition():findConditionWithID(self.SUMMON_BUFF_LIST[1].ID);
            if cond1 == nil then
                if myTeamUnit:getUnitID() == 100253511 then   --SX-602型Limited
                    self.SUMMON_BUFF_LIST[1].VALUE = self.friend1SummonCount
                    self:execAddBuff(myTeamUnit,self.SUMMON_BUFF_LIST[1])
                end
            end

            local cond2 = myTeamUnit:getTeamUnitCondition():findConditionWithID(self.SUMMON_BUFF_LIST[2].ID);
            if cond2 == nil then
                if myTeamUnit:getUnitID() == 100484312 then   --グランガロード
                    self.SUMMON_BUFF_LIST[2].VALUE = self.friend2SummonCount
                    self:execAddBuff(myTeamUnit,self.SUMMON_BUFF_LIST[2])
                end
            end
        end
    end
end

---------------------------------------------------------------------------------
-- attackDamageValue
---------------------------------------------------------------------------------
function class:attackDamageValue(event)
    local enemyUnit = self:getAncestorUnit(event.enemy)
    local gbHatePercent = event.unit:getGBHatePercent(enemyUnit:getIndex())
    local rate = ((gbHatePercent * self.GD.hateGimmickRate) + self.GD.hateGimmickBase) / 100
    --summoner.Utility.messageByEnemy(gbHatePercent.."/"..rate)
    event.value = event.value * rate
    return event.value
end

---------------------------------------------------------------------------------
-- attackDamageValue_OrbitSystem
---------------------------------------------------------------------------------
function class:attackDamageValue_OrbitSystem(event)
    local enemyUnit = self:getAncestorUnit(event.enemy)
    local gbHatePercent = event.unit:getGBHatePercent(enemyUnit:getIndex())
    local rate = ((gbHatePercent * self.GD.hateGimmickRate) + self.GD.hateGimmickBase) / 100
    --summoner.Utility.messageByEnemy(gbHatePercent.."/"..rate)
    event.value = event.value * rate
    return event.value
end

----// takeDamageValue //-----------------------------------------------------------------------------
-- スキップ不可
---------------------------------------------------------------------------------
function class:takeDamageValue(event)
    ---オービット判定
    local enemyUnit = self:getAncestorUnit(event.enemy)
    local pile = self:findUnit(event.unit,501851250)
    if pile ~= nil then
        event.value = event.value * self.GD.pileDmgVal
    else
        if self.barnBuffFlg then
            event.value = event.value * self.GD.barnBuffDmgVal
        end
    end

    event.value = self:adjustHpFlg(event.unit,event.value)
    return event.value
end

function class:adjustHpFlg(unit,value)
    local anotherHp = unit:getHP() - value
    for _,trigger in pairs(self.HP_TRIGGERS) do
        local stopBorder = self.gameUnit:getCalcHPMAX() * trigger.HP * 0.01
        if not trigger.used and stopBorder >= anotherHp then
            self:refresh(self.gameUnit) ---停止系状態異常除去(このタイミングでないとたまにバグる)
            return unit:getHP() < stopBorder and 1 or self:calcDamageValue(unit,stopBorder,value)
        end
    end
    return value
end

function class:calcDamageValue(unit,border,value)
    self.breakSkip = true
    return unit:getHP() - border + 1
end

-- ご先祖ユニットまで遡る
function class:getAncestorUnit(unit)
    if unit:getParentTeamUnit() == nil then
        return unit
    else
        return self:getAncestorUnit(unit:getParentTeamUnit())
    end
end

----// takeBreakeDamageValue //-----------------------------------------------------------------------------
-- 条件 : 被ダメージ時。
-- 引数 : event.unit / 自ユニット  event.enemy / 攻撃者  event.value / 被ブレイクダメージ量
---------------------------------------------------------------------------------
function class:takeBreakeDamageValue(event)
    if self.breakSkip then
        self.breakSkip = false
        return 0
    end
    --オービット判定
    local enemyUnit = self:getAncestorUnit(event.enemy)
    return event.value
end

----// takeBreake //-----------------------------------------------------------------------------
-- 条件 : トリガー条件に到達する攻撃を受けた際、ブレイクしない(スキップ不可が必要)
---------------------------------------------------------------------------------
function class:takeBreake(event)
    for i = 1,table.getn(self.HP_TRIGGERS) do
        local stopBorder = self.gameUnit:getCalcHPMAX() * self.HP_TRIGGERS[i].HP * 0.01
        if event.unit:getHP() <= stopBorder and event.unit:getHP() > stopBorder - 2 then
            return 0
        end
    end
    return 1
end

---------------------------------------------------------------------------------
-- idle
---------------------------------------------------------------------------------
function class:takeIdle(event)
    if self.afterSkillFLG then
        self.gameUnit:setInvincibleTime(0)
        if self.skill1FLG then
            self.skill1FLG = false
            self:stun2(event.unit)
        end
    end
    return 1
end

---------------------------------------------------------------------------------
-- dead
---------------------------------------------------------------------------------
function class:dead(event)
    megast.Battle:getInstance():waveEnd(true);
    return 1
end

--===================================================================================================================
-- メッセージ関係
--===================================================================================================================
function class:showMessage(messageBoxList,index)
    if index == nil then
        self:showMessageAll(messageBoxList)
        return
    end
    self:execShowMessage(messageBoxList[index])
end

function class:showMessageAll(messageBoxList)
    for _,messageBox in ipairs(messageBoxList) do
        self:execShowMessage(messageBox)
    end
end

function class:showMessageRange(messageBoxList,start,finish)
    for i = start,finish do
        self:execShowMessage(messageBoxList[i])
    end
end

function class:execShowMessage(messageBox)
    if messageBox.isPlayer then
        summoner.Utility.messageByPlayer(messageBox.MESSAGE,messageBox.DURATION,messageBox.COLOR);
    else
        summoner.Utility.messageByEnemy(messageBox.MESSAGE,messageBox.DURATION,messageBox.COLOR);
    end
end

function class:showFormatMessage(messageBox,str)
    if messageBox.isPlayer then
        summoner.Utility.messageByPlayer(string.format(messageBox.MESSAGE,str),messageBox.DURATION,messageBox.COLOR);
    else
        summoner.Utility.messageByEnemy(string.format(messageBox.MESSAGE,str),messageBox.DURATION,messageBox.COLOR);
    end
end

--===================================================================================================================
--トリガー
--===================================================================================================================
function class:hpTriggersCheck(unit)
    if not self:getIsHost() then
        return;
    end

    local hpRate = summoner.Utility.getUnitHealthRate(unit) * 100;
    for index,trigger in pairs(self.HP_TRIGGERS) do
        if trigger.HP >= hpRate and not trigger.used then
            if not trigger.isEnableSkip then
                ---通常マーカーはブレイク中は発動しない
                if not unit:isBreak() then
                    self:execTrigger(index)
                end
            else
                ---ブレイクスルー
                self:execTrigger(index)
            end
        end
    end
end

-- トリガー実行。ホストのみ使用可能
function class:execTrigger(index,receiveNumber)
    if not self:getIsHost() or index == nil or table.maxn(self.TRIGGERS) < index then
        return
    end

    receiveNumber = receiveNumber ~= nil and receiveNumber or 3
    local action = "use" .. receiveNumber
    self.TRIGGERS[index].used = true
    if self.TRIGGERS[index].tag == "HP_FLG" then
        self.gameUnit:removeHpMarker(self.hpMarkers[self.TRIGGERS[index].HP])
    end

    ---スキップ可でブレイク中の場合はHPギミック発動しない
    if self.TRIGGERS[index].isEnableSkip == true and self.gameUnit:isBreak() then
        megast.Battle:getInstance():sendEventToLua(self.scriptID,5,index)
        return;
    end

    self.TRIGGERS[index].action(action)
    if receiveNumber ~= 0 then
        megast.Battle:getInstance():sendEventToLua(self.scriptID,receiveNumber,index)
    end
end

function class:getIsHost()
    return megast.Battle:getInstance():isHost();
end

---------------------------------------------------------------------------------
-- receive3(トリガー時ゲスト側)
---------------------------------------------------------------------------------
function class:receive3(args)
    self.TRIGGERS[args.arg].used = true
    self.TRIGGERS[args.arg].action("use3")
    self.gameUnit:removeHpMarker(self.hpMarkers[self.TRIGGERS[args.arg].HP])
    return 1
end

---------------------------------------------------------------------------------
-- receive5(トリガースキップ時ゲスト側)
---------------------------------------------------------------------------------
function class:receive5(args)
    self.TRIGGERS[args.arg].used = true
    if self.TRIGGERS[args.arg].tag == "HP_FLG" then
        self.gameUnit:removeHpMarker(self.hpMarkers[self.TRIGGERS[args.arg].HP])
    end
    return 1
end

-- バフ処理実行
function class:execAddBuff(unit,buffBox)
    local buff  = nil;
    if buffBox.GROUP_ID ~= nil then
        local cond = unit:getTeamUnitCondition():findConditionWithGroupID(buffBox.GROUP_ID);
        if cond ~= nil and cond:getPriority() <= buffBox.PRIORITY then
            unit:getTeamUnitCondition():removeCondition(cond);
        elseif cond ~= nil and cond:getPriority() > buffBox.PRIORITY then
            return;
        end
    end

    local oldBuff = nil
    local count = 1
    if buffBox.MAX ~= nil then
        oldBuff = unit:getTeamUnitCondition():findConditionWithID(buffBox.ID)
        if oldBuff ~= nil then
            count = oldBuff:getNumber() + 1
            if count > buffBox.MAX then
                count = buffBox.MAX
            end
        end
    end

    if buffBox.EFFECT ~= nil then
        buff = unit:getTeamUnitCondition():addCondition(buffBox.ID,buffBox.BUFF_ID,buffBox.VALUE * count,buffBox.DURATION,buffBox.ICON,buffBox.EFFECT);
    elseif buffBox.WEIGHT ~= nil then
        buff = unit:getTeamUnitCondition():addConditionWithWeight(buffBox.ID,buffBox.BUFF_ID,buffBox.VALUE * count,buffBox.DURATION,buffBox.ICON,buffBox.WEIGHT);
    else
        buff = unit:getTeamUnitCondition():addCondition(buffBox.ID,buffBox.BUFF_ID,buffBox.VALUE * count,buffBox.DURATION,buffBox.ICON);
    end

    if buffBox.SCRIPT ~= nil then
        buff:setScriptID(buffBox.SCRIPT.SCRIPT_ID)
        if buffBox.SCRIPT.VALUE1 ~= nil then buff:setValue1(buffBox.SCRIPT.VALUE1) end
        if buffBox.SCRIPT.VALUE2 ~= nil then buff:setValue2(buffBox.SCRIPT.VALUE2) end
        if buffBox.SCRIPT.VALUE3 ~= nil then buff:setValue3(buffBox.SCRIPT.VALUE3) end
        if buffBox.SCRIPT.VALUE4 ~= nil then buff:setValue4(buffBox.SCRIPT.VALUE4) end
        if buffBox.SCRIPT.VALUE5 ~= nil then buff:setValue5(buffBox.SCRIPT.VALUE5) end
    end

    if buffBox.COUNT ~= nil then
        buff:setMaxConditionIconNumber(buffBox.MAX);
        buff:setNumber(buffBox.COUNT);
        megast.Battle:getInstance():updateConditionView();
    end

    if buffBox.MAX ~= nil then
        buff:setMaxConditionIconNumber(buffBox.MAX);
        buff:setNumber(count)
        megast.Battle:getInstance():updateConditionView()
    end

    if buffBox.FUNC ~= nil then
        buffBox.FUNC(buff)
    end
end

-- バフ処理実行
function class:execAddBuff2(unit,buffBox)
    local buff  = nil;
    if buffBox.EFFECT ~= nil then
        buff = unit:getTeamUnitCondition():addCondition(buffBox.ID,buffBox.BUFF_ID,buffBox.VALUE,buffBox.DURATION,buffBox.ICON,buffBox.EFFECT);
    elseif buffBox.WEIGHT ~= nil then
        buff = unit:getTeamUnitCondition():addConditionWithWeight(buffBox.ID,buffBox.BUFF_ID,buffBox.VALUE,buffBox.DURATION,buffBox.ICON,buffBox.WEIGHT);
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

    if buffBox.COUNT ~= nil then
        buff:setMaxConditionIconNumber(buffBox.MAX);
        buff:setNumber(buffBox.COUNT);
        megast.Battle:getInstance():updateConditionView();
    end
end

function class:movePatternState(SET_LIST,stateBox)
    stateBox.actCount = stateBox.actCount + 1
    if #SET_LIST[stateBox.setChar] < stateBox.actCount then
        stateBox.actCount = 1
        stateBox.setCount = stateBox.setCount + 1
        if #stateBox.SET_WEIGHT < stateBox.setCount then
            stateBox.setCount = 1
        end
        stateBox.setChar = summoner.Random.sampleWeighted(stateBox.SET_WEIGHT[stateBox.setCount])
    end
end

class.STATE_ATTACK = {}
function class:initAttackWeight(...)
    --setCountの選択対象。引数を二重カッコにするのが嫌だったのでここでテーブルを作っている。
    local attackList = {...}
    self.STATE_ATTACK = self:initState(#attackList ~= 0 and attackList or self.STATE_ATTACK.SET_WEIGHT)
end

function class:getAttackIndex()
    local attackStr = summoner.Random.sampleWeighted(self.ATTACK_SET_LIST[self.STATE_ATTACK.setChar][self.STATE_ATTACK.actCount]);
    local attackIndex = string.gsub(attackStr,"ATTACK","");
    return tonumber(attackIndex)
end

class.STATE_SKILL = {}
function class:initSkillWeight(...)
    local skillList = {...}
    self.STATE_SKILL = self:initState(#skillList ~= 0 and skillList or self.STATE_SKILL.SET_WEIGHT)
end

function class:getSkillIndex()
    local skillStr = summoner.Random.sampleWeighted(self.SKILL_SET_LIST[self.STATE_SKILL.setChar][self.STATE_SKILL.actCount]);
    local skillIndex = string.gsub(skillStr,"SKILL","");
    return tonumber(skillIndex)
end

function class:initState(weightList)
    local state = {}
    state.SET_WEIGHT = weightList
    state.actCount = 1
    state.setCount = 1
    state.setChar = summoner.Random.sampleWeighted(state.SET_WEIGHT[state.setCount])
    return state
end

---トリガー時状態異常除去---
function class:refresh(unit)
    local badStatusIDs = {89,91,96};
    for i=1,table.maxn(badStatusIDs) do
        local targetID = badStatusIDs[i];
        local flag = true;--whileを出るためだけのフラグ　これ以上同種のバッドステータスが取れなければfalseになります
        local count = 0
        while flag do
            local cond = unit:getTeamUnitCondition():findConditionWithType(targetID);
            if cond ~= nil then
                unit:getTeamUnitCondition():removeCondition(cond);
            else
                flag = false;
            end
            ---100回以上ループした場合はbreak
            count = count + 1
            if count > 100 then
                break
            end
        end
    end
end

---召喚系
---------------------------
function class:summon(unit,unitID)
    if megast.Battle:getInstance():isHost() then
        for i = 0, 6 do
            if unit:getTeam():getTeamUnit(i) == nil then
                unit:getTeam():addUnit(i,unitID)--指定したインデックスの位置に指定したエネミーIDのユニットを出す
                break
            end
        end
    end
end

function class:MultipleSummon(unit,unitID,Num)
    for i = 1,Num do
        self:summon(unit,unitID)
    end
end

---蒼機士ギミック
function class:pileSummon(unit,unitID)
    if megast.Battle:getInstance():isHost() then
        for i = 0, 5 do
            if unit:getTeam():getTeamUnit(i) == nil then
                local addUnit = unit:getTeam():addUnit(i,unitID)
                return addUnit
            end
        end
    end
    return nil
end


class:publish();

return class;