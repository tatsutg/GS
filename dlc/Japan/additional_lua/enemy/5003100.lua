-- 自動生成: クロムお試しクエストギミック草案.md エルプネウマス／お試しクエスト → codegen。出典コメントを消さない。穴(TODO)は補足YAMLで埋める。
local C = require('summoner.Choreo')
local boss = C.createEnemyClass{ label = "おためしクエスト_緑命竜エルプネウマス_クロム", version = 2.8, id = 5003100 }

-- 出典: 戦闘開始時: ヒットストップ・時止め無効（Lua）
boss:add(C.NoHitStop{})

-- 出典: 戦闘開始時: addSP=30（Lua。spine addSP イベント同期・大型ボス定型）
boss:add(C.SpineSPGain{ value = 30 })

-- 出典: 竜種の共有ギミック。火球=スキル1（attack1 の spine fire イベントで火球オービットを発射）
boss:add(C.KindDragon{ fire = {  } })

-- 出典: ギミック: HPは常に自然回復する／60秒間死なない（修行の間の自由訓練 100151201 の setHP(myHP) 方式）
boss:add(C.SuperRegen{})

-- 出典: 戦闘開始時: attack_delay=4（Lua）/ 戦闘開始時奥義ゲージ70（Lua）/ 開幕INFO（黄）3種
boss:add(C.Start{ C.SetAttackDelay{ 4 }, C.GainSP{ 70 }, C.Say{ key = "START_MESSAGE1", text = "超回復" }, C.Say{ key = "START_MESSAGE2", text = "60秒で耐久してクリア" }, C.Say{ key = "START_MESSAGE3", text = "麻痺状態のとき、被ダメージアップ" } })

-- 出典: スキル：スキル3 -> スキル4 -> スキル1 or スキル2 -> 繰り返し
boss:add(C.Attack{ sets = { { 3 }, { 4 }, { 1, 2 } }, anim = { [1] = "attack1", [2] = "attack2", [3] = "attack3", [4] = "attack4", [5] = "skill1", [6] = "skill2", [7] = "skill3" } })

-- 出典: 奥義：奥義5 -> 奥義6 -> 奥義7 -> 繰り返し
boss:add(C.Smash{ sets = { { 5 }, { 6 }, { 7 } }, anim = { [1] = "attack1", [2] = "attack2", [3] = "attack3", [4] = "attack4", [5] = "skill1", [6] = "skill2", [7] = "skill3" } })

-- 出典: ギミック: 60秒経過でクエストクリア（修行の間の自由訓練 100151201 の時限処理。表示位置は先例と同一）
boss:add(C.SurviveClear{ seconds = 60, redtime = 10, png = "unit/animation/timeLimit.png", x = 620, y = -100, scale = 0.8 })

-- [データ] 攻撃力2,000、**防御力500**（草案の意図どおり＝クリティカル・防御無視を持たないクロム向けに普段の値）、break_capacity 200,000、break_power 50、damage_drop_sp 20、need_sp 100、size 3、1wave・ボス単体構成は本番マスタ側（確認済み: enemy_master.csv id=5003100 / battle_relation_master 5003101 / battle_master 50031010101）。麻痺耐性-100%（resistant_paralyze_base/max=-100）と「麻痺状態の時、被ダメージ30%UP」（アビリティ 60045200 / effect 60045201 type=21 value=30 script=18 v1=91）もデータ側。⚠ 草案の HP 40,000,000 に対し本番マスタは 100,000,000。要確認（マスタ設定・Choreo外）

boss:publish()
