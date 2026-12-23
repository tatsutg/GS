-- 自動生成: spec/サマナーエコーズ36層ギミック.md・spec/series/玉精シリーズ.md（佐々木 2026-12-03） → codegen。出典コメントを消さない。穴(TODO)は補足YAMLで埋める。
local C = require('summoner.Choreo')
local boss = C.createEnemyClass{ label = "サマナーエコーズ36層_炎玉精イグニス", version = 2.8, id = 6036026 }

-- 出典: WAVE 2 から先のボスの既定: ヒットストップ無効
boss:add(C.NoHitStop{})

-- 出典: 小技ごとに奥義ゲージ +30（既定。Spine の addSP は attack1〜4）
boss:add(C.SpineSPGain{ value = 30 })

-- 出典: 開幕の INFO・サブタンクを全部消して消した数 × 5% 最大 HP・被回復量アップ（永続・蘇生では付け直さない）・継続ダメージ（数 = トリガーの数 + 1。生きている味方に保つ）
boss:add(C.Start{ C.SetAttackDelay{ 5 }, C.Say{ color = C.Color.yellow, key = "START_MESSAGE1", text = "反射・HP吸収・奥義ゲージ低下耐性" }, C.Say{ color = C.Color.yellow, key = "START_MESSAGE4", text = "ダメージ無効化無効" }, C.Say{ color = C.Color.yellow, key = "START_MESSAGE2", text = "灯りが3つ点くとブレイジングインパクト" }, C.Say{ color = C.Color.yellow, key = "KILLER_MESSAGE1", text = "精霊族キラーを持たないユニットからのダメージ軽減" }, C.Say{ color = C.Color.yellow, key = "KILLER_MESSAGE2", text = "炎属性キラーを持たないユニットからのダメージ軽減" }, C.BreakSubTank{ count = 99, onBreak = { function(self, e)
  local n = (e ~= nil and e.brokenTanks) or 0
  if n <= 0 then return end
  local v = 5 * n
  C.AttachBuff{ target = C.Targeting{ side = 'player', pick = 'all' }, id = 603602611, type = 2, value = v, time = 999999, icon = 1, group = -1 }(self, e)
  C.AttachBuff{ target = C.Targeting{ side = 'player', pick = 'all' }, id = 603602612, type = 110, value = v, time = 999999, icon = 106, group = -1 }(self, e)
end, C.Say{ side = "player", color = C.Color.yellow, key = "SUBTANK_MESSAGE1", text = "サブライフ消費：最大HP・回復量アップ" } } }, C.Say{ side = "player", color = C.Color.red, key = "START_MESSAGE3", text = "継続ダメージ増加" }, function(self, e)
  self._stDotN = 1
  self._lowHpUp = nil
  self._stDotT = 0
  self._stChain = false
  self._stTrigSP = nil
  self._stTrigSave = nil
  if self._stDotWired then self._stDotKeep(self); return end
  self._stDotWired = true
  self._stDotKeep = function(d)
    local n = d._stDotN or 1
    local team = megast.Battle:getInstance():getTeam(true)
    local changed = false
    for i = 0, 7 do
      local u = team:getTeamUnit(i)
      if u ~= nil and u:getHP() > 0 then
        local tc = u:getTeamUnitCondition()
        local c = tc:findConditionWithID(603602610)
        if c == nil or c:getNumber() ~= n then
          if c ~= nil then tc:removeCondition(c) end
          local nc = tc:addCondition(603602610, 129, n, 999999, 180)
          if nc ~= nil then
            nc:setGroupID(-1)
            nc:setPriority(n)
            nc:setScriptID(405)
            nc:setValue1(1.5 * n)
            nc:setValue2(1000 * n)
            nc:setNumber(n)
          end
          changed = true
        end
      end
    end
    if changed then megast.Battle:getInstance():updateConditionView() end
  end
  self._stDotKeep(self)
  self:addEventListener('update', function(d, ev)
    d._stDotT = (d._stDotT or 0) + (ev.deltaTime or 0)
    if d._stDotT < 0.2 then return end
    d._stDotT = 0
    d._stDotKeep(d)
  end)
end })

-- 出典: 玉精の共通: 上部の灯り（3 つの玉。エフェクト 50128ef の crystal_*）。開幕 1 つ・弱奥義のたびに 1 つ点灯・点灯の数の効果は無し。HP の減りでは点かない。強奥義の skill2Start で退場・skill2Compleat で戻る（既定。9 層と同じ）
boss:add(C.Orbs{ positions = { { -200, 360 }, { 200, 360 }, { 0, 410 } }, initial = 1 })

-- 出典: 精霊族キラーも炎属性キラーも持たない相手からのダメージ ×0.5（2026-12-14。25〜49 層のユニークでないボスの共通）
boss:add(C.Defense{
  { mult = 0.5, negate = true, attackerAbility = { 40007300, 40007400, 40007500, 40007600, 40007700, 40007800, 40007900, 40008000, 40008100, 40008200, 40014300, 40014400, 40014500, 40014600, 40014700, 40014800, 40014900, 40015000, 40015100, 40015200, 40209000, 40210100, 40212700, 40302100, 40332300, 40332400, 40332500, 40332600, 40332700, 40332800, 40332900, 40333000, 40333100, 40333200 } },
})

-- 出典: 小技: 天からレーザー → 玉からレーザー → プレス → 地ならし のくり返し（仕様書の行動パターン）
boss:add(C.Attack{ sets = { { 1 }, { 2 }, { 3 }, { 4 } }, anim = { [1] = "attack1", [2] = "attack2", [3] = "attack3", [4] = "attack4", [5] = "skill1", [6] = "skill2" } })

-- 出典: 奥義ゲージが溜まったらインフェルノブラスト（5）だけ。撃つたびに灯りを 1 つ点け、3 つになったらその撃ち終わりにブレイジングインパクト（6）。6 は 3 → 1・撃つ間は無敵
boss:add(C.Smash{ sets = { { 5 } }, onUse = { [5] = { C.LightOrbs{ 1 }, C.Say{ color = C.Color.red, key = "ARTS5_MESSAGE1", text = "インフェルノブラスト：燃焼になったユニットの奥義ゲージダウン" }, function(self, e) if (self._orbLit or 0) >= 3 then self._stChain = true end end }, [6] = { C.UnlightOrbs{ 2 }, C.Invincible{ 60 }, C.Say{ color = C.Color.yellow, key = "ARTS6_MESSAGE1", text = "奥義中無敵" } } }, anim = { [1] = "attack1", [2] = "attack2", [3] = "attack3", [4] = "attack4", [5] = "skill1", [6] = "skill2" } })

-- 出典: 玉精の共通: HP75%・50%・25% でインフェルノブラストを撃ち、継続ダメージを 1 つ足す（真奥義カットイン・ブレイク中は待つ・無敵・バリアは既定）。奥義中は待つ。奥義ゲージは自前で控えて戻す（強奥義へ続くときは強奥義の撃ち終わりで戻すため。keepGauge は使わない）
boss:add(C.Phases{
  { at = 75, deferWhileSkill = true, actions = { C.Invincible{ 9999 }, function(self, e) self._trigInvArm = true end, C.AddBarrier{ id = 603602690, hpRate = 0.25, icon = 24 }, C.Say{ color = C.Color.yellow, key = "HP75_BARRIER", text = "ダメージ無効化バリア" }, function(self, e) self._stDotN = (self._stDotN or 1) + 1; self._stTrigSave = self.unit:getBurstPoint(); if self._stDotKeep ~= nil then self._stDotKeep(self) end end, C.Say{ side = "player", color = C.Color.red, key = "HP75_MESSAGE1", text = "継続ダメージ増加" }, C.UseSkill{ index = 5, keepGauge = false, onUse = { function(self, e) self._stTrigSP = self._stTrigSave; self._stTrigSave = nil end }, cutin = C.Cutin.TrueArts } }, stop = true, deferWhileBreak = true },
  { at = 50, deferWhileSkill = true, actions = { C.Invincible{ 9999 }, function(self, e) self._trigInvArm = true end, C.AddBarrier{ id = 603602690, hpRate = 0.3, icon = 24 }, C.Say{ color = C.Color.yellow, key = "HP50_BARRIER", text = "ダメージ無効化バリア" }, function(self, e) self._stDotN = (self._stDotN or 1) + 1; self._stTrigSave = self.unit:getBurstPoint(); if self._stDotKeep ~= nil then self._stDotKeep(self) end end, C.Say{ side = "player", color = C.Color.red, key = "HP50_MESSAGE1", text = "継続ダメージ増加" }, C.UseSkill{ index = 5, keepGauge = false, onUse = { function(self, e) self._stTrigSP = self._stTrigSave; self._stTrigSave = nil end }, cutin = C.Cutin.TrueArts } }, stop = true, deferWhileBreak = true },
  { at = 25, deferWhileSkill = true, actions = { C.Invincible{ 9999 }, function(self, e) self._trigInvArm = true end, C.AddBarrier{ id = 603602690, hpRate = 0.35, icon = 24 }, C.Say{ color = C.Color.yellow, key = "HP25_BARRIER", text = "ダメージ無効化バリア" }, function(self, e) self._stDotN = (self._stDotN or 1) + 1; self._stTrigSave = self.unit:getBurstPoint(); if self._stDotKeep ~= nil then self._stDotKeep(self) end end, C.Say{ side = "player", color = C.Color.red, key = "HP25_MESSAGE1", text = "継続ダメージ増加" }, function(self, e)
  self._lowHpUp = 0.5
  if self._lowHpWired then return end
  self._lowHpWired = true
  self:addEventListener('attackDamageValue', function(d, ev)
    local r = d._lowHpUp
    if r == nil or ev.enemy == nil or ev.value == nil or ev.value <= 0 then return end
    local mx = ev.enemy:getCalcHPMAX()
    if mx ~= nil and mx > 0 and ev.enemy:getHP() <= mx * 0.5 then ev.value = ev.value * (1 + r) end
  end)
end, C.Say{ color = C.Color.yellow, key = "HP25_MESSAGE2", text = "HP50%以下のユニットへの与ダメージアップ" }, C.UseSkill{ index = 5, keepGauge = false, onUse = { function(self, e) self._stTrigSP = self._stTrigSave; self._stTrigSave = nil end }, cutin = C.Cutin.TrueArts } }, stop = true, deferWhileBreak = true },
  { at = 0.1, stop = true, deferWhileSkill = true, actions = { C.Invincible{ 9999 }, function(self, e) self._trigInvArm = true end, C.AddBarrier{ id = 603602690, hpRate = 0.4, icon = 24 }, C.Say{ color = C.Color.yellow, key = "HP0_1_BARRIER", text = "ダメージ無効化バリア" }, function(self, e) self._stTrigSave = self.unit:getBurstPoint() end, C.SetHP{ rate = 0.4 }, C.Say{ color = C.Color.yellow, key = "HP0_MESSAGE1", text = "HP回復" }, C.UseSkill{ index = 5, keepGauge = false, onUse = { function(self, e) self._stTrigSP = self._stTrigSave; self._stTrigSave = nil end }, cutin = C.Cutin.TrueArts } }, deferWhileBreak = true },
})

-- 出典: インフェルノブラスト（5）の撃ち終わり: 燃焼になっている味方の奥義ゲージ 100 ダウン（2026-12-12）。灯りが 3 つならブレイジングインパクト（6）を強制（トリガーの弱奥義が待っていればそれを先に撃たせ、その撃ち終わりで強制）。強奥義へ続かないときは、トリガーの直前の奥義ゲージを戻す
boss:add(C.SkillFinishWatch{ onSkill = { 5 }, onFinish = { function(self, e)
  local team = megast.Battle:getInstance():getTeam(true)
  for i = 0, 7 do
    local u = team:getTeamUnit(i)
    if u ~= nil and u:getHP() > 0 then
      local tc = u:getTeamUnitCondition()
      if tc:findConditionWithType(97) ~= nil then
        local rate = 1 - tc:findConditionValue(140) / 100
        if rate < 0 then rate = 0 end
        local v = 100 * rate
        if v > 0 then
          local sp = u:getBurstPoint() - v
          if sp < 0 then sp = 0 end
          u:setBurstPoint(sp)
        end
      end
    end
  end
end, function(self, e) if self._stChain then if self._stTrigSave == nil then C.UseSkill{ index = 6 }(self, e) end; return end; if self._stTrigSP ~= nil then self.unit:addSP(self._stTrigSP); self._stTrigSP = nil end end } })

-- 出典: ブレイジングインパクト（6）の撃ち終わり: 無敵を外す・トリガー起点ならトリガーの直前の奥義ゲージを戻す
boss:add(C.SkillFinishWatch{ onSkill = { 6 }, onFinish = { C.Invincible{ 0 }, function(self, e) self._stChain = false; if self._stTrigSP ~= nil then self.unit:addSP(self._stTrigSP); self._stTrigSP = nil end end } })

-- 出典: WAVE 2 から先のボスの既定: トリガーの奥義の撃ち終わりで無敵を外す
boss:add(C.SkillFinishWatch{ arm = "_trigInvArm", onFinish = { C.Invincible{ 0 } } })

boss:publish()
