------
-- summoner.Choreo.Components.Defense
--
-- 被ダメージ補正（takeDamageValue）を「ルール列」で宣言する Component。
-- 各ルール: 条件が成立すれば mult（倍率）か set（固定値）で event.value を補正。上から順に適用。
--
-- ⚠ takeDamageValue を使うため boss version >= 1.1。
-- ⚠ 魔法/物理ダメージ軽減は Lua からクリーンに判定できない → データのバフ（魔法耐性等）= AttachBuff で行う。
--
-- @example
--     boss:add(Defense{
--         { mult = 0.2, bossStatus = {89,90,91,92,93,94,95,96} },  -- 自分が状態異常中は被ダメ×0.2
--         { mult = 0.1, attackerRace = 8 },                        -- 攻撃側が種族8 なら×0.1（親種族も判定）
--         { mult = 0.01, attackerElement = 1 },                    -- 攻撃側が火属性 なら×0.01
--         { set = 1, when = function(self, e) return self.btActive end }, -- 任意条件でダメージ1
--         { mult = 0.5 },                                          -- 条件なし＝常時×0.5
--     })
--     -- Mode の状態のあいだだけ軽減（例: 爆走状態は被ダメ×0.2）:
--     boss:add(Defense{ { mult = 0.2, mode = 'dash' } })
--     -- 指定キャラ（コラボユニット等）以外からのダメージを半減:
--     boss:add(Defense{ { mult = 0.5, attackerBaseID = { 352, 353, 354 }, negate = true } })
--     -- 編成の属性数で倍率（編成時固定・死亡しても不変）:
--     boss:add(Defense{ { byCount = {[1]=0.5,[2]=0.8,[3]=1.0,[4]=1.2}, countPartyElements = true } })
--     -- 編成の種族数で倍率＋死亡で減少（live）:
--     boss:add(Defense{ { byCount = {[1]=0.5,[2]=0.8,[3]=1.0,[4]=1.2}, countParty = { by='race', live=true } } })
--     -- ブレイク中でないときだけ被ダメ×0.01（ブレイクダメージは takeBreakeDamageValue なので掛からない）:
--     boss:add(Defense{ { mult = 0.01, breaking = false } })
--     -- 指定キャラからの被ブレイクを ×0.01（kind = 'break'。被ダメージには掛からない。MEGA_D-9989 20 層 威圧返し）:
--     boss:add(Defense{ { mult = 0.01, attackerBaseID = { 114, 252, 404 } },
--                       { mult = 0.01, attackerBaseID = { 114, 252, 404 }, kind = 'break' } })
--
-- ルールのキー:
--   当てる先:
--     kind           'damage'（既定。被ダメージ takeDamageValue）/ 'break'（被ブレイク takeBreakeDamageValue）。
--                    'break' のルールは被ダメージには掛からず、'damage' のルールは被ブレイクには掛からない。
--                    条件・効果・絞り込みは同じものが使える（攻撃側は event.enemy。オービット弾は祖先）。
--                    ⚠ 'break' は takeBreakeDamageValue を使うため boss version >= 1.3（yaml_to_lua が上げる）。
--                    ⚠ Break（breakByCount 等）と一緒に使うと掛け算（登録の順に掛かる。順は結果に影響しない）。
--   効果: mult=倍率 / set=固定値 / pow=べき乗（0.5 で平方根。0 以下のダメージは変えない）/ cap=上限。1 ルールに 1 つ（set → pow → cap → mult の順に見て、最初の 1 つだけ使う）
--         mult は数値・関数・動的値テーブル（Actions.resolveValue と同じ書式）。
--         例: Mode が transform の間は被ダメを平方根に → { pow = 0.5, mode = 'transform' }（覇罪皇ギアベールの変身中）
--         例: 樹属性の被ダメ ×[1÷(3+階層×0.05)] → { mult = { base = 3, perFloor = 0.05, inverse = true }, attackerMainElement = 3 }（デグルマグナ。主属性だけ）
--         cap は 1HIT のダメージ上限（超えた分を切る。値は整数に切り捨て）。数値・関数・動的値テーブル。
--         出典: 実ボスの takeDamageValue 慣用（`event.value > 9999 and 9999 or event.value`。unit/501491111.lua ほか）／
--               モキュオンチャレンジ unit/502041311.lua（スパクリは別の上限・上限は共有の回数で上がる）。
--         例: 1HIT 9,999（スパクリは 30,000）。共有カウンタの回数で [(1+0.2×回数)×上限]。全ての補正は上限の後 → 先頭に置く
--             { cap = { counter = 'rekyuKill', base = 9999, per = 1999.8, maxCount = 20, floor = true }, superCritical = false }
--             { cap = { counter = 'rekyuKill', base = 30000, per = 6000, maxCount = 20, floor = true }, superCritical = true }
--   カウント依存倍率:
--     byCount        table    count(0,1,2,...) -> 倍率。countStatus / countBleed / countParty(Elements) / countStack と併用。
--                             値は数値のほか動的値テーブルも可（{ perFloor = 4 } ＝ 階層×4。Actions.resolveValue）
--     byCountOver    number   byCount にキーが無いとき（上限超過）の倍率（byCount と同じく動的値も可）
--     countStatus    table    自分が持つ condition type の配列（成立数を count とする）
--     countBleed     bool     自分の出血を Lv の数だけ count に足す（出血 Lv2 なら 2）。
--                             出血は type 21 にグループ 21011 と value5＝Lv を持たせた condition
--                             （skill_effect.lua の出血付与。Lv の読み方は id_257 と同じ getValue5）
--     countStack     number   自分の condition（この ID）の段数（getNumber。StackBuff で積んだ数）を count とする。
--                             無ければ 0。例: 奥義を撃つたびに StackBuff で積む「ひび」の数で被ダメージ倍率を変える
--                             （草案 メイン39章HARD クオ・ヴァディスの白亜の殻）
--     countMinions   bool     [[Minions]]（trackCount）が数えた場の雑魚の生存数（self._minionCount）を count とする。
--                             ホストが数えて配信した数なので全端末で同じ。Minions が無い・まだ数えていなければ 0。
--                             例: 場の冥蟲の数でボスの被ダメージ ×1.0・0.8・0.5…（MEGA_D-9989 10 層 冥蟲姫ラドアクネ）
--     maxCount       number   count の上限（countStatus / countBleed / countParty / countStack / countMinions 共通）
--     countParty     table    プレイヤー編成の distinct 数を count とする（汎用形）:
--                               by    'element'(属性。主・副とも数える。D24) | 'mainElement'(主属性だけ。D40・D41) | 'race'(種族/getRaceType)  既定 'element'
--                               live  true=被弾ごとに生存ユニットのみ再カウント（死亡で減少）
--                                     false/省略=編成が揃った時点で確定・以降不変（編成時固定）
--                                       ⚠ 編成時固定はホストが数を決定し全端末へ配信する（Sync）。
--                                          OnLoad(=TeamUnit::onEnter) は addChild が _TeamUnits.insert より
--                                          先に走るため、その時点ではパーティが揃っておらず、マルチでは
--                                          端末ごとに数がずれる。確定は update でホストが行う。
--     countPartyElements bool  countParty = { by='element', live=false } の従来別名（編成時固定の属性数）。
--   条件（複数指定時は when > mode > attackerBaseID > attackerRace > attackerElement > attackerMainElement >
--         attackerAttribute > attackerStatus > attackerAbility > attackerTarget > attackerProtagonist > protagonistPresent >
--         attackerLeaderElement > bossStatus の順で1つだけ評価）:
--     when           function(self, event) -> bool   任意条件（エスケープ）
--     mode           string|table  [[Mode]] の現在状態名（リストはいずれか一致）。
--                                  「怒り/飛行/暴走 状態のあいだだけ被ダメ補正」を escape 無しで書くための条件。
--     attackerBaseID number|table  攻撃側のキャラ識別ID（getBaseID3。リストはいずれか一致）
--                                  ⚠ getBaseID3 = unit_id / 10000 - 10000（例 unit_id 103527112 → 352）。
--                                     実ボス慣用（`getBaseID3() == 407` 等）と Targeting{pick='byBaseID'} と同じ次元。
--     attackerRace   number   攻撃側(event.enemy)の種族（親 TeamUnit の種族も判定）
--     attackerElement number  攻撃側の属性（主・副のどちらかが一致。hasElement。MEGA_D-9936）
--     attackerMainElement number  攻撃側の主属性だけ（getElementType。副属性は見ない。D39: 神焔竜デグルマグナ）
--     attackerAttribute string|number|table  攻撃の種別 'physical'(1) / 'magic'(2)（getDamageAffectInfo().skillAttribute。オービット弾は祖先で判定）。
--                                  リストはいずれか一致。negate と組むと「物理でも魔法でもない（0 無・3 物魔）」:
--                                  { set = 1, attackerAttribute = { 'physical', 'magic' }, negate = true }
--     attackerStatus number|table  攻撃側が持つ condition type（いずれか）。オービット弾は祖先で判定。
--                                  「状態異常の敵からのダメージを軽減」の定型（escape 不要）。
--     attackerAbility number|table  攻撃側（オービット弾は祖先）が持つアビリティの skill_master id（いずれか）。
--                                  マスタから作ったバフ（getSkillDBID() > 0）の getID() で見る。Lua から直接付けたバフは見ない。
--                                  「キラーを持たないユニットからのダメージ軽減」: { mult = 0.8, attackerAbility = {...}, negate = true }
--                                  ⚠ YAML ではキラーの名前で書ける（attackerKiller: [精霊族, 水属性]。yaml_to_lua が id に展開する）。
--                                  ⚠ 攻撃元が取れない被弾（継続ダメージなど）は negate でも不成立（＝等倍）。
--     attackerProtagonist bool  攻撃側（オービット弾は祖先）が主人公化中（getIsProtagonistMode）。MEGA_D-9982
--                                  「主人公化ユニットからの被ダメージアップ」: { mult = 1.5, attackerProtagonist = true }
--     protagonistPresent bool   プレイヤー側に主人公化中のユニットがいる（Team:getProtagonistUnit。攻撃者は問わない）。MEGA_D-9982
--                                  「主人公化ユニットがいると被ダメージアップ」: { mult = 1.2, protagonistPresent = true }
--       protagonistType number|table  上の 2 つをタイプで絞る（Team:getProtagonistType。1 覇道・4 天命・5 終焉・6 破壊・7 進撃）。省略でどのタイプでも
--       ⚠ 主人公化中は 1 チームに 1 体だけ（別タイプが発動すると入れ替わる）。解けるのは死亡とクロスの交代だけ。
--       ⚠ 攻撃元が無い（attackerProtagonist）・チームが取れない・主人公化の API が無いアプリでは、true/false によらず不成立
--         （古いアプリで DLC の Lua が動いても落とさない。false 指定でも掛からない）。
--       ⚠ 1 ルールに条件は 1 つだけ（protagonistType だけ・ほかの条件と同じルールは yaml_to_lua がエラーにする）。
--       ⚠ 倍率は takeDamageValue で 1 回だけ掛かる（ダメージは攻撃した端末で計算され、確定値が他の端末へ届く）。
--     attackerLeaderElement bool  攻撃側（オービット弾は祖先）の主属性が、プレイヤー側のリーダーの主属性と同じ（副属性は見ない）。
--                                  リーダーは getIsLeader（戦闘不能でも枠を見る＝getTeamUnit(i, true)）。見つからなければ一番小さい枠。
--                                  攻撃元・リーダーが取れなければ true/false によらず不成立。MEGA_D-9989 30 層 餓霊樹モルドーラ
--                                  「リーダーと同じ属性からのダメージを 1」: { set = 1, attackerLeaderElement = true }
--     bossStatus     number|table  自分が持つ condition type（いずれか）
--     （無指定）      常時
--   条件の反転:
--     negate         bool     true で条件の成立を反転（「◯◯以外」）。条件無指定に付けると常に不成立。
--                             例: { mult = 0.5, attackerBaseID = {352,353,354}, negate = true }
--                                 ＝ 指定キャラ**以外**からのダメージを半減（コラボユニット優遇 等）
--   ブレイク状態での絞り込み（上の条件と AND。negate の対象外）:
--     breaking       bool     true=ブレイク中だけ / false=ブレイク中でないときだけ（unit:isBreak()）。
--                             例: { mult = 0.01, breaking = false } / { mult = 2, attackerElement = 1, breaking = true }
--   HP トリガーでの絞り込み（breaking と同じく上の条件と AND。negate の対象外）:
--     afterPhase     number   [[Phases]] の at がこの値のフェーズが発火した後だけ（self._phaseFiredAt。全端末で同じ）。
--                             skipInBreak でブレイク中に使用済みになったフェーズは発火に数えない（効かないまま）。
--                             例: HP20% の後だけリーダーと同じ属性からは 1 → { set = 1, attackerLeaderElement = true, afterPhase = 20 }
--   クリティカルでの絞り込み（breaking と同じく上の条件と AND。negate の対象外）:
--     critical       bool     true=クリティカル（スパクリを含む）の被弾だけ / false=クリティカルでない被弾だけ
--     superCritical  bool     true=スーパークリティカルの被弾だけ / false=スーパークリティカルでない被弾だけ
--                             被弾情報（getDamageAffectInfo）は OnTakeCritical と同じく攻撃側（オービット弾は祖先）から読み、
--                             攻撃元が取れなければ自分側から読む（engine は攻撃側・受け手側の両方に同じ値を書く）。
------
local _NAME = 'summoner.Choreo.Components.Defense'
local _G = _G

local Events = require('summoner.Choreo.Events')
local Sync = require('summoner.Choreo.Components.Sync')
local Party = require('summoner.Choreo.Party')
local Actions = require('summoner.Choreo.Actions')

-- 編成時固定(live=false)のカウントを同期するチャンネル名（次元ごとに1本＝数値1つを配信）。
-- mainElement は主属性だけの種類（MEGA_D-9936 D40・D41）。編成時固定の数をホストが配信するチャンネルも別にする
local FROZEN_CHANNEL = { element = 'defPartyElement', race = 'defPartyRace', mainElement = 'defPartyMainElement' }

-- 出血の condition のグループ（skill_effect.lua の出血付与が setGroupID(21011) で付ける）
local BLEED_GROUP = 21011

-- 出血 Lv（出血していなければ 0。value5 が入っていなければ 1）
local function bleedLevel(cond)
    local c = cond:findConditionWithGroupID(BLEED_GROUP)
    if c == nil then
        return 0
    end
    local lv = c:getValue5()
    if lv == nil or lv < 1 then
        return 1
    end
    return lv
end

-- ルールの「パーティ数カウント」指定を正規化して返す（無ければ nil）。
--   戻り: { by = 'element'|'race', live = bool }
local function partyCountSpec(rule)
    local cfg = rule.countParty
    if cfg ~= nil then
        return {
            by = (cfg.by == 'race' or cfg.by == 'mainElement') and cfg.by or 'element',
            live = cfg.live == true,
        }
    end
    if rule.countPartyElements then
        return { by = 'element', live = false }   -- 従来別名（属性・編成時固定）
    end
    return nil
end

-- パーティ（プレイヤー側）の distinct な属性数 / 種族数を数える。
--   実体は summoner.Choreo.Party（Action の動的 value = countParty と共有する唯一の実装）。
-- ⚠ engine の Team::getTeamUnit は死亡ユニットに NULL を返す（force=false 既定）ため、
--   ここで数えられるのは常に「生存ユニット」。死亡で数は自然に減る。
--   編成時固定(live=false)はこの値をホストが1回だけ確定・配信して固定する（下の frozen 経路）。
local countPartyDistinct = Party.countDistinct

-- カウントを計算（状態異常の数 / パーティの属性数・種族数）
--   cachedFrozen: 編成時固定(live=false)用にホストが確定・配信した数。{ element = n, race = n }
local function computeCount(self, event, rule, cachedFrozen)
    if rule.countMinions then
        return self._minionCount or 0                 -- Minions（trackCount）がホストで数えて配った数
    end
    if rule.countStack ~= nil then
        -- StackBuff が積んだ段数（アイコンの数値＝getNumber）。外されていれば 0
        local c = (event.unit or self.unit):getTeamUnitCondition():findConditionWithID(rule.countStack)
        if c == nil then
            return 0
        end
        return c:getNumber() or 0
    end
    if rule.countStatus ~= nil or rule.countBleed then
        local cond = (event.unit or self.unit):getTeamUnitCondition()
        local c = 0
        if rule.countStatus ~= nil then
            for i = 1, #rule.countStatus do
                if cond:findConditionWithType(rule.countStatus[i]) ~= nil then
                    c = c + 1
                end
            end
        end
        if rule.countBleed then
            c = c + bleedLevel(cond)
        end
        return c
    end
    local spec = partyCountSpec(rule)
    if spec ~= nil then
        if spec.live then
            -- 被弾ごとに再カウント（死亡で変化）。端末ローカルで決定的なので同期不要。
            return countPartyDistinct(spec.by)
        end
        -- 編成時固定: ホストが確定して配信した数を使う（全端末で同一）。
        -- 未確定（配信前に被弾した等）の場合のみその場で数える（ホスト/ゲストで同値になる想定の保険）。
        local cached = cachedFrozen[spec.by]
        if cached ~= nil then
            return cached
        end
        return countPartyDistinct(spec.by)
    end
    return 0
end

-- 攻撃側ユニット（オービット弾なら祖先ユニットまで遡る。出典 2004556 の getAncestorUnit）
local function attackerUnit(event)
    local a = event.enemy
    if a == nil then return nil end
    while a:getParentTeamUnit() ~= nil do
        a = a:getParentTeamUnit()
    end
    return a
end

-- プレイヤー側のリーダー（getIsLeader）。戦闘不能でも枠で見る（getTeamUnit(i, true)）。いなければ一番小さい枠（Team::getLeader と同じ規約）。
-- ⚠ マルチでは getIsLeader が index 0 固定（Targeting の leader と同じ）。MEGA_D-9989
local function leaderUnit()
    local battle = megast.Battle:getInstance()
    local team = battle ~= nil and battle.getTeam ~= nil and battle:getTeam(true) or nil
    if team == nil then return nil end
    local first = nil
    for i = 0, 7 do
        local u = team:getTeamUnit(i, true)
        if u ~= nil then
            if u:getIsLeader() then return u end
            if first == nil then first = u end
        end
    end
    return first
end

-- 主人公化のタイプの絞り（rule.protagonistType）に team の主人公化のタイプが合うか（絞りが無ければ true）。MEGA_D-9982
local function protagonistTypeMatches(rule, team)
    local want = rule.protagonistType
    if want == nil then return true end
    if type(want) == 'number' then want = { want } end
    local t = (team ~= nil and team.getProtagonistType ~= nil) and team:getProtagonistType() or 0
    for i = 1, #want do
        if t == want[i] then return true end
    end
    return false
end

local function conditionMatches(self, event, rule)
    if rule.when ~= nil then
        return rule.when(self, event) and true or false
    end
    if rule.mode ~= nil then
        -- Mode Component の現在状態（dispatcher._mode）。Mode 未使用なら nil＝常に不成立。
        local modes = rule.mode
        if type(modes) == 'string' then modes = { modes } end
        for i = 1, #modes do
            if self._mode == modes[i] then return true end
        end
        return false
    end
    if rule.attackerBaseID ~= nil then
        local a = attackerUnit(event)
        if a == nil then return false end
        local ids = rule.attackerBaseID
        if type(ids) == 'number' then ids = { ids } end
        local baseID = a:getBaseID3()
        for i = 1, #ids do
            if baseID == ids[i] then return true end
        end
        return false
    end
    if rule.attackerRace ~= nil then
        local a = event.enemy
        if a == nil then return false end
        if a:getRaceType() == rule.attackerRace then return true end
        local p = a:getParentTeamUnit()
        return p ~= nil and p:getRaceType() == rule.attackerRace
    end
    if rule.attackerElement ~= nil then
        local a = event.enemy
        return a ~= nil and a:hasElement(rule.attackerElement)   -- 副属性でも当てはまる（MEGA_D-9936）
    end
    if rule.attackerMainElement ~= nil then
        local a = event.enemy
        return a ~= nil and a:getElementType() == rule.attackerMainElement   -- 主属性だけ（MEGA_D-9936 D39）
    end
    if rule.attackerAttribute ~= nil then
        -- 物理/魔法（出典 gb_601601 物理耐性: getDamageAffectInfo().skillAttribute == 1）。リストはいずれか一致
        local a = attackerUnit(event)
        if a == nil then return false end
        local attr = a:getTeamUnitCondition():getDamageAffectInfo().skillAttribute
        local wants = rule.attackerAttribute
        if type(wants) ~= 'table' then wants = { wants } end
        for i = 1, #wants do
            local want = wants[i]
            if want == 'physical' then want = 1 elseif want == 'magic' then want = 2 end
            if attr == want then return true end
        end
        return false
    end
    if rule.attackerStatus ~= nil then
        -- 攻撃側が状態異常か（オービット弾は祖先ユニットで判定）。
        -- 「状態異常の敵からのダメージを軽減」の定型。出典: 2081580 findDeBuffFlg / 炎怪鳥の燃焼判定。
        local a = attackerUnit(event)
        if a == nil then return false end
        local cond = a:getTeamUnitCondition()
        local types = rule.attackerStatus
        if type(types) == 'number' then types = { types } end
        for i = 1, #types do
            if cond:findConditionWithType(types[i]) ~= nil then return true end
        end
        return false
    end
    if rule.attackerAbility ~= nil then
        -- 攻撃側（オービット弾は祖先）が指定のアビリティ（skill_master id）を持つか。
        -- アビリティのバフは getID() が元の skill_master id（BattleSkill が ConditionData の DBID に入れる）。
        local a = attackerUnit(event)
        if a == nil then return false end
        local ids = rule._abilitySet
        if ids == nil then
            ids = {}
            local list = rule.attackerAbility
            if type(list) == 'number' then list = { list } end
            for i = 1, #list do ids[list[i]] = true end
            rule._abilitySet = ids
        end
        local cond = a:getTeamUnitCondition()
        local n = cond:getAllConditionsSize()
        for i = 0, n - 1 do
            local c = cond:getAllConditionsAt(i)
            if c ~= nil and ids[c:getID()] and c:getSkillDBID() > 0 then return true end
        end
        return false
    end
    if rule.attackerTarget ~= nil then
        -- 攻撃側（オービット弾は祖先）が HateTarget のターゲット（count で上位 N 体にしたときはその全員）か。
        -- 出典: サマナーエコーズ 22層 醒魔槍神アルヴィナの「ターゲットからの被ダメージ×0.5」。
        local a = attackerUnit(event)
        if a == nil then return false end
        local ok, idx = pcall(a.getIndex, a)
        local set = self._hateTargetSet
        local isTarget = ok and idx ~= nil and set ~= nil and set[idx] == true
        return isTarget == (rule.attackerTarget ~= false)
    end
    if rule.attackerProtagonist ~= nil then
        -- 攻撃側（オービット弾は祖先）が主人公化中か。MEGA_D-9982
        -- 攻撃元が無い・主人公化の API が無いアプリでは true/false によらず不成立（attackerTarget と同じ扱い）
        local a = attackerUnit(event)
        if a == nil or a.getIsProtagonistMode == nil then return false end
        local isP = a:getIsProtagonistMode() == true
        if isP then
            isP = protagonistTypeMatches(rule, a:getTeam())
        end
        return isP == (rule.attackerProtagonist ~= false)
    end
    if rule.protagonistPresent ~= nil then
        -- プレイヤー側に主人公化中のユニットがいるか（攻撃者は問わない）。MEGA_D-9982
        -- チームが取れない・主人公化の API が無いアプリでは true/false によらず不成立
        local team = megast.Battle:getInstance():getTeam(true)
        if team == nil or team.getProtagonistUnit == nil then return false end
        local u = team:getProtagonistUnit()
        local present = u ~= nil and u ~= false and protagonistTypeMatches(rule, team)
        return present == (rule.protagonistPresent ~= false)
    end
    if rule.attackerLeaderElement ~= nil then
        -- 攻撃側（オービット弾は祖先）の主属性がリーダーの主属性と同じか。MEGA_D-9989
        local a = attackerUnit(event)
        local leader = leaderUnit()
        if a == nil or leader == nil then return false end
        local same = a:getElementType() == leader:getElementType()
        return same == (rule.attackerLeaderElement ~= false)
    end
    if rule.bossStatus ~= nil then
        local cond = (event.unit or self.unit):getTeamUnitCondition()
        local types = rule.bossStatus
        if type(types) == 'number' then types = { types } end
        for i = 1, #types do
            if cond:findConditionWithType(types[i]) ~= nil then return true end
        end
        return false
    end
    return true   -- 条件なし＝常時
end

-- 被弾情報（クリ・スパクリ）。攻撃側（オービット弾は祖先）から読み、攻撃元が取れなければ自分側から読む（OnTakeCritical と同じ）
local function damageAffectInfo(self, event)
    local a = attackerUnit(event)
    if a == nil then
        a = event.unit or self.unit
    end
    if a == nil then
        return nil
    end
    return a:getTeamUnitCondition():getDamageAffectInfo()
end

-- negate=true で条件成立を反転（「◯◯以外」）。breaking・critical・superCritical はその外側で AND（反転しない）。
local function ruleMatches(self, event, rule)
    if rule.breaking ~= nil and (event.unit or self.unit):isBreak() ~= rule.breaking then
        return false
    end
    if rule.afterPhase ~= nil and not (self._phaseFiredAt ~= nil and self._phaseFiredAt[rule.afterPhase] == true) then
        return false
    end
    if rule.critical ~= nil or rule.superCritical ~= nil then
        local info = damageAffectInfo(self, event)
        local isSuper = info ~= nil and info.superCritical == true
        local isCritical = info ~= nil and (info.critical == true or isSuper)
        if rule.critical ~= nil and isCritical ~= rule.critical then
            return false
        end
        if rule.superCritical ~= nil and isSuper ~= rule.superCritical then
            return false
        end
    end
    if rule.attackerAbility ~= nil and attackerUnit(event) == nil then
        -- 攻撃元が取れない被弾（継続ダメージなど）は、negate でも掛けない（持っているか分からないので等倍）。
        return false
    end
    local matched = conditionMatches(self, event, rule)
    if rule.negate then
        return not matched
    end
    return matched
end

local function Defense(rules)
    local component = { name = 'Defense' }

    -- 編成時固定(live=false)で使う次元(element/race)を洗い出す。
    -- （live=true のルールは毎回その場で数えるため同期・キャッシュ不要）
    local frozenDims = {}   -- 宣言順の配列（チャンネル open 順を決定的にするため配列で持つ）
    local seenDim = {}
    for i = 1, #rules do
        local spec = partyCountSpec(rules[i])
        if spec ~= nil and not spec.live and not seenDim[spec.by] then
            seenDim[spec.by] = true
            table.insert(frozenDims, spec.by)
        end
    end
    local anyFrozen = #frozenDims > 0

    local cachedFrozen = {}   -- { element = n, race = n, mainElement = n }（ホスト決定→全端末で埋まる）

    -- 編成が揃ったか。OnLoad(TeamUnit::onEnter) は addChild が _TeamUnits.insert より先に走るため
    -- その時点では 0〜途中までしか見えない。1体以上見えたら「揃った」とみなして確定する。
    -- （ホストのみが判定し、結果を配信するのでゲストの見え方には依存しない）
    local function partyReady()
        local team = megast.Battle:getInstance():getTeam(true)
        for i = 0, 7 do
            if team:getTeamUnit(i) ~= nil then return true end
        end
        return false
    end

    -- ホストが update で1回だけ各次元の数を確定し、全端末へ配信する。
    local function onUpdate(self, event)
        if self._defFrozenDone then return end
        if not self.isHostPlayer then return end
        if not partyReady() then return end
        for i = 1, #frozenDims do
            local by = frozenDims[i]
            self:hostDecide(FROZEN_CHANNEL[by], countPartyDistinct(by))
        end
        self._defFrozenDone = true
    end

    -- 当てる先（kind）ごとにルールを分ける。'damage' は既定
    local damageRules, breakRules = {}, {}
    for i = 1, #rules do
        local kind = rules[i].kind
        if kind == nil or kind == 'damage' then
            table.insert(damageRules, rules[i])
        elseif kind == 'break' then
            table.insert(breakRules, rules[i])
        else
            error("Choreo.Defense: kind は 'damage' か 'break': " .. tostring(kind))
        end
    end

    local function applyRules(self, event, list)
        for i = 1, #list do
            local rule = list[i]
            if ruleMatches(self, event, rule) then
                if rule.byCount ~= nil then
                    -- カウント依存倍率（状態異常数 / 出血Lv / 属性数 / 種族数 → テーブル）
                    local count = computeCount(self, event, rule, cachedFrozen)
                    if rule.maxCount ~= nil and count > rule.maxCount then
                        count = rule.maxCount
                    end
                    local m = rule.byCount[count]
                    if m == nil then m = rule.byCountOver end
                    if m ~= nil then
                        event.value = event.value * Actions.resolveValue(m, self, event)
                    end
                elseif rule.set ~= nil then
                    event.value = rule.set
                elseif rule.pow ~= nil then
                    -- べき乗（0.5 で平方根）。0 以下のダメージはそのまま
                    if event.value > 0 then
                        event.value = event.value ^ rule.pow
                    end
                elseif rule.cap ~= nil then
                    -- 1HIT のダメージ上限（整数に切り捨て。0.2 刻みの率の誤差よけに微小値を足す）
                    local c = Actions.resolveValue(rule.cap, self, event)
                    if c ~= nil then
                        c = math.floor(c + 0.000001)
                        if event.value > c then
                            event.value = c
                        end
                    end
                elseif rule.mult ~= nil then
                    -- 数値はそのまま / 関数倍率（任意）/ { base, perFloor, inverse } 等の動的倍率
                    local m = Actions.resolveValue(rule.mult, self, event)
                    event.value = event.value * m
                end
            end
        end
    end

    local function onDamage(self, event)
        applyRules(self, event, damageRules)
    end

    local function onBreakDamage(self, event)
        applyRules(self, event, breakRules)
    end

    function component.initialize(dispatcher)
        if anyFrozen then
            -- 編成時固定はホストが決めて全端末へ配信する（Phases と同じ Sync 経路）。
            if not dispatcher:hasComponent('Sync') then
                dispatcher:add(Sync.create())
            end
            -- 次元ごとに1チャンネル（1チャンネル＝数値1つ）。宣言順に open してポートを決定的にする。
            for i = 1, #frozenDims do
                local by = frozenDims[i]
                dispatcher:openChannel(FROZEN_CHANNEL[by], function(self, value)
                    cachedFrozen[by] = value   -- ホストは hostDecide 時、ゲストは受信時に同じ値が入る
                end)
            end
            dispatcher:addEventListener(Events.OnUpdate, onUpdate)
        end
        if #damageRules > 0 then
            dispatcher:addEventListener(Events.takeDamageValue, onDamage)
        end
        if #breakRules > 0 then
            dispatcher:addEventListener(Events.takeBreakeDamageValue, onBreakDamage)
        end
    end

    return component
end

_G.package.loaded[_NAME] = Defense
return Defense
