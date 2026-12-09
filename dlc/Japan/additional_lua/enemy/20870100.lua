-- 自動生成: 【草案】レキュオンチャレンジ（2026-11-30）レキュオン → codegen。出典コメントを消さない。穴(TODO)は補足YAMLで埋める。
local C = require('summoner.Choreo')
local boss = C.createEnemyClass{ label = "レキュオンチャレンジ2_レキュオン(100周目)", version = 1.9, id = 20870100 }

-- 出典: 共通／ダメージ上限: 撃破回数（rekyuKill）とハイランダー撃破の印（highlanderDown）を wave1 の開始で 0 に戻す
boss:add(C.Counter{})

-- 出典: ヒットストップ・時止め無効（Lua）
boss:add(C.NoHitStop{})

-- 出典: attack_delay=5（Lua）・氷結回避率／物理回避率（Lua）・戦闘開始時 INFO
boss:add(C.Start{ function(self, e) self.TEXT = summoner.Text:fetchByEnemyID(20870001) end, C.SetAttackDelay{ 5 }, C.AttachBuff{ id = 2087911, type = 108, value = { level = true, formula = "int[ATAN[a×0.05]×2／PI()×140]" }, time = 9999999, icon = 0 }, C.AttachBuff{ id = 2087912, type = 31, value = { level = true, formula = "int[ATAN[a×0.05]×2／PI()×100]" }, time = 9999999, icon = 16, script = { id = 2 } }, C.Say{ key = "START_MESSAGE1", text = "反射・HP吸収・奥義ゲージ低下耐性" }, C.Say{ key = "START_MESSAGE2", text = "レキュオン：時間経過または攻撃で巨大化：氷結で収縮", color = C.Color.red }, C.Say{ key = "START_MESSAGE3", text = "1HITのダメージ上限：9,999" }, C.Say{ key = "START_MESSAGE4", text = "スーパーCRI時、ダメージ上限３倍" }, C.Say{ key = "START_MESSAGE5", text = "レキュオン撃破でダメージ上限アップ（MAX20回）" }, C.Say{ key = "START_MESSAGE6", text = "全体クリティカル・庇う無効化・物理回避率アップ" } })

-- 出典: 巨大化ギミック: 開始 1 倍・最大 8 倍・時間で [7/120]倍/秒・被弾 1HIT +0.008（氷結中は増えない）・攻撃のたびに与ダメージ／攻撃力 [500×サイズ／5]% を掛け直し・最大なら攻撃の代わりに奥義3。氷結収縮ギミック: 氷結でサイズ×0.7（最小 1）・[150×サイズ／8]＋ランダム[0〜その2倍] 後退
boss:add(C.Grow{ max = 8, perSecond = 0.0583333, perHit = 0.008, shrink = { status = 96, rate = 0.7, min = 1, pushBack = { perSize = 18.75, randomRate = 2 } }, onAttack = { C.AttachBuff{ id = 2087913, type = 17, value = { size = true, per = 100 }, time = 9999999, icon = 26 }, C.AttachBuff{ id = 2087914, type = 13, value = { size = true, per = 100 }, time = 9999999, icon = 3 } }, atMax = { C.UseSkill{ index = 3, now = true, onUse = { C.Say{ key = "MAX_MESSAGE1", text = "フレイムブラスト：%sの固定ダメージ", args = { { level = true, per = 1500, comma = true } }, color = C.Color.red } } } }, zOrder = 9000 })

-- 出典: 前進後退ギミック: 前進 5.0＋ランダム[0〜20]（1 秒毎）・前進上限 300・後退下限 −300・5 秒毎に最も近いユニットが [150×サイズ] 以内なら攻撃（外れなら 1 秒後）・攻撃時（backStart〜backEnd）に [200×2＋ランダム 0〜200] 後退・氷結中は進行停止
boss:add(C.Advance{ speed = 5, maxX = 300, minX = -300, attackEvery = 5, attackRange = { size = true, per = 150 }, attackRetry = 1, speedRandom = { min = 0, max = 20, every = 1 }, retreat = { startEvent = "backStart", endEvent = "backEnd", speed = 400, random = 200 } })

-- 出典: 攻撃は 30% がスキル1、70% がスキル2
boss:add(C.Attack{ weights = { [1] = 30, [2] = 70 }, anim = { [1] = "attack1", [2] = "skill1", [3] = "skill2" } })

-- 出典: 奥義3 フレイムブラスト（サイズ最大のとき Grow の atMax で出す）
boss:add(C.Smash{ sets = { { 3 } }, anim = { [1] = "attack1", [2] = "skill1", [3] = "skill2" } })

-- 出典: スキル2 は 30 秒間、敵を燃焼状態にする（a×15/秒。プレイヤーの DoT は value×0.1 なので value＝a×150）。当たった相手ごとに 1 回・付与率 100%（燃焼回避率・燃焼耐性が効く）
boss:add(C.OnHit{ once = "target", attack = { [2] = { C.AttachBuff{ target = C.Targeting{ pick = "hit" }, id = 2087915, type = 97, value = { level = true, formula = "a×150" }, time = 30, icon = 87, weight = 100 } } }, smash = { [3] = { C.FixedDamage{ amount = { level = true, per = 1500 }, target = C.Targeting{ pick = "hit" }, barrier = true } } } })

-- 出典: 共通／ダメージ上限: 1HIT α＝9,999×(1+0.2×撃破回数)・スパクリ β＝30,000×(1+0.2×撃破回数)（切り捨て・20 回まで）。ハイランダーと共有
boss:add(C.Defense{
  { cap = { counter = "rekyuKill", base = 9999, per = 1999.8, maxCount = 20, floor = true }, superCritical = false },
  { cap = { counter = "rekyuKill", base = 30000, per = 6000, maxCount = 20, floor = true }, superCritical = true },
})

-- 出典: ダメージ上限突破ギミック: HP0 で setHP100（撃破扱いにしない）・状態異常回復・サイズはそのまま・後退 5.0・上限アップ・INFO。ハイランダーが倒れたら倒れる（クリア）
boss:add(C.Reraise{ times = 999999, allowDeath = { counter = "highlanderDown" }, actions = { C.SetHP{ rate = 1 }, C.CureStatus{}, C.PushBack{ 5 }, C.AddCounter{ key = "rekyuKill" }, C.Say{ key = "SETHP_MESSAGE1", text = "レキュオン%d回撃破！1HITのダメージ上限：%s", args = { { counter = "rekyuKill" }, { counter = "rekyuKill", base = 9999, per = 1999.8, maxCount = 20, floor = true, comma = true } } }, C.Say{ key = "SETHP_MESSAGE2", text = "スーパーCRIダメージ上限：%s", args = { { counter = "rekyuKill", base = 30000, per = 6000, maxCount = 20, floor = true, comma = true } } } } })

-- [データ] 反射／奥義ゲージ低下／HP吸収耐性 100%、毒・暗闇・病気・燃焼・氷結耐性 0%、その他 1000%、庇う無効、break_capacity 10,000,000、damage_drop_sp 5 は本番マスタ側（マスタ設定・Choreo外）

boss:publish()
