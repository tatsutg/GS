-- 自動生成: spec/サマナーエコーズ40層ギミック.md（佐々木 2026-12-03） → codegen。出典コメントを消さない。穴(TODO)は補足YAMLで埋める。
local C = require('summoner.Choreo')
local boss = C.createEnemyClass{ label = "サマナーエコーズ40層_覇罪皇ギアベール", version = 2.8, id = 6040026 }

-- 出典: WAVE 2 から先のボスの既定: ヒットストップ無効
boss:add(C.NoHitStop{})

-- 出典: 奥義ゲージは小技の spine の addSP で溜まる。初め 30・HP30% から 40（佐々木 2026-12-03）。attack7（噴火）の addSP は 2ndAddSP で原典も拾わない
boss:add(C.SpineSPGain{ value = 30 })

-- 出典: 原典 update の fixPosition（テンプレート 9900117 と同じ）
boss:add(C.LockPosition{ skeleton = true })

-- 出典: 開幕: 足元に under_idle を重ねる（原典 start）／開幕の INFO 1・2 行目（黄）／サブライフを全部消して消した数 × 2% の最大 HP 自然回復（永続・蘇生では付け直さない。kojima 2026-12-18）。1 行目は既定の文に庇う無効を足した（同じ key なので既定の Say は入らない）
boss:add(C.Start{ C.SetAttackDelay{ 5 }, C.PlayAnimation{ name = "under_idle", track = 1, loop = true }, C.Say{ color = C.Color.yellow, key = "START_MESSAGE1", text = "反射・HP吸収・奥義ゲージ低下耐性・庇う無効" }, C.Say{ color = C.Color.yellow, key = "START_MESSAGE2", text = "全体クリティカル無効化" }, C.Say{ side = "player", color = C.Color.red, key = "START_MESSAGE3", text = "プレイヤーユニットの蘇生無効" }, C.AttachBuff{ target = C.Targeting{ pick = "self" }, id = 604002654, type = 17, value = 500, time = 999999, icon = 0, group = -1, script = { id = 14, v1 = 4 } }, C.Say{ color = C.Color.yellow, key = "START_MESSAGE4", text = "光属性キラー" }, C.BreakSubTank{ count = 99, onBreak = { function(self, e)
  local n = (e ~= nil and e.brokenTanks) or 0
  if n <= 0 then return end
  C.AttachBuff{ target = C.Targeting{ side = 'player', pick = 'all' }, id = 604002661, type = 7, value = 2 * n, time = 999999, icon = 35, group = -1, script = { id = 238 } }(self, e)
end, C.Say{ side = "player", color = C.Color.yellow, key = "SUBTANK_MESSAGE1", text = "サブライフ消費：HP自然回復" } } }, C.Say{ color = C.Color.yellow, key = "PROTAGONIST_MESSAGE1", text = "主人公化ユニットがいると被ダメージアップ" } })

-- 出典: すべての蘇生無効（kojima 2026-12-18。部品は NnSuzukiNo の NoRevive）。開幕の INFO は Start の START_MESSAGE3
boss:add(C.NoRevive{})

-- 出典: 原典 switchAnimation（isRage なら idle2・damage2）/ setSetupAnimationName(idle2)
boss:add(C.AnimVariant{ initial = "normal", variants = { normal = "", rage = { suffix = "2", setup = "idle2" } }, apply = { idle = "idle", damage = "damage" } })

-- 出典: normal →（ダークネスシフトの rage イベント）rage。原典の怒り（バフ・攻撃間隔 0）と魔法ダメージ ×0.2 は入れない（佐々木 2026-12-03）
boss:add(C.Mode{ initial = "normal", states = { normal = {  }, rage = { onEnter = { C.SetAnimVariant{ "rage" } } } } })

-- 出典: 小技: 形態変化の前 1 → 2 → 3／後 5（噴火）→ 6（凍結）→ 9（暴風）→ 4（レーザー）のくり返し（佐々木 2026-12-03 了承）。後は形態変化の直後から数え直す
boss:add(C.Attack{ byMode = { normal = { sets = { { 1 }, { 2 }, { 3 } } }, rage = { sets = { { 5 }, { 6 }, { 9 }, { 4 } }, restart = true } }, onUse = { [1] = { C.RemoveBuff{ id = 604002651 }, C.RemoveBuff{ id = 604002652 }, C.RemoveBuff{ id = 604002653 } }, [2] = { C.RemoveBuff{ id = 604002651 }, C.RemoveBuff{ id = 604002652 }, C.RemoveBuff{ id = 604002653 } }, [3] = { C.RemoveBuff{ id = 604002651 }, C.RemoveBuff{ id = 604002652 }, C.RemoveBuff{ id = 604002653 } }, [4] = { C.RemoveBuff{ id = 604002651 }, C.RemoveBuff{ id = 604002652 }, C.RemoveBuff{ id = 604002653 } }, [5] = { C.RemoveBuff{ id = 604002652 }, C.RemoveBuff{ id = 604002653 }, C.AttachBuff{ target = C.Targeting{ pick = "self" }, id = 604002651, type = 17, value = 100, time = 999999, icon = 0, group = -1, script = { id = 14, v1 = 3 } } }, [6] = { C.RemoveBuff{ id = 604002651 }, C.RemoveBuff{ id = 604002653 }, C.AttachBuff{ target = C.Targeting{ pick = "self" }, id = 604002652, type = 17, value = 100, time = 999999, icon = 0, group = -1, script = { id = 14, v1 = 1 } } }, [9] = { C.RemoveBuff{ id = 604002651 }, C.RemoveBuff{ id = 604002652 }, C.AttachBuff{ target = C.Targeting{ pick = "self" }, id = 604002653, type = 17, value = 100, time = 999999, icon = 0, group = -1, script = { id = 14, v1 = 2 } } } }, anim = { [1] = "attack1", [2] = "attack4", [3] = "attack5", [4] = "attack6", [5] = "attack7", [6] = "attack8", [7] = "skill1", [8] = "skill2", [9] = "attack9", [10] = "attack10" }, noVariant = { [1] = true, [2] = true, [3] = true, [4] = true, [5] = true, [6] = true, [7] = true, [8] = true, [9] = true, [10] = true } })

-- 出典: 奥義: 形態変化の前 7（エクスキューション）／後 8（エクスプロージョン）のくり返し。10（ダークネスシフト）は HP50% のトリガーだけ（佐々木 2026-12-03 了承）
boss:add(C.Smash{ byMode = { normal = { sets = { { 7 } } }, rage = { sets = { { 8 } } } }, onUse = { [7] = { C.RemoveBuff{ id = 604002651 }, C.RemoveBuff{ id = 604002652 }, C.RemoveBuff{ id = 604002653 }, C.AttachBuff{ target = C.Targeting{ side = "player", pick = "all" }, id = { base = 604002700, perUse = 1, max = 604002799 }, type = 21, value = 30, time = 999999, icon = 139, group = -1 }, C.Say{ side = "player", color = C.Color.red, key = "ARTS7_MESSAGE1", text = "プレイヤーユニットの被ダメージアップ" } }, [8] = { C.RemoveBuff{ id = 604002651 }, C.RemoveBuff{ id = 604002652 }, C.RemoveBuff{ id = 604002653 }, C.AttachBuff{ target = C.Targeting{ side = "player", pick = "all" }, id = { base = 604002800, perUse = 1, max = 604002899 }, type = 21, value = 50, time = 999999, icon = 139, group = -1 }, C.Say{ side = "player", color = C.Color.red, key = "ARTS8_MESSAGE1", text = "プレイヤーユニットの被ダメージアップ" } }, [10] = { C.RemoveBuff{ id = 604002651 }, C.RemoveBuff{ id = 604002652 }, C.RemoveBuff{ id = 604002653 } } }, anim = { [1] = "attack1", [2] = "attack4", [3] = "attack5", [4] = "attack6", [5] = "attack7", [6] = "attack8", [7] = "skill1", [8] = "skill2", [9] = "attack9", [10] = "attack10" }, noVariant = { [1] = true, [2] = true, [3] = true, [4] = true, [5] = true, [6] = true, [7] = true, [8] = true, [9] = true, [10] = true } })

-- 出典: 原典 enemy/2063935: run の rage で change（形態）→ update で 1.7 秒後に stun（味方全員に気絶 89 を 3 秒・アイコン 79、ボスの x+480・±50 へ）
boss:add(C.Timeline{ rage = { C.SetMode{ "rage" }, C.Say{ color = C.Color.yellow, key = "HP50_MESSAGE1", text = "形態変化" }, C.After{ seconds = 1.7, actions = { C.AttachBuff{ target = C.Targeting{ side = "player", pick = "all" }, id = 604002622, type = 89, value = 100, time = 3, icon = 79 }, C.SetPosition{ target = C.Targeting{ side = "player", pick = "all" }, origin = "self", x = 480, y = 0, spread = 50 }, C.AttachBuff{ target = C.Targeting{ side = "player", pick = "all" }, id = 604002621, type = 2, value = -50, time = 999999, icon = 2, group = -1 }, C.AddBurstPoint{ target = C.Targeting{ side = "player", pick = "all" }, value = -100000 }, C.Say{ side = "player", color = C.Color.red, key = "HP50_MESSAGE2", text = "プレイヤーユニットの最大HPダウン・奥義ゲージ0" } } } } })

-- 出典: HP70%: エクスキューション＆継続ダメージ（5%）／50%: ダークネスシフト（形態変化）＆防御装備ロック／30%: エクスプロージョン＆援護装備ロック＆addSP 40／0%: エクスプロージョン＆回復装備ロック＆HP40%（倒れない）。どれもバリア（既定）
boss:add(C.Phases{
  { at = 70, stop = true, deferWhileSkill = true, actions = { C.Invincible{ 9999 }, function(self, e) self._trigInvArm = true end, C.AddBarrier{ id = 604002690, hpRate = 0.3, icon = 24 }, C.Say{ color = C.Color.yellow, key = "HP70_BARRIER", text = "ダメージ無効化バリア" }, C.AttachBuff{ target = C.Targeting{ side = "player", pick = "all" }, id = 604002611, type = 129, value = 5, time = 999999, icon = 180, group = -1, script = { id = 228 } }, C.Say{ side = "player", color = C.Color.red, key = "HP70_MESSAGE1", text = "プレイヤーユニットに継続ダメージ" }, C.UseSkill{ index = 7, cutin = C.Cutin.TrueArts, keepGauge = true } }, deferWhileBreak = true },
  { at = 50, stop = true, deferWhileSkill = true, actions = { C.Invincible{ 9999 }, function(self, e) self._trigInvArm = true end, C.AddBarrier{ id = 604002690, hpRate = 0.35, icon = 24 }, C.Say{ color = C.Color.yellow, key = "HP50_BARRIER", text = "ダメージ無効化バリア" }, C.AttachBuff{ target = C.Targeting{ side = "player", pick = "all" }, id = 604002641, type = 180, value = 1, time = 999999, icon = 0, group = -1, script = { id = 546, v1 = 2, v2 = 3 } }, C.Say{ color = C.Color.red, key = "HP50_MESSAGE3", text = "防御装備をロック" }, C.UseSkill{ index = 10, cutin = C.Cutin.TrueArts, keepGauge = true } }, deferWhileBreak = true },
  { at = 30, stop = true, deferWhileSkill = true, actions = { C.Invincible{ 9999 }, function(self, e) self._trigInvArm = true end, C.AddBarrier{ id = 604002690, hpRate = 0.4, icon = 24 }, C.Say{ color = C.Color.yellow, key = "HP30_BARRIER", text = "ダメージ無効化バリア" }, C.AttachBuff{ target = C.Targeting{ side = "player", pick = "all" }, id = 604002631, type = 180, value = 1, time = 999999, icon = 0, group = -1, script = { id = 546, v1 = 2, v2 = 5 } }, C.SetSpineSPGain{ 40 }, C.Say{ color = C.Color.red, key = "HP30_MESSAGE1", text = "援護装備をロック" }, C.Say{ color = C.Color.yellow, key = "HP30_MESSAGE2", text = "奥義ゲージ上昇量アップ" }, C.UseSkill{ index = 8, cutin = C.Cutin.TrueArts, keepGauge = true } }, deferWhileBreak = true },
  { at = 0.1, stop = true, deferWhileSkill = true, actions = { C.Invincible{ 9999 }, function(self, e) self._trigInvArm = true end, C.AddBarrier{ id = 604002690, hpRate = 0.45, icon = 24 }, C.Say{ color = C.Color.yellow, key = "HP0_1_BARRIER", text = "ダメージ無効化バリア" }, C.AttachBuff{ target = C.Targeting{ side = "player", pick = "all" }, id = 604002642, type = 180, value = 1, time = 999999, icon = 0, group = -1, script = { id = 546, v1 = 2, v2 = 4 } }, C.SetHP{ rate = 0.4 }, C.Say{ color = C.Color.red, key = "HP0_MESSAGE1", text = "回復装備をロック" }, C.Say{ color = C.Color.yellow, key = "HP0_MESSAGE2", text = "HP回復" }, C.UseSkill{ index = 8, cutin = C.Cutin.TrueArts, keepGauge = true } }, deferWhileBreak = true },
})

-- 出典: 念のため: ダークネスシフト（10）の撃ち終わりで形態変化（rage イベントで入っていれば何もしない。気絶は rage イベントのときだけ）
boss:add(C.SkillFinishWatch{ onSkill = { 10 }, onFinish = { C.SetMode{ "rage" } } })

-- 出典: 原典 dead: takeAnimation(1, out, false)（トラック1の under_idle を out で終える）
boss:add(C.Dead{ actions = { C.PlayAnimation{ name = "out", track = 1, loop = false } } })

-- 出典: WAVE 2 から先のボスの既定: トリガーの奥義の撃ち終わりで無敵を外す
boss:add(C.SkillFinishWatch{ arm = "_trigInvArm", onFinish = { C.Invincible{ 0 } } })

-- 出典: 主人公化: いないときつい（主人公化ユニットがいないと被ダメージ ×0.2。echoes/floors/floor40.yaml）
boss:add(C.Defense{
  { mult = 0.2, protagonistPresent = false },
})

boss:publish()
