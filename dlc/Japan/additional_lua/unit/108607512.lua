local Bootstrap, Color, Random, Utility = summoner.import("Bootstrap", "Color", "Random", "Utility")
local class = summoner.Bootstrap.createUnitClass({label="超覚醒フランチェスカ&真キャスター", version=2.6, id=108607512});

---------------------------------------------------------------------------------
-- start
---------------------------------------------------------------------------------
function class:start(event)
    self.gameUnit = event.unit;
    self.skill5FLG = false;       --- 超奥義を始めた
    self.skill5StateFLG = false;  --- 超奥義のスキル状態に入った
    return 1;
end

---------------------------------------------------------------------------------
-- takeSkill
---------------------------------------------------------------------------------
function class:takeSkill(event)
    if event.index == 5 then
        self.skill5FLG = true;
        self.skill5StateFLG = false;
        --- 超奥義中は背景を暗くしない（背景 LWF をそのままの明るさで見せる）
        megast.Battle:getInstance():setBackGroundColor(60, 255, 255, 255);
    end
    return 1;
end

--- 背景の暗転を元に戻す（次のフレームから通常の暗転判定が再開する）
function class:restoreBackGroundDark()
    megast.Battle:getInstance():setBackGroundColor(0, 255, 255, 255);
end

---------------------------------------------------------------------------------
-- update
---------------------------------------------------------------------------------
function class:update(event)
    --- 超奥義が終わったら（wave 進行等で中断された場合も）背景を戻す
    if self.skill5FLG then
        if event.unit:getUnitState() == kUnitState_skill then
            self.skill5StateFLG = true;
        elseif self.skill5StateFLG then
            self.skill5FLG = false;
            self.skill5StateFLG = false;
            self:restoreBackGroundDark();
            BattleControl:get():restoreBackgroundLWF(event.unit,false,0,0.1,0.3);
        end
    end
    return 1;
end

---------------------------------------------------------------------------------
-- run（Spine の runScript_ イベント）
---------------------------------------------------------------------------------
function class:run(event)
    if event.spineEvent == "BGChange" then
        --- 超奥義（skill5）中の背景。ID は数字で直接書く（make_download_bundle.py がここから背景をダウンロード対象に拾う）
        BattleControl:get():changeBackgroundLWF(8008600,event.unit,0,0.1,0.3);
    end
    if event.spineEvent == "BGChangeEnd" then
        BattleControl:get():restoreBackgroundLWF(event.unit,false,0,0.1,0.3);
    end
    return 1;
end

---------------------------------------------------------------------------------
-- dead
---------------------------------------------------------------------------------
function class:dead(event)
    if self.skill5FLG then
        self:restoreBackGroundDark();
    end
    self.skill5FLG = false;
    BattleControl:get():restoreBackgroundLWF(event.unit,false,0,0.1,0.3);
    megast.Battle:getInstance():sendEventToLua(self.scriptID,4,1);
    return 1;
end

function class:receive4(args)
    BattleControl:get():restoreBackgroundLWF(self.gameUnit,false,0,0.1,0.3);
    return 1;
end

---------------------------------------------------------------------------------
-- changeOut
---------------------------------------------------------------------------------
function class:changeOut(event)
    if self.skill5FLG then
        self:restoreBackGroundDark();
    end
    self.skill5FLG = false;
    BattleControl:get():restoreBackgroundLWF(event.unit,false,0,0.1,0.3);
    return 1;
end

class:publish();

return class;
