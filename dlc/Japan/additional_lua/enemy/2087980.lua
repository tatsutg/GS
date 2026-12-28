-- 自動生成: 草案_Fateコラボ中編_ランサー・アーチャー_EX1～真EX極 アーチャー（Fake）【真EX】 → codegen。出典コメントを消さない。穴(TODO)は補足YAMLで埋める。
local C = require('summoner.Choreo')
local boss = C.createEnemyClass{ label = "アーチャー（Fake）", version = 2.5, id = 2087980 }

-- 出典: ヒットストップ・時止め無効（Lua）
boss:add(C.NoHitStop{})

-- 出典: 奥義ゲージ自然上昇オフ（addSP は AttackSPGain で加算）
boss:add(C.SPGain{ value = 0 })

-- 出典: addSP=20（Lua）
boss:add(C.AttackSPGain{ value = 20 })

-- 出典: 慢心：防御力200%アップ＆HP50%以下のユニットへの与ダメージ30%アップ。奥義を4回使うと解ける
boss:add(C.Mode{ initial = "pride", states = { pride = { onEnter = { C.AttachBuff{ target = C.Targeting{ pick = "self" }, id = 208798002, type = 17, value = 30, time = 999999, icon = 26, group = -1, script = { id = 51, v1 = 50 } }, C.StackBuff{ target = C.Targeting{ pick = "self" }, id = 208798001, type = 15, value = 0, offset = 200, stacks = 4, icon = 5, group = -1 } }, onExit = { C.RemoveBuff{ target = C.Targeting{ pick = "self" }, id = 208798002 } } }, free = {  } } })

-- 出典: 味方の奥義で慢心の残り回数を減らす（つなげた奥義はまとめて1回）／0で「英雄王解除」（黄）
boss:add(C.OnPartySmash{ stack = 208798001, counts = 1, onZero = { C.SetMode{ "free" }, C.Say{ color = C.Color.yellow, key = "MANSIN_MESSAGE1", text = "英雄王解除" } } })

-- 出典: attack_delay=6（Lua）／開始INFO（黄5行）
boss:add(C.Start{ C.SetAttackDelay{ 6 }, C.Say{ color = C.Color.yellow, key = "START_MESSAGE1", text = "我を楽しませよ。" }, C.Say{ color = C.Color.yellow, key = "START_MESSAGE2", text = "反射・HP吸収・奥義ゲージ低下耐性" }, C.Say{ color = C.Color.yellow, key = "START_MESSAGE3", text = "光属性・樹属性ユニットからの被ダメージアップ" }, C.Say{ color = C.Color.yellow, key = "START_MESSAGE4", text = "英雄王：防御力アップ、一定回数の奥義使用で解除" }, C.Say{ color = C.Color.yellow, key = "START_MESSAGE5", text = "英雄王：HP50%以下のユニットへの与ダメージアップ" }, function(self, e) self:addEventListener('takeBreakeDamageValue', function(d, ev) if d.unit:getTeamUnitCondition():findConditionWithID(208798013) ~= nil then ev.value = 0 end end) end, function(self, e)
  self._trigWait = false
  self._trigOn = false
  self:addEventListener('takeSkill', function(d, ev)
    if d._trigWait == true and ev.index == 4 then d._trigWait = false; d._trigOn = true end
  end)
  local function fin(d, ev)
    if d._trigOn ~= true then return end
    d._trigOn = false
    for _, id in ipairs({ 208798011, 208798012 }) do
      (C.RemoveBuff{ target = C.Targeting{ pick = 'self' }, id = id })(d, ev)
    end
  end
  self:addEventListener('takeAttack', fin)
  self:addEventListener('takeIdle', fin)
  self:addEventListener('takeBack', fin)
end })

-- 出典: HP20%の発動から奥義5を撃ち終わるまで TakeDamageValue×0.1（208798013 が付いている間）
boss:add(C.Defense{
  { byCount = { [1] = 0.1 }, countStack = 208798013 },
})

-- 出典: スキル：スキル1 -> スキル1 -> スキル2 -> 繰り返し
boss:add(C.Attack{ sets = { { 1 }, { 1 }, { 2 } }, anim = { [1] = "attack1", [2] = "skill1", [3] = "skill2", [4] = "skill3", [5] = "skill5" } })

-- 出典: 奥義：奥義3 -> 奥義4 -> 繰り返し／奥義4発動時、慢心でなければ慢心になる（最中なら残り回数は戻さない）
boss:add(C.Smash{ sets = { { 3 }, { 4 } }, cutin = { [5] = C.Cutin.SuperArts }, onUse = { [3] = { C.Say{ color = C.Color.red, side = "player", key = "SKILL3_MESSAGE1", text = "物理耐性ダウン" } }, [4] = { C.IfMode{ mode = "free", actions = { C.SetMode{ "pride" }, C.Say{ color = C.Color.yellow, key = "MANSIN_MESSAGE2", text = "英雄王：一定回数の奥義使用で解除" } } }, C.Say{ color = C.Color.red, side = "player", key = "SKILL4_MESSAGE1", text = "装備のCT速度ダウン" } } }, anim = { [1] = "attack1", [2] = "skill1", [3] = "skill2", [4] = "skill3", [5] = "skill5" } })

-- 出典: HP50%：状態異常回復＆真奥義カットインで奥義4＆attack_delay=5（ブレイクスルー・HPはラインで止まらない）／HP20%：状態異常回復＆慢心（残り4に戻す）＆超奥義カットインで奥義5（スキップ不可・ブレイク中は保留）
boss:add(C.Phases{
  { at = 50, breakthrough = true, skipInBreak = true, deferWhileSkill = true, actions = { C.CureStatus{}, C.AttachBuff{ target = C.Targeting{ pick = "self" }, id = 208798011, type = 112, value = 1000 }, C.AttachBuff{ target = C.Targeting{ pick = "self" }, id = 208798012, type = 113, value = 1000 }, function(self, e) self._trigWait = true; self._trigOn = false end, C.SetAttackDelay{ 5 }, C.Say{ color = C.Color.yellow, key = "HP50_MESSAGE1", text = "もっと華美のある悲鳴で我を楽しませよ。" }, C.Say{ color = C.Color.yellow, key = "HP50_MESSAGE2", text = "行動速度アップ" }, C.UseSkill{ index = 4, cutin = C.Cutin.TrueArts } } },
  { at = 20, stop = true, deferWhileBreak = true, deferWhileSkill = true, deferWhileForced = true, actions = { C.CureStatus{}, C.StackBuff{ target = C.Targeting{ pick = "self" }, id = 208798013, type = 112, value = 1000, max = 1 }, C.AttachBuff{ target = C.Targeting{ pick = "self" }, id = 208798014, type = 113, value = 1000 }, C.Say{ color = C.Color.yellow, key = "HP20_MESSAGE1", text = "死をもって鎮まるがいい！！" }, C.IfMode{ mode = "pride", actions = { C.RemoveBuff{ target = C.Targeting{ pick = "self" }, id = 208798001 }, C.StackBuff{ target = C.Targeting{ pick = "self" }, id = 208798001, type = 15, value = 0, offset = 200, stacks = 4, icon = 5, group = -1 } }, otherwise = { C.SetMode{ "pride" } } }, C.Say{ color = C.Color.yellow, key = "MANSIN_MESSAGE2", text = "英雄王：一定回数の奥義使用で解除" }, C.UseSkill{ index = 5, keepGauge = true } } },
})

-- 出典: HP20%の奥義5を撃ち終わったら状態異常耐性・×0.1・怯まないを外す
boss:add(C.SkillFinishWatch{ onSkill = { 5 }, onFinish = { C.RemoveBuff{ target = C.Targeting{ pick = "self" }, id = 208798013 }, C.RemoveBuff{ target = C.Targeting{ pick = "self" }, id = 208798014 } } })

-- 出典: 戦闘不能時（黄）：興が削がれた…
boss:add(C.Dead{ actions = { C.Say{ color = C.Color.yellow, key = "DEAD_MESSAGE1", text = "興が削がれた…" } } })

boss:publish()
