------
-- summoner.Choreo.Components.LockPosition
--
-- 立ち位置を開幕位置に固定する Component。update ごとに座標を書き戻す。
-- 演出アニメのルートモーションやヒットバックで大型ボスが少しずつズレていくのを防ぐ。
-- 出典: 実ボス慣用（update 内で初回に getPositionX/Y を控え、以降 setPositionX/Y で戻す。
--       皇雅(501811213) ほか 8 ファイル）。
--       zOrder / resetSkeleton / pushPlayers は白亜の巨神（unit/501601013.lua・enemy/2205021.lua ほか）の
--       setPosition（setZOrder(1)・getSkeleton():setPosition(0,0)）と checkUnitPosition（相手のユニットを押し戻す）。
--
-- ⚠ update を使うため boss version >= 1.1。
-- ⚠ 「ノックバックしないボス」用。移動する演出（突進で位置が変わる等）を持つボスには使わない。
--
-- 設定:
--   x              number  (任意) 固定する X。省略時は開幕の実座標
--   y              number  (任意) 固定する Y。省略時は開幕の実座標
--   zOrder         number  (任意) update ごとに setZOrder する値（白亜の巨神は 1）
--   resetSkeleton  bool    (任意) update ごとにスケルトンの位置を (0, 0) に戻す
--   skeleton       bool    (任意) resetSkeleton と同じ
--                          （出典: unit/500821513.lua 覇罪皇ギアベールの fixPosition の getSkeleton():setPosition(0,0)）
--   pushPlayers    number  (任意) 相手（プレイヤー）のユニットの getAnimationPositionX がこの値より小さければ、
--                          その差だけ相手を押し戻す（大型ボスの体にめり込ませない。白亜の巨神は 35）
--
-- @example
--     boss:add(LockPosition{})
--     boss:add(LockPosition{ skeleton = true })
--     boss:add(LockPosition{ x = -20, y = -30, zOrder = 1, resetSkeleton = true, pushPlayers = 35 })   -- 白亜の巨神
------
local _NAME = 'summoner.Choreo.Components.LockPosition'
local _G = _G

local Events = require('summoner.Choreo.Events')

-- 走査するプレイヤーの枠（engine の最大枠）
local PLAYER_SLOTS = 8

local function LockPosition(config)
    config = config or {}
    local fixedX = config.x
    local fixedY = config.y
    local zOrder = config.zOrder
    local resetSkeleton = config.resetSkeleton == true or config.skeleton == true
    local pushPlayers = config.pushPlayers
    local component = { name = 'LockPosition' }

    -- start: per-instance 状態を初期化（規約 §6-3。前回戦闘の座標を持ち越さない）
    local function onLoad(self, event)
        self._lockX = nil
        self._lockY = nil
    end

    -- 相手（プレイヤー）のユニットがボスの体に入り込んだら押し戻す（白亜の巨神の checkUnitPosition）
    local function pushBack(limit)
        local team = megast.Battle:getInstance():getTeam(true)
        for i = 0, PLAYER_SLOTS - 1 do
            local u = team:getTeamUnit(i)
            if u ~= nil then
                local ax = u:getAnimationPositionX()
                if ax < limit then
                    u:setPositionX(u:getPositionX() - (ax - limit))
                end
            end
        end
    end

    -- 初回 update で実座標を控える（start 時点ではまだ配置前のことがあるため update で拾う）。
    -- x/y の明示指定はここで優先する（片方だけの指定も可）。
    local function onUpdate(self, event)
        local unit = event.unit
        if self._lockX == nil then
            self._lockX = fixedX or unit:getPositionX()
            self._lockY = fixedY or unit:getPositionY()
        else
            unit:setPositionX(self._lockX)
            unit:setPositionY(self._lockY)
        end
        if zOrder ~= nil then
            unit:setZOrder(zOrder)
        end
        if resetSkeleton then
            local skeleton = unit:getSkeleton()
            if skeleton ~= nil then
                skeleton:setPosition(0, 0)
            end
        end
        if pushPlayers ~= nil then
            pushBack(pushPlayers)
        end
    end

    function component.initialize(dispatcher)
        dispatcher:addEventListener(Events.OnLoad, onLoad)
        dispatcher:addEventListener(Events.OnUpdate, onUpdate)
    end

    return component
end

_G.package.loaded[_NAME] = LockPosition
return LockPosition
