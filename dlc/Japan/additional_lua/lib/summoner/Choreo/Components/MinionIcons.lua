------
-- summoner.Choreo.Components.MinionIcons
--
-- 場にいる雑魚（自チーム＝敵チーム側の指定 enemyID）の数を、**種類ごとに**ボスのアイコンで見せる（見た目だけ）。
-- 種類ごとに効果の無いバフ（type 0）を 1 つずつ持ち、その種類の生存数をアイコンの数字に出す。0 体の種類はアイコンを隠す。
--   例（MEGA_D-9989 10 層 冥蟲姫ラドアクネ）: 冥蟲 5 種類の属性ごとに、属性耐性アップのアイコン（炎 38・水 39・樹 40・光 41・闇 42）
--   に場の数を出す（佐々木 2026-12-08）。
--
-- 作り（前例の合わせ技。調べは Backlog MEGA_D-9989）:
--   - 種類ごとに別の ID の見た目だけのバフ: 2063945 蒼凰フレイダル・2061135 憂月（38〜42・type 0）
--   - 数を setNumber で出し、0 体は setThumbnailID(0) で隠す: 4002300 天閻神マールゼクス・3405033 迅獣ベルギラス
--   - 最初の update で全種類をアイコン 0（隠れた状態）で kinds の順に付けておき、あとは setNumber と setThumbnailID だけ
--     （付け直すと並びの最後へ回るため。アイコンの並びが kinds の順に保たれる）
--   - アイコン番号は「0 ⇔ kinds に書いた番号」の往復だけ（0 でない番号どうしの切り替えは絵が作り直されない見込み）
--   - プレイヤーの解除などで消えていたら付け直す（kReapplySec ごとに確かめる。付け直した分は並びの最後になる）
--
-- 効果は持たない（倍率は Defense の countMinions などが持つ。二重に効かせない）。
--
-- マルチ: 見せるだけなので**全端末がそれぞれ数える**（同期しない。Sync のポートを使わない）。
--   ⚠ ゲストは召喚の同期の分だけ、ホストが配る Minions の数（Defense の倍率）とアイコンが一瞬ずれうる。
--   ⚠ hostDecide の handler の中ではないので condition を触ってよい（Minions のコメント参照）。
--
-- ⚠ update を使うため boss version >= 1.1。
--
-- @example 冥蟲の属性ごとに数（炎・水・樹・光・闇の順に並ぶ）
--     boss:add(MinionIcons{
--         kinds = {
--             { enemies = { 6010093 }, id = 601002691, icon = 38 },   -- 紅冥蟲（炎）
--             { enemies = { 6010094 }, id = 601002692, icon = 39 },   -- 碧冥蟲（水）
--         },
--     })
--
-- 設定:
--   kinds  table   種類の列（この順にアイコンが並ぶ）。各要素:
--                    enemies  table   この種類として数える enemyID の配列
--                    id       number  見た目のバフの ID（ほかのバフと重ならない値。種類ごとに別）
--                    icon     number  出すときのアイコン番号（0 以外）
--   slots  number  走査するチーム枠数（既定 8。Minions と同じ）
------
local _NAME = 'summoner.Choreo.Components.MinionIcons'
local _G = _G

local Events = require('summoner.Choreo.Events')

-- 見た目のバフが消えていないかを確かめる間隔（秒）。付けられない状態で毎フレーム addCondition を叩かないため
local kReapplySec = 0.5
-- 見た目のバフの秒数（実質ずっと）
local kTime = 999999

local function MinionIcons(config)
    config = config or {}
    local slots = config.slots or 8
    local kinds = config.kinds or {}
    local kindOf = {}   -- enemyID => kinds の番号
    for k = 1, #kinds do
        local kind = kinds[k]
        assert(type(kind.id) == 'number' and type(kind.icon) == 'number' and kind.icon ~= 0,
            'Choreo.MinionIcons: kinds は id と icon（0 以外の数値）が必須')
        local enemies = kind.enemies or {}
        for i = 1, #enemies do kindOf[enemies[i]] = k end
    end
    local component = { name = 'MinionIcons' }

    -- 見た目だけのバフを付ける（生の addCondition。type 0 は group の既定 0 でぶつかるので -1。
    -- OnProtagonist / HateTarget と同じ形〔Buff の __call は takeDamageValue の最中に落ちた前例〕）
    local function attach(cond, kind)
        local c = cond:addCondition(kind.id, 0, 0, kTime, 0)
        if c ~= nil then
            c:setGroupID(-1)
            c:setPriority(0)
        end
        return c
    end

    -- 1 種類の見た目をそろえる（無ければ付ける）。数が変わったか、付け直したら true
    local function applyKind(cond, kind, count, force)
        local c = cond:findConditionWithID(kind.id)
        local attached = false
        if c == nil then
            c = attach(cond, kind)
            if c == nil then return false end
            attached = true
        end
        if not (force or attached) then return false end
        if count > 0 then
            c:setNumber(count)
            c:setThumbnailID(kind.icon)
        else
            -- 0 体は隠す（数字を -1 に戻すと古い数字の絵が残る見込みなので数字はそのまま）
            c:setThumbnailID(0)
        end
        return true
    end

    -- 状態は per-instance（規約 §6-3）
    local function onLoad(self, event)
        self._minionIconCounts = nil   -- 種類ごとの前の数（nil = まだ付けていない）
        self._minionIconTimer = 0
    end

    local function onUpdate(self, event)
        local unit = event.unit or self.unit
        if unit == nil or unit == false then return end
        local team = unit:getTeam()
        if team == nil then return end

        local counts = {}
        for k = 1, #kinds do counts[k] = 0 end
        for i = 0, slots - 1 do
            local u = team:getTeamUnit(i)   -- 死亡ユニットは nil（生存だけ数える）
            if u ~= nil then
                local k = kindOf[u:getEnemyID()]
                if k ~= nil and not u:getIsDead() then counts[k] = counts[k] + 1 end
            end
        end

        local cond = unit:getTeamUnitCondition()
        local prev = self._minionIconCounts
        local changed = false
        if prev == nil then
            -- 初めて: 全種類を kinds の順に付ける（並びを固定するため。0 体はアイコン 0 のまま）
            for k = 1, #kinds do
                if applyKind(cond, kinds[k], counts[k], true) then changed = true end
            end
            self._minionIconCounts = counts
            self._minionIconTimer = 0
        else
            self._minionIconTimer = (self._minionIconTimer or 0) + (event.deltaTime or 0)
            local check = self._minionIconTimer >= kReapplySec
            if check then self._minionIconTimer = 0 end
            for k = 1, #kinds do
                local diff = counts[k] ~= prev[k]
                if diff or check then
                    if applyKind(cond, kinds[k], counts[k], diff) then changed = true end
                end
            end
            self._minionIconCounts = counts
        end
        if changed then
            megast.Battle:getInstance():updateConditionView()
        end
    end

    function component.initialize(dispatcher)
        dispatcher:addEventListener(Events.OnLoad, onLoad)
        dispatcher:addEventListener(Events.OnUpdate, onUpdate)
    end

    return component
end

_G.package.loaded[_NAME] = MinionIcons
return MinionIcons
