-- 自動生成: quest_md/1001902_ダメージレース検証2.md → codegen。出典コメントを消さない。穴(TODO)は補足YAMLで埋める。
local C = require('summoner.Choreo')
local boss = C.createEnemyClass{ label = "ダメージレース検証2 ラグシェルム・ファントム", version = 1.2, id = 1001912 }

-- 出典: ヒットストップ・時止め無効（2026-11-15 佐々木。2086090 などと同じ）
boss:add(C.NoHitStop{})

-- 出典: テンプレ定型: 受動的SP獲得を停止（addSPはAttackSPGainで加算）
boss:add(C.SPGain{ value = 0 })

-- 出典: テンプレ定型: スキル攻撃ごとにaddSP=30（奥義直後スキップ。2026-11-14 佐々木 20 → 30）
boss:add(C.AttackSPGain{ value = 30 })

-- 出典: 行動パターン: 1 → 2 → 3 → 4 → 繰り返し
boss:add(C.Attack{ sets = { { 1 }, { 2 }, { 3 }, { 4 } }, anim = { [1] = "attack1", [2] = "attack2", [3] = "attack3", [4] = "attack4", [5] = "skill1", [6] = "skill2" } })

-- 出典: 奥義: ゲージが溜まったら 5。トゥルーナイトメア（6）が実際に出たときに掴む
boss:add(C.Smash{ sets = { { 5 } }, onUse = { [6] = { function(self, e) if self._grabStart ~= nil then self._grabStart(self) end end } }, anim = { [1] = "attack1", [2] = "attack2", [3] = "attack3", [4] = "attack4", [5] = "skill1", [6] = "skill2" } })

-- 出典: 開始 INFO・トゥルーナイトメアの掴み（2086090 の _grabStart／_grabUpdate／_grabEnd を写す）
boss:add(C.Start{ C.SetAttackDelay{ 4.5 }, C.Say{ color = C.Color.yellow, text = "反射・HP吸収・奥義ゲージ低下耐性" }, C.Say{ color = C.Color.yellow, text = "ダメージの大きいものをターゲット" }, C.Say{ color = C.Color.yellow, text = "ターゲットへのクリティカル率アップ" }, function(self, e)
  if self._grabWired then return end
  self._grabWired = true
  -- 掴む相手は HP トリガーのときのターゲット（_tnTrigger が覚える）。引き寄せ先は skill2 の当たり判定の中心（2086090 と同じ）
  -- ターゲット＝idx の枠（無ければ HateTarget が選んだ累計ダメージ最大のユニット）。
  --   どちらもいない（まだ誰もダメージを与えていない・累計をリセットした直後）ときは、生きている一番左の枠（2086090 と同じ）
  self._tnPickTarget = function(d, idx)
    local team = megast.Battle:getInstance():getTeam(true)
    local t = (idx ~= nil and idx >= 0) and team:getTeamUnit(idx) or nil
    if t == nil or t:getHP() <= 0 then
      idx = d._hateTargetIndex
      t = (idx ~= nil and idx >= 0) and team:getTeamUnit(idx) or nil
    end
    if t == nil or t:getHP() <= 0 then
      t = nil
      for i = 0, 7 do
        local c = team:getTeamUnit(i)
        if c ~= nil and c:getHP() > 0 then t = c; break end
      end
    end
    return t
  end
  -- HP トリガーのとき: その時のターゲットに被ダメージ 50% アップ（9999 秒・グループ -1）を付け、
  --   掴む相手として覚えてからトゥルーナイトメアを頼む（2026-11-15 佐々木）。
  --   ID はトリガーごとに分ける（buffId。同じ ID は本体の addCondition が上書きするので、分けて 70%・40% の分を重ねる）
  self._tnTrigger = function(d, ev, buffId)
    -- ボスを無敵にする（トゥルーナイトメアを撃ち終わるまで。撃ち終わりの SkillFinishWatch で 0 に戻す。2026-11-15 佐々木）
    local bu = (ev ~= nil and ev.unit) or d.unit
    if bu ~= nil and bu ~= false then bu:setInvincibleTime(9999) end
    local t = d._tnPickTarget(d, nil)
    if t ~= nil then
      local cond = t:getTeamUnitCondition()
      local buff = cond:addCondition(buffId, 21, 50, 9999, 139)   -- アイコン 139 = 被ダメージアップ（スキルの効果で最も使う絵。2026-11-15 佐々木）
      if buff ~= nil then buff:setGroupID(-1) end   -- グループ -1（2026-11-15 佐々木）
      d._tnTargets = d._tnTargets or {}
      table.insert(d._tnTargets, t:getIndex())
    end
    -- 味方全員を気絶させる（5 秒。2026-11-15 佐々木「全員気絶」）。引き寄せてダメージを受けるのはターゲットだけ。
    --   掴んだときにターゲットにはもう一度 5 秒を付け直す（_grabStart）
    local team = megast.Battle:getInstance():getTeam(true)
    for i = 0, 7 do
      local a = team:getTeamUnit(i)
      if a ~= nil and a:getHP() > 0 then
        local ac = a:getTeamUnitCondition()
        local old = ac:findConditionWithID(10019122)
        if old ~= nil then ac:removeCondition(old) end
        ac:addCondition(10019122, 89, 1, 5, 0)
      end
    end
    d._tnRequest(d, ev)
  end
  self._grabStart = function(d)
    local u = d.unit
    if u == nil or u == false or d._grab ~= nil then return end
    -- 掴む相手＝この回の HP トリガーで被ダメージアップを付けた相手（倒れていたら今のターゲット）
    local idx = nil
    if d._tnTargets ~= nil and #d._tnTargets > 0 then idx = table.remove(d._tnTargets, 1) end
    local t = d._tnPickTarget(d, idx)
    if t == nil then return end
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
    -- 気絶は掴んでから 5 秒（離しても消さない。2026-11-15 佐々木）。前の回の気絶が残っていたら付け直す
    local tcond = t:getTeamUnitCondition()
    local old = tcond:findConditionWithID(10019122)
    if old ~= nil then tcond:removeCondition(old) end
    tcond:addCondition(10019122, 89, 1, 5, 0)
    local tsk = t:getSkeleton()
    d._tnGrabIndex = t:getIndex()   -- 撃ち終わりに、この枠の累計だけリセットする（レビュー 中-3）
    d._grab = { unit = t, orbit = orbit, fromX = fromX, fromY = fromY, toX = toX, toY = toY, time = 0, dur = 0.8,
                skX = tsk:getPositionX(), skY = tsk:getPositionY() }
  end
  self._grabUpdate = function(d, dt)
    local g = d._grab
    local t = g.unit
    if t == nil or t:getHP() <= 0 then d._grabEnd(d); return end
    g.time = g.time + (dt or 0)
    if g.time > 5 then d._grabEnd(d); return end
    local r = g.time / g.dur
    if r > 1 then r = 1 end
    local x = g.fromX + (g.toX - g.fromX) * r
    local y = g.fromY + (g.toY - g.fromY) * r
    if g.orbit ~= nil and g.orbit ~= false then g.orbit:setPosition(x, y) end
    local sk = t:getSkeleton()
    t:setPosition(x - sk:getBoneWorldPositionX('MAIN'), t:getPositionY())
    sk:setPosition(0, y - t:getPositionY() - sk:getBoneWorldPositionY('MAIN'))
  end
  self._grabEnd = function(d)
    local g = d._grab
    if g == nil then return end
    d._grab = nil
    local t = g.unit
    if t ~= nil then
      t:getSkeleton():setPosition(g.skX or 0, g.skY or 0)
    end
    if g.orbit ~= nil and g.orbit ~= false then g.orbit:takeAnimation(0, 'none', false) end
  end
  self:addEventListener('update', function(d, ev)
    if d._grab ~= nil then d._grabUpdate(d, ev.deltaTime) end
  end)
  -- 撃っている途中でボスが倒れた・Wave が終わったときも離す（撃ち終わりの SkillFinishWatch・glabEnd が来ないため）
  self:addEventListener('dead', function(d, ev) if d._grabEnd ~= nil then d._grabEnd(d) end end)
  self:addEventListener('endWave', function(d, ev) d._tnTargets = nil; if d._grabEnd ~= nil then d._grabEnd(d) end end)
  -- トゥルーナイトメアの順番待ち（レビュー 中-2）。撃っている途中・ゲージを戻す前に次のトリガーが来たら、
  --   撃ち終わってゲージを戻した後（Smash の keepGauge の戻し）に撃つ。UseSkill を重ねると保存したゲージが上書きされ、1 回しか出ない
  self._tnRequest = function(d, ev)
    if d._tnPending or d._SmashRestoreArmed or d._SmashRestorePending then
      d._tnQueued = (d._tnQueued or 0) + 1
      return
    end
    d._tnPending = true
    C.UseSkill{ index = 6, cutin = C.Cutin.TrueArts, keepGauge = true }(d, ev)
  end
  self:addEventListener('update', function(d, ev)
    local u = ev.unit or d.unit
    if (d._tnQueued or 0) > 0 and not d._tnPending and not d._SmashRestoreArmed and not d._SmashRestorePending
       and u ~= nil and u ~= false and u:getUnitState() ~= kUnitState_skill then
      d._tnQueued = d._tnQueued - 1
      d._tnRequest(d, { unit = u })
    end
  end)
end })

-- 出典: skill2 のイベント glabEnd で掴んだユニットを離す（2086090 と同じ）
boss:add(C.Timeline{ glabEnd = { function(self, e) if self._grabEnd ~= nil then self._grabEnd(self) end end } })

-- 出典: ボスへの累計ダメージが一番多いユニットをターゲット（フォーカス表示）。ターゲットに被クリティカル率 100%（ボスの攻撃は必ずクリティカル）
boss:add(C.HateTarget{ rule = "hate", icon = 14, targetBuff = { id = 10019121, type = 23, value = 100, icon = 0 } })

-- 出典: HP70%・HP40%: ターゲットに被ダメージ 50% アップ（9999 秒）・ボスを無敵（撃ち終わるまで）・トゥルーナイトメア（ターゲットを掴んで撃つ。気絶 5 秒。奥義ゲージは前後で引き継ぐ。ブレイク中・奥義中は待つ）
boss:add(C.Phases{
  { at = 70, stop = true, deferWhileSkill = true, deferWhileBreak = true, actions = { C.Say{ color = C.Color.red, text = "トゥルーナイトメアの構え" }, function(self, e) if self._tnTrigger ~= nil then self._tnTrigger(self, e, 10019123) end end } },
  { at = 40, stop = true, deferWhileSkill = true, deferWhileBreak = true, actions = { C.Say{ color = C.Color.red, text = "トゥルーナイトメアの構え" }, function(self, e) if self._tnTrigger ~= nil then self._tnTrigger(self, e, 10019124) end end } },
})

-- 出典: トゥルーナイトメア（6）を撃ち終わったら、掴んだユニットを離し、掴んだユニットの累計ダメージだけリセット（次は 2 番手がターゲット）
boss:add(C.SkillFinishWatch{ onSkill = { 6 }, onFinish = { function(self, e) if self._grabEnd ~= nil then self._grabEnd(self) end end, function(self, e) local i = self._tnGrabIndex; self._tnGrabIndex = nil; if i ~= nil and self._hateTotals ~= nil then self._hateTotals[i] = nil; self._hateSentIndex = nil else C.ResetHate{ scope = 'target' }(self, e) end; self._tnPending = false end, function(self, e) if (self._tnQueued or 0) == 0 then local u = e.unit or self.unit; if u ~= nil and u ~= false then u:setInvincibleTime(0) end end end } })

boss:publish()
