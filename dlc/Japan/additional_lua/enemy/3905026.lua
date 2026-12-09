-- 自動生成: 草案_聖女イリス_EX1～真EX極_1124_V1.md 聖女イリス【真EX】 → codegen。出典コメントを消さない。穴(TODO)は補足YAMLで埋める。
local C = require('summoner.Choreo')
local boss = C.createEnemyClass{ label = "聖女イリス", version = 1.3, id = 3905026 }

-- 出典: ヒットストップ・時止め無効（Lua）
boss:add(C.NoHitStop{})

-- 出典: 奥義ゲージ自然上昇オフ（addSP は AttackSPGain で加算）
boss:add(C.SPGain{ value = 0 })

-- 出典: addSP=10（Lua）。HP70% を踏むと SetAttackSPGain{20}
boss:add(C.AttackSPGain{ value = 10 })

-- 出典: attack_delay=12（Lua）／開始INFO（黄3行）
boss:add(C.Start{ C.SetAttackDelay{ 12 }, C.Say{ color = C.Color.yellow, key = "START_MESSAGE1", text = "私も、戦う。持てるすべての力を使って" }, C.Say{ color = C.Color.yellow, key = "START_MESSAGE2", text = "反射・HP吸収・奥義ゲージ低下耐性" }, C.Say{ color = C.Color.yellow, key = "START_MESSAGE3", text = "光属性・樹属性ユニットからの被ダメージアップ" }, function(self, e) self:addEventListener('takeBreakeDamageValue', function(d, ev) if d._hpTrigActive == true then ev.value = 0 end end) end })

-- 出典: 聖域が消えたとき（黄）：聖域解除
boss:add(C.OnStatus{ key = "sanctuary", types = { 98 }, onEnd = { C.Say{ color = C.Color.yellow, key = "SANCTUARY_MESSAGE1", text = "聖域解除" } } })

-- 出典: HP30%トリガー中（発動から撃ち終わるまで）TakeDamageValue×0.1
boss:add(C.Defense{
  { mult = 0.1, when = function(self, e) return self._hpTrigActive == true end },
})

-- 出典: スキル：スキル1 -> スキル2 -> （スキル1 or スキル2） -> 繰り返し
boss:add(C.Attack{ sets = { { 1 }, { 2 }, { 1, 2 } }, anim = { [1] = "attack1", [2] = "skill1", [3] = "skill2", [4] = "skill3" } })

-- 出典: 奥義：奥義3 -> 奥義4 -> 繰り返し／奥義3で聖域（データ）／奥義4のたびに与ダメージ10%アップ（最大5）
boss:add(C.Smash{ sets = { { 3 }, { 4 } }, onUse = { [3] = { C.Say{ color = C.Color.yellow, key = "SKILL3_MESSAGE1", text = "聖域：一定量のダメージを無効化" } }, [4] = { C.StackBuff{ id = 390502601, type = 17, value = 10, max = 5, icon = 26 }, C.Say{ color = C.Color.yellow, key = "SKILL4_MESSAGE1", text = "与ダメージアップ" }, C.Say{ color = C.Color.red, side = "player", key = "SKILL4_MESSAGE2", text = "奥義ゲージダウン" } } }, anim = { [1] = "attack1", [2] = "skill1", [3] = "skill2", [4] = "skill3" } })

-- 出典: HP70%：奥義カットインで奥義3＆addSP=20（ブレイクスルー）／HP30%：状態異常回復＆真奥義カットインで奥義4＆attack_delay=8（スキップ不可・TakeDamageValue×0.1・状態異常耐性1000%・ゲージ引き継ぎ）
boss:add(C.Phases{
  { at = 70, stop = true, breakthrough = true, actions = { function(self, e) local u = self.unit; if u.m_breaktime ~= nil and u.m_breaktime > 0 then return end; (C.UseSkill{ index = 3, cutin = C.Cutin.Arts })(self, e); (C.SetAttackSPGain{ 20 })(self, e); (C.Say{ color = C.Color.yellow, key = 'HP70_MESSAGE1', text = '星の光よ――我が力となれ' })(self, e); (C.Say{ color = C.Color.yellow, key = 'HP70_MESSAGE2', text = '奥義ゲージ上昇量アップ' })(self, e) end } },
  { at = 30, stop = true, deferWhileSkill = true, deferWhileBreak = true, actions = { C.CureStatus{}, function(self, e) self._hpTrigPending = true; self._hpTrigActive = true end, C.AttachBuff{ target = C.Targeting{ pick = "self" }, id = 390502611, type = 112, value = 1000 }, C.AttachBuff{ target = C.Targeting{ pick = "self" }, id = 390502612, type = 113, value = 1000 }, C.SetAttackDelay{ 8 }, C.UseSkill{ index = 4, cutin = C.Cutin.TrueArts, keepGauge = true }, C.Say{ color = C.Color.yellow, key = "HP30_MESSAGE1", text = "うつろう記憶よ――結び、連なり、穿て" }, C.Say{ color = C.Color.yellow, key = "HP30_MESSAGE2", text = "行動速度アップ" } } },
})

-- 出典: HP30% の奥義4を撃ち終わったら窓を閉じる（TakeDamageValue×0.1・状態異常耐性1000%を外す）
boss:add(C.SkillFinishWatch{ arm = "_hpTrigPending", active = "_hpTrigActive", onFinish = { C.RemoveBuff{ id = 390502611 }, C.RemoveBuff{ id = 390502612 } } })

-- 出典: 戦闘不能時（黄）：まだ…だめっ…！
boss:add(C.Dead{ actions = { C.Say{ color = C.Color.yellow, key = "DEAD_MESSAGE1", text = "まだ…だめっ…！" } } })

-- [データ] 反射耐性100%・奥義ゲージ低下耐性100%・HP吸収耐性100%・光属性ユニット/樹属性ユニットからの被ダメージ50%アップ（アビリティ 60006700／60022800／60006600／60028600／60028500。skill_relation_master relation_type=4 に未登録）、燃焼・病気・毒・暗闇耐性0%・麻痺・氷結・気絶耐性80%・その他200%、HP 10,000,000・防御力 2,000・break_capacity 150,000・damage_drop_sp 20 は本番マスタ側（enemy_master.csv id=3905026。⚠ いまは仮の値）。被ダメUPは Lua 側に入れると二重適用になるため入れない。ブライト・シグニチャーの自身の奥義ゲージ10アップ、テラ・シャイニングの自己回復5%と聖域（自分対象 type 98・合計1,000,000・20秒）、エーテル・エンコードのヒットに関係なく敵全体の奥義ゲージ50ダウン（type 124・target 3・値50）はデータの技効果（マスタ設定・Choreo外）

boss:publish()
