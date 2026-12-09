-- 自動生成: 草案_聖女イリス_EX1～真EX極_1124_V1.md 聖女イリス【真EX・極】 → codegen。出典コメントを消さない。穴(TODO)は補足YAMLで埋める。
local C = require('summoner.Choreo')
local boss = C.createEnemyClass{ label = "聖女イリス", version = 1.3, id = 3905029 }

-- 出典: ヒットストップ・時止め無効（Lua）
boss:add(C.NoHitStop{})

-- 出典: 奥義ゲージ自然上昇オフ（addSP は AttackSPGain で加算）
boss:add(C.SPGain{ value = 0 })

-- 出典: addSP=20（Lua）。HP70% を踏むと SetAttackSPGain{30}
boss:add(C.AttackSPGain{ value = 20 })

-- 出典: unit/104417412.lua run: START（奥義5 オメガ・ジェネシスの木と紋章の演出）
boss:add(C.Timeline{ START = { function(self, e) local u = (e ~= nil and e.unit) or self.unit; local flip = not u:getisPlayer(); local t = u:addOrbitSystem('skill5_tree_Lv1', 0); if t ~= nil then t:setHitStopSync(true); t:setAutoZOrder(false); t:setZOrder(97); if flip then t:getSkeleton():setScaleX(-1) end end; local s = u:addOrbitSystem('skill5_EF_symbol_main8_Humans', 0); if s ~= nil then s:setDefaultPosition(u:getPositionX(), u:getPositionY()); s:setHitStopSync(true); if flip then s:getSkeleton():setScaleX(-1) end end end } })

-- 出典: attack_delay=7（Lua）／開始INFO（黄3行）
boss:add(C.Start{ C.SetAttackDelay{ 7 }, C.Say{ color = C.Color.yellow, key = "START_MESSAGE1", text = "私も、戦う。持てるすべての力を使って" }, C.Say{ color = C.Color.yellow, key = "START_MESSAGE2", text = "反射・HP吸収・奥義ゲージ低下耐性" }, C.Say{ color = C.Color.yellow, key = "START_MESSAGE3", text = "光属性・樹属性ユニットからの被ダメージアップ" }, function(self, e) self:addEventListener('takeBreakeDamageValue', function(d, ev) if d._hpTrigActive == true then ev.value = 0 end end) end })

-- 出典: 聖域が消えたとき（黄）：聖域解除
boss:add(C.OnStatus{ key = "sanctuary", types = { 98 }, onEnd = { C.Say{ color = C.Color.yellow, key = "SANCTUARY_MESSAGE1", text = "聖域解除" } } })

-- 出典: HP50%トリガー中（発動から撃ち終わるまで）TakeDamageValue×0.05
boss:add(C.Defense{
  { mult = 0.05, when = function(self, e) return self._hpTrigActive == true end },
})

-- 出典: スキル：スキル1 -> スキル2 -> （スキル1 or スキル2） -> 繰り返し
boss:add(C.Attack{ sets = { { 1 }, { 2 }, { 1, 2 } }, anim = { [1] = "attack1", [2] = "skill1", [3] = "skill2", [4] = "skill3", [5] = "skill5" } })

-- 出典: 奥義：奥義3 -> 奥義4 -> 繰り返し／奥義3で聖域（データ）と、ヒットに関係なく永続で敵全体の魔法耐性15%ダウン（最大5）／奥義4のたびに与ダメージ30%アップ（最大5）
boss:add(C.Smash{ sets = { { 3 }, { 4 } }, onUse = { [3] = { C.Say{ color = C.Color.yellow, key = "SKILL3_MESSAGE1", text = "聖域：一定量のダメージを無効化" }, C.StackDebuff{ id = 390502904, type = 21, value = 15, max = 5, icon = 175, group = -1, script = { id = 3 } }, C.Say{ color = C.Color.red, side = "player", key = "SKILL3_MESSAGE2", text = "魔法耐性ダウン" } }, [4] = { C.StackBuff{ id = 390502905, type = 17, value = 30, max = 5, icon = 26 }, C.Say{ color = C.Color.yellow, key = "SKILL4_MESSAGE1", text = "与ダメージアップ" }, C.Say{ color = C.Color.red, side = "player", key = "SKILL4_MESSAGE2", text = "奥義ゲージダウン" } } }, anim = { [1] = "attack1", [2] = "skill1", [3] = "skill2", [4] = "skill3", [5] = "skill5" } })

-- 出典: HP70%：奥義カットインで奥義3＆addSP=30（ブレイクスルー）／HP50%：状態異常回復＆真奥義カットインで奥義4（スキップ不可・TakeDamageValue×0.05・状態異常耐性1000%・ゲージ引き継ぎ）／HP20%：状態異常回復＆超奥義カットインで奥義5＆attack_delay=5（スキップ不可・無敵・ゲージ引き継ぎ）
boss:add(C.Phases{
  { at = 70, stop = true, breakthrough = true, actions = { function(self, e) local u = self.unit; if u.m_breaktime ~= nil and u.m_breaktime > 0 then return end; (C.UseSkill{ index = 3, cutin = C.Cutin.Arts })(self, e); (C.SetAttackSPGain{ 30 })(self, e); (C.Say{ color = C.Color.yellow, key = 'HP70_MESSAGE1', text = '星の光よ――我が力となれ' })(self, e); (C.Say{ color = C.Color.yellow, key = 'HP70_MESSAGE2', text = '奥義ゲージ上昇量アップ' })(self, e) end } },
  { at = 50, stop = true, deferWhileSkill = true, deferWhileBreak = true, actions = { C.CureStatus{}, function(self, e) self._hpTrigPending = true; self._hpTrigActive = true end, C.AttachBuff{ target = C.Targeting{ pick = "self" }, id = 390502911, type = 112, value = 1000 }, C.AttachBuff{ target = C.Targeting{ pick = "self" }, id = 390502912, type = 113, value = 1000 }, C.UseSkill{ index = 4, cutin = C.Cutin.TrueArts, keepGauge = true }, C.Say{ color = C.Color.yellow, key = "HP50_MESSAGE1", text = "うつろう記憶よ――結び、連なり、穿て" } } },
  { at = 20, stop = true, deferWhileSkill = true, deferWhileBreak = true, actions = { C.CureStatus{}, function(self, e) self._hpTrigPending = true; self._hpTrigActive = true end, C.SetAttackDelay{ 5 }, C.UseSkill{ index = 5, cutin = C.Cutin.SuperArts, invincible = 30, keepGauge = true }, C.Say{ color = C.Color.yellow, key = "HP20_MESSAGE1", text = "世界樹――起動 イリスが命ずる" }, C.Say{ color = C.Color.yellow, key = "HP20_MESSAGE2", text = "行動速度アップ" } } },
})

-- 出典: HP50% の奥義4・HP20% の奥義5を撃ち終わったら窓を閉じる（TakeDamageValue×0.05・状態異常耐性1000%・無敵を外す）
boss:add(C.SkillFinishWatch{ arm = "_hpTrigPending", active = "_hpTrigActive", onFinish = { C.Invincible{ seconds = 0 }, C.RemoveBuff{ id = 390502911 }, C.RemoveBuff{ id = 390502912 } } })

-- 出典: 戦闘不能時（黄）：まだ…だめっ…！
boss:add(C.Dead{ actions = { C.Say{ color = C.Color.yellow, key = "DEAD_MESSAGE1", text = "まだ…だめっ…！" } } })

-- [データ] 反射耐性100%・奥義ゲージ低下耐性100%・HP吸収耐性100%・光属性ユニット/樹属性ユニットからの被ダメージ50%アップ（アビリティ 60006700／60022800／60006600／60028600／60028500。skill_relation_master relation_type=4 に未登録）、燃焼・病気・毒・暗闇耐性0%・麻痺・氷結・気絶耐性300%・その他200%、HP 25,000,000・防御力 2,500・break_capacity 200,000・damage_drop_sp 18 は本番マスタ側（enemy_master.csv id=3905029。⚠ いまは仮の値）。被ダメUPは Lua 側に入れると二重適用になるため入れない。ブライト・シグニチャーの自身の奥義ゲージ10アップ、テラ・シャイニングの自己回復10%と聖域（自分対象 type 98・合計3,750,000・20秒）、エーテル・エンコードのヒットに関係なく敵全体の奥義ゲージ100ダウン（type 124・target 3・値100）、オメガ・ジェネシスの自身の奥義ゲージ100アップはデータの技効果（マスタ設定・Choreo外）

boss:publish()
