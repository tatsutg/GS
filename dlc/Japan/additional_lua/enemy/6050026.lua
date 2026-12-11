-- 自動生成: spec/サマナーエコーズ50層ギミック.md（佐々木 2026-12-03） → codegen。出典コメントを消さない。穴(TODO)は補足YAMLで埋める。
local C = require('summoner.Choreo')
local boss = C.createEnemyClass{ label = "サマナーエコーズ50層_シーリア", version = 2.8, id = 6050026 }

-- 出典: WAVE 2 から先のボスの既定: ヒットストップ無効
boss:add(C.NoHitStop{})

-- 出典: 奥義ゲージは小技の spine の addSP で溜まる。初め 30・HP0% から 40（佐々木 2026-12-03）。ディシジョン（attack4 を奥義で使う）の addSP は 0
boss:add(C.SpineSPGain{ value = 30, byIndex = { [4] = 0 } })

-- 出典: 開幕の INFO 1・2 行目（黄）。1 行目は既定の文に庇う無効を足した（同じ key なので既定の Say は入らない）
boss:add(C.Start{ C.SetAttackDelay{ 5 }, C.Say{ color = C.Color.yellow, key = "START_MESSAGE1", text = "反射・HP吸収・奥義ゲージ低下耐性・庇う無効" }, C.Say{ color = C.Color.yellow, key = "START_MESSAGE2", text = "クリティカル耐性・全体防御無視無効化" }, C.Say{ color = C.Color.yellow, key = "PROTAGONIST_MESSAGE1", text = "主人公化ユニットがいると被ダメージアップ" } })

-- 出典: 開幕の INFO 4 行目（黄）。3 行目は主人公化（echoes_gen）
boss:add(C.Start{ C.Say{ color = C.Color.yellow, key = "START_MESSAGE3", text = "ダメージの大きいものをターゲット・ターゲットへのダメージアップ" } })

-- 出典: 累計ダメージの大きい者をターゲット（ターゲットのアイコン）・ターゲットへのダメージ 100% アップ（被ダメージ 21 +100）
boss:add(C.HateTarget{ rule = "hate", icon = 14, targetBuff = { id = 605002601, type = 21, value = 100, icon = 139, group = -1 } })

-- 出典: テンプレート 9900129 の Hold（DAMAGEAREA・MAIN 合わせ・描画順 10000）。掴む相手はランダムでなくターゲット（累計ダメージ最大）
boss:add(C.Hold{ bone = "DAMAGEAREA", align = "main", zOrder = 10000, target = C.Targeting{ side = "player", pick = "hate" }, hold = { id = 605002612, type = 89, value = 1, time = 30, icon = 0 } })

-- 出典: ディシジョン（attack4）の glabStart で掴み・掴んだ相手の奥義ゲージ 0・攻撃力 100% ダウン（永続・ディシジョンのたびに重ねる）・INFO（赤。名前付き）／glabEnd で放す
boss:add(C.Timeline{ glabStart = { C.HoldStart{}, C.AddBurstPoint{ target = C.Targeting{ side = "player", pick = "held" }, value = -100000 }, C.StackBuff{ target = C.Targeting{ side = "player", pick = "held" }, id = 605002611, type = 13, value = -100, max = 99, icon = 4, time = 999999, group = -1 }, C.Say{ side = "player", color = C.Color.red, key = "ARTS4_MESSAGE1", text = "の奥義ゲージ0・攻撃力ダウン", name = true, target = C.Targeting{ side = "player", pick = "held" } } }, glabEnd = { C.HoldEnd{} } })

-- 出典: 小技: 1（レーザー射撃）→ 2（突き）→ 3（斬り払い）のくり返し（佐々木 2026-12-03 了承）
boss:add(C.Attack{ sets = { { 1 }, { 2 }, { 3 } }, anim = { [1] = "attack1", [2] = "attack2", [3] = "attack3", [4] = "attack4", [5] = "skill1", [6] = "skill3", [7] = "skill2" } })

-- 出典: 奥義: 5（プロフェシー）→ 6（アポカリプス）のくり返し。4（ディシジョン）・7（エンドレス）は HP トリガーだけ（佐々木 2026-12-03 了承）
boss:add(C.Smash{ sets = { { 5 }, { 6 } }, anim = { [1] = "attack1", [2] = "attack2", [3] = "attack3", [4] = "attack4", [5] = "skill1", [6] = "skill3", [7] = "skill2" } })

-- 出典: HP0%: 10 秒間、最大 HP の 3% を毎秒回復（Regen の rate・seconds）
boss:add(C.Regen{ perSec = 0 })

-- 出典: HP80・40%: ディシジョン／60%: アポカリプス＆物攻装備ロック＆人族キラー／20%: アポカリプス＆防御装備ロック＆神族キラー／0%: エンドレス＆addSP 40＆自然回復（倒れない）。どれもバリア（既定）
boss:add(C.Phases{
  { at = 80, stop = true, deferWhileSkill = true, actions = { C.Invincible{ 9999 }, function(self, e) self._trigInvArm = true end, C.AddBarrier{ id = 605002690, hpRate = 0.1, icon = 24 }, C.Say{ color = C.Color.yellow, key = "HP80_BARRIER", text = "ダメージ無効化バリア" }, C.UseSkill{ index = 4, cutin = C.Cutin.TrueArts, keepGauge = true } }, deferWhileBreak = true },
  { at = 60, stop = true, deferWhileSkill = true, actions = { C.Invincible{ 9999 }, function(self, e) self._trigInvArm = true end, C.AddBarrier{ id = 605002690, hpRate = 0.15, icon = 24 }, C.Say{ color = C.Color.yellow, key = "HP60_BARRIER", text = "ダメージ無効化バリア" }, C.AttachBuff{ target = C.Targeting{ side = "player", pick = "all" }, id = 605002651, type = 180, value = 1, time = 999999, icon = 0, group = -1, script = { id = 546, v1 = 2, v2 = 1 } }, C.AttachBuff{ target = C.Targeting{ pick = "self" }, id = 605002641, type = 72, value = 300, time = 999999, icon = 0, group = -1 }, C.AttachBuff{ target = C.Targeting{ pick = "self" }, id = 605002642, type = 17, value = 1, time = 999999, icon = 0, group = -1, script = { id = 283, v1 = 300, v2 = 1, v3 = 6050283 } }, C.Say{ color = C.Color.red, key = "HP60_MESSAGE1", text = "物攻装備をロック" }, C.Say{ color = C.Color.yellow, key = "HP60_MESSAGE2", text = "人族キラー" }, C.UseSkill{ index = 6, cutin = C.Cutin.TrueArts, keepGauge = true } }, deferWhileBreak = true },
  { at = 40, stop = true, deferWhileSkill = true, actions = { C.Invincible{ 9999 }, function(self, e) self._trigInvArm = true end, C.AddBarrier{ id = 605002690, hpRate = 0.2, icon = 24 }, C.Say{ color = C.Color.yellow, key = "HP40_BARRIER", text = "ダメージ無効化バリア" }, C.UseSkill{ index = 4, cutin = C.Cutin.TrueArts, keepGauge = true } }, deferWhileBreak = true },
  { at = 20, stop = true, deferWhileSkill = true, actions = { C.Invincible{ 9999 }, function(self, e) self._trigInvArm = true end, C.AddBarrier{ id = 605002690, hpRate = 0.25, icon = 24 }, C.Say{ color = C.Color.yellow, key = "HP20_BARRIER", text = "ダメージ無効化バリア" }, C.AttachBuff{ target = C.Targeting{ side = "player", pick = "all" }, id = 605002652, type = 180, value = 1, time = 999999, icon = 0, group = -1, script = { id = 546, v1 = 2, v2 = 3 } }, C.AttachBuff{ target = C.Targeting{ pick = "self" }, id = 605002661, type = 78, value = 300, time = 999999, icon = 0, group = -1 }, C.AttachBuff{ target = C.Targeting{ pick = "self" }, id = 605002662, type = 17, value = 1, time = 999999, icon = 0, group = -1, script = { id = 283, v1 = 300, v2 = 7, v3 = 6050284 } }, C.Say{ color = C.Color.red, key = "HP20_MESSAGE1", text = "防御装備をロック" }, C.Say{ color = C.Color.yellow, key = "HP20_MESSAGE2", text = "神族キラー" }, C.UseSkill{ index = 6, cutin = C.Cutin.TrueArts, keepGauge = true } }, deferWhileBreak = true },
  { at = 0.1, stop = true, deferWhileSkill = true, actions = { C.Invincible{ 9999 }, function(self, e) self._trigInvArm = true end, C.AddBarrier{ id = 605002690, hpRate = 0.3, icon = 24 }, C.Say{ color = C.Color.yellow, key = "HP0_1_BARRIER", text = "ダメージ無効化バリア" }, C.SetSpineSPGain{ 40 }, C.SetRegen{ rate = 0.03, seconds = 10 }, C.Say{ color = C.Color.yellow, key = "HP0_MESSAGE1", text = "奥義ゲージ上昇量アップ・HP回復" }, C.UseSkill{ index = 7, onUse = { C.AttachBuff{ target = C.Targeting{ pick = "self" }, id = 605002671, type = 22, value = 200, time = 60, icon = 11, group = -1 }, C.AttachBuff{ target = C.Targeting{ pick = "self" }, id = 605002672, type = 142, value = 30, time = 60, icon = 229, group = -1 } }, cutin = C.Cutin.TrueArts, keepGauge = true } }, deferWhileBreak = true },
})

-- 出典: ディシジョン（4）の撃ち終わり: ターゲット（掴んだ相手）の累計ダメージを 0（次は 2 番手がターゲット）
boss:add(C.SkillFinishWatch{ onSkill = { 4 }, onFinish = { C.ResetHate{ scope = "target" } } })

-- 出典: エンドレス（7）の撃ち終わり: この奥義中のクリティカル率・スーパークリティカル率アップを外す
boss:add(C.SkillFinishWatch{ onSkill = { 7 }, onFinish = { C.RemoveBuff{ id = 605002671 }, C.RemoveBuff{ id = 605002672 } } })

-- 出典: WAVE 2 から先のボスの既定: トリガーの奥義の撃ち終わりで無敵を外す
boss:add(C.SkillFinishWatch{ arm = "_trigInvArm", onFinish = { C.Invincible{ 0 } } })

-- 出典: 主人公化: いないときつい（主人公化ユニットがいないと被ダメージ ×0.2。echoes/floors/floor50.yaml）
boss:add(C.Defense{
  { mult = 0.2, protagonistPresent = false },
})

boss:publish()
