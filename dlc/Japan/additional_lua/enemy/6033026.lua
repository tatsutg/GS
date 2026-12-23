-- 自動生成: spec/サマナーエコーズ33層ギミック.md・spec/series/ドラゴンシリーズ.md（佐々木 2026-12-03） → codegen。出典コメントを消さない。穴(TODO)は補足YAMLで埋める。
local C = require('summoner.Choreo')
local boss = C.createEnemyClass{ label = "サマナーエコーズ33層_絶氷竜アエルグラキエス", version = 2.8, id = 6033026 }

-- 出典: WAVE 2 から先のボスの既定: ヒットストップ無効
boss:add(C.NoHitStop{})

-- 出典: 火球（attack1 の spine の fire イベントで火球を撃つ）
boss:add(C.KindDragon{ fire = { neckAngle = 295 } })

-- 出典: 奥義ゲージの上昇量 30
boss:add(C.SpineSPGain{ value = 30 })

-- 出典: トリガーの奥義の間は怯まない（被ブレイク 0）／開幕の INFO 2 行目（ドラゴンシリーズの共通）
boss:add(C.Start{ C.SetAttackDelay{ 5 }, C.Say{ color = C.Color.yellow, key = "START_MESSAGE1", text = "反射・HP吸収・奥義ゲージ低下耐性・庇う無効" }, C.Say{ color = C.Color.yellow, key = "START_MESSAGE2", text = "気絶・暗闇のとき被ダメージアップ" }, C.Say{ color = C.Color.yellow, key = "KILLER_MESSAGE1", text = "竜族キラーを持たないユニットからのダメージ軽減" }, C.Say{ color = C.Color.yellow, key = "KILLER_MESSAGE2", text = "水属性キラーを持たないユニットからのダメージ軽減" }, function(self, e) self:addEventListener('takeBreakeDamageValue', function(d, ev) if d._hpTrigActive == true then ev.value = 0 end end) end })

-- 出典: トリガーの発動から撃ち終わりまで、受けるダメージ ×0.05／気絶・暗闇でないとき ×0.1
boss:add(C.Defense{
  { mult = 0.05, when = function(self, e) return self._hpTrigActive == true end },
  { mult = 0.1, bossStatus = { 89, 93 }, negate = true },
})

-- 出典: 気絶するたびに気絶耐性・気絶回避率 30% アップ（重ねがけ・上限なし。野宮 2026-12-15）
boss:add(C.OnStatus{ key = "stunResist", types = { 89 }, actions = { C.StackBuff{ target = C.Targeting{ pick = "self" }, id = 603302631, type = 52, value = 30, max = 9999, icon = 58 }, C.StackBuff{ target = C.Targeting{ pick = "self" }, id = 603302632, type = 101, value = 30, max = 9999, icon = 0 }, C.Say{ color = C.Color.yellow, key = "STUN_MESSAGE1", text = "気絶耐性アップ" } } })

-- 出典: 暗闇になるたびに暗闇回避率 5% アップ（重ねがけ・15 回まで。野宮 2026-12-15）
boss:add(C.OnStatus{ key = "blindAvoid", types = { 93 }, actions = { C.StackBuff{ target = C.Targeting{ pick = "self" }, id = 603302633, type = 105, value = 5, max = 15, icon = 62 }, C.Say{ color = C.Color.yellow, key = "BLIND_MESSAGE1", text = "暗闇回避率アップ" } } })

-- 出典: 竜族キラーも水属性キラーも持たない相手からのダメージ ×0.8（2026-12-14。25〜49 層のユニークでないボスの共通）
boss:add(C.Defense{
  { mult = 0.8, negate = true, attackerAbility = { 40008300, 40008400, 40008500, 40008600, 40008700, 40008800, 40008900, 40009000, 40009100, 40009200, 40017300, 40017400, 40017500, 40017600, 40017700, 40017800, 40017900, 40018000, 40018100, 40018200, 40210200, 40273500, 40289500, 40291100, 40342600 } },
})

-- 出典: 小技: 火球 → スタンプ → 噛みつき → 踏み潰し のくり返し
boss:add(C.Attack{ sets = { { 1 }, { 2 }, { 3 }, { 4 } }, anim = { [1] = "attack1", [2] = "attack2", [3] = "attack3", [4] = "attack4", [5] = "skill1", [6] = "skill2" } })

-- 出典: トリガー以外の奥義はすべてアイス・ブリューレン。撃つたびに与ダメージ 37% アップ（上限なし・アイコンに回数）
boss:add(C.Smash{ sets = { { 5 } }, onUse = { [5] = { C.StackBuff{ target = C.Targeting{ pick = "self" }, id = 603302601, type = 17, value = 37, max = 9999, icon = 26, group = -1 }, C.Say{ color = C.Color.yellow, key = "ARTS5_MESSAGE1", text = "与ダメージアップ" } } }, anim = { [1] = "attack1", [2] = "attack2", [3] = "attack3", [4] = "attack4", [5] = "skill1", [6] = "skill2" } })

-- 出典: HP70・50・20%: スキップ不可・奥義（ヘルフロスト）と同時・ゲージは引き継ぐ
boss:add(C.Phases{
  { at = 70, stop = true, deferWhileSkill = true, actions = { C.AddBarrier{ id = 603302690, hpRate = 0.2, icon = 24 }, C.Say{ color = C.Color.yellow, key = "HP70_BARRIER", text = "ダメージ無効化バリア" }, C.CureStatus{}, function(self, e) self._hpTrigPending = true; self._hpTrigActive = true end, function(self, e) local u = self.unit; if u:getBreakPoint() <= 0 then u:setBreakPoint(u:getBaseBreakCapacity()) end end, C.AttachBuff{ target = C.Targeting{ pick = "self" }, id = 603302611, type = 17, value = 50, time = 999999, icon = 26, group = -1 }, C.AttachBuff{ target = C.Targeting{ side = "player", pick = "all" }, id = 603302622, type = 180, value = 1, time = 999999, icon = 0, group = -1, script = { id = 546, v1 = 2, v2 = 1 } }, C.AttachBuff{ target = C.Targeting{ side = "player", pick = "all" }, id = 603302623, type = 180, value = 1, time = 999999, icon = 0, group = -1, script = { id = 546, v1 = 2, v2 = 2 } }, C.UseSkill{ index = 6, keepGauge = true, cutin = C.Cutin.TrueArts }, C.Say{ color = C.Color.yellow, key = "HP70_MESSAGE1", text = "与ダメージアップ" }, C.Say{ color = C.Color.yellow, key = "HP70_MESSAGE2", text = "奥義中被ダメージ軽減" }, C.Say{ color = C.Color.red, key = "HP70_MESSAGE3", text = "物攻・魔攻装備をロック" }, C.Say{ color = C.Color.yellow, key = "HP70_MESSAGE4", text = "状態異常回復" } }, deferWhileBreak = true },
  { at = 50, stop = true, deferWhileSkill = true, actions = { C.AddBarrier{ id = 603302690, hpRate = 0.25, icon = 24 }, C.Say{ color = C.Color.yellow, key = "HP50_BARRIER", text = "ダメージ無効化バリア" }, C.CureStatus{}, function(self, e) self._hpTrigPending = true; self._hpTrigActive = true end, function(self, e) local u = self.unit; if u:getBreakPoint() <= 0 then u:setBreakPoint(u:getBaseBreakCapacity()) end end, C.AttachBuff{ target = C.Targeting{ pick = "self" }, id = 603302612, type = 17, value = 50, time = 999999, icon = 26, group = -1 }, C.UseSkill{ index = 6, keepGauge = true, cutin = C.Cutin.TrueArts }, C.Say{ color = C.Color.yellow, key = "HP50_MESSAGE1", text = "与ダメージアップ" }, C.Say{ color = C.Color.yellow, key = "HP50_MESSAGE2", text = "奥義中被ダメージ軽減" }, C.Say{ color = C.Color.yellow, key = "HP50_MESSAGE3", text = "状態異常回復" } }, deferWhileBreak = true },
  { at = 20, stop = true, deferWhileSkill = true, actions = { C.AddBarrier{ id = 603302690, hpRate = 0.3, icon = 24 }, C.Say{ color = C.Color.yellow, key = "HP20_BARRIER", text = "ダメージ無効化バリア" }, C.CureStatus{}, function(self, e) self._hpTrigPending = true; self._hpTrigActive = true end, function(self, e) local u = self.unit; if u:getBreakPoint() <= 0 then u:setBreakPoint(u:getBaseBreakCapacity()) end end, C.AttachBuff{ target = C.Targeting{ pick = "self" }, id = 603302613, type = 17, value = 50, time = 999999, icon = 26, group = -1 }, C.SetSpineSPGain{ 40 }, C.UseSkill{ index = 6, keepGauge = true, cutin = C.Cutin.TrueArts }, C.Say{ color = C.Color.yellow, key = "HP20_MESSAGE1", text = "与ダメージ・奥義ゲージ上昇量アップ" }, C.Say{ color = C.Color.yellow, key = "HP20_MESSAGE2", text = "奥義中被ダメージ軽減" }, C.Say{ color = C.Color.yellow, key = "HP20_MESSAGE3", text = "状態異常回復" } }, deferWhileBreak = true },
})

-- 出典: トリガーのヘルフロストを撃ち終わったら窓を閉じる（×0.05・被ブレイク 0 を外す）
boss:add(C.SkillFinishWatch{ arm = "_hpTrigPending", active = "_hpTrigActive" })

boss:publish()
