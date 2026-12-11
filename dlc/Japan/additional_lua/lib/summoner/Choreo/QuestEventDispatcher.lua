------
-- summoner.Choreo.QuestEventDispatcher
--
-- Quest Lua（quest/quest_<クエストID>.lua）を「Component + Action」の宣言で書くための土台。
-- アプリは Quest Lua のグローバル関数を名前で呼ぶ（quest_init / waveRun / deadUnit など）。
-- publish でその関数を全部定義し、登録したリスナへ配る。
-- リスナの登録・prevent・Component の合成は UnitEventDispatcher と同じ（add / addEventListener）。
--
-- 出典: 既存の Quest Lua（quest/quest_*.lua）が定義する関数一式と、C++ 側の呼び出し
--       （Battle.cpp / Team.cpp / BattleStatus.cpp / BattleItem.cpp / BattleControl.cpp の luaGetGlobal）。
--
-- ⚠ 戻り値は既定で 1。リスナが event:prevent() を呼ぶと 0 を返す。0 の意味は関数ごとに違う:
--     quest_init      Quest Lua を無効にする
--     initPlayerTeam / initEnemyTeam / quest_takeIn   アプリ側の既定の処理を行わない
--     battleReady     戦闘開始の準備を止める
--     waveRun         Wave の開始を保留する（1 を返すまで毎フレーム呼ばれる）
--     quest_update    そのフレームのバトルの更新を飛ばす
--     deadUnit        死亡を取り消す
-- ⚠ アプリが呼ぶ関数は 1 つでも欠けると Lua エラーになるので、リスナの有無に関係なく全部定義する。
-- ⚠ Quest Lua はバトルのたびに読み直される。dispatcher もバトルごとに作り直される
--    （バトルをまたいで状態は残らない。Component の状態は OnQuestInit で初期化する）。
-- ⚠ ユニットのイベント（start / update / takeSkill など）は来ない。ユニット用の Component は置けない。
--
-- イベント名は呼ばれる関数名と同じ（Events.OnQuestInit / OnQuestWaveRun / OnQuestUpdate / OnQuestDead /
-- OnQuestWaveEnd）。Wave の開始は Events.OnQuestWave を使う（その Wave で最初に先へ進む waveRun の 1 回だけ。
-- waveRun はシナリオの前後で 2 回呼ばれることがあるため）。
--
-- event のフィールド:
--   quest_init / questStart        （なし）
--   initPlayerTeam                 team
--   initEnemyTeam                  team, wave
--   quest_takeIn / deadUnit        wave, unit
--   battleReady / waveRun          wave
--   quest_update                   wave, deltaTime, time（バトルの経過秒）
--   waveEnd                        wave, isWin
--   onTouchBegan / onTouchEnded    x, y
--   onTouchSkillEnded / useSkill   index, isBurst
--   onTouchItem                    index, itemIndex
--   quest_castItem                 index, itemNo, targetIndex
--   scenarioOnButtonCallback       data
--   scenarioEndCallback            eventName
--
-- @example
--     local C = require('summoner.Choreo')
--     local quest = C.createQuestClass{ label = "クエスト名", id = 1001902 }
--     quest:add(C.DamageRace{ waves = { [2] = { mode = "overkill", seconds = 30, goal = 5000000,
--                                               section = { damage = 2000000 } } } })
--     quest:publish()
------
local _NAME = 'summoner.Choreo.QuestEventDispatcher'
local _M = {}
local _G = _G

local Logger = require('summoner.Logger')
local Text = require('summoner.Text')
local Events = require('summoner.Choreo.Events')
local UnitEventDispatcher = require('summoner.Choreo.UnitEventDispatcher')

------
-- アプリが名前で呼ぶ Quest Lua の関数と、その引数名（event のフィールド名になる）
------
_M.HOOK_FUNCTIONS = {
    quest_init = { args = {} },
    initPlayerTeam = { args = { 'team' } },
    initEnemyTeam = { args = { 'team', 'wave' } },
    quest_takeIn = { args = { 'wave', 'unit' } },
    questStart = { args = {} },
    battleReady = { args = { 'wave' } },
    waveRun = { args = { 'wave' } },
    quest_update = { args = { 'wave', 'deltaTime', 'time' } },
    deadUnit = { args = { 'wave', 'unit' } },
    waveEnd = { args = { 'wave', 'isWin' } },
    onTouchBegan = { args = { 'x', 'y' } },
    onTouchEnded = { args = { 'x', 'y' } },
    onTouchSkillEnded = { args = { 'index', 'isBurst' } },
    onTouchItem = { args = { 'index', 'itemIndex' } },
    useSkill = { args = { 'index', 'isBurst' } },
    quest_castItem = { args = { 'index', 'itemNo', 'targetIndex' } },
    scenarioOnButtonCallback = { args = { 'data' } },
    scenarioEndCallback = { args = { 'eventName' } },
}

------
-- リスナを登録順に呼ぶ。誰かが event:prevent() を呼んだら残りは呼ばずに false を返す
------
local function fire(dispatcher, eventName, event)
    local listeners = dispatcher.eventListeners[eventName]
    if listeners ~= nil then
        for i, listener in ipairs(listeners) do
            listener(dispatcher, event)
            if event.prevented == true then
                return false
            end
        end
    end
    return true
end

------
-- アプリから呼ばれるグローバル関数を 1 つ作る
------
local function makeHook(dispatcher, eventName, args)
    local eventMaker = UnitEventDispatcher.makeEventMaker(eventName, args, UnitEventDispatcher.Event.returnKey)
    return function(...)
        local event = eventMaker(...)
        if not fire(dispatcher, eventName, event) then
            return 0
        end
        -- Wave の開始: waveRun が保留されずに先へ進む最初の 1 回だけ配る
        if eventName == Events.OnQuestWaveRun and dispatcher._questWaveStarted ~= event.wave then
            dispatcher._questWaveStarted = event.wave
            if not fire(dispatcher, Events.OnQuestWave, event) then
                return 0
            end
        end
        return event:getReturnValue()
    end
end

------
-- アプリが呼ぶ関数名 => 関数 の表を作る
------
function _M.generate(dispatcher)
    local hooks = {}
    for eventName, hook in pairs(_M.HOOK_FUNCTIONS) do
        hooks[eventName] = makeHook(dispatcher, eventName, hook.args)
    end
    return hooks
end

------
-- アプリが呼ぶ関数をグローバルに定義する（Quest Lua の末尾で呼ぶ）
------
function _M.publish(dispatcher)
    for eventName, hook in pairs(dispatcher:generate()) do
        _G[eventName] = hook
    end
    print('Publish by <summoner.Choreo.QuestEventDispatcher>')
    print(('    Label: %s'):format(dispatcher.LABEL))
    print(('    Quest ID: %s'):format(tostring(dispatcher.ID)))
end

------
-- Quest 用の dispatcher を作る
--
-- @param table param
--     number id     クエスト ID（Say の key を引く locale の QUESTS[id] にも使う）
--     string label  クエスト名（ログ用）
------
function _M.create(param)
    assert(type(param) == 'table', "bad argument #1 to 'createQuestClass' (table expected, got " .. type(param) .. ')')
    assert(param.id ~= nil, "bad argument #1 at 'id' to 'createQuestClass' (quest id expected)")

    local dispatcher = {}
    UnitEventDispatcher.initialize(dispatcher)
    dispatcher.isQuest = true
    dispatcher.ID = param.id
    dispatcher.LABEL = param.label or ''
    dispatcher.TEXT = Text:fetchByQuestID(param.id)
    dispatcher.logger = Logger:new(dispatcher.LABEL)
    dispatcher.generate = _M.generate
    dispatcher.publish = _M.publish
    return dispatcher
end

_G.package.loaded[_NAME] = _M
return _M
