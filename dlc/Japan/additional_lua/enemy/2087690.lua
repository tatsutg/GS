-- 自動生成: 草案_Fateコラボ前編_アサシン・セイバー_EX1～真EX極_1217_V15.md セイバー（Fake）【真EX・極】 → codegen。出典コメントを消さない。穴(TODO)は補足YAMLで埋める。
local C = require('summoner.Choreo')
local boss = C.createEnemyClass{ label = "セイバー（Fake）", version = 2.5, id = 2087690 }

-- 出典: ヒットストップ・時止め無効（Lua）
boss:add(C.NoHitStop{})

-- 出典: 奥義ゲージ自然上昇オフ（addSP は AttackSPGain で加算）
boss:add(C.SPGain{ value = 0 })

-- 出典: addSP=20（Lua）。開幕の獅子心の間は＋10（SetAttackSPGain{ add }）。HP20% から 40（絶対値）
boss:add(C.AttackSPGain{ value = 20 })

-- 出典: CreateExtraTimer を使うためのマネージャ宣言（⚠ これが無いと onRound が配線されない）
boss:add(C.ExtraTimer{})

-- 出典: 獅子心（戦闘開始から60秒。addSP＋10・与ダメージ30%アップ・クリティカル率40%アップ。60秒・HP70%・ブレイクで解除）／HP20%・HP0% の獅子心（addSP は足さない）
boss:add(C.Mode{ initial = "shishi", states = { normal = {  }, shishi = { onEnter = { C.SetAttackSPGain{ add = 10 }, C.AttachBuff{ target = C.Targeting{ pick = "self" }, id = 208769001, type = 17, value = 30, time = 999999, icon = 26, group = -1 }, C.AttachBuff{ target = C.Targeting{ pick = "self" }, id = 208769002, type = 22, value = 40, time = 999999, icon = 11, group = -1 }, function(self, e) megast.Battle:getInstance():updateConditionView() end }, onExit = { C.SetAttackSPGain{ add = -10 }, C.RemoveBuff{ target = C.Targeting{ pick = "self" }, id = 208769001 }, C.RemoveBuff{ target = C.Targeting{ pick = "self" }, id = 208769002 }, C.RemoveExtraTimer{ key = "shishi" }, function(self, e) megast.Battle:getInstance():updateConditionView() end, C.Say{ color = C.Color.yellow, key = "SHISHI_MESSAGE1", text = "獅子心解除" } } }, shishi2 = { onEnter = { C.AttachBuff{ target = C.Targeting{ pick = "self" }, id = 208769001, type = 17, value = 30, time = 999999, icon = 26, group = -1 }, C.AttachBuff{ target = C.Targeting{ pick = "self" }, id = 208769002, type = 22, value = 40, time = 999999, icon = 11, group = -1 }, function(self, e) megast.Battle:getInstance():updateConditionView() end }, onExit = { C.RemoveBuff{ target = C.Targeting{ pick = "self" }, id = 208769001 }, C.RemoveBuff{ target = C.Targeting{ pick = "self" }, id = 208769002 }, C.RemoveExtraTimer{ key = "shishi" }, function(self, e) megast.Battle:getInstance():updateConditionView() end, C.Say{ color = C.Color.yellow, key = "SHISHI_MESSAGE1", text = "獅子心解除" } } } } })

-- 出典: attack_delay=7（Lua）／獅子心になったとき奥義ゲージ50UP／獅子心のタイマー（60秒）／開始INFO（赤1行・黄3行）
boss:add(C.Start{ C.SetAttackDelay{ 7 }, C.GainSP{ 50 }, C.CreateExtraTimer{ key = "shishi", maxTime = 60, loopLimit = 1, icon = { 26, 11 }, onRound = { C.SetMode{ "normal" } } }, C.Say{ color = C.Color.red, key = "START_MESSAGE1", text = "さあ、戦を始めようか！" }, C.Say{ color = C.Color.yellow, key = "START_MESSAGE2", text = "反射・HP吸収・奥義ゲージ低下耐性" }, C.Say{ color = C.Color.yellow, key = "START_MESSAGE3", text = "炎属性・闇属性ユニットからの被ダメージアップ" }, C.Say{ color = C.Color.yellow, key = "START_MESSAGE4", text = "獅子心：奥義ゲージ上昇量・与ダメージ・CRI率アップ：ブレイクで解除" }, function(self, e) self:addEventListener('takeBreakeDamageValue', function(d, ev) if d._hpTrigActive == true then ev.value = 0 end end) end, C.After{ seconds = 0.5, actions = { function(self, e) megast.Battle:getInstance():updateConditionView() end } }, function(self, e) self._trigSeen = false; self:addEventListener('takeSkill', function(d, ev) if d._trigIdx ~= nil and ev.index == d._trigIdx then d._trigIdx = nil; d._trigSeen = true end end); local function fin(d, ev) if d._trigSeen == true then d._trigSeen = false; d._hpTrigActive = false; d._tdvWindow = false; for _, id in ipairs({ 208769011, 208769012, 208769013, 208769014 }) do (C.RemoveBuff{ target = C.Targeting{ pick = 'self' }, id = id })(d, ev) end end end; self:addEventListener('takeAttack', fin); self:addEventListener('takeIdle', fin); self:addEventListener('takeBack', fin) end })

-- 出典: 獅子心はブレイクすると解ける／HP0% は発動から撃ち終わるまでブレイク不可
boss:add(C.Break{ lockWhileInvincible = true, onBreak = { C.SetMode{ "normal" } } })

-- 出典: HP20%トリガー中（発動から撃ち終わるまで）TakeDamageValue×0.05
boss:add(C.Defense{
  { mult = 0.05, when = function(self, e) return self._tdvWindow == true end },
  { mult = 1, when = function(self, e) if e.value == nil or e.value <= 0 then return false end; if e.enemy ~= nil and e.enemy:getTeamUnitCondition():findConditionValue(132) ~= 0 then return false end; local tc = self.unit:getTeamUnitCondition(); local c = tc:findConditionWithType(98); if c == nil then return false end; local v = c:getValue(); if v <= 0 then return false end; local a = math.min(v, e.value); c:setValue(v - a); e.value = e.value - a; if v - a <= 0 then c:setIsPassive(false); tc:removeCondition(c) end; return false end },
})

-- 出典: スキル：スキル1 -> スキル2 -> 繰り返し
boss:add(C.Attack{ sets = { { 1 }, { 2 } }, anim = { [1] = "attack1", [2] = "skill1", [3] = "skill2", [4] = "skill3", [5] = "skill5" } })

-- 出典: 奥義：奥義3 -> 奥義4 -> 繰り返し／奥義3発動時（黄）：勇躍の咆哮：一定時間の間、被ダメージ軽減・被ダメージを回復
boss:add(C.Smash{ sets = { { 3 }, { 4 } }, onUse = { [3] = { function(self, e) if self._tdvWindow == true then return end; (C.Say{ color = C.Color.yellow, key = 'SKILL3_MESSAGE1', text = '勇躍の咆哮：一定時間の間、被ダメージ軽減・被ダメージを回復' })(self, e) end } }, anim = { [1] = "attack1", [2] = "skill1", [3] = "skill2", [4] = "skill3", [5] = "skill5" } })

-- 出典: HP0% の予備（ほかの端末から届くダメージで HP0% を飛ばして倒れないように）
boss:add(C.Reraise{ times = 1 })

-- 出典: HP70%：状態異常回復＆真奥義カットインで奥義4（状態異常耐性1000%・獅子心を解く）／HP20%：状態異常回復＆ダメージ無効化（最大HPの20%）＆永続で物理回避率70%アップ＆敵全体の最大HP20%ダウン＆60秒の獅子心＆奥義カットインで奥義3＆addSP=40＆attack_delay=5（TakeDamageValue×0.05・状態異常耐性1000%・ゲージ引き継ぎ）／HP0%：状態異常回復＆獅子心＆クリティカルダメージ30%・与ダメージ50%アップ＆超奥義カットインで奥義5、撃ち終わると戦闘不能（無敵・ブレイク不可・状態異常無効・ゲージ引き継ぎ）。3つともスキップ不可・ブレイク中は明けまで保留
boss:add(C.Phases{
  { at = 70, stop = true, deferWhileSkill = true, deferWhileBreak = true, actions = { C.Say{ color = C.Color.red, key = "HP70_MESSAGE1", text = "人間たちの凱歌を、ここに歌い上げてみせる！" }, C.SetMode{ "normal" }, C.CureStatus{}, function(self, e) self._trigIdx = 4; self._trigSeen = false; self._hpTrigActive = true end, C.AttachBuff{ target = C.Targeting{ pick = "self" }, id = 208769011, type = 112, value = 1000 }, C.AttachBuff{ target = C.Targeting{ pick = "self" }, id = 208769012, type = 113, value = 1000 }, C.UseSkill{ index = 4, cutin = C.Cutin.TrueArts } } },
  { at = 20, stop = true, deferWhileSkill = true, deferWhileBreak = true, actions = { C.CureStatus{}, function(self, e) self._trigIdx = 3; self._trigSeen = false; self._hpTrigActive = true; self._tdvWindow = true end, C.AttachBuff{ target = C.Targeting{ pick = "self" }, id = 208769013, type = 112, value = 1000 }, C.AttachBuff{ target = C.Targeting{ pick = "self" }, id = 208769014, type = 113, value = 1000 }, C.SetMode{ "normal" }, C.SetAttackSPGain{ 40 }, C.SetAttackDelay{ 5 }, C.AttachBuff{ target = C.Targeting{ pick = "self" }, id = 208769003, type = 98, value = 4400000, time = 999999, icon = 24 }, C.AttachBuff{ target = C.Targeting{ pick = "self" }, id = 208769004, type = 31, value = 70, time = 999999, icon = 16, group = -1, script = { id = 2 } }, function(self, e) megast.Battle:getInstance():updateConditionView() end, C.AttachBuff{ target = C.Targeting{ side = "player", pick = "all" }, id = 208769005, type = 2, value = -20, time = 999999, icon = 2, group = -1 }, C.RemoveExtraTimer{ key = "shishi" }, C.CreateExtraTimer{ key = "shishi", maxTime = 60, loopLimit = 1, icon = { 26, 11 }, onRound = { C.SetMode{ "normal" } } }, C.SetMode{ "shishi2" }, C.Say{ color = C.Color.red, key = "HP20_MESSAGE1", text = "轟け、この剣が放つ衝撃よ！" }, C.Say{ color = C.Color.yellow, key = "HP20_MESSAGE2", text = "ダメージ無効化" }, C.Say{ color = C.Color.yellow, key = "SKILL3_MESSAGE1", text = "勇躍の咆哮：一定時間の間、被ダメージ軽減・被ダメージを回復" }, C.Say{ color = C.Color.yellow, key = "HP20_MESSAGE4", text = "獅子心：一定時間の間、奥義ゲージ上昇量・与ダメージ・CRI率アップ：ブレイクで解除" }, C.Say{ color = C.Color.yellow, key = "HP20_MESSAGE3", text = "物理回避率アップ" }, C.Say{ color = C.Color.red, side = "player", key = "HP20_MESSAGE5", text = "パーティの最大HPダウン" }, C.UseSkill{ index = 3, cutin = C.Cutin.Arts, keepGauge = true } } },
  { at = 0.1, stop = true, deferWhileSkill = true, deferWhileBreak = true, actions = { function(self, e) self._reraiseCount = 1 end, C.CureStatus{}, C.AttachBuff{ target = C.Targeting{ pick = "self" }, id = 208769015, type = 112, value = 1000 }, C.AttachBuff{ target = C.Targeting{ pick = "self" }, id = 208769016, type = 113, value = 1000 }, C.RemoveExtraTimer{ key = "shishi" }, C.SetMode{ "shishi2" }, C.AttachBuff{ target = C.Targeting{ pick = "self" }, id = 208769006, type = 17, value = 30, time = 999999, icon = 26, group = -1, script = { id = 22 } }, C.AttachBuff{ target = C.Targeting{ pick = "self" }, id = 208769007, type = 17, value = 50, time = 999999, icon = 26, group = -1 }, function(self, e) megast.Battle:getInstance():updateConditionView() end, C.Say{ color = C.Color.red, key = "HP0_MESSAGE1", text = "今ひとたび刻む…その剣、それこそは！" }, C.Say{ color = C.Color.yellow, key = "HP0_MESSAGE2", text = "獅子心：与ダメージ・CRI率・CRIダメージアップ" }, C.UseSkill{ index = 5, cutin = C.Cutin.SuperArts, invincible = 30, keepGauge = true } } },
})

-- 出典: HP0% の奥義5を撃ち終わったら戦闘不能になる
boss:add(C.SkillFinishWatch{ onSkill = { 5 }, onFinish = { C.Invincible{ seconds = 0 }, C.SetHP{ 0 } } })

-- [データ] 反射耐性100%・奥義ゲージ低下耐性100%・HP吸収耐性100%・炎属性ユニット/闇属性ユニットからの被ダメージ50%アップ（アビリティ 60006700／60022800／60006600／60028400／60028000。skill_relation_master relation_type=4）、燃焼・病気・毒耐性0%・麻痺・氷結・気絶耐性300%・その他200%、HP 22,000,000・防御力 2,500・break_capacity 180,000・damage_drop_sp 18 は本番マスタ側（enemy_master.csv id=2087690）。被ダメUPは Lua 側に入れると二重適用になるため入れない。勝利への一閃の30秒の攻撃力30%アップ（type 13）、勇躍の咆哮の10秒の物理ダメージ30%軽減（type 21・script 2）と受けたダメージ300%回復（type 99・script 92）はデータの技効果（獅子駆ける衝動・永久に遠き勝利の剣は効果の行なし）（マスタ設定・Choreo外）

-- 出典: 戦闘不能時（赤）：王の名折れ…
boss:add(C.Dead{ actions = { C.Say{ color = C.Color.red, key = "DEAD_MESSAGE1", text = "王の名折れ…" } } })

boss:publish()
