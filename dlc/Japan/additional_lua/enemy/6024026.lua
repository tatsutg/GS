-- 自動生成: spec/サマナーエコーズ24層ギミック.md・spec/series/ドラゴンシリーズ.md（佐々木 2026-12-03） → codegen。出典コメントを消さない。穴(TODO)は補足YAMLで埋める。
local C = require('summoner.Choreo')
local boss = C.createEnemyClass{ label = "サマナーエコーズ24層_冥蝕竜マヴロスギア", version = 2.8, id = 6024026 }

-- 出典: WAVE 2 から先のボスの既定: ヒットストップ無効
boss:add(C.NoHitStop{})

-- 出典: 闇火球（attack1 の spine の fire イベントで火球を撃つ）
boss:add(C.KindDragon{ fire = { neckAngle = 295 } })

-- 出典: 奥義ゲージの上昇量 30
boss:add(C.SpineSPGain{ value = 30 })

-- 出典: トリガーの奥義の間は怯まない（被ブレイク 0）／開幕の INFO 2 行目（ドラゴンシリーズの共通）／開幕にトラック 1 で setUpNormal（unit/500155513.lua の start と同じ）
boss:add(C.Start{ C.SetAttackDelay{ 5 }, C.Say{ color = C.Color.yellow, key = "START_MESSAGE1", text = "反射・HP吸収・奥義ゲージ低下耐性・庇う無効" }, C.Say{ color = C.Color.yellow, key = "START_MESSAGE2", text = "麻痺・病気のとき被ダメージアップ" }, function(self, e) self:addEventListener('takeBreakeDamageValue', function(d, ev) if d._hpTrigActive == true then ev.value = 0 end end) end, C.PlayAnimation{ track = 1, name = "setUpNormal", loop = true } })

-- 出典: トリガーの発動から撃ち終わりまで、受けるダメージ ×0.05／麻痺・病気でないとき ×0.25
boss:add(C.Defense{
  { mult = 0.05, when = function(self, e) return self._hpTrigActive == true end },
  { mult = 0.25, bossStatus = { 91, 94 }, negate = true },
  { mult = function(self, e) if self._phaseFiredAt ~= nil and self._phaseFiredAt[40] == true then return 1 end return 0.1 end, attackerAttribute = "magic", afterPhase = 70 },
  { mult = 0.1, attackerAttribute = "physical", afterPhase = 40 },
})

-- 出典: 小技: 闇火球 → 両足スタンプ → 噛みつき → 片足スタンプ のくり返し
boss:add(C.Attack{ sets = { { 1 }, { 2 }, { 3 }, { 4 } }, anim = { [1] = "attack1", [2] = "attack2", [3] = "attack3", [4] = "attack4", [5] = "skill1", [6] = "skill2" } })

-- 出典: トリガー以外の奥義はすべてダーク・シュナイダー。撃つたびに与ダメージ 35% アップ（上限なし・アイコンに回数）
boss:add(C.Smash{ sets = { { 5 } }, onUse = { [5] = { C.StackBuff{ target = C.Targeting{ pick = "self" }, id = 602402601, type = 17, value = 35, max = 9999, icon = 26, group = -1 }, C.Say{ color = C.Color.yellow, key = "ARTS5_MESSAGE1", text = "与ダメージアップ" } } }, anim = { [1] = "attack1", [2] = "attack2", [3] = "attack3", [4] = "attack4", [5] = "skill1", [6] = "skill2" } })

-- 出典: HP70・40%: スキップ不可・奥義（イービル・エンド・ロア）と同時・ゲージは引き継ぐ
boss:add(C.Phases{
  { at = 70, stop = true, deferWhileSkill = true, actions = { C.AddBarrier{ id = 602402690, hpRate = 0.1, icon = 24 }, C.Say{ color = C.Color.yellow, key = "HP70_BARRIER", text = "ダメージ無効化バリア" }, function(self, e) self._hpTrigPending = true; self._hpTrigActive = true end, function(self, e) local u = self.unit; if u:getBreakPoint() <= 0 then u:setBreakPoint(u:getBaseBreakCapacity()) end end, C.AttachBuff{ target = C.Targeting{ pick = "self" }, id = 602402611, type = 17, value = 50, time = 999999, icon = 26, group = -1 }, C.AttachBuff{ target = C.Targeting{ side = "player", pick = "all" }, id = 602402622, type = 180, value = 1, time = 999999, icon = 0, group = -1, script = { id = 546, v1 = 2, v2 = 1 } }, C.AttachBuff{ target = C.Targeting{ side = "player", pick = "all" }, id = 602402623, type = 180, value = 1, time = 999999, icon = 0, group = -1, script = { id = 546, v1 = 2, v2 = 2 } }, C.UseSkill{ index = 6, keepGauge = true, cutin = C.Cutin.TrueArts }, C.Say{ color = C.Color.yellow, key = "HP70_MESSAGE1", text = "与ダメージアップ" }, C.Say{ color = C.Color.yellow, key = "HP70_MESSAGE2", text = "奥義中被ダメージ軽減" }, C.Say{ color = C.Color.red, key = "HP70_MESSAGE3", text = "物攻・魔攻装備をロック" }, C.Say{ color = C.Color.yellow, key = "HP70_MESSAGE4", text = "魔法被ダメージ軽減" } }, deferWhileBreak = true },
  { at = 40, stop = true, deferWhileSkill = true, actions = { C.AddBarrier{ id = 602402690, hpRate = 0.15, icon = 24 }, C.Say{ color = C.Color.yellow, key = "HP40_BARRIER", text = "ダメージ無効化バリア" }, function(self, e) self._hpTrigPending = true; self._hpTrigActive = true end, function(self, e) local u = self.unit; if u:getBreakPoint() <= 0 then u:setBreakPoint(u:getBaseBreakCapacity()) end end, C.AttachBuff{ target = C.Targeting{ pick = "self" }, id = 602402612, type = 17, value = 50, time = 999999, icon = 26, group = -1 }, C.SetSpineSPGain{ 40 }, C.UseSkill{ index = 6, keepGauge = true, cutin = C.Cutin.TrueArts }, C.Say{ color = C.Color.yellow, key = "HP40_MESSAGE1", text = "与ダメージ・奥義ゲージ上昇量アップ" }, C.Say{ color = C.Color.yellow, key = "HP40_MESSAGE2", text = "奥義中被ダメージ軽減" }, C.Say{ color = C.Color.yellow, key = "HP40_MESSAGE3", text = "物理被ダメージ軽減" } }, deferWhileBreak = true },
})

-- 出典: トリガーのイービル・エンド・ロアを撃ち終わったら窓を閉じる（×0.05・被ブレイク 0 を外す）
boss:add(C.SkillFinishWatch{ arm = "_hpTrigPending", active = "_hpTrigActive" })

boss:publish()
