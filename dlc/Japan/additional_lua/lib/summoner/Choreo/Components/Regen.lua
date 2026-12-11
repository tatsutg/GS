------
-- summoner.Choreo.Components.Regen
--
-- 毎秒HP回復（自然回復）。update の deltaTime を1秒ぶん貯めるごとに takeHeal する。
-- 回復量は SetRegen アクションで実行時に変更できる（HPフェーズで 300→500→700 等）。
-- 出典: 実ボス慣用（update + event.deltaTime 累積 + takeHeal、最大HPは takeHeal が自動キャップ）。
--
-- ⚠ update を使うため boss version >= 1.1。ホスト権限でのみ回復（HP は engine が同期）。
--
-- @example
--     boss:add(Regen{ perSec = 300 })          -- 毎秒300回復
--     -- HPフェーズで回復量を上げる:
--     boss:add(Phases{ { at = 70, actions = { SetRegen{ 500 } } } })
--
-- 設定:
--   perSec  number  毎秒の回復量（既定0）。SetRegen で変更可。
--   rate    number  (任意) 毎秒、最大HP（getCalcHPMAX）× rate を回復（perSec の代わり。MEGA_D-9989 50 層）
--   seconds number  (任意) この秒数（1 秒ごとの回数）だけ回復したら止まる。書かなければ止まらない（今までどおり）。
--                   0 以下は回復しない（1 回も回さない）
--
-- SetRegen{ perSec } は今までどおり。SetRegen{ rate = 0.03, seconds = 10 } で「10 秒間、毎秒 最大HPの3% を回復」
--   （seconds を書いたときは 1 秒の数え始めをその時点にする＝ちょうど seconds 回）。
-- ⚠ SetRegen は perSec・rate・seconds を**まとめて置き換える**。SetRegen{ rate, seconds } は前の perSec を 0 にし、
--   seconds 秒が終わっても前の perSec には戻らない（止まるだけ）。続けて回復させたいなら、後で SetRegen{ perSec } を書く。
------
local _NAME = 'summoner.Choreo.Components.Regen'
local _G = _G

local Events = require('summoner.Choreo.Events')
local Action = require('summoner.Choreo.Action')

local makeRegen

local Regen = setmetatable({}, {
    __call = function(_, config) return makeRegen(config) end
})

function makeRegen(config)
    config = config or {}
    local perSec = config.perSec or config[1] or 0
    local component = { name = 'Regen' }

    local function onLoad(self, event)
        self._regenPerSec = perSec
        self._regenRate = config.rate
        self._regenLeft = config.seconds
        self._regenAccum = 0
        if config.seconds ~= nil and config.seconds <= 0 then   -- 0 秒以下は回復しない
            self._regenPerSec = 0
            self._regenRate = nil
            self._regenLeft = nil
        end
    end

    local function onUpdate(self, event)
        if not self.isHostPlayer then return end       -- ホストのみ（HP は engine が同期）
        local rate = self._regenPerSec or 0
        local hpRate = self._regenRate
        if rate == 0 and (hpRate == nil or hpRate == 0) then return end
        self._regenAccum = (self._regenAccum or 0) + (event.deltaTime or 0)
        while self._regenAccum >= 1.0 do
            local amount = rate
            if hpRate ~= nil and hpRate ~= 0 then
                amount = event.unit:getCalcHPMAX() * hpRate
            end
            event.unit:takeHeal(amount)                -- 最大HPは takeHeal が自動キャップ
            self._regenAccum = self._regenAccum - 1.0
            if self._regenLeft ~= nil then             -- 回数（秒数）を決めたとき: 使い切ったら止める
                self._regenLeft = self._regenLeft - 1
                if self._regenLeft <= 0 then
                    self._regenPerSec = 0
                    self._regenRate = nil
                    self._regenLeft = nil
                    self._regenAccum = 0
                    break
                end
            end
        end
    end

    function component.initialize(dispatcher)
        dispatcher:addEventListener(Events.OnLoad, onLoad)
        dispatcher:addEventListener(Events.OnUpdate, onUpdate)
    end

    return component
end

-- 回復量を実行時に変更（HPフェーズ等から）
-- rate（最大HP×rate／秒）・seconds（回数）は任意。書かなければ今までどおり perSec だけを変える
Regen.Set = Action.define('SetRegen', function(a, d, e)
    d._regenPerSec = a.perSec or a[1] or 0
    d._regenRate = a.rate
    d._regenLeft = a.seconds
    if a.seconds ~= nil then
        d._regenAccum = 0
        if a.seconds <= 0 then                         -- 0 秒以下は回復しない（止めるだけ）
            d._regenPerSec = 0
            d._regenRate = nil
            d._regenLeft = nil
        end
    end
end)

_G.package.loaded[_NAME] = Regen
return Regen
