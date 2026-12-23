-- 自動生成: spec/サマナーエコーズ30層ギミック.md（佐々木 2026-12-03） → codegen。出典コメントを消さない。穴(TODO)は補足YAMLで埋める。
local C = require('summoner.Choreo')
local boss = C.createEnemyClass{ label = "サマナーエコーズ30層_餓霊樹モルドーラ", version = 2.8, id = 6030026 }

-- 出典: WAVE 2 から先のボスの既定: ヒットストップ無効
boss:add(C.NoHitStop{})

-- 出典: セットアップは setUpBud（元の start）。HP60% から待機は idle1（元の takeIdle。HP60% のトリガーで切り替える）
boss:add(C.AnimVariant{ initial = "normal", variants = { normal = { setup = "setUpBud" }, low = { names = { idle = "idle1" }, setup = "setUpBud" } }, setupAtStart = true })

-- 出典: 奥義ゲージは小技の spine の addSP（attack1〜3）で溜まる。初め 40・HP20% から 50（佐々木 2026-12-03）
boss:add(C.SpineSPGain{ value = 40 })

-- 出典: 開幕: つぼみ（bud）を重ねる（元の start）／開幕の INFO 1・2 行目（黄）。1 行目は既定の文に庇う無効を足した（同じ key なので既定の Say は入らない）
boss:add(C.Start{ C.SetAttackDelay{ 5 }, C.PlayAnimation{ track = 1, name = "bud", loop = true }, C.Say{ color = C.Color.yellow, key = "START_MESSAGE1", text = "反射・HP吸収・奥義ゲージ低下耐性・庇う無効" }, C.Say{ color = C.Color.yellow, key = "START_MESSAGE2", text = "毒・麻痺・病気の敵へのクリティカル率アップ・被ダメージ軽減" }, C.Say{ color = C.Color.yellow, key = "PROTAGONIST_MESSAGE1", text = "主人公化ユニットがいると被ダメージアップ" } })

-- 出典: 開幕の INFO 4 行目（黄）
boss:add(C.Start{ C.Say{ side = "player", color = C.Color.red, key = "START_MESSAGE3", text = "時間経過でプレイヤーユニットの被ダメージアップ（燃焼で遅延）" } })

-- 出典: 主人公化: いないときつい（主人公化ユニットがいないと被ダメージ ×0.2。echoes/floors/floor30.yaml）
boss:add(C.Defense{
  { mult = 0.2, protagonistPresent = false },
})

-- 出典: 毒・麻痺・病気（どれか 1 つでも）の味方からのダメージ ×0.1／HP20% の後は、攻撃した味方の主属性がリーダーの主属性と同じならダメージ 1（副属性は見ない）（佐々木 2026-12-03）
boss:add(C.Defense{
  { mult = 0.1, attackerStatus = { 90, 91, 94 } },
  { set = 1, attackerLeaderElement = true, afterPhase = 20 },
})

-- 出典: 小技: 1 → 2 → 3 → 2 → 3 のくり返し（佐々木 2026-12-03）
boss:add(C.Attack{ sets = { { 1 }, { 2 }, { 3 }, { 2 }, { 3 } }, anim = { [1] = "attack1", [2] = "attack2", [3] = "attack3", [4] = "skill1", [5] = "skill2", [6] = "skill3" } })

-- 出典: 奥義: 猛毒の風（4）→ 体液散布（5）の交互。オーバーローズ（6）は HP トリガーだけ（佐々木 2026-12-03 了承）
boss:add(C.Smash{ sets = { { 4 }, { 5 } }, anim = { [1] = "attack1", [2] = "attack2", [3] = "attack3", [4] = "skill1", [5] = "skill2", [6] = "skill3" } })

-- 出典: 15 秒で一周・n 回目 +10+10(n−1)%（2026-12-15 kojima: 怪鳥シリーズと同じ +10+5(n−1)% から変えた。プレイヤーユニット全員の被ダメージ〔効果の種類 21〕・回数をアイコンに）。ブレイク中・無敵中は止まる・ボスが燃焼（上位燃焼＝猛炎 208 も）は 1/3（佐々木 2026-12-03。2026-12-14 に与ダメージ → プレイヤーの被ダメージ。kojima）
boss:add(C.ExtraTimer{ key = "mordoraRage", maxTime = 15, loopLimit = 999, icon = { 26, 0 }, onRound = { C.StackBuff{ target = C.Targeting{ side = "player", pick = "all" }, id = 603002601, type = 21, value = 10, step = 10, icon = 139, group = -1, keep = true } }, speedRules = { { when = { invincible = true }, speed = 0 }, { when = { breaking = true }, speed = 0 }, { when = { status = { 97, 208 } }, speed = 0.333 } } })

-- 出典: HP80・60・40・20%: オーバーローズ（6）＆それぞれの効果＆バリア（既定）。2026-12-14（kojima）: どのトリガーでも状態異常回復（ボス自身）・HP80% は燃焼耐性 80% アップ・HP40% はプレイヤーユニット全員を病気（強制）
boss:add(C.Phases{
  { at = 80, stop = true, deferWhileSkill = true, actions = { C.Invincible{ 9999 }, function(self, e) self._trigInvArm = true end, C.AddBarrier{ id = 603002690, hpRate = 0.2, icon = 24 }, C.Say{ color = C.Color.yellow, key = "HP80_BARRIER", text = "ダメージ無効化バリア" }, C.AttachBuff{ target = C.Targeting{ pick = "self" }, id = 603002611, type = 17, value = 50, time = 999999, icon = 26, script = { id = 22 }, group = -1 }, C.Say{ color = C.Color.yellow, key = "HP80_MESSAGE1", text = "クリティカルダメージアップ" }, C.CureStatus{}, C.AttachBuff{ target = C.Targeting{ pick = "self" }, id = 603002641, type = 60, value = 80, time = 999999, icon = 66, group = -1 }, C.AttachBuff{ target = C.Targeting{ pick = "self" }, id = 603002642, type = 109, value = 80, time = 999999, icon = 0, group = -1 }, C.Say{ color = C.Color.yellow, key = "HP80_MESSAGE2", text = "燃焼耐性アップ" }, C.Say{ color = C.Color.yellow, key = "HP80_MESSAGE3", text = "状態異常回復" }, C.UseSkill{ index = 6, cutin = C.Cutin.TrueArts, keepGauge = true } }, deferWhileBreak = true },
  { at = 60, stop = true, deferWhileSkill = true, actions = { C.Invincible{ 9999 }, function(self, e) self._trigInvArm = true end, C.AddBarrier{ id = 603002690, hpRate = 0.25, icon = 24 }, C.Say{ color = C.Color.yellow, key = "HP60_BARRIER", text = "ダメージ無効化バリア" }, C.AttachBuff{ target = C.Targeting{ side = "player", pick = "all" }, id = 603002621, type = 102, value = -50, time = 999999, icon = 69, group = -1 }, C.AttachBuff{ target = C.Targeting{ side = "player", pick = "all" }, id = 603002622, type = 53, value = -50, time = 999999, icon = 0, group = -1 }, C.SetAnimVariant{ "low" }, C.Say{ side = "player", color = C.Color.red, key = "HP60_MESSAGE1", text = "プレイヤーユニットの毒耐性ダウン" }, C.CureStatus{}, C.Say{ color = C.Color.yellow, key = "HP60_MESSAGE2", text = "状態異常回復" }, C.UseSkill{ index = 6, cutin = C.Cutin.TrueArts, keepGauge = true } }, deferWhileBreak = true },
  { at = 40, stop = true, deferWhileSkill = true, actions = { C.Invincible{ 9999 }, function(self, e) self._trigInvArm = true end, C.AddBarrier{ id = 603002690, hpRate = 0.3, icon = 24 }, C.Say{ color = C.Color.yellow, key = "HP40_BARRIER", text = "ダメージ無効化バリア" }, C.AttachBuff{ target = C.Targeting{ side = "player", pick = "all" }, id = 603002631, type = 180, value = 1, time = 999999, icon = 0, group = -1, script = { id = 546, v1 = 2, v2 = 4 } }, C.Say{ color = C.Color.red, key = "HP40_MESSAGE1", text = "回復装備をロック" }, C.CureStatus{}, C.AttachBuff{ target = C.Targeting{ side = "player", pick = "all" }, id = 603002651, type = 94, value = 80, time = 60, icon = 84 }, C.Say{ side = "player", color = C.Color.red, key = "HP40_MESSAGE2", text = "プレイヤーユニットを病気（被回復量ダウン）にする" }, C.Say{ color = C.Color.yellow, key = "HP40_MESSAGE3", text = "状態異常回復" }, C.UseSkill{ index = 6, cutin = C.Cutin.TrueArts, keepGauge = true } }, deferWhileBreak = true },
  { at = 20, stop = true, deferWhileSkill = true, actions = { C.Invincible{ 9999 }, function(self, e) self._trigInvArm = true end, C.AddBarrier{ id = 603002690, hpRate = 0.35, icon = 24 }, C.Say{ color = C.Color.yellow, key = "HP20_BARRIER", text = "ダメージ無効化バリア" }, C.SetSpineSPGain{ 50 }, C.Say{ color = C.Color.yellow, key = "HP20_MESSAGE1", text = "奥義ゲージ上昇量アップ" }, C.Say{ color = C.Color.yellow, key = "HP20_MESSAGE2", text = "リーダーと同じ属性からの被ダメージ無効" }, C.CureStatus{}, C.Say{ color = C.Color.yellow, key = "HP20_MESSAGE3", text = "状態異常回復" }, C.UseSkill{ index = 6, cutin = C.Cutin.TrueArts, keepGauge = true } }, deferWhileBreak = true },
})

-- 出典: WAVE 2 から先のボスの既定: トリガーの奥義の撃ち終わりで無敵を外す
boss:add(C.SkillFinishWatch{ arm = "_trigInvArm", onFinish = { C.Invincible{ 0 } } })

boss:publish()
