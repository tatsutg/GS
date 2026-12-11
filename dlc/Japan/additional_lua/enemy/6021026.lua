-- 自動生成: 仕様書 spec/サマナーエコーズ21層ギミック.md・spec/series/怪鳥シリーズ.md（佐々木 2026-12-03） → codegen。出典コメントを消さない。穴(TODO)は補足YAMLで埋める。
local C = require('summoner.Choreo')
local boss = C.createEnemyClass{ label = "サマナーエコーズ21層_霹翠トニトゥルス", version = 2.8, id = 6021026 }

-- 出典: WAVE 2 から先のボスの既定: ヒットストップ無効
boss:add(C.NoHitStop{})

-- 出典: 奥義ゲージの上昇量: 飛行 30（1 回目のトリガーの後 40）・地上 50（怪鳥の共通。Mode の onEnter で変える）
boss:add(C.SpineSPGain{ value = 30 })

-- 出典: テンプレート: 最初の update で位置／回避率の初期値 30%（21 層。2026-12-08 に 20 → 35 → 30）／開幕の INFO／ブレイクのたびにブレイク補正を半分（怪鳥の共通）
boss:add(C.Start{ C.SetAttackDelay{ 5 }, C.Say{ color = C.Color.yellow, key = "START_MESSAGE1", text = "反射・HP吸収・奥義ゲージ低下耐性" }, C.After{ seconds = 0, actions = { C.SetMainPosition{ -46, 263 }, C.SetDefaultPosition{ x = -260, y = 20, positionY = 0 } } }, C.AttachBuff{ target = C.Targeting{ pick = "self" }, id = 602102603, type = 31, value = 30, time = 999999, icon = 0, group = -1 }, C.Say{ color = C.Color.yellow, key = "START_MESSAGE2", text = "時間経過で与ダメージアップ" }, function(self, e) self:addEventListener('takeBreakeDamageValue', function(d, ev) local k = d._kaichoBreakN or 0; if k > 0 then ev.value = ev.value * (0.5 ^ k) end end) end })

-- 出典: テンプレート: 空 = 無印・地上 = 2 付き（待機・被弾・撃破・セットアップ）
boss:add(C.AnimVariant{ initial = "sky", variants = { sky = "", ground = "2" }, apply = { idle = "idle", damage = "damage", out = "out" }, setup = "idle", setupAtStart = true })

-- 出典: 怪鳥の共通: 開幕は飛行・ブレイクで地上・次の奥義で離陸。trigLift = HP トリガーを地上で迎えたときの離陸待ち
boss:add(C.Mode{ initial = "sky", states = { sky = { onEnter = { C.SetAnimVariant{ "sky" }, function(self, e) self._spineSPGainValue = self._kaichoSkySP or 30 end } }, ground = { onEnter = { C.SetAnimVariant{ "ground" }, C.SetMainPosition{ 0, 225 }, C.SetSpineSPGain{ 50 } } }, liftoff = { onEnter = { C.SetAnimVariant{ "sky" }, C.SetMainPosition{ -46, 313 }, function(self, e) self._spineSPGainValue = self._kaichoSkySP or 30 end } }, trigLift = {  } } })

-- 出典: 7 層と同じ重み（飛行: 4=20%・5=80%／地上: 1=20%・2=35%・3=45%）
boss:add(C.Attack{ byMode = { sky = { weights = { [4] = 20, [5] = 80 } }, liftoff = { weights = { [4] = 20, [5] = 80 } }, ground = { weights = { [1] = 20, [2] = 35, [3] = 45 } }, trigLift = { weights = { [1] = 20, [2] = 35, [3] = 45 } } }, anim = { [1] = "attack1", [2] = "attack2", [3] = "attack3", [4] = "attack4", [5] = "attack5", [6] = "skill1", [7] = "skill2", [8] = "skill3", [9] = "take_off", [10] = "skill3" }, animeff = { [9] = "enpty" }, noVariant = { [1] = true, [2] = true, [3] = true, [4] = true, [5] = true, [6] = true, [7] = true, [8] = true, [9] = true, [10] = true } })

-- 出典: 7 層と同じ重み（飛行: 6=30%・7=30%・8=40%／地上: 離陸 9 → 6 か 7）。トリガー以外の奥義のたびに回避率 +25%（21 層。2026-12-08 に 25 → 35 → 25。初期値 30% は開幕の別のバフ・回数をアイコンに・上限なし）
boss:add(C.Smash{ byMode = { sky = { weights = { [6] = 30, [7] = 30, [8] = 40 } }, ground = { sets = { { 9 } } }, liftoff = { weights = { [6] = 50, [7] = 50 } }, trigLift = { sets = { { 9 } } } }, onUse = { [6] = { C.SetMode{ "sky" }, C.StackBuff{ target = C.Targeting{ pick = "self" }, id = 602102601, type = 31, value = 25, time = 999999, icon = 16, group = -1 }, C.Say{ color = C.Color.yellow, key = "ARTS6_MESSAGE1", text = "回避率アップ" } }, [7] = { C.SetMode{ "sky" }, C.StackBuff{ target = C.Targeting{ pick = "self" }, id = 602102601, type = 31, value = 25, time = 999999, icon = 16, group = -1 }, C.Say{ color = C.Color.yellow, key = "ARTS7_MESSAGE1", text = "回避率アップ" } }, [8] = { C.SetMode{ "sky" }, C.StackBuff{ target = C.Targeting{ pick = "self" }, id = 602102601, type = 31, value = 25, time = 999999, icon = 16, group = -1 }, C.Say{ color = C.Color.yellow, key = "ARTS8_MESSAGE1", text = "回避率アップ" } }, [9] = { C.IfMode{ mode = "trigLift", otherwise = { C.SetMode{ "liftoff" } } } } }, anim = { [1] = "attack1", [2] = "attack2", [3] = "attack3", [4] = "attack4", [5] = "attack5", [6] = "skill1", [7] = "skill2", [8] = "skill3", [9] = "take_off", [10] = "skill3" }, animeff = { [9] = "enpty" }, noVariant = { [1] = true, [2] = true, [3] = true, [4] = true, [5] = true, [6] = true, [7] = true, [8] = true, [9] = true, [10] = true } })

-- 出典: テンプレート: 離陸の終わりで奥義（トリガーの離陸ならトリガーの奥義 10）／風のオーラ（Spine にイベントがある怪鳥だけ来る）
boss:add(C.Timeline{ takeOffEnd = { C.IfMode{ mode = "trigLift", actions = { C.SetMode{ "sky" }, C.SetMainPosition{ -46, 313 }, C.UseSkill{ index = 10, cutin = C.Cutin.TrueArts } }, otherwise = { C.GainSP{ 100 } } } }, showWindAura = { C.RemoveOrbit{ "wind" }, C.SpawnOrbit{ key = "wind", anim = "wind_roop", orbitType = "aura", follow = true, zOrder = 9998, chain = { after = "wind_roop", anim = "wind_roop", loop = true } } }, hideWindAura = { C.RemoveOrbit{ "wind" } } })

-- 出典: 怪鳥の共通: ブレイクで地上（地上のブレイクは形態そのまま）・ブレイクのたびにブレイク補正を半分（Start の takeBreakeDamageValue）
boss:add(C.Break{ onBreak = { C.SetMode{ "ground" }, C.RemoveOrbit{ "wind" }, function(self, e) self._kaichoBreakN = (self._kaichoBreakN or 0) + 1 end, C.Say{ color = C.Color.yellow, key = "BREAK_MESSAGE1", text = "ブレイク耐性アップ" } } })

-- 出典: 怪鳥の共通: 時間経過で与ダメージアップ（n 回目 +a+b(n−1)。15 秒・a 10・b 5）。WAVE 2 から・ブレイク中と無敵中は止まる・地上は 1/2
boss:add(C.ExtraTimer{ key = "kaichoRage", maxTime = 15, loopLimit = 999, icon = { 26, 0 }, onRound = { C.StackBuff{ target = C.Targeting{ pick = "self" }, id = 602102602, type = 17, value = 10, step = 5, icon = 26, group = -1 } }, speedRules = { { when = { invincible = true }, speed = 0 }, { when = { breaking = true }, speed = 0 }, { when = { mode = { "ground", "trigLift" } }, speed = 0.5 } } })

-- 出典: HP70%・HP30%: スキップ不可・状態異常回復・無敵（撃ち終わりまで）・クリティカル率 HP70%・HP30% とも 40% アップ（重ねる。2026-12-08 に 30 → 40）・奥義のたびの回避率 +25%（2026-12-08 に 25 → 35 → 25）・1 回目は飛行の奥義ゲージ 40・真奥義カットインでテュノスブランテー（地上なら離陸してから）・その後は飛行（仕様書 21 層）。バリアは echoes_gen の既定
boss:add(C.Phases{
  { at = 70, stop = true, deferWhileSkill = true, actions = { C.AddBarrier{ id = 602102690, hpRate = 0.1, icon = 24 }, C.Say{ color = C.Color.yellow, key = "HP70_BARRIER", text = "ダメージ無効化バリア" }, C.CureStatus{}, C.Invincible{ 60 }, function(self, e) self._kaichoSkySP = 40; if self._mode ~= 'ground' and self._mode ~= 'trigLift' then self._spineSPGainValue = 40 end end, C.StackBuff{ target = C.Targeting{ pick = "self" }, id = 602102611, type = 22, value = 40, time = 999999, icon = 11, group = -1 }, C.IfMode{ mode = { "ground", "trigLift" }, actions = { function(self, e) self._kaichoTrigSP = self.unit:getBurstPoint() end, C.SetMode{ "trigLift" }, C.GainSP{ 100 } }, otherwise = { C.SetMode{ "sky" }, C.UseSkill{ index = 10, cutin = C.Cutin.TrueArts, keepGauge = true } } }, C.Say{ color = C.Color.yellow, key = "HP70_MESSAGE1", text = "クリティカル率・奥義ゲージ上昇量アップ" }, C.Say{ color = C.Color.yellow, key = "HP70_MESSAGE2", text = "状態異常回復・奥義中無敵" } }, deferWhileBreak = true },
  { at = 30, stop = true, deferWhileSkill = true, actions = { C.AddBarrier{ id = 602102690, hpRate = 0.15, icon = 24 }, C.Say{ color = C.Color.yellow, key = "HP30_BARRIER", text = "ダメージ無効化バリア" }, C.CureStatus{}, C.Invincible{ 60 }, C.StackBuff{ target = C.Targeting{ pick = "self" }, id = 602102611, type = 22, value = 40, time = 999999, icon = 11, group = -1 }, C.IfMode{ mode = { "ground", "trigLift" }, actions = { function(self, e) self._kaichoTrigSP = self.unit:getBurstPoint() end, C.SetMode{ "trigLift" }, C.GainSP{ 100 } }, otherwise = { C.SetMode{ "sky" }, C.UseSkill{ index = 10, cutin = C.Cutin.TrueArts, keepGauge = true } } }, C.Say{ color = C.Color.yellow, key = "HP30_MESSAGE1", text = "クリティカル率アップ" }, C.Say{ color = C.Color.yellow, key = "HP30_MESSAGE2", text = "状態異常回復・奥義中無敵" } }, deferWhileBreak = true },
})

-- 出典: トリガーのテュノスブランテー（10）を撃ち終わったら無敵を外す・地上で迎えたときは控えた奥義ゲージを戻す（ゲージは引き継ぐ）
boss:add(C.SkillFinishWatch{ onSkill = { 10 }, onFinish = { C.Invincible{ 0 }, function(self, e) if self._kaichoTrigSP ~= nil then self.unit:setBurstPoint(self._kaichoTrigSP); self._kaichoTrigSP = nil end end } })

boss:publish()
