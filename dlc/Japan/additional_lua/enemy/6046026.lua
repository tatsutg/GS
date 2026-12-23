-- 自動生成: spec/サマナーエコーズ46層ギミック.md・spec/series/ドラゴンシリーズ.md（佐々木 2026-12-03） → codegen。出典コメントを消さない。穴(TODO)は補足YAMLで埋める。
local C = require('summoner.Choreo')
local boss = C.createEnemyClass{ label = "サマナーエコーズ46層_冥蝕竜マヴロスギア", version = 2.8, id = 6046026 }

-- 出典: WAVE 2 から先のボスの既定: ヒットストップ無効
boss:add(C.NoHitStop{})

-- 出典: 闇火球（attack1 の spine の fire イベントで火球を撃つ）
boss:add(C.KindDragon{ fire = { neckAngle = 295 } })

-- 出典: 奥義ゲージの上昇量 30
boss:add(C.SpineSPGain{ value = 30 })

-- 出典: トリガーの奥義の間は怯まない（被ブレイク 0）／開幕の INFO 2 行目（ドラゴンシリーズの共通）／開幕にトラック 1 で setUpNormal（unit/500155513.lua の start と同じ）
boss:add(C.Start{ C.SetAttackDelay{ 5 }, C.Say{ color = C.Color.yellow, key = "START_MESSAGE1", text = "反射・HP吸収・奥義ゲージ低下耐性・庇う無効" }, C.Say{ color = C.Color.yellow, key = "START_MESSAGE2", text = "麻痺・病気のとき被ダメージアップ" }, C.Say{ color = C.Color.yellow, key = "KILLER_MESSAGE1", text = "竜族キラーを持たないユニットからのダメージ軽減" }, C.Say{ color = C.Color.yellow, key = "KILLER_MESSAGE2", text = "闇属性キラーを持たないユニットからのダメージ軽減" }, function(self, e) self:addEventListener('takeBreakeDamageValue', function(d, ev) if d._hpTrigActive == true then ev.value = 0 end end) end, C.PlayAnimation{ track = 1, name = "setUpNormal", loop = true } })

-- 出典: トリガーの発動から撃ち終わりまで、受けるダメージ ×0.05／麻痺・病気でないとき ×0.02
boss:add(C.Defense{
  { mult = 0.05, when = function(self, e) return self._hpTrigActive == true end },
  { mult = 0.02, bossStatus = { 91, 94 }, negate = true },
})

-- 出典: 麻痺するたびに麻痺耐性・麻痺回避率 60% アップ（重ねがけ・上限なし。野宮 2026-12-18・2026-12-21 に 40 → 60%）
boss:add(C.OnStatus{ key = "paralyzeResist", types = { 91 }, actions = { C.StackBuff{ target = C.Targeting{ pick = "self" }, id = 604602631, type = 54, value = 60, max = 9999, icon = 60 }, C.StackBuff{ target = C.Targeting{ pick = "self" }, id = 604602632, type = 103, value = 60, max = 9999, icon = 0 }, C.Say{ color = C.Color.yellow, key = "PARALYZE_MESSAGE1", text = "麻痺耐性アップ" } } })

-- 出典: 病気になるたびに病気耐性・病気回避率 10% アップ（重ねがけ・12 回まで。野宮 2026-12-18）
boss:add(C.OnStatus{ key = "sickResist", types = { 94 }, actions = { C.StackBuff{ target = C.Targeting{ pick = "self" }, id = 604602633, type = 57, value = 10, max = 12, icon = 63 }, C.StackBuff{ target = C.Targeting{ pick = "self" }, id = 604602634, type = 106, value = 10, max = 12, icon = 0 }, C.Say{ color = C.Color.yellow, key = "SICK_MESSAGE1", text = "病気耐性アップ" } } })

-- 出典: 竜族キラーも闇属性キラーも持たない相手からのダメージ ×0.4（2026-12-14。25〜49 層のユニークでないボスの共通）
boss:add(C.Defense{
  { mult = 0.4, negate = true, attackerAbility = { 40011300, 40011400, 40011500, 40011600, 40011700, 40011800, 40011900, 40012000, 40012100, 40012200, 40012201, 40017300, 40017400, 40017500, 40017600, 40017700, 40017800, 40017900, 40018000, 40018100, 40018200, 40212800, 40230600, 40244700, 40326800, 40326900, 40327000, 40327100, 40327200, 40327300, 40327400, 40327500, 40327600, 40327700, 40342600 } },
})

-- 出典: 小技: 闇火球 → 両足スタンプ → 噛みつき → 片足スタンプ のくり返し
boss:add(C.Attack{ sets = { { 1 }, { 2 }, { 3 }, { 4 } }, onUse = { [1] = { C.StackBuff{ target = C.Targeting{ side = "player", pick = "all" }, id = 604602640, type = 56, value = -40, icon = 72, group = -1, keep = true }, C.StackBuff{ target = C.Targeting{ side = "player", pick = "all" }, id = 604602641, type = 105, value = -40, group = -1, keep = true }, C.Say{ side = "player", color = C.Color.red, key = "ATTACK1_MESSAGE1", text = "プレイヤーユニットの暗闇耐性ダウン" } } }, anim = { [1] = "attack1", [2] = "attack2", [3] = "attack3", [4] = "attack4", [5] = "skill1", [6] = "skill2" } })

-- 出典: トリガー以外の奥義はすべてダーク・シュナイダー。撃つたびに与ダメージ 40% アップ（上限なし・アイコンに回数）
boss:add(C.Smash{ sets = { { 5 } }, onUse = { [5] = { C.StackBuff{ target = C.Targeting{ pick = "self" }, id = 604602601, type = 17, value = 40, max = 9999, icon = 26, group = -1 }, C.Say{ color = C.Color.yellow, key = "ARTS5_MESSAGE1", text = "与ダメージアップ" } } }, anim = { [1] = "attack1", [2] = "attack2", [3] = "attack3", [4] = "attack4", [5] = "skill1", [6] = "skill2" } })

-- 出典: HP70・50・20%: スキップ不可・奥義（イービル・エンド・ロア）と同時・ゲージは引き継ぐ
boss:add(C.Phases{
  { at = 70, stop = true, deferWhileSkill = true, actions = { C.AddBarrier{ id = 604602690, hpRate = 0.35, icon = 24 }, C.Say{ color = C.Color.yellow, key = "HP70_BARRIER", text = "ダメージ無効化バリア" }, C.CureStatus{}, function(self, e) self._hpTrigPending = true; self._hpTrigActive = true end, function(self, e) local u = self.unit; if u:getBreakPoint() <= 0 then u:setBreakPoint(u:getBaseBreakCapacity()) end end, C.AttachBuff{ target = C.Targeting{ pick = "self" }, id = 604602611, type = 17, value = 50, time = 999999, icon = 26, group = -1 }, C.AttachBuff{ target = C.Targeting{ side = "player", pick = "all" }, id = 604602622, type = 180, value = 1, time = 999999, icon = 0, group = -1, script = { id = 546, v1 = 2, v2 = 1 } }, C.AttachBuff{ target = C.Targeting{ side = "player", pick = "all" }, id = 604602623, type = 180, value = 1, time = 999999, icon = 0, group = -1, script = { id = 546, v1 = 2, v2 = 2 } }, C.UseSkill{ index = 6, keepGauge = true, cutin = C.Cutin.TrueArts }, C.Say{ color = C.Color.yellow, key = "HP70_MESSAGE1", text = "与ダメージアップ" }, C.Say{ color = C.Color.yellow, key = "HP70_MESSAGE2", text = "奥義中被ダメージ軽減" }, C.Say{ color = C.Color.red, key = "HP70_MESSAGE3", text = "物攻・魔攻装備をロック" }, C.Say{ color = C.Color.yellow, key = "HP70_MESSAGE4", text = "状態異常回復" } }, deferWhileBreak = true },
  { at = 50, stop = true, deferWhileSkill = true, actions = { C.AddBarrier{ id = 604602690, hpRate = 0.4, icon = 24 }, C.Say{ color = C.Color.yellow, key = "HP50_BARRIER", text = "ダメージ無効化バリア" }, C.CureStatus{}, function(self, e) self._hpTrigPending = true; self._hpTrigActive = true end, function(self, e) local u = self.unit; if u:getBreakPoint() <= 0 then u:setBreakPoint(u:getBaseBreakCapacity()) end end, C.AttachBuff{ target = C.Targeting{ pick = "self" }, id = 604602612, type = 17, value = 50, time = 999999, icon = 26, group = -1 }, C.UseSkill{ index = 6, keepGauge = true, cutin = C.Cutin.TrueArts }, C.Say{ color = C.Color.yellow, key = "HP50_MESSAGE1", text = "与ダメージアップ" }, C.Say{ color = C.Color.yellow, key = "HP50_MESSAGE2", text = "奥義中被ダメージ軽減" }, C.Say{ color = C.Color.yellow, key = "HP50_MESSAGE3", text = "状態異常回復" } }, deferWhileBreak = true },
  { at = 20, stop = true, deferWhileSkill = true, actions = { C.AddBarrier{ id = 604602690, hpRate = 0.45, icon = 24 }, C.Say{ color = C.Color.yellow, key = "HP20_BARRIER", text = "ダメージ無効化バリア" }, C.CureStatus{}, function(self, e) self._hpTrigPending = true; self._hpTrigActive = true end, function(self, e) local u = self.unit; if u:getBreakPoint() <= 0 then u:setBreakPoint(u:getBaseBreakCapacity()) end end, C.AttachBuff{ target = C.Targeting{ pick = "self" }, id = 604602613, type = 17, value = 50, time = 999999, icon = 26, group = -1 }, C.SetSpineSPGain{ 40 }, C.UseSkill{ index = 6, keepGauge = true, cutin = C.Cutin.TrueArts }, C.Say{ color = C.Color.yellow, key = "HP20_MESSAGE1", text = "与ダメージ・奥義ゲージ上昇量アップ" }, C.Say{ color = C.Color.yellow, key = "HP20_MESSAGE2", text = "奥義中被ダメージ軽減" }, C.Say{ color = C.Color.yellow, key = "HP20_MESSAGE3", text = "状態異常回復" } }, deferWhileBreak = true },
})

-- 出典: トリガーのイービル・エンド・ロアを撃ち終わったら窓を閉じる（×0.05・被ブレイク 0 を外す）
boss:add(C.SkillFinishWatch{ arm = "_hpTrigPending", active = "_hpTrigActive" })

boss:publish()
