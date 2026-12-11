------
-- summoner.Choreo.Components.Vanish
--
-- HP が 0 になったら、C++ の死亡の流れ（dead）を止め、次の update で Team::deadUnit を呼んで退場させる Component。
-- 退場のアニメ（out・dying）を持たない設置物・召喚物を、倒れたらその場で消す。
-- 出典: enemy/2064571.lua ほか グラーシーザ（設置兵器）の dead（return 0）と update（getHP() == 0 で getTeam():deadUnit(getIndex())）。
--
-- @example
--     boss:add(NoAction{ idle = false, flinch = false })
--     boss:add(Vanish{})
--
-- 設定: なし
--
-- ⚠ dead を止めるので、Dead（倒れたときの Action）や Reraise（倒れない）とは一緒に使わない（どちらも dead の流れを使う）。
-- ⚠ update を使うため version >= 1.1。
-- 同期: 各端末が自分の HP を見て退場させる（マルチではホストの退場が DEADENEMY で配られ、ゲストでも Team::deadUnit が走る。
--   二重に呼んでも Team::deadUnit は退場済みなら何もしない）。
------
local _NAME = 'summoner.Choreo.Components.Vanish'
local _G = _G

local Events = require('summoner.Choreo.Events')

local function Vanish(config)
    local component = { name = 'Vanish' }

    local function onLoad(self, event)
        self._vanished = false
    end

    -- 死亡の流れを止める（HP 0 のまま残し、update で退場させる）
    local function onDead(self, event)
        event:prevent()
    end

    local function onUpdate(self, event)
        if self._vanished then
            return
        end
        local unit = event.unit or self.unit
        if unit == nil or unit == false then
            return
        end
        if unit:getHP() <= 0 then
            self._vanished = true
            unit:getTeam():deadUnit(unit:getIndex())
        end
    end

    function component.initialize(dispatcher)
        dispatcher:addEventListener(Events.OnLoad, onLoad)
        dispatcher:addEventListener(Events.OnDrop, onDead)
        dispatcher:addEventListener(Events.OnUpdate, onUpdate)
    end

    return component
end

_G.package.loaded[_NAME] = Vanish
return Vanish
