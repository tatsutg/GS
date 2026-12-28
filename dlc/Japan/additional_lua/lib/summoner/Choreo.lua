------
-- summoner.Choreo
--
-- ボス/ユニット実装を「Component + Action」の宣言で記述するフレームワーク層。
-- summoner.Bootstrap の上に乗り、生のイベントハンドラ方式を
-- addEventListener / Component 合成へ作り替える。
--
-- 旧称: summoner.Workless（~/Dev/codes/summoner/Workless）
-- 設計: _WORK/lua/docs/08-choreo-design.md / 拡張ガイド: _WORK/lua/docs/13-extending-choreo.md
--
-- @example
--     local boss = summoner.Choreo.createEnemyClass{ label="ボス名", version=2.6, id=599990000 }
--     -- boss:add(Component{...}) で組み立てる
--     boss:publish()
------
local _NAME = 'summoner.Choreo'
local _M = {}
local _G = _G

local Bootstrap = require('summoner.Bootstrap')

_M.Color = require('summoner.Color')
_M.Buff = require('summoner.Choreo.Buff')
_M.BuffType = _M.Buff.Types
_M.Message = require('summoner.Choreo.Message')
_M.Events = require('summoner.Choreo.Events')
_M.UnitEventDispatcher = require('summoner.Choreo.UnitEventDispatcher')

-- Action 層
_M.Action = require('summoner.Choreo.Action')
_M.Targeting = require('summoner.Choreo.Targeting')
_M.Party = require('summoner.Choreo.Party')          -- パーティの属性数/種族数カウント（共有ヘルパ）
_M.Actions = require('summoner.Choreo.Actions')

-- 各 Action 動詞を Choreo 直下にも展開（boss側で summoner.Choreo.SpawnOrbit 等で参照可能）
for name, action in pairs(_M.Actions) do
    _M[name] = action
end

-- Component 層
_M.Start = require('summoner.Choreo.Components.Start')        -- 戦闘開始時 Action 実行
_M.Sync = require('summoner.Choreo.Components.Sync')          -- 内部用（同期プリミティブ）
_M.Attack = require('summoner.Choreo.Components.Attack')      -- 通常攻撃の抽選
_M.Smash = require('summoner.Choreo.Components.Smash')        -- 奥義の抽選（カットイン対応）
_M.UseSkill = _M.Smash.UseSkill                              -- 任意奥義の強制発動 Action
_M.Cutin = { Arts = 0, TrueArts = 1, SuperArts = 4 }        -- カットイン種別(BurstType): Arts(奥義)/TrueArts(真奥義)/SuperArts(超覚醒奥義=kBurstType_3)
_M.Phases = require('summoner.Choreo.Components.Phases')      -- HPフェーズ（HPトリガー）
_M.DamageStep = require('summoner.Choreo.Components.DamageStep')  -- 自分の与ダメージ N ごとに発動（レイド）
_M.Defense = require('summoner.Choreo.Components.Defense')    -- 被ダメージ補正(takeDamageValue)
_M.DamageRate = require('summoner.Choreo.Components.DamageRate')  -- 行動ごとの与ダメ/ブレイクの取り分(オービットへの委譲)
_M.AnnounceOrbit = require('summoner.Choreo.Components.AnnounceOrbit')  -- 【MEGA_D-9763】奥義ごとの Lua の弾の取り分をボスの技の予告に知らせる（表示専用）
_M.Break = require('summoner.Choreo.Components.Break')        -- ブレイク回数による段階補正テーブル
_M.HateTarget = require('summoner.Choreo.Components.HateTarget')  -- 累計ダメ最大ターゲティング(ヘイト)
_M.SubGauge = require('summoner.Choreo.Components.SubGauge')  -- サブゲージ/エクストラゲージ
_M.ShowSubGauge = _M.SubGauge.Show
_M.HideSubGauge = _M.SubGauge.Hide
_M.ResetSubGauge = _M.SubGauge.Reset
_M.Regen = require('summoner.Choreo.Components.Regen')        -- 毎秒HP回復
_M.SetRegen = _M.Regen.Set
_M.SPGain = require('summoner.Choreo.Components.SPGain')      -- SP上昇率(addSP)の宣言
_M.SetSPGain = _M.SPGain.Set
_M.TimeLimit = require('summoner.Choreo.Components.TimeLimit') -- 制限時間→全滅
_M.ResetTimeLimit = _M.TimeLimit.Reset
_M.NoHitStop = require('summoner.Choreo.Components.NoHitStop')  -- ヒットストップ/時止め無効
-- Scale は Action 化（Choreo.Actions.Scale）。Component 公開は廃止 ―― Start/Phases 等の actions で使う。
_M.AttackSPGain = require('summoner.Choreo.Components.AttackSPGain')  -- 通常攻撃ごとSP加算
_M.SetAttackSPGain = _M.AttackSPGain.Set                       -- 通常攻撃ごとSP加算量の実行時変更
_M.Reraise = require('summoner.Choreo.Components.Reraise')    -- 復活/HP0トリガー(dead で死亡を取り消す)
_M.Dead = require('summoner.Choreo.Components.Dead')          -- 死亡時アクション(clearWave=ボス撃破でクリア)
_M.OnPartyWipe = require('summoner.Choreo.Components.OnPartyWipe')  -- プレイヤー全滅時アクション(update で判定)
_M.OnPartySmash = require('summoner.Choreo.Components.OnPartySmash')  -- 味方の奥義で残り回数を減らし、0 でアクション
_M.NoRevive = require('summoner.Choreo.Components.NoRevive')  -- 味方の蘇生を無効にする(自動蘇生を外し続け、蘇生したら倒し直す)
_M.Mode = require('summoner.Choreo.Components.Mode')          -- 名前付きサブステート(状態マシン)
_M.SetMode = _M.Mode.Set
_M.OnStatus = require('summoner.Choreo.Components.OnStatus')  -- 状態異常になったら発火(エッジ)
_M.PlayerStatus = require('summoner.Choreo.Components.PlayerStatus')  -- 相手側各ユニットの状態異常を監視(エッジ)
_M.OnProtagonist = require('summoner.Choreo.Components.OnProtagonist')  -- 【MEGA_D-9982】相手側の主人公化中のユニットの有無を監視(エッジ)
_M.OnTakeCritical = require('summoner.Choreo.Components.OnTakeCritical')  -- 被クリティカルで発火(takeDamageValue)
_M.OnHit = require('summoner.Choreo.Components.OnHit')  -- 行動が相手に当たった時に発火(attackDamageValue。回避・無敵では発火しない)
_M.Timeline = require('summoner.Choreo.Components.Timeline')  -- spine イベント連動
_M.AnimVariant = require('summoner.Choreo.Components.AnimVariant')  -- アニメ名バリアント(形態/天候別サフィックス)＋setup切替
_M.SetAnimVariant = _M.AnimVariant.Set
_M.SetSetupAnim = _M.AnimVariant.SetSetup                     -- セットアップアニメ(静止ポーズ)を直接指定
_M.StageEffect = require('summoner.Choreo.Components.StageEffect')  -- 常設カメラオービット(全画面演出)の1枠管理
_M.ShowStageEffect = _M.StageEffect.Show
_M.HideStageEffect = _M.StageEffect.Hide
_M.SetStageLevel = _M.StageEffect.SetLevel
_M.LockPosition = require('summoner.Choreo.Components.LockPosition')  -- 立ち位置を開幕位置に固定
_M.Advance = require('summoner.Choreo.Components.Advance')    -- 少しずつ前へ進む敵（止まる状態異常・N 秒ごとにその場で攻撃・被弾で下がる）
_M.SetAdvanceSpeed = _M.Advance.SetSpeed                      -- 進む速さを変える
_M.PushBack = _M.Advance.PushBack                             -- 前進の位置を下げる（負なら前へ）
_M.Counter = require('summoner.Choreo.Components.Counter')    -- 共有カウンタを wave1 の開始で 0 に戻す（足すのは AddCounter・読むのは { counter = key }）
_M.Grow = require('summoner.Choreo.Components.Grow')          -- 時間・被弾で大きくなり状態異常で縮む（サイズ比例のバフ・最大で攻撃を差し替え。レキュオン）
_M.Wave = require('summoner.Choreo.Components.Wave')          -- Wave 進行
_M.Minions = require('summoner.Choreo.Components.Minions')    -- 雑魚の生存/撃破監視（バフ着脱・撃破カウント）
_M.MinionIcons = require('summoner.Choreo.Components.MinionIcons')  -- 【MEGA_D-9989】場の雑魚の数を種類ごとにボスのアイコンで見せる（見た目だけ）
_M.DauntBlock = require('summoner.Choreo.Components.DauntBlock')    -- 【MEGA_D-9989】プレイヤーのアビリティ「威圧」をこのボスのウェーブで効かせない（20 層 威圧返し）
_M.Tests = require('summoner.Choreo.Components.Tests')        -- テスト/デバッグ出力
_M.ExtraTimer = require('summoner.Choreo.Components.ExtraTimer')  -- engine タイマー（マネージャ + Action）
_M.SkillFinishWatch = require('summoner.Choreo.Components.SkillFinishWatch')  -- スキル撃ち終わり(getUnitState)監視→onFinish
_M.Stance = require('summoner.Choreo.Components.Stance')      -- 奥義の後の構え（その間は行動しない。状態異常・ブレイクで中止／成功で onSuccess）
_M.StopStance = _M.Stance.Stop                                -- 構えを黙って止める（HP トリガーを優先）
_M.UntintedSlots = require('summoner.Choreo.Components.UntintedSlots')  -- 状態異常の色を付けないスロット（足場など）を色が付く間だけコピーで描く
_M.KindWhiteGiant = require('summoner.Choreo.Components.KindWhiteGiant')  -- 白亜の巨神種プリセット（立ち位置＋足場を状態異常の色から外す）
_M.StatusModeSwap = require('summoner.Choreo.Components.StatusModeSwap')  -- 奥義ゲージ満タンの時点で状態異常なら回復し、その奥義の後にモードを入れ替える
_M.StatusErosion = require('summoner.Choreo.Components.StatusErosion')  -- 状態異常が長引くほど能力を削る（壊毒・幻炎）
_M.StartStatusErosion = _M.StatusErosion.Start                           -- 積み始める
_M.StopStatusErosion = _M.StatusErosion.Stop                             -- 止める（積んだ分は残る）
_M.SpineSPGain = require('summoner.Choreo.Components.SpineSPGain')  -- 大型ボス定型: spine addSP イベント同期のゲージ加算
_M.SetSpineSPGain = _M.SpineSPGain.Set                             -- spine addSP 加算量の実行時変更
_M.SurviveClear = require('summoner.Choreo.Components.SurviveClear') -- 耐久クリア: 制限時間まで生存→クエストクリア
_M.SuperRegen = require('summoner.Choreo.Components.SuperRegen')   -- 超回復: HPを常に基準値へ戻す（死なない）
_M.ReviveFull = require('summoner.Choreo.Components.ReviveFull')   -- 不死＋全快: HP0で死なず最大HPへ戻す（バーは削れる）
_M.NoAction = require('summoner.Choreo.Components.NoAction')       -- 自分からは行動しない（サンドバッグ）
_M.OrdeusSkull = require('summoner.Choreo.Components.OrdeusSkull')  -- オルデウス種: 壊魂振動（ホーミング弾）
_M.OrdeusDeathScene = require('summoner.Choreo.Components.OrdeusDeathScene')  -- オルデウス種: 滅魂宿世（全停止→掴み→Hit効果）
_M.KindOrdeus = require('summoner.Choreo.Components.KindOrdeus')    -- オルデウス種プリセット（種の共有ギミック束ね）
_M.DragonFire = require('summoner.Choreo.Components.DragonFire')            -- 竜種: 火球
_M.DragonFirePillar = require('summoner.Choreo.Components.DragonFirePillar')  -- 竜種: 火柱
_M.KindDragon = require('summoner.Choreo.Components.KindDragon')            -- 竜種プリセット（火球・火柱）
_M.MavrosGravity = require('summoner.Choreo.Components.MavrosGravity')      -- マヴロスギア種: 時空追放（重力吸引）
_M.KindMavros = require('summoner.Choreo.Components.KindMavros')            -- マヴロスギア種プリセット（時空追放）
_M.MeteorInferno = require('summoner.Choreo.Components.MeteorInferno')      -- メテオヘイズ種: 炎の場（インフェルノヴィジョン）
_M.KindMeteorHaze = require('summoner.Choreo.Components.KindMeteorHaze')    -- メテオヘイズ種プリセット（炎の場）
_M.KindBelgirus = require('summoner.Choreo.Components.KindBelgirus')        -- ベルギラス種プリセット（必須スキン＋addSP同期）
_M.XtfFunnel = require('summoner.Choreo.Components.XtfFunnel')              -- CODE XTF 系: ファンネル（召喚・周回・一斉攻撃）
_M.XtfBall = require('summoner.Choreo.Components.XtfBall')                  -- CODE XTF 系: ホーミング弾
_M.XtfMissile = require('summoner.Choreo.Components.XtfMissile')            -- CODE XTF 系: ミサイル
_M.XtfLaser = require('summoner.Choreo.Components.XtfLaser')                -- CODE XTF 系: 照準レーザー（着弾＋砲身照準）
_M.XtfForm = require('summoner.Choreo.Components.XtfForm')                  -- CODE XTF 系: 形態（盾／攻撃モード・属性色のアニメ）
_M.KindSeeker = require('summoner.Choreo.Components.KindSeeker')            -- CODE XTF:SEEKER 種プリセット（必須スキン＋弾4系統）
_M.XtfLastAttack = require('summoner.Choreo.Components.XtfLastAttack')      -- CODE XTF:ERASER: 最後の攻撃（HP0で奥義7を撃ってから倒れる）
_M.KindEraser = require('summoner.Choreo.Components.KindEraser')            -- CODE XTF:ERASER 種プリセット（KindSeeker＋ERASER の値と最後の攻撃）
_M.XtfFunnelSummon = _M.XtfFunnel.Summon                                    -- ファンネル召喚 Action
_M.XtfFunnelAttack = _M.XtfFunnel.Attack                                    -- ファンネル一斉攻撃 Action
_M.XtfFunnelRetreat = _M.XtfFunnel.Retreat                                  -- ファンネル全機撤退 Action
_M.SetXtfColor = _M.XtfForm.SetColor                                      -- 属性色の切替 Action
_M.XtfTransform = _M.XtfForm.Transform                                    -- 形態を変え、変形を終えてから actions（変形→奥義）
_M.VirakazCharge = require('summoner.Choreo.Components.VirakazCharge')      -- ヴィラカーズ種: 力溜め（状態異常/ブレイクで解除）
_M.StartVirakazCharge = _M.VirakazCharge.Start                              -- 力溜めに入る
_M.KindVirakaz = require('summoner.Choreo.Components.KindVirakaz')          -- ヴィラカーズ種プリセット（addSP同期・自爆・退場アニメ。全opt-in）
_M.Orbs = require('summoner.Choreo.Components.Orbs')                        -- 玉精種: 3つの玉（点灯数で効果を切替・skill2 で退場/復帰）
_M.LightOrbs = _M.Orbs.Light                                                -- 玉を点灯
_M.UnlightOrbs = _M.Orbs.Unlight                                            -- 玉を消灯
_M.Grab = require('summoner.Choreo.Components.Grab')                        -- 掴み投げ（相手をボーンに合わせて持ち上げ、着弾のオービットで投げる）
_M.Items = require('summoner.Choreo.Components.Items')                      -- 装備（開幕にセット・使うモーションの差し替え）
_M.UseItem = _M.Items.Use                                                   -- 装備を使う
_M.Absorb = require('summoner.Choreo.Components.Absorb')                    -- 吸収の技（1ヒットを固定値にして、その分回復）
_M.Interval = require('summoner.Choreo.Components.Interval')                -- 画面に出ないタイマー（N 秒ごとに Action）
_M.Lob = require('summoner.Choreo.Components.Lob')                          -- 投げ物（ボーンから放物線で弾を投げる。巨人の背中のゴブリン）
_M.ThrowLob = _M.Lob.Throw                                                  -- 投げるモーションを流す（ホストが決めて配る）
_M.OnAction = require('summoner.Choreo.Components.OnAction')                -- 行動のたびに（N 行動ごと）Action を実行（ホストだけ）
_M.PhantasmLock = require('summoner.Choreo.Components.PhantasmLock')        -- 天魔帥ゼ＝レムナ: ファンタズム・ロック（味方を1体ずつロック・全員ロックで全滅）
_M.LockTarget = _M.PhantasmLock.Lock                                        -- ロックする（ホストが相手を決めて配る）
_M.ReleaseLocks = _M.PhantasmLock.Release                                   -- 全員のロックを解く
_M.Down = require('summoner.Choreo.Components.Down')                        -- ダウン（状態異常でダウン時間を足し、伏せたアニメで過ごす）
_M.AddDownTime = _M.Down.Add                                                -- ダウン時間を足す（ホストが足して配る）
_M.TriggerWindow = require('summoner.Choreo.Components.TriggerWindow')      -- HPトリガーの奥義の窓（撃ち終わるまで被ダメージ・被ブレイク値 0）
_M.OpenTriggerWindow = _M.TriggerWindow.Open                                -- 窓を開く（ブレイク中ならブレイク値を戻す）
_M.TimeClock = require('summoner.Choreo.Components.TimeClock')              -- フォンギオン: 背後の時計（開幕に出し、tickEnd で針を進める・戻す）
_M.PlayClock = _M.TimeClock.Play                                            -- 時計のアニメを流す（clockActionEnd で base に戻る）
_M.SetClockDirection = _M.TimeClock.SetDirection                            -- 針の向き（1 進む・-1 戻る）
_M.TimeStop = require('summoner.Choreo.Components.TimeStop')                -- フォンギオン: 時間停止（オービット・相手を止める・ひるみで取り消す）
_M.ElementGuard = require('summoner.Choreo.Components.ElementGuard')        -- 有利な属性と無属性の技だけを通す（崩天神マールゼクス）
_M.Vanish = require('summoner.Choreo.Components.Vanish')                    -- HP 0 で死亡の流れを止めてその場で退場（グラーシーザ）
_M.Hold = require('summoner.Choreo.Components.Hold')                        -- 掴み（グロイツの刺す奥義・巨大シーリアの掴み。HoldStart で掴み、HoldEnd で放す）
_M.HoldStart = _M.Hold.Start                                                -- 掴む相手を決めて掴む（ホストが決めて配る）
_M.HoldEnd = _M.Hold.End                                                    -- 放す
_M.OnInterrupt = require('summoner.Choreo.Components.OnInterrupt')          -- 行動が途中で止まったとき（怯み・行動不能・ブレイク・倒れた）に Action
_M.RaceAttack = require('summoner.Choreo.Components.RaceAttack')            -- 一定時間ごとに、いちばんダメージを与えた種族の通常攻撃（巨大シーリア）
_M.Lives = require('summoner.Choreo.Components.Lives')                      -- HP を何本かに分け、0 になったら次の本へ進む（魔導生壁イードの防衛 Lv）
_M.LockOnMissile = require('summoner.Choreo.Components.LockOnMissile')      -- 照準のレーザー → 照準 → ホーミングのミサイル（魔導生壁イード）
_M.ClearLockOns = _M.LockOnMissile.Clear                                    -- 照準とミサイルをすべて閉じる
_M.ChaseFunnel = require('summoner.Choreo.Components.ChaseFunnel')          -- 被ダメージで、攻撃してきた相手を追うファンネル（魔導生壁イード）
-- ExtraTimer の Action を直下にも展開
_M.CreateExtraTimer = _M.ExtraTimer.Create
_M.RemoveExtraTimer = _M.ExtraTimer.Remove
_M.SetExtraTimerSpeed = _M.ExtraTimer.SetSpeed
-- Quest Lua 用
_M.QuestEventDispatcher = require('summoner.Choreo.QuestEventDispatcher')   -- Quest Lua の土台（アプリが呼ぶ関数を定義してリスナへ配る）
_M.DamageRace = require('summoner.Choreo.Components.DamageRace')            -- ダメージレースの開始（Quest Lua 専用）

-- Bootstrap の createUnitClass 等をそのまま引き継ぐ
setmetatable(_M, {__index=Bootstrap})

------
-- Unit クラスを生成し、Choreo の UnitEventDispatcher へ昇格させる
-- initialize がクラスのリスナ表を作り直すので、After の待ちを進める処理（個体ごとの待ちだけを進める）を
-- ここで update の先頭に1回だけ登録する
------
function _M.createUnitClass(...)
    local dispatcher = Bootstrap.createUnitClass(...)
    _M.UnitEventDispatcher.initialize(dispatcher)
    dispatcher:addEventListener(_M.Events.OnUpdate, _M.Actions.After.runQueue)
    return dispatcher
end

------
-- Enemy クラスを生成し、Choreo の UnitEventDispatcher へ昇格させる
-- After の待ちを進める処理の登録は createUnitClass と同じ
------
function _M.createEnemyClass(...)
    local dispatcher = Bootstrap.createEnemyClass(...)
    _M.UnitEventDispatcher.initialize(dispatcher)
    dispatcher:addEventListener(_M.Events.OnUpdate, _M.Actions.After.runQueue)
    return dispatcher
end

------
-- Quest Lua 用の dispatcher を生成する（quest:add(...) で組み立て、quest:publish() で公開する）
------
function _M.createQuestClass(param)
    return _M.QuestEventDispatcher.create(param)
end

_G.package.loaded[_NAME] = _M
return _M
