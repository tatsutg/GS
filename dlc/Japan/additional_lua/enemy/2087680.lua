-- 自動生成: 草案_Fateコラボ前編_アサシン・セイバー_EX1～真EX極_1217_V15.md セイバー（Fake）【真EX】 → codegen。出典コメントを消さない。穴(TODO)は補足YAMLで埋める。
local C = require('summoner.Choreo')
local boss = C.createEnemyClass{ label = "セイバー（Fake）", version = 2.5, id = 2087680 }

-- 出典: ヒットストップ・時止め無効（Lua）
boss:add(C.NoHitStop{})

-- 出典: 奥義ゲージ自然上昇オフ（addSP は AttackSPGain で加算）
boss:add(C.SPGain{ value = 0 })

-- 出典: addSP=15（Lua）。獅子心の間は＋15（SetAttackSPGain{ add }）
boss:add(C.AttackSPGain{ value = 15 })

-- 出典: CreateExtraTimer を使うためのマネージャ宣言（⚠ これが無いと onRound が配線されない）
boss:add(C.ExtraTimer{})

-- 出典: 獅子心（戦闘開始から60秒。addSP＋15・与ダメージ20%アップ・クリティカル率15%アップ。60秒・HP70%・ブレイクで解除）
boss:add(C.Mode{ initial = "shishi", states = { normal = {  }, shishi = { onEnter = { C.SetAttackSPGain{ add = 15 }, C.AttachBuff{ target = C.Targeting{ pick = "self" }, id = 208768001, type = 17, value = 20, time = 999999, icon = 26, group = -1 }, C.AttachBuff{ target = C.Targeting{ pick = "self" }, id = 208768002, type = 22, value = 15, time = 999999, icon = 11, group = -1 }, function(self, e) megast.Battle:getInstance():updateConditionView() end }, onExit = { C.SetAttackSPGain{ add = -15 }, C.RemoveBuff{ target = C.Targeting{ pick = "self" }, id = 208768001 }, C.RemoveBuff{ target = C.Targeting{ pick = "self" }, id = 208768002 }, C.RemoveExtraTimer{ key = "shishi" }, function(self, e) megast.Battle:getInstance():updateConditionView() end, C.Say{ color = C.Color.yellow, key = "SHISHI_MESSAGE1", text = "獅子心解除" } } } } })

-- 出典: attack_delay=6（Lua）／獅子心になったとき奥義ゲージ50UP／獅子心のタイマー（60秒）／開始INFO（赤1行・黄3行）
boss:add(C.Start{ C.SetAttackDelay{ 6 }, C.GainSP{ 50 }, C.CreateExtraTimer{ key = "shishi", maxTime = 60, loopLimit = 1, icon = { 26, 11 }, onRound = { C.SetMode{ "normal" } } }, C.Say{ color = C.Color.red, key = "START_MESSAGE1", text = "さあ、戦を始めようか！" }, C.Say{ color = C.Color.yellow, key = "START_MESSAGE2", text = "反射・HP吸収・奥義ゲージ低下耐性" }, C.Say{ color = C.Color.yellow, key = "START_MESSAGE3", text = "炎属性・闇属性ユニットからの被ダメージアップ" }, C.Say{ color = C.Color.yellow, key = "START_MESSAGE4", text = "獅子心：奥義ゲージ上昇量・与ダメージ・CRI率アップ：ブレイクで解除" }, function(self, e) self:addEventListener('takeBreakeDamageValue', function(d, ev) if d._hpTrigActive == true then ev.value = 0 end end) end, C.After{ seconds = 0.5, actions = { function(self, e) megast.Battle:getInstance():updateConditionView() end } }, function(self, e) self._hp70Seen = false; self:addEventListener('takeSkill', function(d, ev) if d._hp70Active == true and ev.index == 4 then d._hp70Seen = true end end); local function fin(d, ev) if d._hp70Seen == true then d._hp70Seen = false; d._hp70Active = false; (C.RemoveBuff{ target = C.Targeting{ pick = 'self' }, id = 208768013 })(d, ev); (C.RemoveBuff{ target = C.Targeting{ pick = 'self' }, id = 208768014 })(d, ev) end end; self:addEventListener('takeAttack', fin); self:addEventListener('takeIdle', fin); self:addEventListener('takeBack', fin) end })

-- 出典: 獅子心はブレイクすると解ける
boss:add(C.Break{ onBreak = { C.SetMode{ "normal" } } })

-- 出典: HP30%トリガー中（発動から撃ち終わるまで）TakeDamageValue×0.1
boss:add(C.Defense{
  { mult = 0.1, when = function(self, e) return self._hpTrigActive == true end },
})

-- 出典: スキル：スキル1 -> スキル2 -> 繰り返し
boss:add(C.Attack{ sets = { { 1 }, { 2 } }, anim = { [1] = "attack1", [2] = "skill1", [3] = "skill2", [4] = "skill3", [5] = "skill5" } })

-- 出典: 奥義：奥義3 -> 奥義4 -> 繰り返し／奥義3発動時（黄）：勇躍の咆哮：一定時間の間、被ダメージ軽減・被ダメージを回復／奥義4発動時（黄）：攻撃力アップ／奥義5発動時（黄）：与ダメージアップ
boss:add(C.Smash{ sets = { { 3 }, { 4 } }, onUse = { [3] = { C.Say{ color = C.Color.yellow, key = "SKILL3_MESSAGE1", text = "勇躍の咆哮：一定時間の間、被ダメージ軽減・被ダメージを回復" } }, [4] = { C.Say{ color = C.Color.yellow, key = "SKILL4_MESSAGE1", text = "攻撃力アップ" } }, [5] = { C.Say{ color = C.Color.yellow, key = "SKILL5_MESSAGE1", text = "与ダメージアップ" } } }, anim = { [1] = "attack1", [2] = "skill1", [3] = "skill2", [4] = "skill3", [5] = "skill5" } })

-- 出典: HP70%：状態異常回復＆奥義カットインで奥義4＆attack_delay=5（ブレイクスルー・撃ち終わるまで状態異常耐性1000%・獅子心を解く）／HP30%：状態異常回復＆永続で物理回避率30%アップ＆超奥義カットインで奥義5（スキップ不可・ブレイク中は明けまで保留・TakeDamageValue×0.1・状態異常耐性1000%・ゲージ引き継ぎ）
boss:add(C.Phases{
  { at = 70, stop = true, breakthrough = true, actions = { function(self, e) local u = self.unit; if u.m_breaktime ~= nil and u.m_breaktime > 0 then return end; (C.Say{ color = C.Color.red, key = 'HP70_MESSAGE1', text = '人間たちの凱歌を、ここに歌い上げてみせる！' })(self, e); (C.Say{ color = C.Color.yellow, key = 'HP70_MESSAGE2', text = '行動速度アップ' })(self, e); (C.SetMode{ 'normal' })(self, e); (C.CureStatus{})(self, e); self._hp70Active = true; self._hp70Seen = false; (C.AttachBuff{ target = C.Targeting{ pick = 'self' }, id = 208768013, type = 112, value = 1000 })(self, e); (C.AttachBuff{ target = C.Targeting{ pick = 'self' }, id = 208768014, type = 113, value = 1000 })(self, e); (C.UseSkill{ index = 4, cutin = C.Cutin.Arts })(self, e); (C.SetAttackDelay{ 5 })(self, e) end } },
  { at = 30, stop = true, deferWhileSkill = true, deferWhileBreak = true, actions = { C.CureStatus{}, function(self, e) self._hpTrigActive = true end, C.AttachBuff{ target = C.Targeting{ pick = "self" }, id = 208768011, type = 112, value = 1000 }, C.AttachBuff{ target = C.Targeting{ pick = "self" }, id = 208768012, type = 113, value = 1000 }, C.AttachBuff{ target = C.Targeting{ pick = "self" }, id = 208768003, type = 31, value = 30, time = 999999, icon = 16, group = -1, script = { id = 2 } }, function(self, e) megast.Battle:getInstance():updateConditionView() end, C.UseSkill{ index = 5, cutin = C.Cutin.SuperArts, keepGauge = true }, C.Say{ color = C.Color.red, key = "HP30_MESSAGE1", text = "今ひとたび刻む…その剣、それこそは！" }, C.Say{ color = C.Color.yellow, key = "HP30_MESSAGE2", text = "物理回避率アップ" } } },
})

-- 出典: HP30% の奥義5を撃ち終わったら窓を閉じる（TakeDamageValue×0.1・状態異常耐性1000% を外す）
boss:add(C.SkillFinishWatch{ onSkill = { 5 }, active = "_hpTrigActive", onFinish = { C.RemoveBuff{ target = C.Targeting{ pick = "self" }, id = 208768011 }, C.RemoveBuff{ target = C.Targeting{ pick = "self" }, id = 208768012 } } })

-- [データ] 反射耐性100%・奥義ゲージ低下耐性100%・HP吸収耐性100%・炎属性ユニット/闇属性ユニットからの被ダメージ50%アップ（アビリティ 60006700／60022800／60006600／60028400／60028000。skill_relation_master relation_type=4）、燃焼・病気・毒・暗闇耐性0%・麻痺・氷結・気絶耐性80%・その他200%、HP 15,000,000・防御力 2,000・break_capacity 150,000・damage_drop_sp 20 は本番マスタ側（enemy_master.csv id=2087680）。被ダメUPは Lua 側に入れると二重適用になるため入れない。勝利への一閃の自身の奥義ゲージ20アップ、勇躍の咆哮の20秒の物理ダメージ30%軽減（type 21・script 2）と10秒の受けたダメージ100%回復（type 99・script 92）、獅子駆ける衝動の30秒の攻撃力30%アップ（type 13）、永久に遠き勝利の剣の60秒の与ダメージ30%アップ（type 17）はデータの技効果（マスタ設定・Choreo外）

-- 出典: 戦闘不能時（赤）：王の名折れ…
boss:add(C.Dead{ actions = { C.Say{ color = C.Color.red, key = "DEAD_MESSAGE1", text = "王の名折れ…" } } })

boss:publish()
