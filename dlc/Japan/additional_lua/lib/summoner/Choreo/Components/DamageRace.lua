------
-- summoner.Choreo.Components.DamageRace
--
-- ダメージレース（制限時間内の与ダメージで成否を決める Wave）を Quest Lua から始める Component。
-- Wave の開始で、サブタンクの並び順を決め、レースを始め、その Wave の敵を全員「数える敵」に登録する。
--
-- 出典: デモの Quest Lua（quest/quest_1001902.lua ほか）の waveRun と同じ手順。
--       C++ API は megast.Battle の setDamageRaceTankOrder / startDamageRace / registerDamageRaceEnemy。
--
-- ⚠ Quest Lua 専用（createQuestClass で作った quest に add する）。敵の Lua には置けない。
-- ⚠ ソロだけ。マルチ・PvP・アリーナ・レイド・クロスバトルではレースは始まらず、通常の Wave として進む。
-- ⚠ ダメージレースを持たない古いアプリでは何もしない（通常の Wave として進む）。
-- ⚠ オーバーキルの Wave のボスは倒れないようにする（敵の Lua に Reraise{ times = 999999, hp = 1 }）。
--    倒れるとその時点でクリアになり、時間切れまで続かない。
-- ⚠ レースの間（開始の通知からクリアの演出まで）はサブタンクが使われない。得たサブタンクは次の Wave から使われる。
--
-- 設定:
--   order   string  サブタンクの並び順（使う順）。"deadline" = 寿命の短い順 / "newest" = 新しい順。
--                   省略時は変えない（アプリの既定は寿命の短い順）。レースのある Wave の開始で設定し、
--                   バトルの間（Wave をまたいで）続く
--   waves   table   Wave 番号 => その Wave のレースの設定（無い Wave は通常の Wave）
--     mode      string  "simple" = 目標に届いたらその Wave をクリア（届かずに時間切れなら失敗）
--                       "overkill" = 時間切れまで続く（時間切れの時点で目標に届いていればクリア、届いていなければ失敗）。
--                                    目標の後は区分ごとにサブタンクを 1 個得る
--     seconds   number  制限時間（秒）
--     goal      number  目標（初回の目標ダメージ）
--     section   table   (overkill) 目標の後の区分 { damage = D, lifetime = L, heal = H }。
--                       n 個目の区分の必要ダメージは D × n。得るサブタンクの寿命は L 秒（0 = 無期限・既定）、
--                       回復率は最大 HP の H %（既定 100）
--     formula   string  (overkill) 区分を Lua の式で書く（section より優先）。n（1 から）を使い
--                       「必要ダメージ, 寿命, 回復率」を返す式。例 "2000000 * n, 0, 50"
--     enemies   table   数える敵の枠番号（0〜6）の一覧。省略 = その Wave の敵を全員
--     onStart   Action|list  レースが始まったときに実行（任意）
--     defeatOnClear  bool  true で、その Wave のレースがクリア（成功）で終わったとき、数える敵の枠の生きている敵を倒す
--                          （setHP(0) と Team:deadUnit。ふつうの倒れる演出〔out・倒れる SE〕が出てから Wave が移る）。
--                          既定 false（今までどおり倒さない）。失敗（時間切れで目標に届かない・全滅）のときは倒さない。
--                          レースを始められなかった Wave（マルチ・古いアプリ）では何もしない。
--                          出典: Quest Lua の waveEnd（wave, isWin）・Actions の WipeParty（setHP(0) と deadUnit）。
--                          ⚠ Team:deadUnit は敵の Lua の dead を通らないので、倒れない部品（ReviveFull・Reraise）を
--                            付けたままでも倒れる。waveEnd はクリアの演出・Wave の移動より前に呼ばれる（Battle::waveEnd）
--
-- @example
--     quest:add(DamageRace{ order = "newest", waves = {
--         [2] = { mode = "overkill", seconds = 30, goal = 5000000,
--                 section = { damage = 2000000, lifetime = 0, heal = 50 } },
--         [3] = { mode = "simple", seconds = 30, goal = 200000 },
--     } })
------
local _NAME = 'summoner.Choreo.Components.DamageRace'
local _G = _G

local Events = require('summoner.Choreo.Events')
local Action = require('summoner.Choreo.Action')

-- C++ の引数の値（startDamageRace の mode / setDamageRaceTankOrder の order）
local MODES = { simple = 1, overkill = 2 }
local ORDERS = { deadline = 0, newest = 1 }

-- 敵チームの枠は 0〜6
local ENEMY_SLOT_MAX = 6

------
-- 区分の式を返す（C++ が n を引数にして評価し、「必要ダメージ, 寿命, 回復率」を受け取る）
------
local function sectionFormula(race)
    if race.formula ~= nil then
        return race.formula
    end
    local section = race.section
    if section == nil then
        return ''
    end
    return ('%s * n, %s, %s'):format(tostring(section.damage), tostring(section.lifetime or 0), tostring(section.heal or 100))
end

local function DamageRace(config)
    config = config or {}
    local component = { name = 'DamageRace' }
    local waves = config.waves or {}
    local started = {}       -- Wave 番号 => 数える敵の枠の一覧（レースを始められた Wave だけ）

    local function onWave(self, event)
        local race = waves[event.wave]
        if race == nil then
            return
        end
        local battle = megast.Battle:getInstance()
        if battle == nil or battle.startDamageRace == nil then
            return
        end
        if config.order ~= nil and battle.setDamageRaceTankOrder ~= nil then
            battle:setDamageRaceTankOrder(ORDERS[config.order] or config.order)
        end
        if not battle:startDamageRace(MODES[race.mode] or race.mode, race.seconds, race.goal, sectionFormula(race)) then
            print('[DamageRace] startDamageRace failed: wave=' .. tostring(event.wave))
            return
        end
        local enemyTeam = battle:getEnemyTeam()
        local slots = race.enemies
        if slots == nil then
            slots = {}
            for index = 0, ENEMY_SLOT_MAX do
                slots[#slots + 1] = index
            end
        end
        started[event.wave] = slots
        for i = 1, #slots do
            local enemy = enemyTeam:getTeamUnit(slots[i])
            if enemy ~= nil then
                battle:registerDamageRaceEnemy(enemy)
            end
        end
        Action.runActions(self, event, race.onStart)
    end

    -- defeatOnClear: レースがクリアで終わった Wave の数える敵を倒す（Battle::waveEnd → Quest Lua の waveEnd）
    local function onWaveEnd(self, event)
        local slots = started[event.wave]
        started[event.wave] = nil
        local race = waves[event.wave]
        if slots == nil or race == nil or not race.defeatOnClear then
            return
        end
        if event.isWin ~= true and event.isWin ~= 1 then
            return                       -- 失敗（時間切れで届かない・全滅）は倒さない
        end
        local battle = megast.Battle:getInstance()
        if battle == nil then
            return
        end
        local enemyTeam = battle:getEnemyTeam()
        for i = 1, #slots do
            local enemy = enemyTeam:getTeamUnit(slots[i])
            if enemy ~= nil and enemy ~= false and not enemy:getIsDead() then
                enemy:setHP(0)
                enemyTeam:deadUnit(slots[i])
            end
        end
    end

    function component.initialize(dispatcher)
        assert(dispatcher.isQuest == true,
            'Choreo: DamageRace は Quest Lua 専用です（createQuestClass で作った quest に add すること）')
        dispatcher:addEventListener(Events.OnQuestWave, onWave)
        dispatcher:addEventListener(Events.OnQuestWaveEnd, onWaveEnd)
    end

    return component
end

_G.package.loaded[_NAME] = DamageRace
return DamageRace
