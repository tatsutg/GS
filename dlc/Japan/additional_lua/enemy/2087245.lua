-- 自動生成: 2026-12-09 ユーザー連絡（クエスト10のボスがクロムに決定）。真EX 2087280 の技構成からギミックを外した形（サイバーマンシー5 クエスト10 2086445 と同じ作り） → codegen。出典コメントを消さない。穴(TODO)は補足YAMLで埋める。
local C = require('summoner.Choreo')
local boss = C.createEnemyClass{ label = "プロフェッサー・クロム", version = 1.2, id = 2087245 }

-- 出典: ヒットストップ・時止め無効（真EX と同じ）
boss:add(C.NoHitStop{})

-- 出典: 奥義ゲージ自然上昇オフ（addSP は AttackSPGain で加算）
boss:add(C.SPGain{ value = 0 })

-- 出典: addSP=15（真EX と同じ。HP70% で20に上げる処理は入れない）
boss:add(C.AttackSPGain{ value = 15 })

-- 出典: attack_delay=7（真EX と同じ）
boss:add(C.Start{ C.SetAttackDelay{ 7 } })

-- 出典: スキル：スキル1 -> スキル2 -> （スキル1 or スキル2） -> 繰り返し（真EX と同じ。出力アップはなし）
boss:add(C.Attack{ sets = { { 1 }, { 2 }, { 1, 2 } }, anim = { [1] = "attack1", [2] = "skill1", [3] = "skill2", [4] = "skill3" } })

-- 出典: 奥義：奥義3 -> 奥義4 -> 繰り返し（真EX と同じ。出力3段の与ダメージアップ・出力超過はなし）
boss:add(C.Smash{ sets = { { 3 }, { 4 } }, anim = { [1] = "attack1", [2] = "skill1", [3] = "skill2", [4] = "skill3" } })

-- [データ] HP 5,000,000・攻撃力500・防御力800・break_capacity 15,000・damage_drop_sp 20・level 70・size 1・状態異常耐性0 は本番マスタ側（確認済み: enemy_master.csv id=2087245）。耐性・被ダメージアップのアビリティ（relation_type=4）も未登録＝データ側（マスタ設定・Choreo外）

boss:publish()
