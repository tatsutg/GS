------
-- summoner.Choreo.Actions
--
-- Action カタログ。仕様: _WORK/lua/docs/09-action-catalog.md
-- 各 Action は Action.define で生成された callable 値オブジェクト。
-- トリガー Component から Action.runActions(dispatcher, event, {...}) で実行される。
------
local _NAME = 'summoner.Choreo.Actions'
local _M = {}
local _G = _G

local Action = require('summoner.Choreo.Action')
local Buff = require('summoner.Choreo.Buff')
local Message = require('summoner.Choreo.Message')
local Random = require('summoner.Random')
local Party = require('summoner.Choreo.Party')
local Counter = require('summoner.Choreo.Counter')
local Formula = require('summoner.Choreo.Formula')

local resolveTarget = Action.resolveTarget

-- 対象（1 体・列・nil）ごとに fn を呼ぶ。method を持たない table は列（Targeting の pick: all・held などが返す配列）とみなす。
local function eachTarget(target, method, fn)
    if target == nil then return end
    if type(target) == 'table' and target[method] == nil then
        for i = 1, #target do
            fn(target[i])
        end
        return
    end
    fn(target)
end

------
-- 動的な値の解決（AttachBuff / StackBuff / StackDebuff の value と time）。
-- 数値はそのまま。テーブルなら宣言に従って実行時に算出する（「パーティの属性数×10%」等）。
--
--   value = 30                                          -- 静的
--   value = { countParty = 'element', per = 10 }        -- 生存プレイヤーの属性数 × 10
--   value = { countParty = 'race', per = 25 }           -- 種族数 × 25
--   value = { countParty = 'element', per = 10, base = 5, max = 50 }
--   value = { base = 100, perFloor = 30 }               -- 階層比例（グラバト・鉱山）: 100 + 階層×30
--   value = { base = 3, perFloor = 0.05, inverse = true } -- 逆数: 1 ÷ (3 + 階層×0.05)（Defense の mult 等）
--   time  = { base = 1, perUse = 2 }                    -- 使用回数比例: 1 + 使用回数×2（onUse の中で使う）
--   value = { counter = 'rekyuKill', base = 9999, per = 1999.8, maxCount = 20, floor = true }
--                                                       -- 共有カウンタ比例: 9999 + 回数×1999.8 を切り捨て（回数は 20 まで）
--   value = function(d, e) return n end                 -- エスケープ
--
--   countParty  'element'(既定。副属性も数える) | 'mainElement'(主属性だけ。MEGA_D-9936 D40) | 'race' | { by = ... }
--   per         1カウントあたりの値（既定1）
--   base        カウントに依らない加算（既定0）
--   min / max   クランプ（任意）
--   perFloor    1階層あたりの値（鉱山は getCurrentMineFloor、それ以外は getCurrentGrandBattleFloor。どちらでもなければ階層1）
--   inverse     true で perFloor の算出値の逆数を返す
--   perUse      使用1回あたりの値。回数は onUse の event.useCount（その index の通算・今回を含む・1始まり）。
--               onUse の外（event.useCount が無い）では 0 回として base だけになる
--   counter     共有カウンタ（summoner.Choreo.Counter）の名前。値 = base + 回数×per（per 既定1。{ counter = key } だけなら回数そのもの）
--   maxCount    counter の回数の上限（式に入れる前に丸める）
--   size        true で Grow のサイズ（d._growSize。Grow が無ければ 1）。値 = base + サイズ×per
--   level       true＝自分のレベル／{ baseID = N }＝同じチームの生存ユニットのうち getBaseID3() が N のもののレベル（getLevel）。
--               値 = base + a×per、poly があれば Σ poly[i]×a^(i-1)（{ c0, c1, c2 } ＝ c0 + c1·a + c2·a²）。
--               offset で a に足す（前回の相方は getLevel() − 1）、sqrt = true で a を √a にしてから計算。
--               相方が見つからなければ nil（相方が揃う startWave＝Wave Component で使う）
--   floor       true で最後に切り捨て（0.000001 を足してから。0.2 刻みの率の浮動小数誤差で 9999×1.2 等が 1 小さくならないように）
--   formula     式の文字列（summoner.Choreo.Formula。仕様書の書き方のまま「int[ATAN[a×0.02]×2／PI()×140]」等）。
--               base / per / poly / sqrt / perFloor / perUse / inverse の代わりに式で計算する（min / max / floor は式の後に掛かる）。
--               変数 a は level（offset を足した後）・counter（maxCount まで）・size・countParty のどれかで決まる値。
--               ほかに level・floor（階層）・size・count・use。level の相方が見つからなければ nil
--
-- ⚠ 数えるのは**生存**ユニットのみ（engine の getTeamUnit が死亡枠に nil を返すため）。
-- ⚠ 符号は呼び出し側で決める（デバフ方向は per を負に。docs/21 の value 符号規約）。
-- 同期不要: 全端末が同じチーム状態から同じ数を得る決定的処理（summoner.Choreo.Party）。
------
local function clampValue(v, n)
    if v.max ~= nil and n > v.max then n = v.max end
    if v.min ~= nil and n < v.min then n = v.min end
    return n
end

------
-- 現在の階層。鉱山は getCurrentMineFloor、それ以外は getCurrentGrandBattleFloor（グラバト外は engine が 1 を返す）。
------
function _M.currentFloor()
    local b = megast.Battle:getInstance()
    if b.isMine ~= nil and b:isMine() then
        return b:getCurrentMineFloor()
    end
    return b:getCurrentGrandBattleFloor()
end

-- 動的値の level が指すユニットのレベル（見つからなければ nil）
local function levelOf(spec, d, e)
    local me = (e ~= nil and e.unit) or (d ~= nil and d.unit)
    if spec == true then
        return me ~= nil and me:getLevel() or nil
    end
    if type(spec) == 'table' and spec.baseID ~= nil and me ~= nil then
        local team = me:getTeam()
        if team == nil then return nil end
        for i = 0, 7 do
            local u = team:getTeamUnit(i)
            if u ~= nil and u:getBaseID3() == spec.baseID then
                return u:getLevel()
            end
        end
    end
    return nil
end

local function finish(v, n)
    n = clampValue(v, n)
    if v.floor then
        n = math.floor(n + 0.000001)
    end
    return n
end

-- 共有カウンタの回数（maxCount まで）
local function counterOf(v)
    local count = Counter.get(v.counter)
    if v.maxCount ~= nil and count > v.maxCount then
        count = v.maxCount
    end
    return count
end

-- 生存プレイヤーの属性数・種族数（countParty）
local function partyCountOf(spec)
    local by = spec
    if type(spec) == 'table' then by = spec.by end
    return Party.countDistinct((by == 'race' or by == 'mainElement') and by or 'element')
end

local function formulaFail(v, msg)
    error('Choreo formula: ' .. msg .. '（式: ' .. tostring(v.formula) .. '）', 0)
end

-- 式（formula）の値。使っている変数だけを決めてから計算する
local function resolveFormula(v, d, e)
    local _, used = Formula.compile(v.formula)
    local vars = {}
    if used.a then
        if v.level ~= nil then
            local lv = levelOf(v.level, d, e)
            if lv == nil then return nil end
            vars.a = lv + (v.offset or 0)
        elseif v.counter ~= nil then
            vars.a = counterOf(v)
        elseif v.size ~= nil then
            vars.a = (d ~= nil and d._growSize) or 1
        elseif v.countParty ~= nil then
            vars.a = partyCountOf(v.countParty)
        else
            formulaFail(v, 'a は level・counter・size・countParty のどれかで決める')
        end
    end
    if used.level then
        local lv = levelOf(v.level or true, d, e)
        if lv == nil then return nil end
        vars.level = lv + (v.offset or 0)
    end
    if used.floor then
        vars.floor = _M.currentFloor()
    end
    if used.size then
        vars.size = (d ~= nil and d._growSize) or 1
    end
    if used.count then
        if v.counter == nil then
            formulaFail(v, 'count は counter を書いたときだけ使える')
        end
        vars.count = counterOf(v)
    end
    if used.use then
        vars.use = (e ~= nil and e.useCount) or 0
    end
    return finish(v, Formula.eval(v.formula, vars))
end

local function resolveValue(v, d, e)
    if v == nil then return nil end
    local t = type(v)
    if t == 'number' then return v end
    if t == 'function' then return v(d, e) end
    if t ~= 'table' then return v end

    if v.formula ~= nil then              -- 式（仕様書の書き方のまま。summoner.Choreo.Formula）
        return resolveFormula(v, d, e)
    end

    if v.size ~= nil then                 -- Grow のサイズ比例: base + サイズ×per（出典: 501491111 の calcBuffValue）
        local s = (d ~= nil and d._growSize) or 1
        return finish(v, (v.base or 0) + s * (v.per or 1))
    end

    if v.level ~= nil then                -- レベル比例（出典: enemy/20183201.lua の相方のレベルから HP・ブレイク・√lv×80）
        local a = levelOf(v.level, d, e)
        if a == nil then return nil end
        a = a + (v.offset or 0)
        if v.sqrt then
            a = math.sqrt(a > 0 and a or 0)
        end
        local n
        if v.poly ~= nil then
            n = 0
            local p = 1
            for i = 1, #v.poly do
                n = n + v.poly[i] * p
                p = p * a
            end
        else
            n = (v.base or 0) + a * (v.per or 1)
        end
        return finish(v, n)
    end

    if v.perFloor ~= nil then             -- 階層比例: base + 階層×perFloor（通常クエストは階層1）。min/max は逆数化の前に適用
        local floor = _M.currentFloor()
        local n = clampValue(v, (v.base or 0) + floor * v.perFloor)
        if v.inverse then
            return 1 / n
        end
        return n
    end

    if v.perUse ~= nil then               -- 使用回数比例: base + 使用回数×perUse（onUse の event.useCount）
        local uses = (e ~= nil and e.useCount) or 0
        return clampValue(v, (v.base or 0) + uses * v.perUse)
    end

    if v.counter ~= nil then              -- 共有カウンタ比例: base + 回数×per（出典: モキュオンチャレンジの上限アップ率）
        return finish(v, (v.base or 0) + counterOf(v) * (v.per or 1))
    end

    local spec = v.countParty
    if spec == nil then return v end      -- countParty を持たないテーブルは触らない（後方互換）
    return clampValue(v, (v.base or 0) + partyCountOf(spec) * (v.per or 1))
end

_M.resolveValue = resolveValue

------
-- OrbitType（C++ の enum 宣言順。Classes/Team/OrbitSystem.h）。名前でも数値でも書けるようにする。
--   aura は「本体に纏わせる常駐エフェクト」用の専用タイプ（実ボス慣用 setOrbitType(4)）。
------
local ORBIT_TYPES = { lazer = 0, shot = 1, unit = 2, linkburst = 3, aura = 4 }

local function resolveOrbitType(v)
    if v == nil then return nil end
    if type(v) == 'string' then return ORBIT_TYPES[v] end
    return v
end

------
-- Z オーダーの名前（Classes/Battle/BattleConf.h の定数）。数値を直接書いてもよい。
--
-- ⚠ オービットの既定は ZORDER_ORBIT = **8000 の固定値**（OrbitSystem::init が _autoZoder=false にするため
--    以後エンジンは再計算しない）。一方ボス本体の Z は状態で変わる:
--      通常時          -getPositionY() + ZORDER_FRONT(3000)          … 3000未満
--      奥義発動中      **ZORDER_CASTSKILL(8000) の固定値**（size!=3,5。_autoZoder も false になる）
--      小型ボスの行動中 ZORDER_STAGE_OVER-1 = 9099
--    つまり **奥義中はボスと同値の 8000 になり、後から setLocalZOrder したボスが手前に来る**
--    （cocos は localZOrder が同値なら arrival order 順で描画するため）。
--    オーラを常に手前に出したいときは **'top'（9100 = ZORDER_STAGE_OVER）** を指定する
--    ⚠ 'unitfront'(3000) はエンジンの ZORDER_FRONT で「手前」の意味ではない（ユニットの通常帯）。
------
local ZORDERS = {
    back = 100, boss = 2000, unitfront = 3000, takereaction = 6000,
    orbit = 8000, castskill = 8000, dead = 8800, hiteffect = 9000,
    top = 9100,
}

local function resolveZOrder(v)
    if v == nil then return nil end
    if type(v) == 'string' then return ZORDERS[v] end
    return v
end

------
-- 常駐オービットの登録簿（key => orbit）。SpawnOrbit{key} が入れ、RemoveOrbit{key} が消す。
-- ⚠ Action には OnLoad が無いので、**self.unit の同一性**で戦闘の切り替わりを検出して捨てる
--    （generate() が start ごとに self.unit を張り替えるため、リトライ/2戦目では必ず別インスタンスになる）。
--    これをしないと前戦闘の解放済み orbit を掴んだまま remove して落ちる（規約 §6-3 の per-instance）。
------
local function orbitRegistry(d)
    if d._orbits == nil or d._orbitUnit ~= d.unit then
        d._orbits = {}
        d._orbitUnit = d.unit
    end
    return d._orbits
end

------
-- Chance — p% の確率で actions を実行。
--   乱数はホストが実行時に決め、結果(成功/失敗)を全端末へ配信し、両端末で actions を実行する。
--   （condition は端末ローカル決定的＝AttachBuff は両端末で走らせる必要がある。host だけで実行すると
--    ゲストに condition が付かず desync する。レガシー isHost→Random→sendEventToLua→receiveN と同思想。）
--   チャンネルは Component の initialize で `Action.preregisterChances` により**静的に宣言順 pre-open**
--   される（per-instance・port 決定的。到達順や host 限定文脈に依存しない）。
--   ⚠ 前提: Chance は preregisterChances を呼ぶ Component の actions（Selector onUse / Phases stage）に
--      置くこと。未登録の場所で使うと assert で弾く。⚠ マルチ実機未検証（host/guest 2台の実証が別途必要）。
------
_M.Chance = Action.define('Chance', function(a, d, e)
    -- チャンネルは initialize の preregisterChances で dispatcher に開設済み（per-instance）。
    local name = d._chanceChannels and d._chanceChannels[a]
    assert(name ~= nil,
        'Choreo: Chance が未登録です。onUse / Phases など preregisterChances を呼ぶ同期文脈で使うこと')
    d._chanceEvents = d._chanceEvents or {}
    d._chanceEvents[a] = e   -- fire 時の event を handler へ渡す（per-instance）
    if d.isHostPlayer then
        local hit = (Random.range(0, 100) < (a.p or 0)) and 1 or 0
        d:hostDecide(name, hit)   -- 自分で handler(成功時 actions)実行 + 全端末へ配信
    end
    -- ゲストは待機（broadcast 受信時に handler が actions を実行）
end)

------
-- 1. AttachBuff — バフ/デバフ付与（addCondition + group/priority + script + aura）
--   aura: condition に spine を纏わせる（オーラ演出）。
--     aura = true                                → 実ボス最頻の既定 effect/aura1.json の "aura2"
--     aura = { file = "...json", anim = "..." }  → 任意の spine/アニメ
--   出典: 実ボス慣用 `FUNC = function(buff) buff:addAnimationWithFile("effect/aura1.json","aura2") end`
--   （enemy/ 68ファイル。BUFF_ID=0・ICON=0 の「見た目だけのバフ」に付けるのが定型）。
--   target = Targeting{ side = 'player', pick = 'all' } のように配列を返す指定では、生存ユニット全員へ付与する
--   （「パーティを永続で燃焼状態にする（HIT関係なく）」等。HIT・耐性の判定を通さず直接付く）。
--   weight（付与率 %）を書くと、データの状態異常と同じ判定を通して付ける（addConditionWithGroupIDWeight）:
--     相手の回避率（AVOID_<種類>・状態異常回避率）で付くかを決め、耐性（RESIST_<種類>・状態異常耐性）で秒数を縮め、
--     最後にグループの優先度を見る。付かなければ何もしない（出典: execAddBuff の WEIGHT。enemy/2000694.lua ほか）。
--   対象がいない（pick に当てはまるユニットがいない・hit を OnHit の外で使った）ときは何もしない。
------
local function attachOne(a, unit, value, time, id)
    if id == nil then id = a.id end
    local cond = unit:getTeamUnitCondition()

    -- group 規約: 省略時 = 効果タイプ（同種=同グループ）/ priority 省略時 = value（強い方が勝つ）。
    -- 重複あり（並存）にしたい場合のみ group=-1 を明示。
    local group = a.group
    if group == nil then group = a.type end
    local priority = a.priority
    if priority == nil then priority = value or 0 end

    -- グループ上書き制御（-1=無所属は対象外）。
    -- weight つきは、回避・耐性の判定の後で C++ が同じ規則（優先度が同じか上なら外して付ける）で見るので、ここでは外さない
    -- （先に外すと、付かなかったときに既存のバフだけ消える）。
    if group ~= -1 and a.weight == nil then
        local existing = cond:findConditionWithGroupID(group)
        if existing ~= nil then
            if existing:getPriority() <= priority then
                cond:removeCondition(existing)
            else
                return   -- 既存が強い → 付与しない
            end
        end
    end

    -- aura: condition に纏わせる spine（true=定型の effect/aura1.json "aura2" / table=任意指定）
    local auraFile, auraName
    local aura = a.aura
    if aura ~= nil and aura ~= false then
        if type(aura) == 'table' then
            auraFile = aura.file or 'effect/aura1.json'
            auraName = aura.anim or 'aura2'
        else
            auraFile = 'effect/aura1.json'
            auraName = 'aura2'
        end
    end

    local script = a.script
    return Buff{
        id = id,
        type = a.type,
        value = value,
        time = time or 99999,
        icon = a.icon,
        group = group,
        priority = priority,
        effect = a.effect,
        scriptID = script and script.id or nil,
        scriptValue1 = script and script.v1 or nil,
        scriptValue2 = script and script.v2 or nil,
        scriptValue3 = script and script.v3 or nil,
        scriptValue4 = script and script.v4 or nil,
        scriptValue5 = script and script.v5 or nil,
        animationFile = auraFile,
        animationName = auraName,
        weight = a.weight,
    }:attach(unit)
end

_M.AttachBuff = Action.define('AttachBuff', function(a, d, e)
    local target = resolveTarget(a, d, e)
    if target == nil then
        return
    end
    local value = resolveValue(a.value, d, e)   -- countParty 等の動的値をここで確定させる（全員同じ値）
    local time = resolveValue(a.time, d, e)     -- 秒数も動的値可（{ base, perUse } で使用回数比例 等）
    if (a.value ~= nil and value == nil) or (a.time ~= nil and time == nil) then
        return                                  -- 動的値が決まらない（level の相方がいない等）。既定値で付けない
    end
    -- id も動的値可（表のときだけ。{ base = N, perUse = 1 } で撃つたびに別の ID＝別のバフ・別のアイコン。
    -- MEGA_D-9989 10 層 フォーレンライト）。数値の id は今までどおり
    -- 上限は max（{ base = N, perUse = 1, max = N + 99 }。次の ID の帯と重ならないように）。
    -- 数値にならない表（認識しないキーだけ・打ち間違い）は付けない（Lua エラーで技を止めない）
    local id = a.id
    if type(id) == 'table' then
        id = resolveValue(id, d, e)
        if type(id) ~= 'number' then return end
        id = math.floor(id + 0.000001)
    end
    if type(target) == 'table' and target.getTeamUnitCondition == nil then
        -- Targeting{ pick = 'all' } は TeamUnit の配列を返す
        for i = 1, #target do
            attachOne(a, target[i], value, time, id)
        end
        megast.Battle:getInstance():updateConditionView()
        return
    end
    -- 対象不在（pick: hate/byBaseID/leader は Targeting が nil を返す）なら何もしない。
    -- ⚠ ここを素通りすると attachOne 等で 'attempt to index local (a nil value)' で実機が落ちる。
    --    pick: 'all' が空配列で素通りするのと揃える。
    if target == nil then return end
    return attachOne(a, target, value, time, id)
end)

------
-- AddBarrier — 被ダメージ無効化（condition type 98 BARRIER）を「残りに足す」付け方（MEGA_D-9989。WAVE 2 から先のボスの
--   HP トリガーのバリア・10 層 冥蟲姫ラドアクネ）
--   id      : condition の ID（必須）。同じ ID の残りがあればその値に足す（無ければ新しく付ける）
--   value   : 足す量（数値・動的値）／ hpRate : 対象の最大 HP（getCalcHPMAX）× hpRate（value が無いとき）
--   time    : 秒（既定 999999＝永続。新しく付けるときだけ。足すときは今の残り時間のまま）
--   icon    : アイコン（既定 24「一定ダメージ分のバリア」）
--   target  : 対象（既定は event.unit。無ければ self。Phases の actions では event.unit＝ボス自身）
--   残りのゲージは SubGauge{ mirror = { conditionType = 98 } } ＋ ShowSubGauge（足した後の残りを 100% として描き直す）。
--   減り方は engine のまま（BattleLogic の「バリア」: takeDamageValue の倍率を掛けた後のダメージで減り、0 で外れる）。
--   ⚠ group は -1（ほかのダメージ無効化を外さない。engine は type 98 を全部順に削る）。
--   同期不要: 全端末で同じ契機（Phases の actions）から同じ量を足す決定的処理。
--   @example AddBarrier{ id = 601002690, hpRate = 0.1 }   -- 最大 HP の 10% を残りに足す
------
_M.AddBarrier = Action.define('AddBarrier', function(a, d, e)
    assert(a.id ~= nil, 'Choreo.AddBarrier: id が要る')
    local unit = resolveTarget(a, d, e)
    if unit == nil or unit == false or unit.getTeamUnitCondition == nil then return end
    local amount
    if a.value ~= nil then
        amount = resolveValue(a.value, d, e)
    elseif a.hpRate ~= nil then
        amount = unit:getCalcHPMAX() * a.hpRate
    end
    if type(amount) ~= 'number' or amount <= 0 then return end   -- 数値にならない表（打ち間違い）は何もしない
    amount = math.floor(amount + 0.000001)
    local cond = unit:getTeamUnitCondition()
    local c = cond:findConditionWithID(a.id)
    if c ~= nil and c:getValue() > 0 then
        c:setValue(c:getValue() + amount)
    else
        if c ~= nil then cond:removeCondition(c) end
        Buff{ id = a.id, type = 98, value = amount, time = a.time or 999999, icon = a.icon or 24,
              group = -1, priority = amount }:attach(unit)
    end
    megast.Battle:getInstance():updateConditionView()
    return amount
end)

------
-- AddCounter — 共有カウンタ（summoner.Choreo.Counter）に足す
--   key    名前
--   value  足す数（既定 1。位置引数も可）
--   max    これ以上にしない（任意）
--   出典: モキュオンチャレンジ（モキュオン撃破で killCount ＋1・setHP100 で setHpCount ＋1。3 体で共有するグローバル表）。
--   0 に戻すのは Counter Component（wave1 の開始）。読むのは動的値 { counter = key }。
--   ⚠ 端末ごとに数える（同期しない）。同期不要なのは、全端末で同じきっかけ（Reraise の dead・Dead など）で走るとき。
------
_M.AddCounter = Action.define('AddCounter', function(a, d, e)
    if a.key == nil then
        return
    end
    Counter.add(a.key, a.value or a[1] or 1, a.max)
end)

------
-- 2. GainSP — SP加算（正準は value または位置引数。amount も受ける＝silent no-op の罠を防ぐ）
--   afterAction = true: 足す相手が通常攻撃・スキル・奥義の最中なら、その行動が終わった最初の update で足す
--     （奥義ゲージが満タンになると、ボスは行動の途中でも打ち切って奥義に入るため。TeamUnit.cpp の checkEnemySkill）。
--     出典: サマナーエコーズ 21〜30 層の「タイマーのゲージは行動が終わってから足す」（タイマーの onRound に置く）。
------
local function isActing(unit)
    if unit == nil or unit.getUnitState == nil then return false end
    local st = unit:getUnitState()
    return (kUnitState_attack ~= nil and st == kUnitState_attack)
        or (kUnitState_skill ~= nil and st == kUnitState_skill)
end

-- 行動が終わったものから足す（update ごと）
local function flushPendingSP(d, ev)
    local queue = d._gainSPQueue
    if queue == nil or #queue == 0 then return end
    local rest = {}
    for i = 1, #queue do
        local item = queue[i]
        if isActing(item.unit) then
            rest[#rest + 1] = item
        else
            item.unit:addSP(item.value)
        end
    end
    d._gainSPQueue = rest
end

_M.GainSP = Action.define('GainSP', function(a, d, e)
    if a.hostOnly and not d.isHostPlayer then
        return
    end
    local unit = resolveTarget(a, d, e)
    local value = a.value or a[1] or a.amount or 0
    if a.afterAction and isActing(unit) then
        if d._gainSPQueue == nil then
            -- 初回だけ update（足す）と start（次の戦闘へ持ち越さない）を足す。表は戦闘をまたいで残るので二重に足さない
            d._gainSPQueue = {}
            d:addEventListener('update', flushPendingSP)
            d:addEventListener('start', function(dd) dd._gainSPQueue = {} end)
        end
        table.insert(d._gainSPQueue, { unit = unit, value = value })
        return
    end
    unit:addSP(value)
end)

------
-- 数値を 3 桁区切りの文字列にする（11998 → "11,998"。小数は切り捨て）
------
local function commaNumber(n)
    local s = tostring(math.floor(n))
    local sign, digits = s:match('^(%-?)(%d+)$')
    if digits == nil then
        return s
    end
    local out = digits:reverse():gsub('(%d%d%d)', '%1,'):reverse()
    if out:sub(1, 1) == ',' then
        out = out:sub(2)
    end
    return sign .. out
end

------
-- 3. Say — 台詞/メッセージ
--   name  true で、イベントのユニット（event.unit）の名前を文の頭に付ける
--         （PhantasmLock の onLock＝ロックした味方、PlayerStatus の onEnter＝その味方。ふつうの場所ではボス）。
--         出典: enemy/600000085.lua ほか ゼ＝レムナの execShowFixedMessage（getUnitName() .. "をロック：…"）。
--   target  name と一緒に書くと、名前をそのユニット（Targeting）から取る。取れないときは名前を付けない。
--         出典: enemy/2064570.lua ほか ツァイバーZ の pileSet（与ダメージが最大の味方の名前で「%sを氷結：…」）。
--   args  (任意) 数値を埋め込む。text（locale の訳も同じ）の %d / %s に、要素を動的値として解決して順に入れる（string.format）。
--         要素に comma = true を書くと、その数値を 3 桁区切りの文字列にする（text 側は %s で受ける）。
--         例: Say{ key = 'SETHP_MESSAGE1', text = 'レキュオン%d回撃破！1HITのダメージ上限：%s',
--                  args = { { counter = 'rekyuKill' }, { counter = 'rekyuKill', base = 9999, per = 1999.8, floor = true, comma = true } } }
--         出典: モキュオンチャレンジ unit/502041311.lua の showFormatMessage（"1HITのダメージ上限：%d" に上限値を入れる）。
--         ⚠ %d には整数を入れる（動的値なら floor = true）。訳文にも同じ数・順の %d / %s を書く。
------
_M.Say = Action.define('Say', function(a, d, e)
    local text = a.text or a[1]
    -- locale: key 指定があり d.TEXT に登録があれば多言語定数を引く（未登録なら text=リテラルがフォールバック）。
    -- key 未指定でも text 自体がキーなら従来どおり解決する（後方互換）。
    local key = a.key
    if key ~= nil and d.TEXT ~= nil and d.TEXT[key] ~= nil then
        text = d.TEXT[key]
    elseif d.TEXT ~= nil and d.TEXT[text] ~= nil then
        text = d.TEXT[text]
    end
    if a.args ~= nil then
        local values = {}
        for i = 1, #a.args do
            local spec = a.args[i]
            local n = resolveValue(spec, d, e)
            if type(spec) == 'table' and spec.comma and type(n) == 'number' then
                n = commaNumber(n)
            end
            values[i] = n
        end
        text = string.format(text, unpack(values, 1, #a.args))
    end
    if a.name and a.target ~= nil then
        local u = resolveTarget(a, d, e)
        if type(u) == 'table' and u.getTeamUnitCondition == nil then u = u[1] end   -- 列なら先頭
        if u ~= nil and u.getUnitName ~= nil then
            text = u:getUnitName() .. text
        end
    elseif a.name and e ~= nil and e.unit ~= nil and e.unit.getUnitName ~= nil then
        text = e.unit:getUnitName() .. text
    end
    local message = Message{
        text = text,
        time = a.time,
        color = a.color,
        icon = a.icon,
    }
    if a.side == 'player' then
        message:showPlayerSide()
    else
        message:show()
    end
end)

------
-- 標準の状態異常タイプ列（refresh / 状態異常回復で除去する対象）
------
_M.BadStatus = { 89, 90, 91, 92, 93, 94, 95, 96, 97 }

-- 同タイプの condition を全インスタンス除去（refresh 相当・無限ループ防止つき）
local function removeAllOfType(cond, t)
    local c = cond:findConditionWithType(t)
    local guard = 0
    while c ~= nil and guard < 50 do
        cond:removeCondition(c)
        c = cond:findConditionWithType(t)
        guard = guard + 1
    end
end

------
-- 4. RemoveBuff — バフ除去（types[全インスタンス] / id / group）
--   target は列（Targeting{ pick = 'all' } など）でもよい（それぞれから外す）。対象が居なければ何もしない。
------
local function removeBuffFrom(a, unit)
    local cond = unit:getTeamUnitCondition()
    if a.types ~= nil then
        for i = 1, #a.types do
            removeAllOfType(cond, a.types[i])
        end
    end
    if a.id ~= nil then
        local c = cond:findConditionWithID(a.id)
        if c ~= nil then cond:removeCondition(c) end
    end
    if a.group ~= nil then
        local c = cond:findConditionWithGroupID(a.group)
        if c ~= nil then cond:removeCondition(c) end
    end
end

_M.RemoveBuff = Action.define('RemoveBuff', function(a, d, e)
    local target = resolveTarget(a, d, e)
    if target == nil then return end
    if type(target) == 'table' and target.getTeamUnitCondition == nil then
        for i = 1, #target do
            removeBuffFrom(a, target[i])
        end
        return
    end
    removeBuffFrom(a, target)
end)

------
-- SetHateCount — HateTarget のターゲットの体数を変える（HPトリガーで上位2体 → 3体など）
--   n : 体数（位置引数も可。1 以上）
--   ⚠ 再判定は HateTarget のホストが次の update で行い、ゲストへ配信する（Action 自体は全端末で走ってよい）。
--   出典: サマナーエコーズ 22層 醒魔槍神アルヴィナ（HP50%から累計ダメージの上位2体、HP20%から上位3体をターゲット）。
--
-- @example
--     Phases{ { at = 50, actions = { SetHateCount{ 2 } } }, { at = 20, actions = { SetHateCount{ 3 } } } }
------
_M.SetHateCount = Action.define('SetHateCount', function(a, d, e)
    local n = a.n or a[1]
    assert(type(n) == 'number' and n >= 1, 'Choreo: SetHateCount の体数は 1 以上の数')
    d._hateCount = n
    d._hateSentIndex = nil   -- 次の update で上位を再判定・再配信させる
end)

------
-- ResetHate — ヘイト（累計ダメージ）をリセットして再ターゲット（奥義時リセット等）
--   scope = 'all'（既定） … 全員の累計を消す（engine の resetHate も呼ぶ）
--   scope = 'target'      … 現ターゲットの累計だけ消す。他のユニットの累計は残るので、
--                           2番手が次の判定ですぐターゲットになる（前例 enemy/2068885.lua の resetHateDamage・
--                           enemy/2078890.lua の targetStun。どちらもターゲットの dps だけ 0 にしている）
--   ⚠ 再判定は HateTarget のホストが次の update で行い、ゲストへ配信する（Action 自体は全端末で走ってよい）。
--   scope の打ち間違いはボス定義の読み込み時（Action の構築時）に assert で止める（戦闘中には落とさない）。
--
-- @example 奥義3でターゲットを封圧状態にし、ターゲットの累計だけリセット
--     onUse = { [3] = { AttachBuff{ target = Targeting{ pick = 'hate' }, ... }, ResetHate{ scope = 'target' } } }
------
local ResetHateAction = Action.define('ResetHate', function(a, d, e)
    -- HateTarget は累計を Lua 側（dispatcher._hateTotals）で持つのでそれをクリアする。
    -- ⚠ engine の updateHateTarget() は呼ばない（毎フレーム呼んだ際に実機クラッシュ signal 11 を確認）。
    --    resetHate() は _HateList を clear するだけなので engine 側も併せてクリアしておく。
    local unit = resolveTarget(a, d, e)
    if (a.scope or a[1]) == 'target' then
        -- 現ターゲットの枠: HateTarget が決めた index（ホストは判定時・ゲストは受信時に入る）。
        -- 未確定（初被弾前・休止中）なら engine のヘイトターゲットで代用する。
        local idx = d._hateTargetIndex
        if idx == nil or idx < 0 then
            local t = unit:getHateTarget()
            idx = t ~= nil and t:getIndex() or nil
        end
        if idx ~= nil and idx >= 0 and d._hateTotals ~= nil then
            d._hateTotals[idx] = nil
            d._hateSentIndex = nil   -- 次の update で首位を再判定・再配信させる
        end
        return
    end
    unit:resetHate()
    if d._hateTotals ~= nil then
        d._hateTotals = {}
        d._hateSentIndex = nil   -- 次の update で首位を再判定・再配信させる
    end
end)

_M.ResetHate = setmetatable({ meta = ResetHateAction.meta, actionName = ResetHateAction.actionName }, {
    __call = function(_, params)
        local scope = params ~= nil and (params.scope or params[1]) or nil
        assert(scope == nil or scope == 'all' or scope == 'target',
            'Choreo.ResetHate: scope は "all"（既定）か "target"（実際: ' .. tostring(scope) .. '）')
        -- __call を持つテーブル（ResetHateAction）を末尾呼び出し（return X(...)）すると、実機の LuaJIT が
        -- lj_vmeta_callt → lj_BC_TGETS で EXC_BAD_ACCESS になる。いったん受けてから返す
        local action = ResetHateAction(params)
        return action
    end,
})

------
-- InvertBuffs — ステータスアップ効果を反転する（強化を消して、同じ量のデバフに置き換える）
--   出典: enemy/2005951.lua（真EX極 針目縫）の BuffReverseStatus / checkCondition。
--   各ユニットの types の condition のうち「値が正（getValue() > 0）・パッシブ由来でない（not getIsPassive()）」
--   ものを値0・効果時間0・アイコン無しにして消し、**グループごと**に合計した値の負値で同じ type のデバフを付ける。
--   デバフのグループは元のまま、プライオリティは |合計| × priorityRate。engine は同じグループでは優先度の高い方を
--   残して低い付与を弾く（TeamUnitCondition::groupIDCheck）ので、効果中は同じグループのバフを掛け直せない。
--
--   types        反転する condition type の配列（既定 { 1, 2, 12, 13, 14, 15 }＝最大HP・攻撃力・防御力の
--                固定値/割合。原典と同じ）
--   time         デバフの効果時間（既定 30）
--   priorityRate プライオリティ倍率（既定 100）
--   icons        { [type] = icon }。書いた type だけ既定を上書きする
--                （既定 最大HPダウン 2 / 攻撃力ダウン 4 / 防御力ダウン 6 / 奥義ゲージ自然上昇（10・146・237）213。
--                どちらにも無い type は 0＝アイコン無し）
--   id           デバフの condition ID（既定 -type）。負の ID は engine の同 ID 上書きを通らないので、
--                同じ type でグループ違いのデバフが並存できる（正の ID だとグループ違いが上書きし合う）
--   target       対象（既定 プレイヤー全員。Targeting 可）
--   timedOnly    true で効果時間つきの強化だけを反転する（Party.isTimedBuff。全体化アビリティの効果・永続のものは残す）。
--                既定はパッシブ（アビリティ・装備の常時効果）だけを残す
--
--   間隔ごとに効く type（奥義ゲージ自然回復のインターバル指定 146・Lua 版 237。C++ Team::RegCheck が effectMin 秒ごとに足す）は、
--   間隔（getEffectMin）ごとにまとめ、デバフにも同じ間隔を写す（写さないと毎秒減る）。
--
--   ⚠ condition は端末ローカルなので全端末で実行する（AttachBuff と同じ。Phases / onUse の actions に置く）。
--      バフの到着が端末間でずれていると反転量もずれうる（原典も各端末で反転している）。
--
-- @example HP0.5% で全ステータスアップ効果反転（30秒）
--     Phases{ { at = 0.5, stop = true, actions = { InvertBuffs{ time = 30 } } } }
-- @example 最大HPアップ・奥義ゲージ自然上昇（効果時間つきだけ）を反転
--     InvertBuffs{ types = { 1, 2, 10, 146, 237 }, timedOnly = true }
------
local INVERT_TYPES = { 1, 2, 12, 13, 14, 15 }                                       -- 最大HP/攻撃力/防御力 の固定値・割合
local INVERT_ICONS = { [1] = 2, [2] = 2, [12] = 4, [13] = 4, [14] = 6, [15] = 6,   -- 最大HP/攻撃力/防御力 ダウン
                       [10] = 213, [146] = 213, [237] = 213 }                      -- 奥義ゲージ自然上昇（負値で自然減少）
local INTERVAL_TYPES = { [146] = true, [237] = true }                               -- effectMin 秒ごとに効く奥義ゲージ自然回復

-- 反転する condition か（値が正で、パッシブでない。timedOnly なら効果時間つきだけ）
local function invertible(a, c)
    if a.timedOnly then
        return Party.isTimedBuff(c)
    end
    return not c:getIsPassive()
end

-- 1ユニット分: type ごとに正の condition を消してグループ別（間隔ごとに効く type は間隔も）に合計し、同じグループへ負値のデバフを付ける
local function invertUnit(a, unit, types, time, rate)
    local cond = unit:getTeamUnitCondition()
    for ti = 1, #types do
        local t = types[ti]
        local byInterval = INTERVAL_TYPES[t]
        local sums, buckets = {}, {}           -- まとめる単位 => 合計 / 出現順（端末間で同じ順に付ける）
        local size = cond:getAllConditionsSize()
        for i = 0, size - 1 do
            local c = cond:getAllConditionsAt(i)
            if c ~= nil and c:getConditionTypeAsInt() == t and c:getValue() > 0 and invertible(a, c) then
                local g = c:getGroupID()
                local interval = 0
                if byInterval and c.getEffectMin ~= nil then
                    interval = c:getEffectMin()
                end
                local k = tostring(g) .. ':' .. tostring(interval)
                if sums[k] == nil then
                    sums[k] = 0
                    buckets[#buckets + 1] = { key = k, group = g, interval = interval }
                end
                sums[k] = sums[k] + c:getValue()
                c:setValue(0)
                c:setThumbnailID(0)
                c:setTime(0)
            end
        end
        local icon = (a.icons ~= nil and a.icons[t]) or INVERT_ICONS[t] or 0
        for n = 1, #buckets do
            local b = buckets[n]
            local value = -sums[b.key]
            local priority = math.floor(-value * rate + 0.5)
            local debuff = cond:addConditionWithGroupID(a.id or -t, t, value, time, icon, b.group, priority)
            if b.interval > 0 and debuff ~= nil and debuff.setEffectMin ~= nil then
                debuff:setEffectMin(b.interval)
            end
        end
    end
end

_M.InvertBuffs = Action.define('InvertBuffs', function(a, d, e)
    local units = {}
    if a.target ~= nil then
        local target = resolveTarget(a, d, e)
        if type(target) == 'table' and target.getTeamUnitCondition == nil then
            units = target                                  -- Targeting{ pick = 'all' } は配列
        elseif target ~= nil then
            units = { target }
        end
    else
        local team = megast.Battle:getInstance():getTeam(true)
        for i = 0, 7 do
            local u = team:getTeamUnit(i)                   -- 戦闘不能の枠は nil
            if u ~= nil then units[#units + 1] = u end
        end
    end
    local types = a.types or INVERT_TYPES
    local time = resolveValue(a.time, d, e) or 30
    local rate = a.priorityRate or 100
    for i = 1, #units do
        invertUnit(a, units[i], types, time, rate)
    end
    megast.Battle:getInstance():updateConditionView()
end)

------
-- DispelBuffs — プレイヤーの強化を解除する（効果時間を0にして消す。反転のデバフは付けない）
--   出典: enemy/1904025.lua（19章HARD 血界の盟主）の BPReverse と enemy/3305033.lua（33章HARD 剣鬼ベリック）の
--         removeConditionWithType（setTime(0) で消す）。消し方は InvertBuffs と同じ（値0・アイコン無し・効果時間0）。
--
--   types   解除する condition type の配列（必須）
--   target  対象（既定 プレイヤーの 0〜3 番の生存ユニット＝Party.playerUnits。Targeting 可）
--
--   消すのは値が正（getValue() > 0）で、効果時間つきの強化（Party.isTimedBuff）。アビリティ・装備の常時効果と、
--   全体化アビリティの効果（パッシブでないが効果時間 -1。消しても次のフレームで戻る）は残す。
--   ⚠ condition は端末ローカルなので全端末で実行する（AttachBuff / InvertBuffs と同じ。onUse / Phases / Stance の actions に置く）。
--
-- @example 奥義の Hit の時刻に、最大HPアップ・奥義ゲージ自然上昇・ダメージ無効化を解除する
--     onUse = { [7] = { After{ seconds = 12.1, actions = { DispelBuffs{ types = { 1, 2, 10, 146, 237, 98 } } } } } }
------
_M.DispelBuffs = Action.define('DispelBuffs', function(a, d, e)
    local units = {}
    if a.target ~= nil then
        local target = resolveTarget(a, d, e)
        if type(target) == 'table' and target.getTeamUnitCondition == nil then
            units = target                                  -- Targeting{ pick = 'all' } は配列
        elseif target ~= nil then
            units = { target }
        end
    else
        units = Party.playerUnits()
    end
    local types = a.types or {}
    for i = 1, #units do
        local cond = units[i]:getTeamUnitCondition()
        local size = cond:getAllConditionsSize()
        for k = 0, size - 1 do
            local c = cond:getAllConditionsAt(k)
            if c ~= nil and c:getValue() > 0 and Party.isTimedBuff(c) then
                local t = c:getConditionTypeAsInt()
                for j = 1, #types do
                    if t == types[j] then
                        c:setValue(0)
                        c:setThumbnailID(0)
                        c:setTime(0)
                        break
                    end
                end
            end
        end
    end
    megast.Battle:getInstance():updateConditionView()
end)

------
-- CureStatus — 状態異常回復（自分の状態異常を全除去）。types 省略時は BadStatus。
------
_M.CureStatus = Action.define('CureStatus', function(a, d, e)
    local unit = resolveTarget(a, d, e)
    -- 対象不在（pick: hate/byBaseID/leader は Targeting が nil を返す）なら何もしない。
    -- ⚠ ここを素通りすると attachOne 等で 'attempt to index local (a nil value)' で実機が落ちる。
    --    pick: 'all' が空配列で素通りするのと揃える。
    if unit == nil then return end
    local cond = unit:getTeamUnitCondition()
    local types = a.types or _M.BadStatus
    for i = 1, #types do
        removeAllOfType(cond, types[i])
    end
end)

------
-- 5. Invincible — 無敵時間
--   seconds / [1] : 秒数（既定 0＝解く）
--   target        : 対象（既定 self）。列（{ side: player, pick: all } など）でもよい。対象が居なければ何もしない
------
_M.Invincible = Action.define('Invincible', function(a, d, e)
    local seconds = a.seconds or a[1] or 0
    eachTarget(resolveTarget(a, d, e), 'setInvincibleTime', function(u)
        u:setInvincibleTime(seconds)
    end)
end)

------
-- 6. SetAttackDelay — 攻撃間隔変更
--   seconds / [1]  攻撃間隔（秒）
--   reset          true で、この戦闘で最初に SetAttackDelay が変える前の値（マスタの攻撃間隔）へ戻す。
--                  出典: unit/501031213.lua（ハンマー中は setAttackDelay(0)、武器が壊れたら start で控えた getAttackDelay へ戻す）
--   ⚠ reset で戻るのはマスタの値。Start などで変えた値に戻したいときは秒数で書く。
------
_M.SetAttackDelay = Action.define('SetAttackDelay', function(a, d, e)
    local unit = resolveTarget(a, d, e)
    -- 対象不在（pick: hate/byBaseID/leader は Targeting が nil を返す）なら何もしない。
    -- ⚠ ここを素通りすると attachOne 等で 'attempt to index local (a nil value)' で実機が落ちる。
    --    pick: 'all' が空配列で素通りするのと揃える。
    if unit == nil then return end
    if d._attackDelayUnit ~= unit and unit.getAttackDelay ~= nil then
        d._attackDelayUnit = unit                        -- 戦闘ごと（ユニットが変わったら）控え直す
        d._attackDelayDefault = unit:getAttackDelay()
    end
    if a.reset then
        if d._attackDelayDefault ~= nil then
            unit:setAttackDelay(d._attackDelayDefault)
        end
        return
    end
    unit:setAttackDelay(a.seconds or a[1] or 0)
end)

------
-- 7. SpawnOrbit — 弾/分離体生成 ＋ 常駐オーラ
--
-- 常駐オーラ（本体に纏わせ続けるエフェクト）に使う引数:
--   orbitType : 'aura'|'lazer'|'shot'|'unit'|'linkburst' or 数値。file 経路でも効く
--   follow    : true で本体追従（EnabledFollow。C++ が毎フレーム親ユニット位置へ置く）
--   chain     : { after=, anim=, loop=, track= } or その配列。
--               `after` のアニメが終わったら `anim` へ遷移させる（setChainAnimationData）
--   key       : 登録簿に載せる。RemoveOrbit{key} で消せる
--   zOrder    : 描画順。数値 or 名前（'top'=9100 等。既定はエンジンの ZORDER_ORBIT=8000）。
--               **奥義中はボスも 8000 になり後勝ちで前に出る**ので、常に手前へ出すなら 'top'(9100) を指定する
--
-- ⚠ **オーラは chain か loop が無いと消える**。addOrbitSystemWithFile は init が
--    `setAnimation(0, anim, false)`（非ループ）で再生し、OrbitSystem::setAnimation が仕込む
--    completeListener が「チェーン定義が無く、現在アニメが非ループ」なら playEnd() → remove() する。
--    つまり導入アニメ1本だけ渡すと、それが終わった瞬間にオーラごと消滅する。
--    completeListener は **チェーン定義を最優先で見る**ので、chain を張れば remove に落ちない。
--
-- @example 魔血開眼オーラ（導入 → ループへ遷移して残り、本体に追従）
--     SpawnOrbit{ key = 'kaigan', file = 'BloodKaigan2', anim = 'Kaigan_in',
--                 orbitType = 'aura', follow = true,
--                 chain = { after = 'Kaigan_in', anim = 'Kaigan_loop', loop = true } }
--     RemoveOrbit{ 'kaigan' }
--
-- ⚠ `file` は **拡張子・パス無しの素の名前**（Utilities::getUnitAnimationFilePath が
--    dlc/unit/animation/<name>.json へ解決する）。AttachBuff{aura.file} の dlc 相対パスとは書式が違う。
--
-- カメラに付くオービット（画面に貼り付く文字・カットインなど）:
--   camera : true で addOrbitSystemCameraWithFile(file, anim, loop) を使う（file が要る）。
--            画面に付くので位置は置き直さない（at を書いたときだけ置く）
--   loop   : camera のときのループ（既定 false）
--   出典: unit/500861413.lua（フォンギオン）のエンドレスの FONT_ENDLESS。
------
_M.SpawnOrbit = Action.define('SpawnOrbit', function(a, d, e)
    local unit = resolveTarget(a, d, e)
    local orbit
    if a.camera then
        assert(a.file ~= nil, 'Choreo: SpawnOrbit の camera には file が要る')
        orbit = unit:addOrbitSystemCameraWithFile(a.file, a.anim, a.loop == true)
    elseif a.file ~= nil then
        orbit = unit:addOrbitSystemWithFile(a.file, a.anim)
    else
        orbit = unit:addOrbitSystem(a.anim, a.type or 0)
    end
    if orbit == nil then
        return                      -- ファイル未検出等（C++ が CheatWindow に警告を出す）
    end

    -- オーラ用: 型 / 追従 / アニメ遷移 / 登録簿
    local orbitType = resolveOrbitType(a.orbitType)
    if orbitType ~= nil then orbit:setOrbitType(orbitType) end
    if a.follow then orbit.EnabledFollow = true end
    local zOrder = resolveZOrder(a.zOrder)
    if zOrder ~= nil then orbit:setZOrder(zOrder) end
    local chain = a.chain
    if chain ~= nil then
        if chain.after ~= nil then chain = { chain } end     -- 単体指定もリスト扱いに揃える
        for i = 1, #chain do
            local c = chain[i]
            orbit:setChainAnimationData(c.track or 0, c.anim, c.after, c.loop ~= false)
        end
    end
    if a.key ~= nil then orbitRegistry(d)[a.key] = orbit end

    if a.skill ~= nil then orbit:setActiveSkill(a.skill) end
    if a.hits ~= nil then orbit:setHitCountMax(a.hits) end
    if a.endAnim ~= nil then orbit:setEndAnimationName(a.endAnim) end
    if a.element ~= nil then orbit:setElementType(a.element) end
    if a.damageRate ~= nil then orbit:setDamageRateOffset(a.damageRate) end
    if a.breakRate ~= nil then orbit:setBreakRate(a.breakRate) end

    -- 位置: "caster" | ボーン名 | {x=,y=}（camera は at を書いたときだけ）
    if a.camera and a.at == nil then
        return orbit
    end
    local at = a.at or 'caster'
    if type(at) == 'table' then
        orbit:setPosition(at.x or 0, at.y or 0)
    elseif at == 'caster' then
        orbit:setPosition(unit:getPositionX(), unit:getPositionY())
    else
        local sk = unit:getSkeleton()
        local x = unit:getPositionX() + sk:getBoneWorldPositionX(at)
        local y = unit:getPositionY() + sk:getBoneWorldPositionY(at)
        orbit:setPosition(x, y)
    end
    return orbit
end)

------
-- RemoveOrbit — SpawnOrbit{key} で登録した常駐オービットを消す
--   ⚠ remove() 後の userdata は解放済みになり得るので、**先に登録簿から外してから** remove を呼ぶ。
--     二度呼ばれても登録簿に無ければ何もしない。
------
_M.RemoveOrbit = Action.define('RemoveOrbit', function(a, d, e)
    local key = a.key or a[1]
    if key == nil then return end
    local registry = orbitRegistry(d)
    local orbit = registry[key]
    if orbit == nil then return end
    registry[key] = nil
    orbit:remove()
end)

------
-- SetDamageRate — 本体のダメージ/ブレイクの取り分を設定（残りをオービットへ委譲するときの本体側）
--   出典: 107426512 / 108507112 の takeSkill で setDamageRateOffset + setBreakRate を掛ける定型。
--   ⚠ 省略したキーは 1（等倍）に戻る。宣言＝その時点の取り分の**全体像**。
--   ⚠ setDamageRateOffset は resetStates() で戻らない（sticky）。行動 index ごとに切り替えるなら
--      単発の本 Action ではなく Component の DamageRate を使う（未宣言 index を毎行動 1 に戻す）。
------
_M.SetDamageRate = Action.define('SetDamageRate', function(a, d, e)
    local unit = resolveTarget(a, d, e)
    unit:setDamageRateOffset(a.damageRate or 1)
    unit:setBreakRate(a.breakRate or 1)
end)

------
-- 8. PlayAnimation — 任意アニメ再生
------
_M.PlayAnimation = Action.define('PlayAnimation', function(a, d, e)
    local unit = resolveTarget(a, d, e)
    unit:takeAnimation(a.track or 0, a.name or a[1], a.loop or false)
end)

------
-- 9. SetHP — HP直接操作（value 絶対値 or rate 割合）
------
_M.SetHP = Action.define('SetHP', function(a, d, e)
    local unit = resolveTarget(a, d, e)
    if unit == nil then return end      -- 対象が居ない（召喚の敵がもう居ないなど）
    if a.rate ~= nil then
        unit:setHP(math.floor(unit:getCalcHPMAX() * a.rate))
    else
        unit:setHP(a.value or a[1] or 0)
    end
end)

------
-- SetMaxHP — 最大 HP を変えて満タンにする（setBaseHP ＋ setHP）
--   value  数値か動的値（{ level = …, poly = { c0, c1, c2 } } など。整数に切り捨て）。nil（相方が見つからない等）なら何もしない
--   target 対象（既定 self）
--   出典: enemy/20183201.lua（レキュオンチャレンジ 2019 の相方ルーヴェ）の startWave（setBaseHP(HP)・setHP(HP)）。
--   ⚠ 相方のレベルを使うなら、相方が揃っている startWave（Wave Component）で呼ぶ（start ではまだ並んでいないことがある）。
------
_M.SetMaxHP = Action.define('SetMaxHP', function(a, d, e)
    local unit = resolveTarget(a, d, e)
    local v = resolveValue(a.value or a[1], d, e)
    if unit == nil or v == nil then
        return
    end
    v = math.floor(v + 0.000001)
    unit:setBaseHP(v)
    unit:setHP(v)
end)

------
-- SetBreakCapacity — ブレイク値（最大と今の値）を変える（setBaseBreakCapacity ＋ setBreakPoint）
--   value  数値か動的値（{ level = true, base = 30000, per = 10000 } など。整数に切り捨て）。nil なら何もしない
--   target 対象（既定 self）
--   出典: enemy/20183201.lua の startWave（setBaseBreakCapacity(lv×3000)・setBreakPoint(lv×3000)）。
------
_M.SetBreakCapacity = Action.define('SetBreakCapacity', function(a, d, e)
    local unit = resolveTarget(a, d, e)
    local v = resolveValue(a.value or a[1], d, e)
    if unit == nil or v == nil then
        return
    end
    v = math.floor(v + 0.000001)
    unit:setBaseBreakCapacity(v)
    unit:setBreakPoint(v)
end)

------
-- 10a. PlayEffect — エフェクトアニメ
------
_M.PlayEffect = Action.define('PlayEffect', function(a, d, e)
    local unit = resolveTarget(a, d, e)
    unit:takeAnimationEffect(a.track or 0, a.name or a[1], a.loop or false)
end)

------
-- 10b. PlayBGM — BGM を切り替える（BattleControl:get():playBGM）
--   name / 位置引数  BGM のキュー名（例 'GS501_LASTBOSS_02'）
-- 各端末で鳴らす（見た目・音だけ。全端末で同じ Phases・Timeline から呼ぶ）。
-- 出典: unit/500221413.lua（魔神帥オージュ）の transform（変身の in2 と一緒に BGM を替える）。
------
_M.PlayBGM = Action.define('PlayBGM', function(a, d, e)
    local name = a.name or a[1]
    assert(type(name) == 'string' and name ~= '', 'Choreo: PlayBGM は BGM のキュー名（文字列）')
    BattleControl:get():playBGM(name)
end)

------
-- 10c. ShowFieldAnimation / HideFieldAnimation — 戦闘の場に spine を置く・消す（BattleControl:get():addAnimation）
--   ShowFieldAnimation{ key, file, anim, loop, x, y, zOrder }
--     file    dlc/unit/animation/<file>.json（例 'FIRE'）。ボスには付かず、戦闘の場に置く
--     anim    アニメ名（spine に実在する名前だけ）
--     loop    ループ（既定 true）
--     x, y    出したときのボスの位置からのずれ（既定 0）
--     zOrder  描画順（既定 0）
--     key     名前（既定 'default'）。同じ key で出し直すと前のものを消してから出す
--   HideFieldAnimation{ key }（位置引数可）  その key を消す
-- ボスが倒れたとき（dead）に、出しているものを全部消す。各端末で出す（見た目だけ。全端末で同じ Phases・Timeline から呼ぶ）。
-- 出典: unit/500221413.lua（魔神帥オージュ）の firestart（変身の 9 秒後に FIRE の FIRE4_00 をボスの位置 (-50, -20)・zOrder 0 に出し、dead で消す）。
------
local function removeFieldAnimations(d)
    local t = d._fieldAnims
    if t == nil then return end
    for key, node in pairs(t) do
        node:removeFromParent()
        t[key] = nil
    end
end

_M.ShowFieldAnimation = Action.define('ShowFieldAnimation', function(a, d, e)
    local file, anim = a.file, a.anim
    assert(type(file) == 'string' and type(anim) == 'string', 'Choreo: ShowFieldAnimation は file と anim（文字列）')
    local key = a.key or 'default'
    if d._fieldAnims == nil then
        -- 初回だけ dead（全部消す）と start（次の戦闘へ持ち越さない）を足す
        d._fieldAnims = {}
        d:addEventListener('dead', removeFieldAnimations)
        d:addEventListener('start', function(dd) dd._fieldAnims = {} end)
    end
    local old = d._fieldAnims[key]
    if old ~= nil then
        old:removeFromParent()
        d._fieldAnims[key] = nil
    end
    local node = BattleControl:get():addAnimation(file, anim, a.loop ~= false)
    if node == nil then return end
    local unit = d.unit
    if unit ~= nil and unit ~= false then
        node:setPositionX(unit:getPositionX() + (a.x or 0))
        node:setPositionY(unit:getPositionY() + (a.y or 0))
    end
    node:setZOrder(a.zOrder or 0)
    d._fieldAnims[key] = node
end)

_M.HideFieldAnimation = Action.define('HideFieldAnimation', function(a, d, e)
    local key = a.key or a[1] or 'default'
    local t = d._fieldAnims
    if t == nil or t[key] == nil then return end
    t[key]:removeFromParent()
    t[key] = nil
end)

------
-- StackDebuff — チーム全員へスタックするデバフを付与（アイコンに数値・MAX上限・庇い加算）
--   実ボス慣用: condition を find by ID → スタック数 count → addCondition(value*count) + setNumber(count)。
--   value はスタック数ぶん増加し、condition の getNumber がアイコン数値になる。
--   例: 奥義使用ごとにプレイヤー全体の暗闇耐性を 10% ずつ DOWN（MAX10）。
--
--   引数: id, type, value, max, icon, side('player'/'enemy'), time, effect
--   cover (任意): 庇いマーカーの condition type（例 128）。指定すると庇い加算が有効:
--     庇うユニット（cover type を持つ）がいる場合、そのユニットがパーティ全員ぶんを被り（+人数）、
--     被庇護側（cover を持たない）には付与しない。
--     ※ 庇いは clean な API が無く実装がボス毎に揺れる。本実装は仕様記述準拠の前提（要実機確認）。
------
-- baseValue: 1スタックあたりの値。省略時は a.value（呼び出し側で resolveValue 済みの値を渡す）。
-- time     : 効果時間。呼び出し側で resolveValue 済みの値を渡す（nil なら 99999）。
-- setCount : 回数をこの値にする（任意。StackBuff の keep が使う。nil なら今までどおり 今の回数＋addN）。
local function applyStacks(a, cond, addN, baseValue, time, setCount)
    local existing = cond:findConditionWithID(a.id)
    local old = (existing ~= nil and existing:getNumber()) or 0
    -- offset を使うときは、開幕に同じ id で付けた AttachBuff（アイコンの数が -1 で始まる）を 0 回と数える
    if a.offset ~= nil and old < 0 then
        old = 0
    end
    local count = setCount or (old + addN)
    if a.max ~= nil and count > a.max then
        count = a.max
    end
    if baseValue == nil then baseValue = a.value end
    local value = (baseValue or 0) * count
    -- step（任意）: n 回目の上がり幅を value + step×(n−1) にする（合計 = value×n + step×n(n−1)/2）。
    -- 例 value 10・step 5 → 10・25・45・70…（怪鳥の時間経過の与ダメージアップ。MEGA_D-9989）
    if a.step ~= nil then
        value = value + a.step * count * (count - 1) / 2
    end
    -- offset（任意）: 重ねた分に足す初めの値（例 回避率の初期値 10% を同じ id の AttachBuff で開幕に付け、StackBuff に offset 10）
    if a.offset ~= nil then
        value = value + a.offset
    end
    local c
    if a.effect ~= nil then
        c = cond:addCondition(a.id, a.type, value, time or 99999, a.icon or 0, a.effect)
    else
        c = cond:addCondition(a.id, a.type, value, time or 99999, a.icon or 0)
    end
    if c ~= nil then
        -- group 規約: 省略時 = 効果タイプ（同種=同グループ）/ priority 省略時 = 現在の累積 value（強い方が勝つ）。
        -- 重複あり（並存）は group=-1 を明示。addCondition 既定の group 0 は放置しない。
        local group = a.group
        if group == nil then group = a.type end
        c:setGroupID(group)
        local priority = a.priority
        if priority == nil then priority = value end
        c:setPriority(priority)
        if a.max ~= nil then
            c:setMaxConditionIconNumber(a.max)   -- アイコン数値の上限表示（実ボス慣用 1605015）
        end
        c:setNumber(count)   -- アイコン数値を正確に（capped）
        local script = a.script   -- script 付き condition（AttachBuff と同形。例: 与ダメ17+script22=クリティカルダメージ）
        if script ~= nil and script.id ~= nil then
            c:setScriptID(script.id)
            if script.v1 ~= nil then c:setValue1(script.v1) end
            if script.v2 ~= nil then c:setValue2(script.v2) end
            if script.v3 ~= nil then c:setValue3(script.v3) end
            if script.v4 ~= nil then c:setValue4(script.v4) end
            if script.v5 ~= nil then c:setValue5(script.v5) end
        end
        -- 再描画: engine は同一ID再付与で旧 condition を削除→新規追加し、その時点で表示を描き直す。
        -- setNumber は追加後に呼ぶため明示再描画しないと数値が次の再描画まで出ない（実ボス慣用 1605015）。
        megast.Battle:getInstance():updateConditionView()
    end
    return c
end

_M.StackDebuff = Action.define('StackDebuff', function(a, d, e)
    local team = megast.Battle:getInstance():getTeam(a.side ~= 'enemy')
    local baseValue = resolveValue(a.value, d, e)   -- countParty 等の動的値
    local time = resolveValue(a.time, d, e)
    local units = {}
    for i = 0, 7 do
        local u = team:getTeamUnit(i)
        if u ~= nil then units[#units + 1] = u end
    end

    if a.cover ~= nil then
        -- 庇うユニット（cover type を持つ）を抽出
        local coverers = {}
        for _, u in ipairs(units) do
            if u:getTeamUnitCondition():findConditionWithType(a.cover) ~= nil then
                coverers[#coverers + 1] = u
            end
        end
        if #coverers > 0 then
            -- 庇うユニットがパーティ全員ぶんを被る（例: 4人で1人庇い → +4）
            for _, u in ipairs(coverers) do
                applyStacks(a, u:getTeamUnitCondition(), #units, baseValue, time)
            end
            return  -- 被庇護側には付与しない
        end
    end

    -- 通常: 全員 +1
    for _, u in ipairs(units) do
        applyStacks(a, u:getTeamUnitCondition(), 1, baseValue, time)
    end
end)

------
-- StackBuff — 単体（既定 self）へスタックするバフを付与（アイコンに数値・MAX上限）。
--   StackDebuff の単体対象版。出典: 実ボス慣用（2000694 憂月: extraTimerOneRound ごとに
--   execAddBuff で自身へ与ダメUP を ID 固定でスタック、setNumber でアイコン数値）。
--   引数: id, type, value, max, icon, time, effect, target（既定 self。列でもよい＝それぞれに積む）, stacks
--   stacks: 1回で積む数（既定1）。明示の a.stacks > event.stacks > 1 の順で採用する。
--     event.stacks は「同時撃破ぶんを1回にまとめて積む」ための経路（Minions の onKill が入れる）。
--     ⚠ addCondition にはクールタイムがあり、同フレームに複数回叩くと1回ぶんしか乗らない。
--       確定数を合算して**1フレーム1回**で積むこと（実績: unit/103907112 の撃破カウント方式）。
--   keep: true（任意）: 回数を対象ごとでなく、この id ひとつで数える（dispatcher の _keptStacks[id]）。
--     対象には毎回その回数で付け直す。倒れていて付かなかったユニット・倒れて状態が消えたユニットにも、
--     復活したら次の update で今の回数のまま付け直す（復活で 0 回に戻らない）。
--     ⚠ time を書かない（永続）で使う。時間で切れると update でまた付くため。
--     出典: エコーズ 30 層の時間経過のプレイヤーの被ダメージアップ（MEGA_D-9989。kojima 2026-12-16）
------
local function keepStacks(a, d, e, addN, value, time)
    d._keptStacks = d._keptStacks or {}
    local k = d._keptStacks[a.id]
    if k == nil then
        k = { count = 0 }
        d._keptStacks[a.id] = k
        -- 復活したユニットへの付け直し（回数が合っていなければ今の回数で付ける。合っていれば何もしない）
        d:addEventListener('update', function(self, ev)
            if k.count <= 0 then return end
            eachTarget(resolveTarget(a, self, ev), 'getTeamUnitCondition', function(u)
                local cond = u:getTeamUnitCondition()
                local c = cond:findConditionWithID(a.id)
                if c == nil or c:getNumber() ~= k.count then
                    applyStacks(a, cond, 0, k.value, k.time, k.count)
                end
            end)
        end)
    end
    local count = k.count + addN
    if a.max ~= nil and count > a.max then
        count = a.max
    end
    k.count, k.value, k.time = count, value, time
    eachTarget(resolveTarget(a, d, e), 'getTeamUnitCondition', function(u)
        applyStacks(a, u:getTeamUnitCondition(), 0, value, time, count)
    end)
end

_M.StackBuff = Action.define('StackBuff', function(a, d, e)
    local addN = a.stacks or (e ~= nil and e.stacks) or 1
    local value, time = resolveValue(a.value, d, e), resolveValue(a.time, d, e)
    if a.keep then
        keepStacks(a, d, e, addN, value, time)
        return
    end
    eachTarget(resolveTarget(a, d, e), 'getTeamUnitCondition', function(u)
        applyStacks(a, u:getTeamUnitCondition(), addN, value, time)
    end)
end)

------
-- FixedDamage — 固定ダメージ（軽減/無効化/庇い 無視）。直接 setHP で HP を削る。
--   rate    : 最大HPの割合（getCalcHPMAX * rate を減算）
--   amount  : 固定値（rate の代わり）。動的な value と同じく関数・{ base, perFloor } も可
--   target  : 対象（Targeting 等。既定 self ＝ボスなので通常は明示する）。列（pick: all・held など）でもよい
--   side    : 'player'/'enemy' でチーム全員（target より優先）
--   canKill : false なら最低HP1で止める（既定 true ＝ 0で死亡）
--   barrier : true なら被ダメージ無効化（固定値。condition type 98 BARRIER）で受けられる。
--             無効化の残りから先に引き、余った分だけ HP を削る（engine の BattleLogic::damageAffect「バリア」と同じ順・同じ消し方）。
--             既定 false ＝ 無効化も貫通（従来どおり）
--   log     : true で、減った HP をボスの続いている技のメッセージログの行に足す
--             （Battle::addArtsDamageToCurrentSkill。技の途中＝spine のイベントで削るとき。メソッドの無い古いアプリでは何もしない）。
--             出典: グロイツ（enemy/2004346.lua ほか）の damage10（setHP の直後に addArtsDamageToCurrentSkill）
--   ⚠ 技の予告（WARNING）には入らない（予告の知らせは takeSkill の中でしか受け付けない）。
------
local BARRIER_TYPE = 98   -- ConditionType::BARRIER（MegastTypes.h）

-- 被ダメージ無効化（固定値）で dmg を受け、残りのダメージを返す（BattleLogic::damageAffect の「バリア」と同じ処理）
local function absorbByBarrier(u, dmg)
    local cond = u.getTeamUnitCondition and u:getTeamUnitCondition() or nil
    if cond == nil then return dmg end
    for _ = 1, 32 do   -- 無効化が何個重なっていても止まるように上限を置く
        if dmg <= 0 then break end
        local b = cond:findConditionWithType(BARRIER_TYPE)
        if b == nil then break end
        local left = b:getValue()
        b:setValue(left - dmg)
        dmg = dmg - left
        if b:getValue() <= 0 then
            b:setIsPassive(false)
            cond:removeCondition(b)
        else
            dmg = 0
        end
    end
    return math.max(dmg, 0)
end
_M._absorbByBarrier = absorbByBarrier

_M.FixedDamage = Action.define('FixedDamage', function(a, d, e)
    local amount = resolveValue(a.amount, d, e)
    local battle = megast.Battle:getInstance()
    local caster = d.unit
    local function hit(u)
        if u == nil then return end
        local dmg = amount or (u:getCalcHPMAX() * (a.rate or 0))
        if a.barrier then dmg = absorbByBarrier(u, dmg) end
        local before = u:getHP()
        local newHP = before - dmg
        if a.canKill == false and newHP < 1 then newHP = 1 end
        if newHP < 0 then newHP = 0 end
        u:setHP(math.floor(newHP))
        if a.log and megast.Battle.addArtsDamageToCurrentSkill ~= nil and caster ~= nil then
            battle:addArtsDamageToCurrentSkill(caster, u, before - u:getHP())
        end
    end
    if a.side ~= nil then
        local team = battle:getTeam(a.side ~= 'enemy')
        for i = 0, 7 do hit(team:getTeamUnit(i)) end
    else
        eachTarget(resolveTarget(a, d, e), 'getHP', hit)
    end
end)

------
-- AddBurstPoint — 奥義ゲージ（BurstPoint の値）を足す・引く。味方にも使える（GainSP はボスの addSP）
--   value / [1] : 足す量（数値。負で引く）。0 より下は 0 にする（上は C++ の setBurstPoint が最大で止める）
--   target      : 対象（既定 self）。列（pick: held など）でもよい。対象が居なければ何もしない
--   出典: グロイツ（enemy/2004346.lua ほか）の third（掴んだ相手の getBurstPoint() − 300 を setBurstPoint）
------
_M.AddBurstPoint = Action.define('AddBurstPoint', function(a, d, e)
    local value = a.value or a[1]
    assert(type(value) == 'number', 'Choreo.AddBurstPoint: value は数値（例 -300）')
    eachTarget(resolveTarget(a, d, e), 'getBurstPoint', function(u)
        local bp = u:getBurstPoint() + value
        if bp < 0 then bp = 0 end
        u:setBurstPoint(bp)
    end)
end)

------
-- WipeParty — 味方を全滅させる（強制敗北）
--   keepRevive : true で自動蘇生（type 83）を外さない（既定: 外してから倒す＝蘇生させない）
--   出典: enemy/600000085.lua ほか ゼ＝レムナの allDead（全員ロックで強制敗北。自動蘇生を外し、setHP(0) と deadUnit）。
--   原典どおり全端末で行う（呼び出し元の判定が全端末で揃っている前提。PhantasmLock の全員ロックの判定は揃う）。
------
_M.WipeParty = Action.define('WipeParty', function(a, d, e)
    local team = megast.Battle:getInstance():getTeam(true)
    for i = 0, 7 do
        local u = team:getTeamUnit(i)
        if u ~= nil then
            if not a.keepRevive then
                removeAllOfType(u:getTeamUnitCondition(), 83)   -- 自動蘇生
            end
            u:setHP(0)
            team:deadUnit(i)
        end
    end
end)

------
-- ForceAttack / ForceSmash — 次の通常攻撃／奥義の抽選を1回だけその番号にする（奥義ゲージは足さない）
--   index / [1] : 番号（Attack / Smash の番号）
--   cutin       : （ForceSmash だけ・任意）この1回だけのカットイン種別
--   出典: unit/500851513.lua（天魔帥ゼ＝レムナ）の getRage（forceAttackIndex = 6・forceSkillIndex = 2）。
--   UseSkill と違って奥義ゲージを満たさない（次に奥義ゲージが満ちたときの奥義が変わるだけ）。
--   全端末で走ってよい（強制の番号を使うのはホストの抽選だけ）。
------
_M.ForceAttack = Action.define('ForceAttack', function(a, d, e)
    assert(d.forceAttack ~= nil, 'Choreo: ForceAttack は Attack を宣言したボスで使う')
    d:forceAttack(a.index or a[1])
end)

_M.ForceSmash = Action.define('ForceSmash', function(a, d, e)
    assert(d.forceSmash ~= nil, 'Choreo: ForceSmash は Smash を宣言したボスで使う')
    d:forceSmash(a.index or a[1], a.cutin)
end)

------
-- ShiftPosition — ユニットの今の位置をずらす（x・y を足す）
--   x / [1], y / [2] : ずらす量（既定 0）
--   target           : 対象（既定 self。味方全員は Targeting{ side = 'player', pick = 'all' }）
--   出典: enemy/600000085.lua ほか ゼ＝レムナの attackDamageValue（skill1 の最初のヒットで味方全員を setPositionX(x + 1000)）。
--   同期不要（全端末で同じ量ずらす決定的処理）。
------
_M.ShiftPosition = Action.define('ShiftPosition', function(a, d, e)
    local target = resolveTarget(a, d, e)
    local dx = a.x or a[1] or 0
    local dy = a.y or a[2] or 0
    local function shift(u)
        if dx ~= 0 then u:setPositionX(u:getPositionX() + dx) end
        if dy ~= 0 then u:setPositionY(u:getPositionY() + dy) end
    end
    if type(target) == 'table' and target.getTeamUnitCondition == nil then
        for i = 1, #target do
            shift(target[i])
        end
    elseif target ~= nil then
        shift(target)
    end
end)

------
-- SetPosition — ユニットの今の位置を決める（setPosition。書かなかった軸は今のまま）
--   x / [1], y / [2] : 置く位置（バトルの座標）。origin を書いたときは、そのユニットの位置からの差
--   target           : 対象（既定 self）
--   origin           : 'self' でボス（このボスの Lua のユニット）の今の位置を原点にする（書かなければバトルの座標そのまま）
--   spread           : 対象ごとに x・y へ -spread〜spread の乱数を足す（見た目だけ。端末ごとの math.random で、戦闘の乱数は使わない）
--   出典: enemy/2064595.lua ほか 天閻神マールゼクスの新しい敵 Lua の run の back（戻りの back1 の途中で setPosition(-400, -70)）。
--         origin・spread は enemy/2064570.lua ほか ツァイバーZ の stun（味方全員をボスの 480 前・±50 へ寄せる）。
--   同期不要（全端末で同じ位置に置く。spread の分だけは端末ごとに違う）。
--   @example SetPosition{ -400, -70 }
--   @example SetPosition{ target = Targeting{ side = 'player', pick = 'all' }, origin = 'self', x = 480, y = 0, spread = 50 }
------
_M.SetPosition = Action.define('SetPosition', function(a, d, e)
    local target = resolveTarget(a, d, e)
    if target == nil then return end
    local x = a.x or a[1]
    local y = a.y or a[2]
    assert(x ~= nil or y ~= nil, 'Choreo: SetPosition には x か y が要る')
    assert(a.origin == nil or a.origin == 'self', "Choreo: SetPosition の origin は 'self' だけ")
    local ox, oy = 0, 0
    if a.origin == 'self' then
        local me = d.unit
        if me == nil or me == false then return end
        ox, oy = me:getPositionX(), me:getPositionY()
    end
    local spread = a.spread or 0
    local function jitter()
        if spread <= 0 then return 0 end
        return math.random(-spread, spread)
    end
    local function place(u)
        local nx = x ~= nil and (ox + x + jitter()) or u:getPositionX()
        local ny = y ~= nil and (oy + y + jitter()) or u:getPositionY()
        u:setPosition(nx, ny)
    end
    if type(target) == 'table' and target.getTeamUnitCondition == nil then
        for i = 1, #target do
            place(target[i])
        end
    else
        place(target)
    end
end)

------
-- SetSize — ユニットの大きさの区分を変える（setSize。1 小型・3 大型など。敵マスタの size と同じ値）
--   size / [1] : 区分（必須）
--   target     : 対象（既定 self）
--   出典: enemy/2064571.lua ほか 新しいグラーシーザ（設置兵器）の start（setSize(1)。大型の spine を小型として扱い、頭の上の HP バーを出す）。
--   同期不要（全端末で同じ値にする）。
--   @example SetSize{ 1 }
------
_M.SetSize = Action.define('SetSize', function(a, d, e)
    local size = a.size or a[1]
    assert(type(size) == 'number', 'Choreo: SetSize には size（数値）が要る')
    local unit = resolveTarget(a, d, e)
    if unit == nil then return end
    unit:setSize(size)
end)

------
-- SetTakeShake — 攻撃を受けたときに揺れるか（setIsTakeShake）
--   [1] / shake : true 揺れる / false 揺れない（必須）
--   target      : 対象（既定 self）
--   出典: unit/501851250.lua ほか グラーシーザ（設置兵器）の start（setIsTakeShake(false)）。
--   同期不要（見た目のみ）。
--   @example SetTakeShake{ false }
------
_M.SetTakeShake = Action.define('SetTakeShake', function(a, d, e)
    local shake = a.shake
    if shake == nil then shake = a[1] end
    assert(type(shake) == 'boolean', 'Choreo: SetTakeShake には true か false が要る')
    local unit = resolveTarget(a, d, e)
    if unit == nil then return end
    unit:setIsTakeShake(shake)
end)

------
-- SpawnEnemy — 敵ユニットを召喚（空き枠へ addUnit、ホスト限定で engine が同期）
--   ⚠ 召喚する enemyID は boss Lua の1行目に `--@additionalEnemy,<id>,...` で宣言が必要
--     （ビルドのプリロード指示。Choreo 外の規約）。
--
-- 正準形（召喚テーブル）:
--   spawns table  { { enemy=, counts=, weight=, max=, hp= }, ... }
--   mode   string 'each'（既定: 全エントリを独立判定）/ 'pick'（weight で1エントリ抽選）/
--                 'cycle'（event.count で巡回＝交互召喚）/
--                 'distinct'（被りのない kinds 種類を等確率で選び、各エントリを独立判定。MEGA_D-9989 10 層の冥蟲）
--   kinds  number mode='distinct' の種類の数（既定 1）。候補より多ければ候補の全部。場にいる種類は考えない
--   counts table  体数 => 重み。{ [0]=20, [1]=50, [2]=30 } で「なし20% / 1体50% / 2体30%」
--
-- 簡易記法（下の正準形へ展開される）:
--   enemy   = id                        … 1種類（従来どおり）
--   enemy   = { idA, idB }              … mode='cycle' 既定（交互召喚）
--   weights = { [idA]=70, [idB]=30 }    … mode='pick' 既定
--   count   = n | function(現在数)->n   … counts 未指定時の体数
--   chance  = 0..100                    … counts = { [0]=100-chance, [1]=chance } 相当
--
-- 共通引数:
--   max   : 対象 enemyID の**合計**上限（entry.max はその ID 単体の上限）
--   slots : 走査するチーム枠数（既定8。クエストの敵枠数に合わせる）
--   hp    : (任意) 召喚体の最大HP（数値 or function(召喚後の総数)。個数依存スケール）
--   at    : (任意) 召喚体をボスのこのボーンの位置に置く（出典: unit/500031113.lua の summon。gobul_top から落とす）。
--           ⚠ 位置を変えるのはホストだけ（ゲストの召喚体はいつもの枠の位置に出る。見た目だけの違い）
--   offset: (任意) { x, y }。召喚体をボスの今の位置からずらした所に置き、既定の立ち位置（setDefaultPosition）もそこにする。
--           出典: enemy/2064570.lua ほか ツァイバーZ の pileSet（グラーシーザをボスの 180 前へ）。⚠ at と同じくホストだけ
--   hpBarOffset: (任意) 数値。召喚体の頭上の HP バーの高さ（setHPBarHeightOffset。正で上）。召喚と同時に決める。
--           召喚体の start（Start の SetHPBarHeightOffset）は addUnit の中で走るので、こちらが後から上書きする。
--           出典: enemy/2064571.lua（グラーシーザ）の setHPBarHeightOffset(250)。⚠ at と同じくホストだけ（ゲストは召喚体の Start の値）
--
-- @example 交互に1体ずつ（エクストラタイマーの onRound から。event.count は engine の周回数=1始まり）
--     ExtraTimer.Create{ key="A", maxTime=10, loopLimit=999,
--                        onRound = { SpawnEnemy{ enemy = { 4000801, 4000802 } } } }
-- @example ID ごとに体数分布を持たせ、各IDを独立判定（合計0〜4体）
--     SpawnEnemy{ spawns = {
--         { enemy = 4000801, counts = { [0]=20, [1]=50, [2]=30 } },
--         { enemy = 4000802, counts = { [0]=40, [1]=40, [2]=20 } },
--     } }
--
-- @example 5 種類から被りのない 3 種類を 1 体ずつ（場の合計 6 体まで。あふれる分は出さない）
--     SpawnEnemy{ enemy = { A, B, C, D, E }, mode = 'distinct', kinds = 3, max = 6 }
--
-- ⚠ 抽選はホストのみで走る（先頭で isHostPlayer を見て return）。実体は engine が同期するため
--    Sync/hostDecide は不要（Chance Action と違い、ここでは配信経路を作らない）。
-- ⚠ `max` は「対象 enemyID の数」で数える。ボス自身や無関係のユニットは数えない
--    （旧実装は占有枠を全部数えていたためボスが1体ぶん食っていた）。
-- ⚠ 抽選で決まった体数より空き枠 / max が少ない場合は**出せた分だけ**（切り捨て）。戻り値は実召喚数。
------

-- 簡易記法 → spawns の正規化。
-- weights はキー昇順に並べる（pairs 順に依存させない＝mode を cycle に上書きされても順序が安定する）。
local function normalizeSpawns(a)
    if a.spawns ~= nil then
        return a.spawns, a.mode or 'each'
    end
    local counts = a.counts
    if counts == nil and a.chance ~= nil then
        counts = { [0] = 100 - a.chance, [1] = a.chance }
    end
    if a.weights ~= nil then
        local ids = {}
        for id in pairs(a.weights) do ids[#ids + 1] = id end
        table.sort(ids)
        local list = {}
        for i = 1, #ids do
            list[i] = { enemy = ids[i], weight = a.weights[ids[i]], counts = counts }
        end
        return list, a.mode or 'pick'
    end
    if type(a.enemy) == 'table' then
        local list = {}
        for i = 1, #a.enemy do
            list[i] = { enemy = a.enemy[i], counts = counts }
        end
        return list, a.mode or 'cycle'
    end
    return { { enemy = a.enemy, counts = counts } }, a.mode or 'each'
end

-- 指定 enemyID 集合に一致するユニット数（max のカウント基準）
local function countEnemies(team, slots, ids)
    local n = 0
    for i = 0, slots - 1 do
        local u = team:getTeamUnit(i)
        if u ~= nil and ids[u:getEnemyID()] then n = n + 1 end
    end
    return n
end

-- そのエントリの召喚体数（counts があれば重み抽選 / 無ければ count）
local function resolveSpawnCount(entry, a, current)
    if entry.counts ~= nil then
        return Random.sampleWeighted(entry.counts) or 0
    end
    local n = entry.count or a.count or 1
    if type(n) == 'function' then n = n(current) end
    return n or 0
end

_M.SpawnEnemy = Action.define('SpawnEnemy', function(a, d, e)
    if not d.isHostPlayer then
        return                                  -- ホストのみ召喚（engine が同期）
    end
    local boss = (e ~= nil and e.unit) or d.unit
    local team = boss:getTeam()
    local slots = a.slots or 8
    local spawns, mode = normalizeSpawns(a)
    if #spawns == 0 then
        return 0
    end

    -- 対象 enemyID の集合（max のカウント基準）
    local targetIds = {}
    for i = 1, #spawns do targetIds[spawns[i].enemy] = true end

    -- 実行するエントリを決める
    local order = {}
    if mode == 'cycle' then
        local round = (e ~= nil and e.count) or 1        -- extraTimerOneRound の周回数（1始まり）
        order[1] = spawns[(round - 1) % #spawns + 1]
    elseif mode == 'distinct' then
        -- 被りのない kinds 種類（Fisher-Yates の先頭 kinds 個）。並びも抽選の順＝上限であふれるのは後ろの種類
        local pool = {}
        for i = 1, #spawns do pool[i] = spawns[i] end
        local kinds = a.kinds or 1
        if kinds > #pool then kinds = #pool end
        for i = 1, kinds do
            local j = i + Random.range(0, #pool - i + 1)
            pool[i], pool[j] = pool[j], pool[i]
            order[i] = pool[i]
        end
    elseif mode == 'pick' then
        local weights = {}
        for i = 1, #spawns do weights[i] = spawns[i].weight or 1 end
        local index = Random.sampleWeighted(weights)
        if index ~= nil then order[1] = spawns[index] end
    else
        for i = 1, #spawns do order[i] = spawns[i] end   -- each: 全エントリを独立判定
    end

    local total = countEnemies(team, slots, targetIds)
    local spawned = 0
    for k = 1, #order do
        local entry = order[k]
        local n = resolveSpawnCount(entry, a, total)
        if entry.max ~= nil then                          -- その ID 単体の上限
            local own = countEnemies(team, slots, { [entry.enemy] = true })
            if own + n > entry.max then n = entry.max - own end
        end
        if a.max ~= nil and total + n > a.max then        -- 対象 ID 合計の上限
            n = a.max - total
        end
        local placed = 0
        for i = 0, slots - 1 do
            if placed >= n then break end
            if team:getTeamUnit(i) == nil then
                local u = team:addUnit(i, entry.enemy)
                placed = placed + 1
                total = total + 1
                spawned = spawned + 1
                local hp = entry.hp or a.hp
                if hp ~= nil and u ~= nil then
                    if type(hp) == 'function' then hp = hp(total) end
                    u:setBaseHP(hp)
                    u:setHP(hp)
                end
                if a.at ~= nil and u ~= nil then
                    local sk = boss:getSkeleton()
                    u:setPosition(boss:getPositionX() + sk:getBoneWorldPositionX(a.at),
                                  boss:getPositionY() + sk:getBoneWorldPositionY(a.at))
                end
                if a.offset ~= nil and u ~= nil then
                    local x = boss:getPositionX() + (a.offset.x or a.offset[1] or 0)
                    local y = boss:getPositionY() + (a.offset.y or a.offset[2] or 0)
                    u:setDefaultPosition(x, y)
                    u:setPosition(x, y)
                end
                if a.hpBarOffset ~= nil and u ~= nil then
                    u:setHPBarHeightOffset(a.hpBarOffset)
                end
            end
        end
    end
    return spawned
end)

------
-- 10b. Burst — バースト（奥義）状態切替
------
_M.Burst = Action.define('Burst', function(a, d, e)
    local unit = resolveTarget(a, d, e)
    local active = a.active
    if active == nil then active = true end
    unit:setBurstState(active and kBurstState_active or kBurstState_none)
end)

------
-- SetSkin — spine スキン切替（TeamUnit::setSkin ＝ setSkinName + Skeleton::setSkin）
--   ボスによっては **spine 既定スキンが本体の一部しか出さない**ため、開幕に正しいスキンを
--   当てないと見た目が欠ける（例: ベルギラス種は setSkin("normal") 必須。enemy/ の実装に
--   「ベルギラスはこのメソッドを使用しないと全身が表示されない」というコメントが残っている）。
--   怒り形態への切替（"rage"）にも使う。
--   name  : スキン名（spine の skins に実在する名前。位置引数可）
--   target: 対象（既定 self＝ボス）
--   出典: enemy/ 154ファイル（"normal" / "rage" / "1" / "2" 等）。
--   ⚠ spine に無いスキン名を渡すと該当パーツが一切描かれない（Skeleton::setSkin は失敗しても無言）。
--   同期不要（全端末で同じ見た目にする決定的処理）。
------
_M.SetSkin = Action.define('SetSkin', function(a, d, e)
    local unit = resolveTarget(a, d, e)
    unit:setSkin(a.name or a[1])
end)

------
-- SetGrayScale — ユニットの色をグレーへ寄せる（TeamUnit::takeGrayScale。spine のシェーダーの u_rate）
--   rate  : 度合い（数値。位置引数可）。小さいほど灰色。出典の値は 0.01（灰色にする）と 0.99（戻す）
--   target: 対象（既定 self＝ボス）。列（{ side: player, pick: all } など）でもよい。対象が居なければ何もしない
--   出典: 妖狐「憂月」（enemy/2061135.lua ほか）の change（変身で自分と味方を takeGrayScale(0.01)、1.2 秒後に 0.99）。
--   背景だけのグレーは SetBackgroundGrayScale（別の仕組み）。同期不要（見た目のみ・全端末で同じ契機から呼ぶ）。
------
_M.SetGrayScale = Action.define('SetGrayScale', function(a, d, e)
    local rate = a.rate or a[1]
    assert(type(rate) == 'number', 'Choreo.SetGrayScale: rate は数値（例 0.01）')
    local target = resolveTarget(a, d, e)
    if target == nil then return end
    if type(target) == 'table' and target.takeGrayScale == nil then
        for i = 1, #target do
            target[i]:takeGrayScale(rate)
        end
        return
    end
    target:takeGrayScale(rate)
end)

------
-- Scale — スケルトンのサイズ拡縮（任意タイミング）。
--   旧 Component（開幕 start 固定）を Action 化。Start / Phases / Timeline 等の actions に置けば
--   任意タイミングで getSkeleton():setScaleX/Y を呼べる。
--   value : スケール倍率（既定1.0＝等倍）
--   flip  : 向き（既定 nil＝現在の向きを自動検出して保持。左右反転ボスは現状の符号を維持）
--   target: 対象（既定 self＝ボス）
--   出典: 実ボス慣用（start 内 event.unit:getSkeleton():setScale(1.5) ―― サイズ拡縮）。
------
_M.Scale = Action.define('Scale', function(a, d, e)
    local unit = resolveTarget(a, d, e)
    local skeleton = unit:getSkeleton()
    local value = a.value or 1.0
    local flip = a.flip or (skeleton:getScaleX() < 0 and -1 or 1)
    skeleton:setScaleX(flip * value)
    skeleton:setScaleY(value)
end)

------
-- SetHPBarHeightOffset — HPバーの表示位置を縦にずらす（TeamUnit::setHPBarHeightOffset）
--   engine の updateHPBar が毎フレーム「HPバー基準位置 + offset」に置くので、一度設定すれば次の設定まで持続する。
--   Start に置けば開幕の高さ調整、Phases / Timeline 等に置けば任意タイミングで隠す／戻す。
--   value : 縦オフセット（px・正で上。位置引数可。既定0＝基準位置へ戻す）。C++ 側で int に切り捨て。
--   target: 対象（既定 self＝ボス）
--   出典: 実ボス慣用（start 内 event.unit:setHPBarHeightOffset(n)。enemy/ unit/ 38箇所）。
--     10000 = 画面外へ飛ばして HP バーを隠す定型（2059745 等）／250 = GB ボスの高さ調整（gb_401602 等）。
--     途中で戻す例: 2037806（退避中 10000 → 復帰で 10）。
--   同期不要（見た目のみ・全端末で同じ位置にする決定的処理）。
------
_M.SetHPBarHeightOffset = Action.define('SetHPBarHeightOffset', function(a, d, e)
    local unit = resolveTarget(a, d, e)
    unit:setHPBarHeightOffset(a.value or a[1] or 0)
end)

------
-- SetMainPosition — ユニットの既定の MAIN 位置を変える（TeamUnit::setDefaultMainPositionX / Y）
--   C++ は resetPosition（アニメの座標を位置へ反映する処理）でスケルトンの高さを baseData.y − MAIN 位置 y だけずらし、
--   HP 表示・影の大きさ・行動名の位置にもこの値を使う。一度設定すれば次の設定まで持続する。
--   x, y  : 既定の MAIN 位置（位置引数可: SetMainPosition{ -46, 313 }）。省略した軸は変えない。C++ 側で int に切り捨て。
--   target: 対象（既定 self＝ボス）
--   出典: 怪鳥（unit/500071113・500081213・500921313・501221213）の setDefaultMainPosition
--     （最初の update で (-46, 263)・離陸で (-46, 313)・着地で (0, 225)）。enemy/ unit/ 11 ファイル。
--   同期不要（見た目のみ・全端末で同じ位置にする決定的処理）。
------
_M.SetMainPosition = Action.define('SetMainPosition', function(a, d, e)
    local unit = resolveTarget(a, d, e)
    local x = a.x or a[1]
    local y = a.y or a[2]
    if x ~= nil then unit:setDefaultMainPositionX(x) end
    if y ~= nil then unit:setDefaultMainPositionY(y) end
end)

------
-- SetDefaultPosition — ユニットの既定の立ち位置を変える（TeamUnit::setDefaultPosition）。positionY で今の Y 座標も変える
--   x, y      : 既定の立ち位置（位置引数可: SetDefaultPosition{ -260, 20 }）。C++ 側で int に切り捨て。
--   positionY : （任意）今の Y 座標（setPositionY）
--   target    : 対象（既定 self＝ボス）
--   出典: 怪鳥の FirstUpdateInitialize（最初の update で setDefaultPosition(-260, 20) → setPositionY(0)）。enemy/ unit/ 45 ファイル。
--   ⚠ 原典は start ではなく最初の update で呼ぶ（Choreo では Start の After{ seconds: 0 } に置く）。
--   同期不要（見た目のみ・全端末で同じ位置にする決定的処理）。
------
_M.SetDefaultPosition = Action.define('SetDefaultPosition', function(a, d, e)
    local unit = resolveTarget(a, d, e)
    unit:setDefaultPosition(a.x or a[1] or 0, a.y or a[2] or 0)
    if a.positionY ~= nil then unit:setPositionY(a.positionY) end
end)

------
-- SetBackgroundGrayScale / ResetBackgroundGrayScale — 背景LWFのグレースケール化
--   C++: Battle::setBackGroundGrayScale(rate) / resetBackGroundGrayScale()
--   rate: **0.0 = 完全グレースケール / 1.0 = 元の色**（Lua 仕様。C++ 側で u_desaturate = 1-rate に変換）
--   出典: unit/103617312.lua（奥義3で setBackGroundGrayScale(0)、奥義5で reset）。
--   ⚠ 背景 LWF を RenderTexture 経由で描き替える演出。ボスの見た目ではなくステージ全体に効く。
--   ⚠ 出したら必ず戻す（reset を呼ばないとクエスト終了まで灰色のまま）。
--   同期不要（見た目のみ・全端末で同じ演出になる決定的処理）。
------
_M.SetBackgroundGrayScale = Action.define('SetBackgroundGrayScale', function(a, d, e)
    local rate = a.rate or a.value or a[1] or 0
    megast.Battle:getInstance():setBackGroundGrayScale(rate)
end)

_M.ResetBackgroundGrayScale = Action.define('ResetBackgroundGrayScale', function(a, d, e)
    megast.Battle:getInstance():resetBackGroundGrayScale()
end)

------
-- SetBackgroundColor — 背景の色を変える（奥義の背景の暗転を止めて色を付ける）
--   C++: Battle::setBackGroundColor(time, r, g, b)。time 秒のあいだ Battle::checkFog（奥義中の暗転）を止め、背景に色を直接付ける。
--   色は乗算（255 が元の色。元より明るくはならない）。切れると元の色（奥義中なら暗転）に戻る。
--   出典: unit/501111413.lua（堕天神獣オージュ）の showRageEffect・redEnd（99999 秒・紫）と red（15 秒・赤）。
--   引数: seconds（秒・必須）・r / g / b（0〜255・既定 255）。位置引数 { seconds, r, g, b } でも書ける。
--   ⚠ 99999 秒にすると、そのバトルの間は奥義の暗転が出なくなる（原典の書き方。戻すなら seconds 0）。
--   ⚠ 暗転の出入り（0.1 秒）のあいだに呼ぶと灰色のまま固まる。奥義の出ていない時に呼ぶ。
--   同期不要（見た目のみ・各端末で同じ演出になる決定的処理）。
--   @example SetBackgroundColor{ seconds = 15, r = 255, g = 0, b = 0 }
------
_M.SetBackgroundColor = Action.define('SetBackgroundColor', function(a, d, e)
    local seconds = a.seconds or a[1]
    assert(type(seconds) == 'number', 'Choreo: SetBackgroundColor には seconds（秒）が要る')
    local r = a.r or a[2] or 255
    local g = a.g or a[3] or 255
    local b = a.b or a[4] or 255
    megast.Battle:getInstance():setBackGroundColor(seconds, r, g, b)
end)

------
-- CameraLock — カメラをある位置へ寄せる（unit:cameraLock）
--   C++: TeamUnit::cameraLock(inTime, time, offsetX, offsetY)。spine のイベント cameraLock(…) と同じ口。
--   出典: unit/500861413.lua（フォンギオン）の cameraControll（エンドレスの間、0.03 秒ごとに MAIN ボーンの 250 下へ寄せ続ける）。
--   引数: inTime（既定 0）・seconds（既定 0.2）・x / y（バトルの座標）か bone（ボーン名。そのワールド位置）・dx / dy（ずらす量）。
--   ⚠ 位置は int に切り捨てる（C++ の引数が int）。
--   同期不要（カメラは各端末の見た目）。
--   @example CameraLock{ bone = 'MAIN', dy = -250 }
------
_M.CameraLock = Action.define('CameraLock', function(a, d, e)
    local unit = resolveTarget(a, d, e)
    local x, y = a.x or 0, a.y or 0
    if a.bone ~= nil then
        local sk = unit:getSkeleton()
        x = sk:getBoneWorldPositionX(a.bone)
        y = sk:getBoneWorldPositionY(a.bone)
    end
    unit:cameraLock(a.inTime or 0, a.seconds or 0.2, math.floor(x + (a.dx or 0)), math.floor(y + (a.dy or 0)))
end)

------
-- SetBreakPoint — ブレイク値（ブレイクゲージの残り）を変える（unit:setBreakPoint）
--   出典: unit/500861413.lua（フォンギオン）の reInit（巻き戻しで setBreakPoint(getBaseBreakCapacity())。新しい敵 Lua も同じ）。
--   引数: rate（既定 1）＝基本のブレイク値（getBaseBreakCapacity）に掛ける割合。value（位置引数）で値をそのまま書くこともできる。
--   @example SetBreakPoint{ rate = 1 }   -- 満タンに戻す
------
_M.SetBreakPoint = Action.define('SetBreakPoint', function(a, d, e)
    local unit = resolveTarget(a, d, e)
    local value = a.value or a[1]
    if value == nil then
        value = unit:getBaseBreakCapacity() * (a.rate or 1)
    end
    unit:setBreakPoint(math.floor(value))
end)

------
-- SetElement — 属性を変える（ボスなら奥義カウンターの色も）
--   element : 0 無 / 1 炎 / 2 水 / 3 樹 / 4 光 / 5 闇（位置引数も可。名前の 無・炎・水・樹・光・闇 でも書ける）
--   counter : false で奥義カウンター（Battle::setBossCounterElement）を変えない（既定 true）。
--             C++ の setBossCounterElement は、敵チームのボス（getBoss）の属性と奥義カウンターの色を変える。ボスでない敵では false にする
--   target  : 属性を変えるユニット（既定 self）
--   出典: unit/501191413.lua（崩天神マールゼクス）の modeChange（形態ごとに setElementType と setBossCounterElement）。
--   同期不要（全端末で同じ Mode の onEnter・onUse から呼ぶ決定的な処理）。
--   @example SetElement{ 3 }   -- 樹属性へ
------
local ELEMENT_NAMES = { ['無'] = 0, ['炎'] = 1, ['水'] = 2, ['樹'] = 3, ['光'] = 4, ['闇'] = 5 }

_M.SetElement = Action.define('SetElement', function(a, d, e)
    local element = a.element
    if element == nil then element = a[1] end
    if type(element) == 'string' then element = ELEMENT_NAMES[element] end
    assert(type(element) == 'number' and element >= 0 and element <= 5,
           'Choreo: SetElement の element は 0〜5 か 無・炎・水・樹・光・闇')
    local unit = resolveTarget(a, d, e)
    if unit == nil then return end
    unit:setElementType(element)
    if a.counter ~= false then
        megast.Battle:getInstance():setBossCounterElement(element)
    end
end)

------
-- After — seconds 秒後に actions を実行（例: HPトリガーで idle 1秒待ってから奥義）
--   After{ seconds = 1, actions = { UseSkill{ index = 4, cutin = Choreo.Cutin.TrueArts } } }
--   同期は呼び出し元に従う（Phases の actions なら全端末で同じ時刻に積まれる）。
--   待ちは個体ごとの _afterQueue に積む。待ちを進める After.runQueue は、Choreo.createEnemyClass /
--   createUnitClass がクラスを組むたびに update の先頭へ1回だけ登録する。同じ ID の個体はクラスのリスナを
--   共有し、個体が場に入るたびにリスナ表が作り直されるので、After の実行中には登録しない。
------
local function runAfterQueue(d, e)
    local queue = rawget(d, '_afterQueue')
    if queue == nil then return end
    local dt = e.deltaTime or 0
    local i = 1
    while i <= #queue do
        local q = queue[i]
        q.left = q.left - dt
        if q.left <= 0 then
            table.remove(queue, i)
            Action.runActions(d, q.event, q.actions)
        else
            i = i + 1
        end
    end
end

_M.After = Action.define('After', function(a, d, e)
    local queue = rawget(d, '_afterQueue')
    if queue == nil then
        queue = {}
        rawset(d, '_afterQueue', queue)
    end
    table.insert(queue, { left = a.seconds or a[1] or 0, actions = a.actions, event = e })
end)
_M.After.runQueue = runAfterQueue

------
-- IfUseCount — onUse で、そのスキル/奥義の使用回数が count のときだけ actions を実行する
--   （「奥義3初回発動時だけ INFO」等）。
--   count   : 回数（数値）またはその配列（位置引数可）。onUse の event.useCount（その index の通算・
--             今回を含む・1始まり）と比べる
--   actions : 実行する Action 列
--   ⚠ Attack / Smash の onUse の中で使う。event.useCount が無い場所では何もしない。
--   同期は呼び出し元に従う（onUse は全端末の pass2 で走り、回数も全端末で同じ）。
--   中の Chance は Selector が initialize で事前登録する（Action.preregisterChances が辿る）。
--
-- @example 奥義3の初回だけ説明の INFO を出す
--     Smash{ sets = { {3}, {4} }, onUse = { [3] = {
--         IfUseCount{ count = 1, actions = { Say{ text = "封圧：封印効果に加え、効果中装備CTダウン" } } },
--     } } }
------
_M.IfUseCount = Action.define('IfUseCount', function(a, d, e)
    local uses = e ~= nil and e.useCount or nil
    if uses == nil then
        return
    end
    local want = a.count or a[1]
    local hit = false
    if type(want) == 'table' then
        for i = 1, #want do
            if want[i] == uses then
                hit = true
                break
            end
        end
    else
        hit = (want == uses)
    end
    if hit then
        Action.runActions(d, e, a.actions)
    end
end)

------
-- IfBreak — ボスがブレイク中なら actions、そうでなければ otherwise を実行する
--   actions   : ブレイク中に実行する Action 列
--   otherwise : （任意）ブレイク中でないときに実行する Action 列
--   判定するのはボス自身（d.unit:isBreak()）。イベントのユニットではない。
--   同期は呼び出し元に従う（ブレイクは engine が全端末で揃える）。
--
-- @example HP60% を切ったときブレイク中なら5秒無敵（覇罪皇ギアベール unit/500821513.lua の excuteTrigger）
--     Phases{ { at = 60, actions = { IfBreak{ actions = { Invincible{ 5 } } } } } }
------
_M.IfBreak = Action.define('IfBreak', function(a, d, e)
    local unit = d.unit
    if unit ~= nil and unit:isBreak() then
        Action.runActions(d, e, a.actions)
    else
        Action.runActions(d, e, a.otherwise)
    end
end)

------
-- IfMode — Mode の状態で分ける（その状態なら actions、そうでなければ otherwise）
--   mode      : Mode の状態名（列ならいずれか）
--   actions   : その状態のときに実行する Action 列
--   otherwise : （任意）そうでないときに実行する Action 列
--   Mode の無いボスでは、いつも otherwise。
--   同期は呼び出し元に従う（Mode は全端末で同じ SetMode から変わる）。
--
-- @example 形態ごとに背景の色を変える（崩天神マールゼクス unit/501191413.lua の colorChange）
--     Timeline{ colorChange = { IfMode{ mode = 'fire', actions = { SetBackgroundColor{ 99999, 255, 0, 0 } } },
--                               IfMode{ mode = 'ice', actions = { SetBackgroundColor{ 99999, 0, 0, 255 } } } } }
------
_M.IfMode = Action.define('IfMode', function(a, d, e)
    local modes = a.mode or a[1]
    if type(modes) == 'string' then modes = { modes } end
    assert(type(modes) == 'table', 'Choreo: IfMode には mode（状態名か、その列）が要る')
    local hit = false
    if d._mode ~= nil then
        for i = 1, #modes do
            if d._mode == modes[i] then
                hit = true
                break
            end
        end
    end
    if hit then
        Action.runActions(d, e, a.actions)
    else
        Action.runActions(d, e, a.otherwise)
    end
end)

------
-- サブタンク（ダメージレースで得る、味方が倒れる直前に自動で使われる回復）の Action。
-- 敵の Lua と Quest Lua のどちらからも使える。レースの部品（DamageRace）が無い Wave でも使える
-- （サブタンクは Wave をまたいで持ち越すので、壊すのは次の Wave のボスになるのが普通）。
--
-- 出典: C++ API の megast.Battle:addDamageRaceTank / breakDamageRaceTanks / getDamageRaceTanks / getDamageRaceTankCount /
--       setDamageRaceTankLifetime / setDamageRaceTankOrder / registerDamageRaceEnemy / stopDamageRace
--       （デモの Quest Lua は quest/quest_1001902.lua）。
--
-- ⚠ ダメージレースを持たない古いアプリでは何もしない（メソッドの有無を見てから呼ぶ）。
-- ⚠ ソロだけ。マルチ・PvP・アリーナ・レイド・クロスバトルではサブタンクを持てないので、足す・壊すは 0 個になる。
-- 同期不要（ソロ専用の機能で、マルチでは全端末が同じく何もしない）。
------
local function damageRaceBattle(method)
    local battle = megast.Battle:getInstance()
    if battle == nil or battle[method] == nil then
        return nil
    end
    return battle
end

-- C++ の引数の値（setDamageRaceTankOrder の order）
local SUB_TANK_ORDERS = { deadline = 0, newest = 1 }

------
-- AddSubTank — サブタンクを足す
--   count    : 足す個数（既定 1）
--   lifetime : 寿命（秒）。0 = 無期限（既定）
--   heal     : 回復率（最大 HP の %。0 より大きく 100 以下。既定 100）
--   ⚠ 足せるのは Wave の開始（Quest Lua の Wave）から戦闘中だけ。それ以外の時点では足されない。
--
-- @example Wave 1 の開始で、無期限・50% 回復のサブタンクを 2 個持たせる
--     quest:add(Wave{ [1] = { AddSubTank{ count = 2, heal = 50 } } })
------
_M.AddSubTank = Action.define('AddSubTank', function(a, d, e)
    local battle = damageRaceBattle('addDamageRaceTank')
    if battle == nil then
        return
    end
    for i = 1, (a.count or a[1] or 1) do
        battle:addDamageRaceTank(a.lifetime or 0, a.heal or 100)
    end
end)

------
-- BreakSubTank — サブタンクを壊す（回復はしない。瓶が割れる演出が出る）
--   count   : 壊す個数（既定 1）。持っている数より多ければある分だけ壊す
--   from    : 'front' = 次に使われるものから（既定）/ 'back' = 最後に使われるものから
--   onBreak : 1 個以上壊れたときだけ実行する Action 列（任意。event.brokenTanks に壊した数が入る）
--   レースの間（サブタンクが使われない間）も壊せる。
--
-- @example 奥義5を使うたび、使う順の後ろから 2 個壊す。壊れたときだけ INFO を出す
--     Smash{ sets = { {5} }, onUse = { [5] = {
--         BreakSubTank{ count = 2, from = 'back', onBreak = { Say{ text = "サブタンクが破壊された" } } },
--     } } }
------
_M.BreakSubTank = Action.define('BreakSubTank', function(a, d, e)
    local battle = damageRaceBattle('breakDamageRaceTanks')
    if battle == nil then
        return
    end
    local broken = battle:breakDamageRaceTanks(a.count or a[1] or 1, a.from == 'back' and 1 or 0)
    if broken ~= nil and broken > 0 and a.onBreak ~= nil then
        local event = e or {}
        event.brokenTanks = broken
        Action.runActions(d, event, a.onBreak)
    end
end)

------
-- SetSubTankLifetime — サブタンクの残りの寿命を置き換える（寿命の棒は新しい寿命で満タンから減り直す）
--   seconds     : 新しい残りの寿命（秒）。0 = 無期限
--   count       : 対象の個数（省略 = 全部）。使う順の前か後ろから count 個だけを対象にする
--   from        : count の数え始め。'front' = 次に使われるものから（既定）/ 'back' = 最後に使われるものから
--   shortenOnly : true で、対象のうち、残りが seconds より長いもの・無期限のものだけ変える（短くするだけ。既定 false）
--   ⚠ 並び順が「寿命の短い順」のときは、変えた寿命で使う順が並び直る（「新しい順」は変わらない）。
--   レースの間（サブタンクが使われない間）も変えられる。
--
-- @example 残りが 10 秒より長いサブタンクを、すべて残り 10 秒にする
--     SetSubTankLifetime{ seconds = 10, shortenOnly = true }
-- @example 次に使われる 1 個だけを、残り 5 秒にする
--     SetSubTankLifetime{ seconds = 5, count = 1 }
------
_M.SetSubTankLifetime = Action.define('SetSubTankLifetime', function(a, d, e)
    local battle = damageRaceBattle('setDamageRaceTankLifetime')
    if battle == nil then
        return
    end
    local seconds = a.seconds or a[1] or 0
    if not a.shortenOnly and a.count == nil then
        battle:setDamageRaceTankLifetime(0, seconds)   -- id 0 = 全部
        return
    end
    if (a.shortenOnly and seconds <= 0) or battle.getDamageRaceTanks == nil then
        return
    end
    -- 一覧は使う順（先頭 = 次に使われるもの）。寿命を変えると並び直ることがあるので、先に対象の id を集める
    local tanks = battle:getDamageRaceTanks()
    local total = #tanks
    local count = a.count or total
    if count > total then
        count = total
    end
    local ids = {}
    for i = 1, count do
        local tank = tanks[a.from == 'back' and (total - i + 1) or i]
        if not a.shortenOnly or tank.unlimited or tank.remain > seconds then
            ids[#ids + 1] = tank.id
        end
    end
    for i = 1, #ids do
        battle:setDamageRaceTankLifetime(ids[i], seconds)
    end
end)

------
-- SetSubTankOrder — サブタンクの並び順（使う順）を変える
--   order : 'deadline' = 寿命の短い順（アプリの既定）/ 'newest' = 新しい順（最後に得たものから使う）
--   持っているサブタンクもその場で並び直り、以後に得る分にも続く（Wave をまたぐ）。
--   レースのある Wave の開始で決めるなら DamageRace の order に書く。この Action は、レースの無い Wave や戦闘の途中で変える用。
--
-- @example Wave 1 の開始で新しい順にしてから、サブタンクを 2 個持たせる
--     quest:add(Wave{ [1] = { SetSubTankOrder{ order = 'newest' }, AddSubTank{ count = 2 } } })
------
_M.SetSubTankOrder = Action.define('SetSubTankOrder', function(a, d, e)
    local battle = damageRaceBattle('setDamageRaceTankOrder')
    if battle == nil then
        return
    end
    local order = a.order or a[1]
    battle:setDamageRaceTankOrder(SUB_TANK_ORDERS[order] or order)
end)

------
-- IfSubTankCount — 持っているサブタンクの個数が範囲に入っているときだけ、Action 列を実行する
--   min     : この個数以上のとき（省略 = 下限なし）
--   max     : この個数以下のとき（省略 = 上限なし）
--   actions : 条件を満たしたときに実行する Action 列
--   ダメージレースを持たない古いアプリと、サブタンクを持てないバトル（マルチなど）では、0 個として扱う。
--
-- @example 1 個以上持っていたら壊して INFO、1 個も無ければ別の INFO
--     IfSubTankCount{ min = 1, actions = { BreakSubTank{}, Say{ text = "サブタンクが破壊された" } } }
--     IfSubTankCount{ max = 0, actions = { Say{ text = "サブタンクは残っていない" } } }
------
_M.IfSubTankCount = Action.define('IfSubTankCount', function(a, d, e)
    local battle = damageRaceBattle('getDamageRaceTankCount')
    local count = 0
    if battle ~= nil then
        count = battle:getDamageRaceTankCount() or 0
    end
    if (a.min ~= nil and count < a.min) or (a.max ~= nil and count > a.max) then
        return
    end
    Action.runActions(d, e, a.actions)
end)

------
-- JoinDamageRace — この敵を、動いているダメージレースの「数える敵」に加える
--   Wave の開始の時点で居る敵は DamageRace が登録する。要るのは途中で召喚される敵だけ（召喚される敵の Start に置く）。
--   レースが動いていない・その敵が倒れている、のときは何もしない。重ねて呼んでも二重には数えない。
--   ⚠ ユニットが要るので、敵の Lua でだけ使える（Quest Lua には置けない）。
--
-- @example 召喚される敵の Lua
--     boss:add(Start{ JoinDamageRace{} })
------
_M.JoinDamageRace = Action.define('JoinDamageRace', function(a, d, e)
    local battle = damageRaceBattle('registerDamageRaceEnemy')
    if battle == nil then
        return
    end
    local unit = (e ~= nil and e.unit) or d.unit
    if unit == nil or unit == false then
        return
    end
    battle:registerDamageRaceEnemy(unit)
end)

------
-- StopDamageRace — ダメージレースの計測を途中で止める（得たサブタンクは残り、その時点から使われる）
--
-- @example
--     StopDamageRace{}
------
_M.StopDamageRace = Action.define('StopDamageRace', function(a, d, e)
    local battle = damageRaceBattle('stopDamageRace')
    if battle == nil then
        return
    end
    battle:stopDamageRace()
end)

_G.package.loaded[_NAME] = _M
return _M
