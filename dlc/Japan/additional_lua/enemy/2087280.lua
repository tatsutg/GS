-- 自動生成: 草案_プロフェッサー・クロム_EX1～真EX極_1202_V14.md プロフェッサー・クロム【真EX】 → codegen。出典コメントを消さない。穴(TODO)は補足YAMLで埋める。
local C = require('summoner.Choreo')
local boss = C.createEnemyClass{ label = "プロフェッサー・クロム", version = 1.3, id = 2087280 }

-- 出典: ヒットストップ・時止め無効（Lua）
boss:add(C.NoHitStop{})

-- 出典: 奥義ゲージ自然上昇オフ（addSP は AttackSPGain で加算）
boss:add(C.SPGain{ value = 0 })

-- 出典: addSP=15（Lua）。HP70% を踏むと SetAttackSPGain{20}
boss:add(C.AttackSPGain{ value = 15 })

-- 出典: attack_delay=7（Lua）／開始INFO（赤1行・黄2行）
boss:add(C.Start{ C.SetAttackDelay{ 7 }, C.Say{ color = C.Color.red, key = "START_MESSAGE1", text = "貴様は世界の形を知っているか？" }, C.Say{ color = C.Color.yellow, key = "START_MESSAGE2", text = "反射・HP吸収・奥義ゲージ低下耐性" }, C.Say{ color = C.Color.yellow, key = "START_MESSAGE3", text = "炎属性・人族ユニットからの被ダメージアップ" }, function(self, e) self:addEventListener('takeBreakeDamageValue', function(d, ev) if d._hpTrigActive == true then ev.value = 0 end end) end })

-- 出典: 出力（スキル2で1段ずつ・最大3。1段につき攻撃力・防御力10%アップ）／出力超過（10秒・被ダメージ50%アップ。終わると出力0）
boss:add(C.Mode{ initial = "p0", states = { p0 = { onEnter = { C.RemoveBuff{ target = C.Targeting{ pick = "self" }, id = 208728001 }, C.RemoveBuff{ target = C.Targeting{ pick = "self" }, id = 208728002 }, function(self, e) megast.Battle:getInstance():updateConditionView() end } }, p1 = { onEnter = { C.StackBuff{ id = 208728001, type = 13, value = 10, max = 3, icon = 3, group = -1 }, C.StackBuff{ id = 208728002, type = 15, value = 10, max = 3, icon = 5, group = -1 }, C.Say{ color = C.Color.white, key = "CHARGE_MESSAGE1", text = "チャージします" }, C.Say{ color = C.Color.yellow, key = "POWER_MESSAGE1", text = "出力上昇：攻撃力・防御力アップ" } } }, p2 = { onEnter = { C.StackBuff{ id = 208728001, type = 13, value = 10, max = 3, icon = 3, group = -1 }, C.StackBuff{ id = 208728002, type = 15, value = 10, max = 3, icon = 5, group = -1 }, C.Say{ color = C.Color.white, key = "CHARGE_MESSAGE1", text = "チャージします" }, C.Say{ color = C.Color.yellow, key = "POWER_MESSAGE1", text = "出力上昇：攻撃力・防御力アップ" } } }, p3 = { onEnter = { C.StackBuff{ id = 208728001, type = 13, value = 10, max = 3, icon = 3, group = -1 }, C.StackBuff{ id = 208728002, type = 15, value = 10, max = 3, icon = 5, group = -1 }, C.Say{ color = C.Color.white, key = "CHARGE_MESSAGE1", text = "チャージします" }, C.Say{ color = C.Color.yellow, key = "POWER_MESSAGE1", text = "出力上昇：攻撃力・防御力アップ" }, C.Say{ color = C.Color.white, key = "POWER_MESSAGE2", text = "チャージ完了" } } }, p3t = { onEnter = { function(self, e) local c = self.unit:getTeamUnitCondition():findConditionWithID(208728001); local n = (c ~= nil) and c:getNumber() or 0; if n >= 3 then return end; (C.StackBuff{ target = C.Targeting{ pick = 'self' }, id = 208728001, type = 13, value = 10, max = 3, icon = 3, group = -1, stacks = 3 - n })(self, e); (C.StackBuff{ target = C.Targeting{ pick = 'self' }, id = 208728002, type = 15, value = 10, max = 3, icon = 5, group = -1, stacks = 3 - n })(self, e) end, C.Say{ color = C.Color.white, key = "POWER_MESSAGE2", text = "チャージ完了" } } }, overheat = { onEnter = { function(self, e) self._ohSeq = (self._ohSeq or 0) + 1; local s = self._ohSeq; (C.After{ seconds = 10, actions = { function(d, ev) if d._ohSeq == s and d._mode == 'overheat' then (C.SetMode{ 'p0' })(d, ev) end end } })(self, e) end, C.AttachBuff{ target = C.Targeting{ pick = "self" }, id = 208728004, type = 21, value = 50, time = 999999, icon = 139, group = -1 }, function(self, e) megast.Battle:getInstance():updateConditionView() end, C.Say{ color = C.Color.yellow, key = "OVERHEAT_MESSAGE1", text = "出力超過：被ダメージアップ" }, C.Say{ color = C.Color.white, key = "OVERHEAT_MESSAGE3", text = "保証の対象外となる恐れがあります" } }, onExit = { C.RemoveBuff{ target = C.Targeting{ pick = "self" }, id = 208728004 }, function(self, e) megast.Battle:getInstance():updateConditionView() end, C.Say{ color = C.Color.yellow, key = "OVERHEAT_MESSAGE2", text = "出力超過解除" } } } } })

-- 出典: HP30%トリガー中（発動から撃ち終わるまで）TakeDamageValue×0.1
boss:add(C.Defense{
  { mult = 0.1, when = function(self, e) return self._hpTrigActive == true end },
})

-- 出典: スキル：スキル1 -> スキル2 ->(スキル1 or スキル2) -> 繰り返し／スキル2で出力1段アップ
boss:add(C.Attack{ sets = { { 1 }, { 2 }, { 1, 2 } }, onUse = { [2] = { function(self, e) local nx = { p0 = 'p1', p1 = 'p2', p2 = 'p3' }; local m = nx[self._mode]; if m ~= nil then (C.SetMode{ m })(self, e) end end } }, anim = { [1] = "attack1", [2] = "skill1", [3] = "skill2", [4] = "skill3" } })

-- 出典: 奥義：奥義3 -> 奥義4 -> 繰り返し／出力3段の奥義は与ダメージ30%アップ／奥義4発動時（赤/プレイヤー側）：被ダメージアップ
boss:add(C.Smash{ sets = { { 3 }, { 4 } }, onUse = { [3] = { function(self, e) if self._mode == 'p3' or self._mode == 'p3t' then self._powerShot = true; (C.AttachBuff{ target = C.Targeting{ pick = 'self' }, id = 208728003, type = 17, value = 30, time = 999999, icon = 26, group = -1 })(self, e); megast.Battle:getInstance():updateConditionView() end end }, [4] = { function(self, e) if self._mode == 'p3' or self._mode == 'p3t' then self._powerShot = true; (C.AttachBuff{ target = C.Targeting{ pick = 'self' }, id = 208728003, type = 17, value = 30, time = 999999, icon = 26, group = -1 })(self, e); megast.Battle:getInstance():updateConditionView() end end, C.Say{ color = C.Color.red, side = "player", key = "SKILL4_MESSAGE1", text = "被ダメージアップ" } } }, anim = { [1] = "attack1", [2] = "skill1", [3] = "skill2", [4] = "skill3" } })

-- 出典: 出力3段の奥義を撃ち終わると出力超過になる
boss:add(C.SkillFinishWatch{ onSkill = { 3, 4 }, onFinish = { function(self, e) if not self._powerShot then return end; self._powerShot = false; (C.RemoveBuff{ target = C.Targeting{ pick = 'self' }, id = 208728003 })(self, e); (C.SetMode{ 'overheat' })(self, e) end } })

-- 出典: HP70%：状態異常回復＆奥義カットインで奥義3＆addSP=20（ブレイクスルー・撃ち終わるまで状態異常耐性1000%）／HP30%：状態異常回復＆出力3段＆真奥義カットインで奥義4＆attack_delay=5（スキップ不可・ブレイク中は明けまで保留・TakeDamageValue×0.1・状態異常耐性1000%・ゲージ引き継ぎ）
boss:add(C.Phases{
  { at = 70, stop = true, breakthrough = true, actions = { function(self, e) local u = self.unit; if u.m_breaktime ~= nil and u.m_breaktime > 0 then return end; (C.CureStatus{})(self, e); self._hp70Pending = true; self._hp70Active = true; (C.AttachBuff{ target = C.Targeting{ pick = 'self' }, id = 208728013, type = 112, value = 1000 })(self, e); (C.AttachBuff{ target = C.Targeting{ pick = 'self' }, id = 208728014, type = 113, value = 1000 })(self, e); (C.UseSkill{ index = 3, cutin = C.Cutin.Arts })(self, e); (C.SetAttackSPGain{ 20 })(self, e); (C.Say{ color = C.Color.red, key = 'HP70_MESSAGE1', text = '兵装更新申請…' })(self, e); (C.Say{ color = C.Color.white, key = 'HP70_MESSAGE3', text = 'アップデート完了' })(self, e); (C.Say{ color = C.Color.yellow, key = 'HP70_MESSAGE2', text = '奥義ゲージ上昇量アップ' })(self, e) end } },
  { at = 30, stop = true, deferWhileSkill = true, deferWhileBreak = true, actions = { C.CureStatus{}, function(self, e) self._hpTrigPending = true; self._hpTrigActive = true end, C.AttachBuff{ target = C.Targeting{ pick = "self" }, id = 208728011, type = 112, value = 1000 }, C.AttachBuff{ target = C.Targeting{ pick = "self" }, id = 208728012, type = 113, value = 1000 }, C.SetMode{ "p3t" }, C.SetAttackDelay{ 5 }, C.UseSkill{ index = 4, cutin = C.Cutin.TrueArts, keepGauge = true }, C.Say{ color = C.Color.red, key = "HP30_MESSAGE1", text = "昔とった杵柄よ" }, C.Say{ color = C.Color.white, key = "HP30_MESSAGE3", text = "同期します" }, C.Say{ color = C.Color.yellow, key = "HP30_MESSAGE2", text = "行動速度アップ" } } },
})

-- 出典: HP70% の奥義3を撃ち終わったら状態異常耐性1000% を外す
boss:add(C.SkillFinishWatch{ arm = "_hp70Pending", active = "_hp70Active", onFinish = { C.RemoveBuff{ target = C.Targeting{ pick = "self" }, id = 208728013 }, C.RemoveBuff{ target = C.Targeting{ pick = "self" }, id = 208728014 } } })

-- 出典: HP30% の奥義4を撃ち終わったら窓を閉じる（TakeDamageValue×0.1・状態異常耐性1000% を外す）
boss:add(C.SkillFinishWatch{ arm = "_hpTrigPending", active = "_hpTrigActive", onFinish = { C.RemoveBuff{ target = C.Targeting{ pick = "self" }, id = 208728011 }, C.RemoveBuff{ target = C.Targeting{ pick = "self" }, id = 208728012 } } })

-- [データ] 反射耐性100%・奥義ゲージ低下耐性100%・HP吸収耐性100%・人族ユニット/炎属性ユニットからの被ダメージ50%アップ（アビリティ 60006700／60022800／60006600／60030000／60028400。skill_relation_master relation_type=4 に登録済み）、燃焼・病気・毒・暗闇耐性0%・麻痺耐性10%・氷結・気絶耐性80%・その他200%、HP 11,000,000・防御力 2,000・break_capacity 150,000・damage_drop_sp 20 は本番マスタ側（enemy_master.csv id=2087280）。被ダメUPは Lua 側に入れると二重適用になるため入れない。アップデートシーケンスの自身の奥義ゲージ10アップ、穿鋼破の麻痺（30%・5秒）、双覇玉震の敵の被ダメージ30%アップ（20秒）はデータの技効果（マスタ設定・Choreo外）

-- 出典: 戦闘不能時（赤）：後悔など…ない…それは……捨てた……
boss:add(C.Dead{ actions = { C.Say{ color = C.Color.red, key = "DEAD_MESSAGE1", text = "後悔など…ない…それは……捨てた……" } } })

boss:publish()
