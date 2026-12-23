local Bootstrap, Color, Random, Utility = summoner.import("Bootstrap", "Color", "Random", "Utility")
local class = summoner.Bootstrap.createUnitClass({label="覚醒フランチェスカ&真キャスター", version=2.6, id=108606512});
class:inheritFromUnit("108607512");

class:publish();

return class;
