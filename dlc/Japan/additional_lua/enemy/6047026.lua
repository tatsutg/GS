-- 自動生成: 仕様書 spec/サマナーエコーズ47層ギミック.md・spec/series/怪鳥シリーズ.md（佐々木 2026-12-03） → codegen。出典コメントを消さない。穴(TODO)は補足YAMLで埋める。
local C = require('summoner.Choreo')
local boss = C.createEnemyClass{ label = "サマナーエコーズ47層_霹翠トニトゥルス", version = 2.8, id = 6047026 }

-- 出典: WAVE 2 から先のボスの既定: ヒットストップ無効
boss:add(C.NoHitStop{})

-- 出典: 奥義ゲージの上昇量: 飛行 30（1 回目のトリガーの後 40）・地上 50（怪鳥の共通。Mode の onEnter で変える）
boss:add(C.SpineSPGain{ value = 30 })

-- 出典: テンプレート: 最初の update で位置／回避率の初期値 100%（47 層。35→120→100 固定 kozu 2026-12-17）／開幕の INFO／ブレイクのたびにブレイク補正を半分（怪鳥の共通）
boss:add(C.Start{ C.SetAttackDelay{ 5 }, C.After{ seconds = 0, actions = { C.SetMainPosition{ -46, 263 }, C.SetDefaultPosition{ x = -260, y = 20, positionY = 0 } } }, C.AttachBuff{ target = C.Targeting{ pick = "self" }, id = 604702603, type = 31, value = 200, time = 999999, icon = 0, group = -1 }, C.Say{ color = C.Color.yellow, key = "START_MESSAGE1", text = "反射・HP吸収・奥義ゲージ低下耐性・庇う無効" }, C.Say{ color = C.Color.yellow, key = "START_MESSAGE2", text = "時間経過で与ダメージアップ" }, C.Say{ color = C.Color.yellow, key = "START_MESSAGE3", text = "水属性キラー" }, C.Say{ color = C.Color.yellow, key = "KILLER_MESSAGE1", text = "獣族キラーを持たないユニットからのダメージ軽減" }, C.Say{ color = C.Color.yellow, key = "KILLER_MESSAGE2", text = "樹属性キラーを持たないユニットからのダメージ軽減" }, function(self, e) self:addEventListener('takeBreakeDamageValue', function(d, ev) local k = d._kaichoBreakN or 0; if k > 0 then ev.value = ev.value * (0.5 ^ k) end end) end })

-- 出典: テンプレート: 空 = 無印・地上 = 2 付き（待機・被弾・撃破・セットアップ）
boss:add(C.AnimVariant{ initial = "sky", variants = { sky = "", ground = "2" }, apply = { idle = "idle", damage = "damage", out = "out" }, setup = "idle", setupAtStart = true })

-- 出典: 怪鳥の共通: 開幕は飛行・ブレイクで地上・次の奥義で離陸。trigLift = HP トリガーを地上で迎えたときの離陸待ち
boss:add(C.Mode{ initial = "sky", states = { sky = { onEnter = { C.SetAnimVariant{ "sky" }, function(self, e) self._spineSPGainValue = self._kaichoSkySP or 30 end } }, ground = { onEnter = { C.SetAnimVariant{ "ground" }, C.SetMainPosition{ 0, 225 }, C.SetSpineSPGain{ 50 } } }, liftoff = { onEnter = { C.SetAnimVariant{ "sky" }, C.SetMainPosition{ -46, 313 }, function(self, e) self._spineSPGainValue = self._kaichoSkySP or 30 end } }, trigLift = {  } } })

-- 出典: 獣族キラーも樹属性キラーも持たない相手からのダメージ ×0.4（2026-12-14。25〜49 層のユニークでないボスの共通）
boss:add(C.Defense{
  { mult = 0.4, negate = true, attackerAbility = { 40009300, 40009400, 40009500, 40009600, 40009700, 40009800, 40009900, 40010000, 40010100, 40010200, 40013300, 40013400, 40013500, 40013600, 40013700, 40013800, 40013900, 40014000, 40014100, 40014200, 40210300, 40273000, 40284300, 40340100, 40340200, 40340300, 40340400, 40340500, 40340600, 40340700, 40340800, 40340900, 40341000, 40341100, 40341200, 40341300, 40341400, 40341500, 40341600, 40341700, 40341800, 40341900, 40342000 } },
})

-- 出典: 7 層と同じ重み（飛行: 4=20%・5=80%／地上: 1=20%・2=35%・3=45%）
boss:add(C.Attack{ byMode = { sky = { weights = { [4] = 20, [5] = 80 } }, liftoff = { weights = { [4] = 20, [5] = 80 } }, ground = { weights = { [1] = 20, [2] = 35, [3] = 45 } }, trigLift = { weights = { [1] = 20, [2] = 35, [3] = 45 } } }, anim = { [1] = "attack1", [2] = "attack2", [3] = "attack3", [4] = "attack4", [5] = "attack5", [6] = "skill1", [7] = "skill2", [8] = "skill3", [9] = "take_off", [10] = "skill3" }, animeff = { [9] = "enpty" }, noVariant = { [1] = true, [2] = true, [3] = true, [4] = true, [5] = true, [6] = true, [7] = true, [8] = true, [9] = true, [10] = true } })

-- 出典: 7 層と同じ重み（飛行: 6=30%・7=30%・8=40%／地上: 離陸 9 → 6 か 7）。トリガー以外の奥義のたびに回避率 +50%（47 層。40→50→55→50 kozu 2026-12-21。初期値 200% は開幕の別のバフ・回数をアイコンに・上限なし）
boss:add(C.Smash{ byMode = { sky = { weights = { [6] = 30, [7] = 30, [8] = 40 } }, ground = { sets = { { 9 } } }, liftoff = { weights = { [6] = 50, [7] = 50 } }, trigLift = { sets = { { 9 } } } }, onUse = { [6] = { C.SetMode{ "sky" }, C.StackBuff{ target = C.Targeting{ pick = "self" }, id = 604702601, type = 31, value = 50, time = 999999, icon = 16, group = -1 }, C.Say{ color = C.Color.yellow, key = "ARTS6_MESSAGE1", text = "回避率アップ" } }, [7] = { C.SetMode{ "sky" }, C.StackBuff{ target = C.Targeting{ pick = "self" }, id = 604702601, type = 31, value = 50, time = 999999, icon = 16, group = -1 }, C.Say{ color = C.Color.yellow, key = "ARTS7_MESSAGE1", text = "回避率アップ" } }, [8] = { C.SetMode{ "sky" }, C.StackBuff{ target = C.Targeting{ pick = "self" }, id = 604702601, type = 31, value = 50, time = 999999, icon = 16, group = -1 }, C.Say{ color = C.Color.yellow, key = "ARTS8_MESSAGE1", text = "回避率アップ" } }, [9] = { C.IfMode{ mode = "trigLift", otherwise = { C.SetMode{ "liftoff" } } } } }, anim = { [1] = "attack1", [2] = "attack2", [3] = "attack3", [4] = "attack4", [5] = "attack5", [6] = "skill1", [7] = "skill2", [8] = "skill3", [9] = "take_off", [10] = "skill3" }, animeff = { [9] = "enpty" }, noVariant = { [1] = true, [2] = true, [3] = true, [4] = true, [5] = true, [6] = true, [7] = true, [8] = true, [9] = true, [10] = true } })

-- 出典: テンプレート: 離陸の終わりで奥義（トリガーの離陸ならトリガーの奥義 10）／風のオーラ（Spine にイベントがある怪鳥だけ来る）
boss:add(C.Timeline{ takeOffEnd = { C.IfMode{ mode = "trigLift", actions = { C.SetMode{ "sky" }, C.SetMainPosition{ -46, 313 }, C.UseSkill{ index = 10, cutin = C.Cutin.TrueArts } }, otherwise = { C.GainSP{ 100 } } } }, showWindAura = { C.RemoveOrbit{ "wind" }, C.SpawnOrbit{ key = "wind", anim = "wind_roop", orbitType = "aura", follow = true, zOrder = 9998, chain = { after = "wind_roop", anim = "wind_roop", loop = true } } }, hideWindAura = { C.RemoveOrbit{ "wind" } } })

-- 出典: 怪鳥の共通: ブレイクで地上（地上のブレイクは形態そのまま）・ブレイクのたびにブレイク補正を半分（Start の takeBreakeDamageValue）
boss:add(C.Break{ onBreak = { C.SetMode{ "ground" }, C.RemoveOrbit{ "wind" }, function(self, e) self._kaichoBreakN = (self._kaichoBreakN or 0) + 1 end, C.Say{ color = C.Color.yellow, key = "BREAK_MESSAGE1", text = "ブレイク耐性アップ" } } })

-- 出典: 怪鳥の共通: 時間経過で与ダメージアップ（n 回目 +a+b(n−1)。15 秒・a 10・b 5）。WAVE 2 から・ブレイク中と無敵中は止まる・地上は 1/2
boss:add(C.ExtraTimer{ key = "kaichoRage", maxTime = 15, loopLimit = 999, icon = { 26, 0 }, onRound = { C.StackBuff{ target = C.Targeting{ pick = "self" }, id = 604702602, type = 17, value = 10, step = 5, icon = 26, group = -1 } }, speedRules = { { when = { invincible = true }, speed = 0 }, { when = { breaking = true }, speed = 0 }, { when = { mode = { "ground", "trigLift" } }, speed = 0.5 } } })

-- 出典: kozu 2026-12-17: ダメージ無効化バリア（condition 98）が付いている間だけ時間を数える（1 秒ごとに 1。アイコンに回数。最大 60。kozu 2026-12-17）。HP0% のトリガーで 回数 × 500 の固定ダメージを味方全員に（FixedDamage。軽減・無効化・庇いを無視）。撃ったら数えるのをやめる
boss:add(C.Interval{ seconds = 0.1, actions = { function(self, e)
  if self._barrierCntDone or (self._barrierCntN or 0) >= 60 then return end   -- 最大 60 回（固定ダメージは最大 30,000）
  local cond = self.unit:getTeamUnitCondition()
  if cond == nil or cond:findConditionWithType(98) == nil then return end   -- バリアが付いていない間は数えない
  self._barrierCntT = (self._barrierCntT or 0) + 1   -- 0.1 秒を 1 として数える
  if self._barrierCntT < 10 then return end
  self._barrierCntT = 0
  self._barrierCntN = (self._barrierCntN or 0) + 1
  -- 回数を見せるだけのアイコン（与ダメージ 17・値 0 なので効果はない。アイコンはクリティカルダメージアップと同じ 26）
  C.StackBuff{ target = C.Targeting{ pick = 'self' }, id = 604702631, type = 17, value = 0, max = 60, time = 999999, icon = 26, group = -1 }(self, e)
end } })

-- 出典: HP75%・HP50%・HP25%: スキップ不可・状態異常回復・無敵（撃ち終わりまで）・クリティカル率 40% アップ（重ねる）・1 回目は飛行の奥義ゲージ 40・真奥義カットインでテュノスブランテー（地上なら離陸してから）・その後は飛行（仕様書 47 層）。バリアは echoes_gen の既定
boss:add(C.Phases{
  { at = 75, stop = true, deferWhileSkill = true, actions = { C.AddBarrier{ id = 604702690, hpRate = 0.35, icon = 24 }, C.Say{ color = C.Color.yellow, key = "HP75_BARRIER", text = "ダメージ無効化バリア" }, C.Say{ color = C.Color.yellow, key = "HP75_MESSAGE4", text = "怪鳥が力をためている：バリア状態の時間が長いほど上昇" }, C.CureStatus{}, C.Invincible{ 60 }, function(self, e) self._kaichoSkySP = 40; if self._mode ~= 'ground' and self._mode ~= 'trigLift' then self._spineSPGainValue = 40 end end, C.StackBuff{ target = C.Targeting{ pick = "self" }, id = 604702611, type = 22, value = 60, time = 999999, icon = 11, group = -1 }, C.AttachBuff{ target = C.Targeting{ side = "player", pick = "all" }, id = 604702641, type = 180, value = 1, time = 999999, icon = 0, group = -1, script = { id = 546, v1 = 2, v2 = 3 } }, C.IfMode{ mode = { "ground", "trigLift" }, actions = { function(self, e) self._kaichoTrigSP = self.unit:getBurstPoint() end, C.SetMode{ "trigLift" }, C.GainSP{ 100 } }, otherwise = { C.SetMode{ "sky" }, C.UseSkill{ index = 10, cutin = C.Cutin.TrueArts, keepGauge = true } } }, C.Say{ color = C.Color.yellow, key = "HP75_MESSAGE1", text = "クリティカル率・奥義ゲージ上昇量アップ" }, C.Say{ color = C.Color.yellow, key = "HP75_MESSAGE2", text = "状態異常回復・奥義中無敵" }, C.Say{ color = C.Color.red, key = "HP75_MESSAGE3", text = "防御装備をロック" } }, deferWhileBreak = true },
  { at = 50, stop = true, deferWhileSkill = true, actions = { C.AddBarrier{ id = 604702690, hpRate = 0.4, icon = 24 }, C.Say{ color = C.Color.yellow, key = "HP50_BARRIER", text = "ダメージ無効化バリア" }, C.Say{ color = C.Color.yellow, key = "HP50_MESSAGE4", text = "怪鳥が力をためている：バリア状態の時間が長いほど上昇" }, C.CureStatus{}, C.Invincible{ 60 }, C.StackBuff{ target = C.Targeting{ pick = "self" }, id = 604702611, type = 22, value = 60, time = 999999, icon = 11, group = -1 }, C.AttachBuff{ target = C.Targeting{ side = "player", pick = "all" }, id = 604702621, type = 102, value = -30, time = 999999, icon = 69, group = -1 }, C.AttachBuff{ target = C.Targeting{ side = "player", pick = "all" }, id = 604702622, type = 53, value = -30, time = 999999, icon = 0, group = -1 }, C.IfMode{ mode = { "ground", "trigLift" }, actions = { function(self, e) self._kaichoTrigSP = self.unit:getBurstPoint() end, C.SetMode{ "trigLift" }, C.GainSP{ 100 } }, otherwise = { C.SetMode{ "sky" }, C.UseSkill{ index = 10, cutin = C.Cutin.TrueArts, keepGauge = true } } }, C.Say{ color = C.Color.yellow, key = "HP50_MESSAGE1", text = "クリティカル率アップ" }, C.Say{ color = C.Color.yellow, key = "HP50_MESSAGE2", text = "状態異常回復・奥義中無敵" }, C.Say{ side = "player", color = C.Color.red, key = "HP50_MESSAGE3", text = "プレイヤーユニットの毒耐性ダウン" } }, deferWhileBreak = true },
  { at = 25, stop = true, deferWhileSkill = true, actions = { C.AddBarrier{ id = 604702690, hpRate = 0.45, icon = 24 }, C.Say{ color = C.Color.yellow, key = "HP25_BARRIER", text = "ダメージ無効化バリア" }, C.Say{ color = C.Color.yellow, key = "HP25_MESSAGE3", text = "怪鳥が力をためている：バリア状態の時間が長いほど上昇" }, C.CureStatus{}, C.Invincible{ 60 }, C.StackBuff{ target = C.Targeting{ pick = "self" }, id = 604702611, type = 22, value = 60, time = 999999, icon = 11, group = -1 }, C.IfMode{ mode = { "ground", "trigLift" }, actions = { function(self, e) self._kaichoTrigSP = self.unit:getBurstPoint() end, C.SetMode{ "trigLift" }, C.GainSP{ 100 } }, otherwise = { C.SetMode{ "sky" }, C.UseSkill{ index = 10, cutin = C.Cutin.TrueArts, keepGauge = true } } }, C.Say{ color = C.Color.yellow, key = "HP25_MESSAGE1", text = "クリティカル率アップ" }, C.Say{ color = C.Color.yellow, key = "HP25_MESSAGE2", text = "状態異常回復・奥義中無敵" } }, deferWhileBreak = true },
  { at = 0.1, stop = true, deferWhileSkill = true, actions = { function(self, e)
  local n = self._barrierCntN or 0
  self._barrierCntDone = true
  local cond = self.unit:getTeamUnitCondition()
  local c = cond and cond:findConditionWithID(604702631)
  if c ~= nil then cond:removeCondition(c); megast.Battle:getInstance():updateConditionView() end
  if n > 0 then C.FixedDamage{ side = 'player', amount = n * 500 }(self, e) end
end, C.CureStatus{}, C.Invincible{ 60 }, C.SetHP{ rate = 0.2 }, C.AddBarrier{ id = 604702690, hpRate = 0.3, icon = 24 }, C.IfMode{ mode = { "ground", "trigLift" }, actions = { function(self, e) self._kaichoTrigSP = self.unit:getBurstPoint() end, C.SetMode{ "trigLift" }, C.GainSP{ 100 } }, otherwise = { C.SetMode{ "sky" }, C.UseSkill{ index = 10, cutin = C.Cutin.TrueArts, keepGauge = true } } }, C.Say{ color = C.Color.yellow, key = "HP0_MESSAGE1", text = "状態異常回復・奥義中無敵" }, C.Say{ color = C.Color.yellow, key = "HP0_MESSAGE2", text = "HP回復" }, C.Say{ side = "player", color = C.Color.red, key = "HP0_MESSAGE3", text = "怪鳥が溜めていた力を開放：%dの固定ダメージ", args = { function(d, e) return (d._barrierCntN or 0) * 500 end } }, C.Say{ color = C.Color.yellow, key = "HP0_1_BARRIER", text = "ダメージ無効化バリア" } }, deferWhileBreak = true },
})

-- 出典: トリガーのテュノスブランテー（10）を撃ち終わったら無敵を外す・地上で迎えたときは控えた奥義ゲージを戻す（ゲージは引き継ぐ）
boss:add(C.SkillFinishWatch{ onSkill = { 10 }, onFinish = { C.Invincible{ 0 }, function(self, e) if self._kaichoTrigSP ~= nil then self.unit:setBurstPoint(self._kaichoTrigSP); self._kaichoTrigSP = nil end end } })

boss:publish()
