------
-- summoner.Choreo.Counter
--
-- 戦闘の中で、敵どうし・wave をまたいで共有する数の表（チャレンジの「上限アップの回数」など）。
-- 敵の Lua は同じ VM で動くので、このモジュールの表を全員が見る。
-- 出典: モキュオンチャレンジ enemy/20851101.lua・enemy/20851211.lua・unit/502041311.lua のグローバル表
--       MOKYUON_CHALLENGE_STATE（ボスの start で getWaveNum() == 1 のとき作り直し、3 体が読み書きする）。
--
-- 0 に戻すのは Counter Component（wave1 の開始）。足すのは Action AddCounter、読むのは動的値 { counter = key }。
-- ⚠ 値は端末ごとに持つ（同期しない）。マルチで端末ごとに数がずれうるものは、足す側をホスト決定にすること。
------
local _NAME = 'summoner.Choreo.Counter'
local _M = {}
local _G = _G

_M.values = {}

------
-- 今の値（未登録は 0）
------
function _M.get(key)
    return _M.values[key] or 0
end

------
-- value（既定 1）を足す。max を渡せばそれ以上にしない。足した後の値を返す
------
function _M.add(key, value, max)
    local n = (_M.values[key] or 0) + (value or 1)
    if max ~= nil and n > max then
        n = max
    end
    _M.values[key] = n
    return n
end

------
-- 全部 0 に戻す
------
function _M.reset()
    _M.values = {}
end

_G.package.loaded[_NAME] = _M
return _M
