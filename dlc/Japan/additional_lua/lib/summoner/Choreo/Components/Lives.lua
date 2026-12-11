------
-- summoner.Choreo.Components.Lives
--
-- HP の本数: 開幕の最大 HP を rates の割合で何本かに分ける。今の本の HP が 0 になったら倒れずに次の本へ進み
-- （最大 HP をその本の割合にして満タン）、onNext[本の番号] の Action 列を実行する。最後の本が 0 になったら倒れる。
-- 出典: unit/500211013.lua（魔導生壁イード）の start（setBaseHP(最大 HP × hpRate.first)・addNumHpMarker(0)）と
--   dead（防衛 Lv を上げ、setBaseHP(最大 HP × 次の割合)・setHP(最大)・stopAllActions・登場アニメ・マーカーを外す → return 0）。
--
-- 設定:
--   rates       list   本ごとの最大 HP（開幕の最大 HP に対する割合）。{ 0.2, 0.3, 0.5 } なら 3 本（必須・2 つ以上）
--   zeroMarker  bool   true で、1 本目の HP バーの 0% に HP マーカーを出す（2 本目に進むと外す。原典の addNumHpMarker(0)）
--   onNext      table  本の番号 → Action 列。その本に入ったとき（全端末。最大 HP を変えて満タンにした後。event.life に本の番号）
--
-- 同期: dead は各端末で起き、最大 HP・HP・Action は各端末で同じことをする（決定的。Reraise と同じ）。
-- ⚠ 次の本へ進むときは dead を取り消す（event:prevent()）ので、後ろに宣言した dead のリスナ（Dead・ほかの部品の後始末）は走らない。
--   Reraise と同じく Dead より前に宣言し、進むときの後始末は onNext に書く。最後の本では取り消さない。
-- ⚠ 今の本は self._livesIndex（1 始まり）、本の数は self._livesCount（LockOnMissile が「まだ倒れていない」の判定に使う）。
--
-- @example 魔導生壁イード（20%・30%・50% の 3 本。進むたびに登場のアニメ）
--     boss:add(Lives{ rates = { 0.2, 0.3, 0.5 }, zeroMarker = true,
--         onNext = { [2] = { SetMode{ 'lv2' }, PlayAnimation{ 'in_2' } }, [3] = { SetMode{ 'lv3' }, PlayAnimation{ 'in_3' } } } })
------
local _NAME = 'summoner.Choreo.Components.Lives'
local _G = _G

local Events = require('summoner.Choreo.Events')
local Action = require('summoner.Choreo.Action')

local function setMax(unit, value)
    local v = math.floor(value + 0.000001)
    unit:setBaseHP(v)
    unit:setHP(v)
end

local function Lives(config)
    config = config or {}
    local rates = config.rates
    assert(type(rates) == 'table' and #rates >= 2, 'Choreo: Lives には rates（2 本以上の割合の列）が要ります')
    local onNext = config.onNext or {}

    local component = { name = 'Lives' }

    local function onLoad(self, event)
        local unit = event.unit or self.unit
        self._livesIndex = 1
        self._livesCount = #rates
        self._livesOrigin = unit:getCalcHPMAX()
        setMax(unit, self._livesOrigin * rates[1])
        self._livesMarker = nil
        if config.zeroMarker then
            self._livesMarker = unit:addNumHpMarker(0)
        end
    end

    local function onDead(self, event)
        local unit = event.unit or self.unit
        local index = self._livesIndex or 1
        if index >= #rates then
            return    -- 最後の本: 倒れる
        end
        index = index + 1
        self._livesIndex = index
        event:prevent()    -- 倒れたのを取り消す（C++ へ 0 を返し、後ろの dead のリスナも止める）
        if unit.stopAllActions ~= nil then
            unit:stopAllActions()
        end
        setMax(unit, self._livesOrigin * rates[index])
        if self._livesMarker ~= nil then
            unit:removeHpMarker(self._livesMarker)
            self._livesMarker = nil
        end
        local list = onNext[index]
        if list ~= nil then
            Action.runActions(self, { unit = unit, name = 'OnLife', life = index }, list)
        end
    end

    function component.initialize(dispatcher)
        dispatcher:addEventListener(Events.OnLoad, onLoad)
        dispatcher:addEventListener(Events.OnDrop, onDead)
    end

    return component
end

_G.package.loaded[_NAME] = Lives
return Lives
