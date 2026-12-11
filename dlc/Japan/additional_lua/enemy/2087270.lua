-- 自動生成: 草案_プロフェッサー・クロム_EX1～真EX極_1202_V14.md 覚醒ヴァルティー-Lr-【EX2】 → codegen。出典コメントを消さない。穴(TODO)は補足YAMLで埋める。
local C = require('summoner.Choreo')
local boss = C.createEnemyClass{ label = "覚醒ヴァルティー-Lr-", version = 1.2, id = 2087270 }

-- 出典: ヒットストップ・時止め無効（Lua）
boss:add(C.NoHitStop{})

-- 出典: 奥義ゲージ自然上昇オフ（addSP は AttackSPGain で加算）
boss:add(C.SPGain{ value = 0 })

-- 出典: addSP=20（Lua）
boss:add(C.AttackSPGain{ value = 20 })

-- 出典: skill3_PB_3 の runScript_PB：当たりのオービット PB_Hit_3 を出す（奥義4）
boss:add(C.Timeline{ PB = { function(self, e) local u = (e ~= nil and e.unit) or self.unit; local o = u:addOrbitSystem('PB_Hit_3', 0); if o ~= nil then o:setActiveSkill(4) end end } })

-- 出典: attack_delay=8（Lua）／開始INFO（緑1行・黄1行）
boss:add(C.Start{ C.SetAttackDelay{ 8 }, C.Say{ color = C.Color.green, key = "START_MESSAGE1", text = "邪魔をするな" }, C.Say{ color = C.Color.yellow, key = "START_MESSAGE2", text = "反射・奥義ゲージ低下耐性" } })

-- 出典: スキル：スキル1 -> スキル2 -> 繰り返し
boss:add(C.Attack{ sets = { { 1 }, { 2 } }, anim = { [1] = "attack1", [2] = "skill1", [3] = "skill2", [4] = "skill3_PB_3" }, animeff = { [4] = "2-skill3_PB" } })

-- 出典: 奥義：奥義3 -> 奥義3 -> 奥義4 -> 繰り返し／奥義3で1発装填（最大3）／奥義4は装填1発につき与ダメージ20%アップ
boss:add(C.Smash{ sets = { { 3 }, { 3 }, { 4 } }, onUse = { [3] = { C.StackBuff{ id = 208727001, type = 0, value = 0, max = 3, icon = 26, group = -1 }, C.Say{ color = C.Color.yellow, key = "SKILL3_MESSAGE1", text = "装填" } }, [4] = { function(self, e) local c = self.unit:getTeamUnitCondition():findConditionWithID(208727001); local n = (c ~= nil) and c:getNumber() or 0; if n > 0 then (C.AttachBuff{ target = C.Targeting{ pick = 'self' }, id = 208727002, type = 17, value = n * 20, time = 999999, icon = 0, group = -1 })(self, e); megast.Battle:getInstance():updateConditionView() end end, C.Say{ color = C.Color.yellow, key = "SKILL4_MESSAGE1", text = "装填に応じて与ダメージアップ" } } }, anim = { [1] = "attack1", [2] = "skill1", [3] = "skill2", [4] = "skill3_PB_3" }, animeff = { [4] = "2-skill3_PB" } })

-- 出典: 奥義4を撃ち終わったら与ダメージアップを外し、装填を0に戻す
boss:add(C.SkillFinishWatch{ onSkill = { 4 }, onFinish = { C.RemoveBuff{ id = 208727002 }, C.RemoveBuff{ id = 208727001 }, function(self, e) megast.Battle:getInstance():updateConditionView() end } })

-- 出典: 麻痺・氷結・気絶状態になると、装填した弾をすべて落とす（装填が0に戻る）／装填を落としたとき（黄）：装填解除
boss:add(C.OnStatus{ key = "dropBullet", types = { 89, 91, 96 }, actions = { function(self, e) local c = self.unit:getTeamUnitCondition():findConditionWithID(208727001); if c == nil or c:getNumber() <= 0 then return end; (C.RemoveBuff{ target = C.Targeting{ pick = 'self' }, id = 208727001 })(self, e); megast.Battle:getInstance():updateConditionView(); (C.Say{ color = C.Color.yellow, key = 'BULLET_MESSAGE1', text = '装填解除' })(self, e) end } })

-- 出典: HP50%：真奥義カットインで奥義4を発動（スキップ可）
boss:add(C.Phases{
  { at = 50, actions = { C.UseSkill{ index = 4, cutin = C.Cutin.TrueArts }, C.Say{ color = C.Color.green, key = "HP50_MESSAGE1", text = "俺が『裁き』だ" } } },
})

-- 出典: 戦闘不能時（緑）：ふざっ…けんなっ…！
boss:add(C.Dead{ actions = { C.Say{ color = C.Color.green, key = "DEAD_MESSAGE1", text = "ふざっ…けんなっ…！" } } })

-- [データ] 反射耐性100%・奥義ゲージ低下耐性100%（アビリティ 60006700／60022800。skill_relation_master relation_type=4 に登録済み）、麻痺・毒・燃焼・暗闇耐性0%・氷結耐性30%・気絶耐性50%・その他200%、HP 1,600,000・防御力 500・break_capacity 100,000・damage_drop_sp 20 は本番マスタ側（enemy_master.csv id=2087270）。アシッド・ペインの自身の奥義ゲージ10アップはデータの技効果（マスタ設定・Choreo外）

boss:publish()
