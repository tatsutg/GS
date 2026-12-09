local Bootstrap, Color, Random, Utility = summoner.import("Bootstrap", "Color", "Random", "Utility");
local class = summoner.Bootstrap.createUnitClass({label="覚醒イリス", version=2.7, id=104416412});
class:inheritFromUnit("104417412");


class:publish();

return class;
