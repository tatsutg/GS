-- 自動生成: spec/サマナーエコーズ48層ギミック.md・spec/series/ラグシェルム・ファントムシリーズ.md（佐々木 2026-12-03） → codegen。出典コメントを消さない。穴(TODO)は補足YAMLで埋める。
local C = require('summoner.Choreo')
local boss = C.createEnemyClass{ label = "サマナーエコーズ48層_ラグシェルム・ファントム（赤）", version = 2.8, id = 6048026 }

-- 出典: WAVE 2 から先のボスの既定: ヒットストップ無効
boss:add(C.NoHitStop{})

-- 出典: 小技ごとに奥義ゲージ +30（既定）。構え（attack6 の中の addSP）は 0
boss:add(C.SpineSPGain{ value = 30 })

-- 出典: 開幕の INFO・構えの奥義ゲージ 0・拘束（検証2 1001902 の掴みを写して、構えの中で掴み・定位置の 2 秒後に奥義へ）
boss:add(C.Start{ C.SetAttackDelay{ 5 }, C.SetSpineSPGain{ index = 6, value = 0 }, C.Say{ color = C.Color.yellow, key = "START_MESSAGE1", text = "反射・HP吸収・奥義ゲージ低下耐性・庇う無効" }, C.Say{ color = C.Color.yellow, key = "START_MESSAGE2", text = "光属性耐性アップ・人族キラー" }, C.Say{ color = C.Color.yellow, key = "START_MESSAGE3", text = "ダメージの大きいものをターゲット" }, C.Say{ color = C.Color.yellow, key = "START_MESSAGE4", text = "ターゲットへのクリティカル率アップ" }, C.Say{ color = C.Color.yellow, key = "KILLER_MESSAGE1", text = "魔族キラーを持たないユニットからのダメージ軽減" }, C.Say{ color = C.Color.yellow, key = "KILLER_MESSAGE2", text = "闇属性キラーを持たないユニットからのダメージ軽減" }, function(self, e)
  if self._grabWired then return end
  self._grabWired = true
  -- 拘束する相手＝トリガーのときのターゲット（累計ダメージ最大）。居なければ生きている一番左
  self._tnPickTarget = function(d)
    local team = megast.Battle:getInstance():getTeam(true)
    local idx = d._hateTargetIndex
    local t = (idx ~= nil and idx >= 0) and team:getTeamUnit(idx) or nil
    if t == nil or t:getHP() <= 0 then
      t = nil
      for i = 0, 7 do
        local c = team:getTeamUnit(i)
        if c ~= nil and c:getHP() > 0 then t = c; break end
      end
    end
    return t
  end
  -- トリガー: 無敵（撃ち終わりまで）・拘束する相手を決める・構え（6）を撃たせる（奥義ゲージは前後で引き継ぐ）
  self._tnTrigger = function(d, ev)
    local bu = (ev ~= nil and ev.unit) or d.unit
    if bu ~= nil and bu ~= false then bu:setInvincibleTime(9999) end
    local t = d._tnPickTarget(d)
    d._tnTargetIndex = t ~= nil and t:getIndex() or nil
    C.UseSkill{ index = 6, keepGauge = true }(d, ev)
  end
  -- 構えの tryGlab（2.03 秒）で掴む: 気絶を付け、ロックオンでボスの手元へ 0.8 秒で引き寄せる
  self._grabStart = function(d)
    local u = d.unit
    if u == nil or u == false or d._grab ~= nil or d._tnTargetIndex == nil then return end
    local t = megast.Battle:getInstance():getTeam(true):getTeamUnit(d._tnTargetIndex)
    if t == nil or t:getHP() <= 0 then t = d._tnPickTarget(d) end
    if t == nil then return end
    -- 掴んだ瞬間にトゥルーナイトメア（技 8・skill2）の溜め予告（CHARGE）を出す。技名で WARNING に替わる（佐々木 2026-12-08。
    -- 前のファントム系の MEGA_D-9761 と同じ。メソッドの無い古いアプリでは呼ばない）
    if u.announceSkill then u:announceSkill(8, "skill2") end
    local bsk = u:getSkeleton()
    local sc = u:getScaleY() * bsk:getScaleY()
    local fx = 1
    if u:getScaleX() * bsk:getScaleX() < 0 then fx = -1 end
    local toX = u:getPositionX() + bsk:getPositionX() + 150 * sc * fx
    local toY = u:getPositionY() + bsk:getPositionY() + 465 * sc
    local fromX, fromY = t:getAnimationPositionX(), t:getAnimationPositionY()
    local orbit = u:addOrbitSystem('lock-on')
    if orbit ~= nil and orbit ~= false then
      orbit:takeAnimation(0, 'lock-on', true)
      orbit:setPosition(fromX, fromY)
    end
    local tc = t:getTeamUnitCondition()
    local old = tc:findConditionWithID(604802611)
    if old ~= nil then tc:removeCondition(old) end
    tc:addCondition(604802611, 89, 1, 30, 0)   -- 掴んでいる間は気絶（離すときに外す。既存踏襲）
    local tsk = t:getSkeleton()
    d._tnGrabIndex = t:getIndex()
    d._grab = { unit = t, orbit = orbit, fromX = fromX, fromY = fromY, toX = toX, toY = toY, time = 0, dur = 0.8,
                skX = tsk:getPositionX(), skY = tsk:getPositionY(), fired = false }
  end
  self._grabUpdate = function(d, dt)
    local g = d._grab
    local t = g.unit
    if t == nil or t:getHP() <= 0 then d._grabEnd(d); return end
    g.time = g.time + (dt or 0)
    local r = g.time / g.dur
    if r > 1 then r = 1 end
    local x = g.fromX + (g.toX - g.fromX) * r
    local y = g.fromY + (g.toY - g.fromY) * r
    if g.orbit ~= nil and g.orbit ~= false then g.orbit:setPosition(x, y) end
    local sk = t:getSkeleton()
    t:setPosition(x - sk:getBoneWorldPositionX('MAIN'), t:getPositionY())
    sk:setPosition(0, y - t:getPositionY() - sk:getBoneWorldPositionY('MAIN'))
    -- 定位置（引き寄せ終わり）の 2 秒後にトゥルーナイトメア（構えを切り上げてその場で撃つ）
    if not g.fired and g.time >= g.dur + 2 then
      g.fired = true
      C.UseSkill{ index = 8, cutin = C.Cutin.TrueArts, now = true }(d, { unit = d.unit })
    end
  end
  self._grabEnd = function(d)
    local g = d._grab
    if g == nil then return end
    d._grab = nil
    local t = g.unit
    if t ~= nil then
      t:getSkeleton():setPosition(g.skX or 0, g.skY or 0)
      local tc = t:getTeamUnitCondition()
      local st = tc:findConditionWithID(604802611)
      if st ~= nil then tc:removeCondition(st) end
    end
    if g.orbit ~= nil and g.orbit ~= false then g.orbit:takeAnimation(0, 'none', false) end
  end
  self:addEventListener('update', function(d, ev)
    if d._grab ~= nil then d._grabUpdate(d, ev.deltaTime) end
  end)
  self:addEventListener('dead', function(d, ev) if d._grabEnd ~= nil then d._grabEnd(d) end end)
  self:addEventListener('endWave', function(d, ev) if d._grabEnd ~= nil then d._grabEnd(d) end end)
end })

-- 出典: ラグシェルムの共通: 累計ダメージの大きいユニットをターゲット＋ターゲットへのクリティカル率 100% アップ（被クリティカル率 +100。エコーズ 21 層・検証2 と同じ）
boss:add(C.HateTarget{ rule = "hate", icon = 14, targetBuff = { id = 604802601, type = 23, value = 100, icon = 13, group = -1 } })

-- 出典: 魔族キラーも闇属性キラーも持たない相手からのダメージ ×0.4（2026-12-14。25〜49 層のユニークでないボスの共通）
boss:add(C.Defense{
  { mult = 0.4, negate = true, attackerAbility = { 40011300, 40011400, 40011500, 40011600, 40011700, 40011800, 40011900, 40012000, 40012100, 40012200, 40012201, 40019300, 40019400, 40019500, 40019600, 40019700, 40019800, 40019900, 40020000, 40020100, 40020200, 40212800, 40230600, 40238600, 40244700, 40297000, 40297100, 40326800, 40326900, 40327000, 40327100, 40327200, 40327300, 40327400, 40327500, 40327600, 40327700, 40331300, 40331400, 40331500, 40331600, 40331700, 40331800, 40331900, 40332000, 40332100, 40332200 } },
})

-- 出典: 原典の重み（1・2・3・5 は 20、4 は 15）。構え（6）はトリガーだけ
boss:add(C.Attack{ weights = { [1] = 20, [2] = 20, [3] = 20, [4] = 15, [5] = 20 }, anim = { [1] = "attack1", [2] = "attack2", [3] = "attack3", [4] = "attack4", [5] = "attack5", [6] = "attack6", [7] = "skill1", [8] = "skill2" } })

-- 出典: 奥義ゲージが溜まったらヘルグロリア（7）だけ。撃つたびに当たりに関係なく味方全員に 600 秒 被ダメージ 60% アップ（2026-12-21 野宮さん調整: 54 → 60%）（重複あり＝別々に重なる。ID は負で上書きしない）
boss:add(C.Smash{ sets = { { 7 } }, onUse = { [7] = { C.AttachBuff{ target = C.Targeting{ side = "player", pick = "all" }, id = -604802, type = 21, value = 60, time = 600, icon = 139, group = -1 }, C.Say{ side = "player", color = C.Color.red, key = "ARTS7_MESSAGE1", text = "プレイヤーユニットの被ダメージアップ" } } }, anim = { [1] = "attack1", [2] = "attack2", [3] = "attack3", [4] = "attack4", [5] = "attack5", [6] = "attack6", [7] = "skill1", [8] = "skill2" } })

-- 出典: 構え（attack6）の tryGlab で掴む・トゥルーナイトメア（skill2）の glabEnd で離す（原典と同じ時点）
boss:add(C.Timeline{ tryGlab = { function(self, e) if self._grabStart ~= nil then self._grabStart(self) end end }, glabEnd = { function(self, e) if self._grabEnd ~= nil then self._grabEnd(self) end end } })

-- 出典: HP85%・70%・55%・40%・25%: 拘束（構え → 定位置の 2 秒後にトゥルーナイトメア）。構えから撃ち終わりまで無敵・奥義ゲージは引き継ぐ・奥義中は待つ（ブレイク中は待つ・バリアは既定）
boss:add(C.Phases{
  { at = 85, stop = true, deferWhileSkill = true, actions = { C.AddBarrier{ id = 604802690, hpRate = 0.35, icon = 24 }, C.Say{ color = C.Color.yellow, key = "HP85_BARRIER", text = "ダメージ無効化バリア" }, C.Say{ color = C.Color.red, key = "HP85_MESSAGE1", text = "トゥルーナイトメアの構え" }, function(self, e) if self._tnTrigger ~= nil then self._tnTrigger(self, e) end end }, deferWhileBreak = true },
  { at = 70, stop = true, deferWhileSkill = true, actions = { C.AddBarrier{ id = 604802690, hpRate = 0.4, icon = 24 }, C.Say{ color = C.Color.yellow, key = "HP70_BARRIER", text = "ダメージ無効化バリア" }, C.Say{ color = C.Color.red, key = "HP70_MESSAGE1", text = "トゥルーナイトメアの構え" }, function(self, e) if self._tnTrigger ~= nil then self._tnTrigger(self, e) end end }, deferWhileBreak = true },
  { at = 55, stop = true, deferWhileSkill = true, actions = { C.AddBarrier{ id = 604802690, hpRate = 0.45, icon = 24 }, C.Say{ color = C.Color.yellow, key = "HP55_BARRIER", text = "ダメージ無効化バリア" }, C.Say{ color = C.Color.red, key = "HP55_MESSAGE1", text = "トゥルーナイトメアの構え" }, function(self, e) if self._tnTrigger ~= nil then self._tnTrigger(self, e) end end }, deferWhileBreak = true },
  { at = 40, stop = true, deferWhileSkill = true, actions = { C.AddBarrier{ id = 604802690, hpRate = 0.5, icon = 24 }, C.Say{ color = C.Color.yellow, key = "HP40_BARRIER", text = "ダメージ無効化バリア" }, C.Say{ color = C.Color.red, key = "HP40_MESSAGE1", text = "トゥルーナイトメアの構え" }, function(self, e) if self._tnTrigger ~= nil then self._tnTrigger(self, e) end end }, deferWhileBreak = true },
  { at = 25, stop = true, deferWhileSkill = true, actions = { C.AddBarrier{ id = 604802690, hpRate = 0.55, icon = 24 }, C.Say{ color = C.Color.yellow, key = "HP25_BARRIER", text = "ダメージ無効化バリア" }, C.Say{ color = C.Color.red, key = "HP25_MESSAGE1", text = "トゥルーナイトメアの構え" }, function(self, e) if self._tnTrigger ~= nil then self._tnTrigger(self, e) end end }, deferWhileBreak = true },
})

-- 出典: トゥルーナイトメア（8）の撃ち終わり: 離す・拘束した相手の累計ダメージを 0（次は 2 番手がターゲット）・無敵を外す
boss:add(C.SkillFinishWatch{ onSkill = { 8 }, onFinish = { function(self, e) if self._grabEnd ~= nil then self._grabEnd(self) end end, function(self, e) local i = self._tnGrabIndex; self._tnGrabIndex = nil; self._tnTargetIndex = nil; if i ~= nil and self._hateTotals ~= nil then self._hateTotals[i] = nil end end, C.Invincible{ 0 } } })

boss:publish()
