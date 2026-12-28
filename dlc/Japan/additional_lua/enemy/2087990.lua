-- 自動生成: 草案_Fateコラボ中編_ランサー・アーチャー_EX1～真EX極 アーチャー（Fake）【真EX・極】 → codegen。出典コメントを消さない。穴(TODO)は補足YAMLで埋める。
local C = require('summoner.Choreo')
local boss = C.createEnemyClass{ label = "アーチャー（Fake）", version = 2.5, id = 2087990 }

-- 出典: ヒットストップ・時止め無効（Lua）
boss:add(C.NoHitStop{})

-- 出典: 奥義ゲージ自然上昇オフ（addSP は AttackSPGain で加算）
boss:add(C.SPGain{ value = 0 })

-- 出典: addSP=25（Lua）
boss:add(C.AttackSPGain{ value = 25 })

-- 出典: 慢心：防御力300%アップ＆被ダメージ軽減（80%→50%）＆HP50%以下のユニットへの与ダメージアップ（50%→80%）。奥義を6回使うと解ける。HP20%で捨てる（与ダメージ120%アップだけ残る）
boss:add(C.Mode{ initial = "prideA", states = { prideA = { onEnter = { C.AttachBuff{ target = C.Targeting{ pick = "self" }, id = 208799002, type = 21, value = -80, time = 999999, icon = 20, group = -1 }, C.AttachBuff{ target = C.Targeting{ pick = "self" }, id = 208799003, type = 17, value = 50, time = 999999, icon = 26, group = -1, script = { id = 51, v1 = 50 } } } }, prideB = { onEnter = { C.AttachBuff{ target = C.Targeting{ pick = "self" }, id = 208799002, type = 21, value = -50, time = 999999, icon = 20, group = -1 }, C.AttachBuff{ target = C.Targeting{ pick = "self" }, id = 208799003, type = 17, value = 80, time = 999999, icon = 26, group = -1, script = { id = 51, v1 = 50 } } } }, freeA = { onEnter = { C.RemoveBuff{ target = C.Targeting{ pick = "self" }, id = 208799002 }, C.RemoveBuff{ target = C.Targeting{ pick = "self" }, id = 208799003 } } }, freeB = { onEnter = { C.RemoveBuff{ target = C.Targeting{ pick = "self" }, id = 208799002 }, C.RemoveBuff{ target = C.Targeting{ pick = "self" }, id = 208799003 } } }, thrown = { onEnter = { C.RemoveBuff{ target = C.Targeting{ pick = "self" }, id = 208799001 }, C.RemoveBuff{ target = C.Targeting{ pick = "self" }, id = 208799002 }, C.AttachBuff{ target = C.Targeting{ pick = "self" }, id = 208799003, type = 17, value = 120, time = 999999, icon = 26, group = -1, script = { id = 51, v1 = 50 } } } } } })

-- 出典: 味方の奥義で慢心の残り回数を減らす（つなげた奥義はまとめて1回）／0で「英雄王解除」（黄）
boss:add(C.OnPartySmash{ stack = 208799001, counts = 1, onZero = { C.IfMode{ mode = "prideA", actions = { C.SetMode{ "freeA" } }, otherwise = { C.SetMode{ "freeB" } } }, C.Say{ color = C.Color.yellow, key = "MANSIN_MESSAGE1", text = "英雄王解除" } } })

-- 出典: attack_delay=7（Lua）／慢心の残り6回／開始INFO（黄5行）
boss:add(C.Start{ C.SetAttackDelay{ 7 }, C.StackBuff{ target = C.Targeting{ pick = "self" }, id = 208799001, type = 15, value = 0, offset = 300, stacks = 6, icon = 5, group = -1 }, C.Say{ color = C.Color.yellow, key = "START_MESSAGE1", text = "我を楽しませよ。" }, C.Say{ color = C.Color.yellow, key = "START_MESSAGE2", text = "反射・HP吸収・奥義ゲージ低下耐性" }, C.Say{ color = C.Color.yellow, key = "START_MESSAGE3", text = "光属性・樹属性ユニットからの被ダメージアップ" }, C.Say{ color = C.Color.yellow, key = "START_MESSAGE4", text = "英雄王：防御力アップ・被ダメージ軽減、一定回数の奥義使用で解除" }, C.Say{ color = C.Color.yellow, key = "START_MESSAGE5", text = "英雄王：HP50%以下のユニットへの与ダメージアップ" }, function(self, e) self:addEventListener('takeBreakeDamageValue', function(d, ev) if d.unit:getTeamUnitCondition():findConditionWithID(208799011) ~= nil then ev.value = 0 end end) end, function(self, e)
  self._trigWait = false
  self._trigOn = false
  self:addEventListener('takeSkill', function(d, ev)
    if d._trigWait == true and ev.index == 4 then d._trigWait = false; d._trigOn = true end
  end)
  local function fin(d, ev)
    if d._trigOn ~= true then return end
    d._trigOn = false
    for _, id in ipairs({ 208799011, 208799012 }) do
      (C.RemoveBuff{ target = C.Targeting{ pick = 'self' }, id = id })(d, ev)
    end
  end
  self:addEventListener('takeAttack', fin)
  self:addEventListener('takeIdle', fin)
  self:addEventListener('takeBack', fin)
end })

-- 出典: HP20%は発動から撃ち終わるまでブレイク不可
boss:add(C.Break{ lockWhileInvincible = true })

-- 出典: HP80%・HP50%の発動から奥義4を撃ち終わるまで TakeDamageValue×0.1（208799011 が付いている間）
boss:add(C.Defense{
  { byCount = { [1] = 0.1 }, countStack = 208799011 },
})

-- 出典: スキル：スキル1 -> スキル1 -> スキル2 -> 繰り返し
boss:add(C.Attack{ sets = { { 1 }, { 1 }, { 2 } }, anim = { [1] = "attack1", [2] = "skill1", [3] = "skill2", [4] = "skill3", [5] = "skill5" } })

-- 出典: 奥義：奥義3 -> 奥義4 -> 繰り返し／HP20%以降：奥義3 -> 奥義5 -> 繰り返し／奥義4発動時、慢心が解けていれば残り6で慢心になる
boss:add(C.Smash{ sets = { { 3 }, { 4 } }, byMode = { thrown = { sets = { { 3 }, { 5 } }, restart = true } }, onUse = { [3] = { C.Say{ color = C.Color.red, side = "player", key = "SKILL3_MESSAGE1", text = "物理耐性ダウン" }, C.Say{ color = C.Color.red, side = "player", key = "SKILL3_MESSAGE2", text = "一定確率で麻痺" } }, [4] = { C.IfMode{ mode = { "freeA", "freeB" }, actions = { C.StackBuff{ target = C.Targeting{ pick = "self" }, id = 208799001, type = 15, value = 0, offset = 300, stacks = 6, icon = 5, group = -1 }, C.Say{ color = C.Color.yellow, key = "MANSIN_MESSAGE2", text = "英雄王：一定回数の奥義使用で解除" } } }, C.IfMode{ mode = "freeA", actions = { C.SetMode{ "prideA" } } }, C.IfMode{ mode = "freeB", actions = { C.SetMode{ "prideB" } } }, C.Say{ color = C.Color.red, side = "player", key = "SKILL4_MESSAGE1", text = "装備のCT速度ダウン" } }, [5] = { C.Say{ color = C.Color.yellow, key = "SKILL5_MESSAGE1", text = "天地乖離す開闢の星：ダメージ無効化無効" } } }, anim = { [1] = "attack1", [2] = "skill1", [3] = "skill2", [4] = "skill3", [5] = "skill5" } })

-- 出典: HP80%：状態異常回復＆真奥義カットインで奥義4／HP50%：同じ＋慢心の量を変更＆attack_delay=6／HP20%：慢心を捨てる＆バリア（最大HPの20%）＆超奥義カットインで奥義5＆attack_delay=5（無敵）。3つともスキップ不可・ブレイク中は保留・ゲージ引き継ぎ
boss:add(C.Phases{
  { at = 80, stop = true, deferWhileBreak = true, deferWhileSkill = true, actions = { C.CureStatus{}, C.StackBuff{ target = C.Targeting{ pick = "self" }, id = 208799011, type = 112, value = 1000, max = 1 }, C.AttachBuff{ target = C.Targeting{ pick = "self" }, id = 208799012, type = 113, value = 1000 }, function(self, e) self._trigWait = true; self._trigOn = false end, C.Say{ color = C.Color.yellow, key = "HP80_MESSAGE1", text = "よもや命乞いはすまいな？" }, C.UseSkill{ index = 4, cutin = C.Cutin.TrueArts, keepGauge = true } } },
  { at = 50, stop = true, deferWhileBreak = true, deferWhileSkill = true, deferWhileForced = true, actions = { C.CureStatus{}, C.StackBuff{ target = C.Targeting{ pick = "self" }, id = 208799011, type = 112, value = 1000, max = 1 }, C.AttachBuff{ target = C.Targeting{ pick = "self" }, id = 208799012, type = 113, value = 1000 }, function(self, e) self._trigWait = true; self._trigOn = false end, C.IfMode{ mode = "prideA", actions = { C.SetMode{ "prideB" } }, otherwise = { C.SetMode{ "freeB" } } }, C.SetAttackDelay{ 6 }, C.Say{ color = C.Color.yellow, key = "HP50_MESSAGE1", text = "もっと華美のある悲鳴で我を楽しませよ。" }, C.Say{ color = C.Color.yellow, key = "HP50_MESSAGE2", text = "英雄王：被ダメージ軽減ダウン" }, C.Say{ color = C.Color.yellow, key = "HP50_MESSAGE3", text = "HP50%以下のユニットへの与ダメージアップ" }, C.Say{ color = C.Color.yellow, key = "HP50_MESSAGE4", text = "行動速度アップ" }, C.UseSkill{ index = 4, cutin = C.Cutin.TrueArts, keepGauge = true } } },
  { at = 20, stop = true, deferWhileBreak = true, deferWhileSkill = true, deferWhileForced = true, actions = { C.CureStatus{}, C.SetMode{ "thrown" }, C.AddBarrier{ id = 208799004, hpRate = 0.2, icon = 24 }, C.SetAttackDelay{ 5 }, C.Say{ color = C.Color.yellow, key = "HP20_MESSAGE1", text = "死をもって鎮まるがいい！！" }, C.Say{ color = C.Color.yellow, key = "HP20_MESSAGE2", text = "英雄王：ダメージ無効化" }, C.Say{ color = C.Color.yellow, key = "HP50_MESSAGE3", text = "HP50%以下のユニットへの与ダメージアップ" }, C.Say{ color = C.Color.yellow, key = "HP50_MESSAGE4", text = "行動速度アップ" }, C.UseSkill{ index = 5, cutin = C.Cutin.SuperArts, invincible = 30, keepGauge = true } } },
})

-- 出典: HP20%の奥義5を撃ち終わったら無敵を外す
boss:add(C.SkillFinishWatch{ onSkill = { 5 }, onFinish = { C.Invincible{ seconds = 0 } } })

-- 出典: 戦闘不能時（黄）：興が削がれた…
boss:add(C.Dead{ actions = { C.Say{ color = C.Color.yellow, key = "DEAD_MESSAGE1", text = "興が削がれた…" } } })

boss:publish()
