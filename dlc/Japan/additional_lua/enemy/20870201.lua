-- 自動生成: 【草案】レキュオンチャレンジ（2026-11-30）ハイランダー → codegen。出典コメントを消さない。穴(TODO)は補足YAMLで埋める。
local C = require('summoner.Choreo')
local boss = C.createEnemyClass{ label = "レキュオンチャレンジ2_ハイランダー", version = 1.9, id = 20870201 }

-- 出典: 共通／ダメージ上限: 共有カウンタを wave1 の開始で 0 に戻す（レキュオンにも置く。どちらが先でも同じ）
boss:add(C.Counter{})

-- 出典: 奥義ゲージ自然上昇オフ（addSP は AttackSPGain で加算）
boss:add(C.SPGain{ value = 0 })

-- 出典: addSP=20（Lua）
boss:add(C.AttackSPGain{ value = 20 })

-- 出典: attack_delay=5（Lua）／HP トリガー中のブレイク不可の口
boss:add(C.Start{ C.SetAttackDelay{ 5 }, function(self, e) self._hpTrigActive = false; self._hpTrigPending = false; if not self._hlBreakLock then self._hlBreakLock = true; self:addEventListener('takeBreakeDamageValue', function(d, ev) if d._hpTrigActive then ev.value = 0 end end) end end })

-- 出典: HP 35000a²+350000・break_capacity [a×10000+30000]（Lua）・与ダメージ [√a×80]% アップ（Lua）・物理回避率 int[ATAN[a×0.05]×2／PI()×50]%（Lua）。a＝レキュオンのレベル
boss:add(C.Wave{ [1] = { C.SetMaxHP{ value = { level = { baseID = 40149 }, poly = { 350000, 0, 35000 } } }, C.SetBreakCapacity{ value = { level = { baseID = 40149 }, base = 30000, per = 10000 } }, C.AttachBuff{ id = 2087921, type = 17, value = { level = { baseID = 40149 }, sqrt = true, per = 80, floor = true }, time = 9999999, icon = 26 }, C.AttachBuff{ id = 2087922, type = 31, value = { level = { baseID = 40149 }, formula = "int[ATAN[a×0.05]×2／PI()×50]" }, time = 9999999, icon = 16, script = { id = 2 } } } })

-- 出典: スキル1 と 2 を 50% ずつ
boss:add(C.Attack{ weights = { [1] = 50, [2] = 50 }, anim = { [1] = "attack1", [2] = "skill1", [3] = "skill2", [4] = "skill3", [5] = "skill5", [6] = "skill5" } })

-- 出典: 奥義3 -> 奥義4 -> 奥義5 -> 繰り返し。奥義5 を使用した場合、60 秒間、味方全体の被ダメージを合計 [a×50000] 無効化（バリアのエフェクト effect 1 付き）
boss:add(C.Smash{ sets = { { 3 }, { 4 }, { 5 } }, onUse = { [5] = { C.AttachBuff{ target = C.Targeting{ side = "enemy", pick = "all" }, id = 2087923, type = 98, value = { level = { baseID = 40149 }, per = 50000 }, time = 60, icon = 24, effect = 1 } } }, anim = { [1] = "attack1", [2] = "skill1", [3] = "skill2", [4] = "skill3", [5] = "skill5", [6] = "skill5" } })

-- 出典: スキル1・奥義6 を使用した場合、100% の確率で永続で継続ダメージ [a×5]（プレイヤーの DoT は value×0.1 なので value＝a×50）。スキル1 と奥義6 は重複（id を分ける）。継続ダメージは DOT_NORMAL 150（状態異常の判定に引っかからない）
boss:add(C.OnHit{ once = "target", attack = { [1] = { C.AttachBuff{ target = C.Targeting{ pick = "hit" }, id = 2087924, type = 150, value = { level = { baseID = 40149 }, per = 50 }, time = 9999999, icon = 180, group = -1 } } }, smash = { [6] = { C.AttachBuff{ target = C.Targeting{ pick = "hit" }, id = 2087925, type = 150, value = { level = { baseID = 40149 }, per = 50 }, time = 9999999, icon = 180, group = -1 } } } })

-- 出典: HP50%：奥義6 発動＆超奥義カットイン＆addSP=35。発動から打ち終わるまでブレイク不可・スキップ不可（stop＋deferWhileSkill）
boss:add(C.Phases{
  { at = 50, stop = true, deferWhileSkill = true, actions = { function(self, e) self._hpTrigActive = true; self._hpTrigPending = true end, C.SetAttackSPGain{ 35 }, C.UseSkill{ index = 6, cutin = C.Cutin.SuperArts }, C.Say{ key = "HP50_MESSAGE1", text = "奥義ゲージ上昇量アップ" } } },
})

-- 出典: HP50% の奥義6 の撃ち終わりでブレイク不可を解除
boss:add(C.SkillFinishWatch{ arm = "_hpTrigPending", active = "_hpTrigActive", onFinish = function(self, e) self._hpTrigActive = false end })

-- 出典: 共通／ダメージ上限（レキュオンと共有）
boss:add(C.Defense{
  { cap = { counter = "rekyuKill", base = 9999, per = 1999.8, maxCount = 20, floor = true }, superCritical = false },
  { cap = { counter = "rekyuKill", base = 30000, per = 6000, maxCount = 20, floor = true }, superCritical = true },
})

-- 出典: ハイランダーが倒されるとレキュオンがいてもクリア扱い（印を立ててから残りの敵の HP を 0 に。レキュオンの Reraise が allowDeath で死亡を許す）
boss:add(C.Dead{ clearWave = true, actions = { C.AddCounter{ key = "highlanderDown" } } })

-- [データ] 反射／奥義ゲージ低下／HP吸収耐性 100%、毒・暗闇・病気・燃焼耐性 0%、その他 1000%、庇う無効・全体クリティカル無効、damage_drop_sp 5、スキル2 の気絶・奥義3 の被ダメージアップ・奥義4 の奥義ゲージダウンは本番マスタ側（マスタ設定・Choreo外）

boss:publish()
