--[[
    クエストに紐づくスクリプト
    MEGA_D-9798 ダメージレースのデモ: ダメージレース検証2（通常 → オーバーキル → 通常）
    本番に出す前に消す（本体の claudedocs/battle/damage-race/demo-quests.md）。

    ダメージレースの使い方（エコーズのクエストに写すときは RACES だけを書き換える）:
      RACES[Wave の番号] = { mode = 1 か 2, seconds = 制限時間（秒）, goal = 目標（初回の目標）, formula = 区分の式 }
        mode    : 1 = シンプル（目標を達成したらその Wave をクリア）、2 = オーバーキル（時間切れまで続け、区分ごとにサブタンクを得る）
        formula : オーバーキルだけ使う。n（1 から）を使う Lua の式で「必要ダメージ, タンクの寿命（秒。0 = 無期限）, 回復率（%）」を返す
      TANK_ORDER: サブタンクの並び順。0 = 寿命の短い順（既定）、1 = 新しい順（右上から溜まり、最後に溜まったものから使う）
      その Wave の敵は全員を登録する（登録した敵への実ダメージだけを数える）。
      数値は仮（運用の既定値ではない）。
]]

-- サブタンクは無期限なので、右上から溜めて最後に溜まったものから使う（2026-11-14 佐々木）
local TANK_ORDER = 1

-- Wave ごとのダメージレース（無い Wave は通常の Wave）
local RACES = {
    -- [1] は通常の Wave（ワイバーン 2 体）
    [2] = { mode = 2, seconds = 30, goal = 5000000, formula = "2000000 * n, 0, 50" },  -- ヴァルザンデス
    -- [3] は通常の Wave（ラグシェルム・ファントム）。Wave 2 で得たサブタンクを持ち越して使う
}

--初期化
function quest_init()
    return 1;
end

--プレイヤーのチームの初期化
function initPlayerTeam(team)
    return 1;
end

--エネミーのチームの初期化
function initEnemyTeam(team, wave)
    return 1;
end

--ユニットが生成された時
function quest_takeIn(wave,unit)
    return 1;
end

--バトルのセットアップ時
function questStart()
    return 1;
end

--戦闘開始の準備ができた時
function battleReady(wave)
    return 1;
end

--戦闘の開始命令 注意 return 0している限り毎フレーム呼ばれます。
function waveRun(wave)
    local race = RACES[wave]
    local battle = megast.Battle:getInstance()
    -- ダメージレースを持たない古いアプリでは、通常の Wave として進める
    if race and battle and battle.setDamageRaceTankOrder then
        battle:setDamageRaceTankOrder(TANK_ORDER)
    end
    if race and battle and battle.startDamageRace then
        if battle:startDamageRace(race.mode, race.seconds, race.goal, race.formula or "") then
            local enemyTeam = battle:getEnemyTeam()
            for i = 0, 6 do
                local enemy = enemyTeam:getTeamUnit(i)
                if enemy then
                    battle:registerDamageRaceEnemy(enemy)
                end
            end
        else
            print("[DamageRace] startDamageRace failed: wave=" .. tostring(wave))
        end
    end
    return 1;
end

--戦闘中のupdate
function quest_update(wave , delta ,time)
    return 1;
end

--ユニットが死亡した時
function deadUnit(wave, unit)
    return 1;
end

--ウェーブ終了時
function waveEnd(wave, iswin)
    return 1;
end

--画面をタッチした時（クライアントはタッチのたびに呼ぶ。無いと Lua のエラーになる）
function onTouchBegan()
    return 1;
end

--タッチを離した時
function onTouchEnded(x , y)
    return 1;
end

--スキル・奥義のボタンを離した時（クライアントはボタンのたびに呼ぶ。無いと Lua のエラーになる）
function onTouchSkillEnded(index, isBurst)
    return 1;
end

--装備のボタンを押した時・離した時
function onTouchItem(index, itemIndex)
    return 1;
end

--ユニットがスキル・奥義・通常攻撃を出した時（手で押したとき）
function useSkill(index, isBurst)
    return 1;
end

--装備を使った時
function quest_castItem(index, itemNo, targetIndex)
    return 1;
end

--シナリオのボタン・終わり（本番の Quest Lua はみな持っている）
function scenarioOnButtonCallback(event)
    return 1;
end

function scenarioEndCallback()
    return 1;
end
