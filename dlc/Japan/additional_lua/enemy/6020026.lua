-- 自動生成: spec/サマナーエコーズ20層ギミック.md（佐々木 2026-12-03） → codegen。出典コメントを消さない。穴(TODO)は補足YAMLで埋める。
local C = require('summoner.Choreo')
local boss = C.createEnemyClass{ label = "サマナーエコーズ20層_天魔帥ゼ＝レムナ", version = 2.8, id = 6020026 }

-- 出典: WAVE 2 から先のボスの既定: ヒットストップ無効
boss:add(C.NoHitStop{})

-- 出典: 奥義ゲージは小技の spine の addSP（attack1〜6）で溜まる。WAVE 2 から先のボスの値 30（skill1〜3 には無い）
boss:add(C.SpineSPGain{ value = 30 })

-- 出典: 開幕の INFO 1・2 行目（黄）。1 行目は既定の文にダメージ無効化無効を足した（同じ key なので既定の Say は入らない）
boss:add(C.Start{ C.SetAttackDelay{ 5 }, C.Say{ color = C.Color.yellow, key = "START_MESSAGE1", text = "反射・HP吸収・奥義ゲージ低下耐性・ダメージ無効化無効" }, C.Say{ color = C.Color.yellow, key = "START_MESSAGE2", text = "神族キラー" }, C.Say{ color = C.Color.yellow, key = "PROTAGONIST_MESSAGE1", text = "主人公化ユニットがいると被ダメージアップ" } })

-- 出典: 開幕の INFO 4 行目（黄）
boss:add(C.Start{ C.Say{ color = C.Color.yellow, key = "START_MESSAGE3", text = "時間経過で与ダメージアップ（毒・病気で遅延）" } })

-- 出典: 開幕の INFO 5 行目（黄）。威圧返し（佐々木 2026-12-09）
boss:add(C.Start{ C.Say{ color = C.Color.yellow, key = "START_MESSAGE4", text = "威圧返し：威圧無効・威圧を持つユニットのダメージ・ブレイクを軽減" } })

-- 出典: 威圧返し: 威圧を無効（味方の startWave より前に目印 1040499 を付ける・保険でブレイク値を戻す。佐々木 2026-12-09）
boss:add(C.DauntBlock{})

-- 出典: 主人公化: いないときつい（主人公化ユニットがいないと被ダメージ ×0.2。echoes/floors/floor20.yaml）
boss:add(C.Defense{
  { mult = 0.2, protagonistPresent = false },
})

-- 出典: 威圧返し: 威圧を持つユニット（エスト 114・デューク 252・幻聖プラチナ 404）からの被ダメージ・被ブレイク ×0.01（佐々木 2026-12-09。Lv90 未満のプラチナも含める）
boss:add(C.Defense{
  { mult = 0.01, attackerBaseID = { 114, 252, 404 } },
  { mult = 0.01, attackerBaseID = { 114, 252, 404 }, kind = "break" },
})

-- 出典: 小技: 1 → 2 → 3 →（4 か 5）のくり返し（佐々木 2026-12-03 了承）
boss:add(C.Attack{ sets = { { 1 }, { 2 }, { 3 }, { 4, 5 } }, anim = { [1] = "attack1", [2] = "attack2", [3] = "attack3", [4] = "attack4", [5] = "attack5", [6] = "skill1", [7] = "skill2", [8] = "skill3" } })

-- 出典: 奥義ゲージの奥義はマグナ・ランス（6）だけ。この奥義中 クリティカル率 50% アップ（撃ち終わりで外す）
boss:add(C.Smash{ sets = { { 6 } }, onUse = { [6] = { C.AttachBuff{ target = C.Targeting{ pick = "self" }, id = 602002621, type = 22, value = 50, time = 60, icon = 11, group = -1 } } }, anim = { [1] = "attack1", [2] = "attack2", [3] = "attack3", [4] = "attack4", [5] = "attack5", [6] = "skill1", [7] = "skill2", [8] = "skill3" } })

-- 出典: HP トリガーの LockTarget（枠）／ReleaseLocks（解いた味方の奥義ゲージ 0）。INFO はロック（赤）・解除（黄）とも味方の名前付き
boss:add(C.PhantasmLock{ onAllLocked = false, onLock = { C.Say{ side = "player", color = C.Color.red, key = "LOCK_MESSAGE1", text = "をロック", name = true } }, onReleaseUnit = { C.Say{ side = "player", color = C.Color.yellow, key = "RELEASE_MESSAGE1", text = "のロックを解除", name = true } } })

-- 出典: 怪鳥シリーズと同じタイマー: 15 秒で一周・n 回目 +10+5(n−1)%（与ダメージ・回数をアイコンに）。ブレイク中・無敵中は止まる・ボスが毒・病気（どちらでも・両方でも）は 1/3（佐々木 2026-12-03 了承）
boss:add(C.ExtraTimer{ key = "zeremnaRage", maxTime = 15, loopLimit = 999, icon = { 26, 0 }, onRound = { C.StackBuff{ target = C.Targeting{ pick = "self" }, id = 602002601, type = 17, value = 10, step = 5, icon = 26, group = -1 } }, speedRules = { { when = { invincible = true }, speed = 0 }, { when = { breaking = true }, speed = 0 }, { when = { status = { 90, 94, 201, 205 } }, speed = 0.333 } } })

-- 出典: HP80・60・40%: ファンタズム・ロック（左から 1・2・3 番目をロック・前の 1 人を解除して奥義ゲージ 0）＆バリア（既定）／HP0%: 3 番目を解除＆ダーク・シャイニング・ボム（バリアなし・撃ち終わりで倒れる）
boss:add(C.Phases{
  { at = 80, stop = true, deferWhileSkill = true, actions = { C.Invincible{ 9999 }, function(self, e) self._trigInvArm = true end, C.AddBarrier{ id = 602002690, hpRate = 0.1, icon = 24 }, C.Say{ color = C.Color.yellow, key = "HP80_BARRIER", text = "ダメージ無効化バリア" }, C.UseSkill{ index = 7, onUse = { C.LockTarget{ slot = 0 } }, cutin = C.Cutin.TrueArts, keepGauge = true } }, deferWhileBreak = true },
  { at = 60, stop = true, deferWhileSkill = true, actions = { C.Invincible{ 9999 }, function(self, e) self._trigInvArm = true end, C.AddBarrier{ id = 602002690, hpRate = 0.15, icon = 24 }, C.Say{ color = C.Color.yellow, key = "HP60_BARRIER", text = "ダメージ無効化バリア" }, C.ReleaseLocks{ resetGauge = true }, C.UseSkill{ index = 7, onUse = { C.LockTarget{ slot = 1 } }, cutin = C.Cutin.TrueArts, keepGauge = true } }, deferWhileBreak = true },
  { at = 40, stop = true, deferWhileSkill = true, actions = { C.Invincible{ 9999 }, function(self, e) self._trigInvArm = true end, C.AddBarrier{ id = 602002690, hpRate = 0.2, icon = 24 }, C.Say{ color = C.Color.yellow, key = "HP40_BARRIER", text = "ダメージ無効化バリア" }, C.ReleaseLocks{ resetGauge = true }, C.UseSkill{ index = 7, onUse = { C.LockTarget{ slot = 2 } }, cutin = C.Cutin.TrueArts, keepGauge = true } }, deferWhileBreak = true },
  { at = 0.1, stop = true, deferWhileSkill = true, actions = { C.Invincible{ 9999 }, function(self, e) self._trigInvArm = true end, C.ReleaseLocks{ resetGauge = true }, C.UseSkill{ index = 8, onUse = { C.AttachBuff{ target = C.Targeting{ pick = "self" }, id = 602002622, type = 22, value = 100, time = 60, icon = 11, group = -1 } }, cutin = C.Cutin.TrueArts, keepGauge = true } }, deferWhileBreak = true },
})

-- 出典: マグナ・ランス（6）の撃ち終わりでクリティカル率 50% アップを外す（この奥義中だけ）
boss:add(C.SkillFinishWatch{ onSkill = { 6 }, onFinish = { C.RemoveBuff{ id = 602002621 } } })

-- 出典: ダーク・シャイニング・ボム（8。HP0% だけ）の撃ち終わり: クリティカル率 100% アップを外す・無敵を外して倒れる
boss:add(C.SkillFinishWatch{ onSkill = { 8 }, onFinish = { C.RemoveBuff{ id = 602002622 }, C.Invincible{ 0 }, C.SetHP{ 0 } } })

-- 出典: WAVE 2 から先のボスの既定: トリガーの奥義の撃ち終わりで無敵を外す
boss:add(C.SkillFinishWatch{ arm = "_trigInvArm", onFinish = { C.Invincible{ 0 } } })

boss:publish()
