-- 自動生成: 設計の表「ボスの指定」6 層・cards/floor06.md v3（佐々木 2026-12-03） → codegen。出典コメントを消さない。穴(TODO)は補足YAMLで埋める。
local C = require('summoner.Choreo')
local boss = C.createEnemyClass{ label = "サマナーエコーズ6層_神焔竜デグルマグナ", version = 2.8, id = 6006026 }

-- 出典: WAVE 2 から先のボスの既定: ヒットストップ無効
boss:add(C.NoHitStop{})

-- 出典: 通常の姿のまま（炎の姿にしない）
boss:add(C.AnimVariant{ initial = "normal", variants = { normal = { prefix = "zcloneN", setup = "setUpNormal" } }, setupAtStart = true })

-- 出典: 火球（attack1 の spine の fire イベントで火球を撃つ）
boss:add(C.KindDragon{ fire = { neckAngle = 295 } })

-- 出典: 奥義ゲージの上昇量 30
boss:add(C.SpineSPGain{ value = 30 })

-- 出典: トリガーの奥義の間は怯まない（被ブレイク 0。ブレイクで奥義が消えて窓が閉じなくなるのを防ぐ）／開幕の INFO 2 行目（ドラゴンシリーズの共通）
boss:add(C.Start{ C.SetAttackDelay{ 5 }, C.Say{ color = C.Color.yellow, key = "START_MESSAGE1", text = "反射・奥義ゲージ低下耐性" }, C.Say{ color = C.Color.yellow, key = "START_MESSAGE2", text = "氷結・病気のとき被ダメージアップ" }, function(self, e) self:addEventListener('takeBreakeDamageValue', function(d, ev) if d._hpTrigActive == true then ev.value = 0 end end) end })

-- 出典: トリガーの発動から撃ち終わりまで、受けるダメージ ×0.05／氷結・病気でないとき ×0.3（佐々木 2026-12-03）
boss:add(C.Defense{
  { mult = 0.05, when = function(self, e) return self._hpTrigActive == true end },
  { mult = 0.3, bossStatus = { 96, 94 }, negate = true },
})

-- 出典: 小技: 火球 → スタンプ → 噛みつき → 踏み潰し のくり返し
boss:add(C.Attack{ sets = { { 1 }, { 2 }, { 3 }, { 4 } }, anim = { [1] = "attack1", [2] = "attack2", [3] = "attack3", [4] = "attack4", [5] = "skill1", [6] = "skill2" } })

-- 出典: トリガー以外の奥義はすべてクリムゾンブレス。撃つたびに与ダメージ 20% アップ（上限なし・アイコンに回数。佐々木 2026-12-03）
boss:add(C.Smash{ sets = { { 5 } }, onUse = { [5] = { C.StackBuff{ target = C.Targeting{ pick = "self" }, id = 600602601, type = 17, value = 20, max = 9999, icon = 26, group = -1 }, C.Say{ color = C.Color.yellow, key = "ARTS5_MESSAGE1", text = "与ダメージアップ" } } }, anim = { [1] = "attack1", [2] = "attack2", [3] = "attack3", [4] = "attack4", [5] = "skill1", [6] = "skill2" } })

-- 出典: HP70%・30%: スキップ不可・奥義（イラプション）と同時・ゲージは引き継ぐ（佐々木 2026-12-03）
boss:add(C.Phases{
  { at = 70, stop = true, deferWhileSkill = true, actions = { function(self, e) self._hpTrigPending = true; self._hpTrigActive = true end, function(self, e) local u = self.unit; if u:getBreakPoint() <= 0 then u:setBreakPoint(u:getBaseBreakCapacity()) end end, C.AttachBuff{ target = C.Targeting{ pick = "self" }, id = 600602611, type = 17, value = 50, time = 999999, icon = 26, group = -1 }, C.AttachBuff{ target = C.Targeting{ side = "player", pick = "all" }, id = 600602622, type = 180, value = 1, time = 999999, icon = 0, group = -1, script = { id = 546, v1 = 2, v2 = 1 } }, C.AttachBuff{ target = C.Targeting{ side = "player", pick = "all" }, id = 600602623, type = 180, value = 1, time = 999999, icon = 0, group = -1, script = { id = 546, v1 = 2, v2 = 2 } }, C.UseSkill{ index = 6, keepGauge = true, cutin = C.Cutin.TrueArts }, C.Say{ color = C.Color.yellow, key = "HP70_MESSAGE1", text = "与ダメージアップ" }, C.Say{ color = C.Color.yellow, key = "HP70_MESSAGE2", text = "奥義中被ダメージ軽減" }, C.Say{ color = C.Color.red, key = "HP70_MESSAGE3", text = "物攻・魔攻装備をロック" } }, deferWhileBreak = true },
  { at = 30, stop = true, deferWhileSkill = true, actions = { function(self, e) self._hpTrigPending = true; self._hpTrigActive = true end, function(self, e) local u = self.unit; if u:getBreakPoint() <= 0 then u:setBreakPoint(u:getBaseBreakCapacity()) end end, C.AttachBuff{ target = C.Targeting{ pick = "self" }, id = 600602612, type = 17, value = 30, time = 999999, icon = 26, group = -1 }, C.SetSpineSPGain{ 40 }, C.UseSkill{ index = 6, keepGauge = true, cutin = C.Cutin.TrueArts }, C.Say{ color = C.Color.yellow, key = "HP30_MESSAGE1", text = "与ダメージ・奥義ゲージ上昇量アップ" }, C.Say{ color = C.Color.yellow, key = "HP30_MESSAGE2", text = "奥義中被ダメージ軽減" } }, deferWhileBreak = true },
})

-- 出典: トリガーのイラプションを撃ち終わったら窓を閉じる（×0.05・被ブレイク 0 を外す）
boss:add(C.SkillFinishWatch{ arm = "_hpTrigPending", active = "_hpTrigActive" })

boss:publish()
