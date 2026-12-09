------
-- summoner.Choreo.Formula
--
-- 式の文字列を、仕様書の書き方のまま数に直す。動的値の formula で使う（Actions.resolveValue）。
--     value = { level = true, formula = "int[ATAN[a×0.02]×2／PI()×140]" }   -- a ＝ 自分のレベル
-- 文字列を Lua のコードとして実行しない（決まった演算子・関数・変数だけを読む構文解析器）。
-- 同じ式は 1 回だけ解析して使い回す。
-- lua_gen の scripts/lib/formula.py が同じ規則で読む（codegen が生成の時点で式を確かめる）。両方を同じに保つこと。
--
-- 書ける物:
--   数      12 / 0.02 / .5（全角の数字も可）
--   演算子  + - * / ^（べき乗。** も可）。× ÷ ／ － ＋ ＊ − は読み替える。² ³ は 2 乗・3 乗、√ は平方根（√a・√(a+1)・√a² ＝ √(a²)）
--           数・変数・括弧が並んだら掛け算（500a² ＝ 500×a²、2(a+1) ＝ 2×(a+1)、2√a ＝ 2×√a）
--           -a^2 は -(a^2)。a^b^c は a^(b^c)
--   括弧    ( ) と [ ]（全角も可）
--   関数    int floor ceil ceiling round rounddown roundup trunc sqrt abs exp ln log log10 pow power atan min max mod pi()
--           大文字・小文字は区別しない。意味は Excel と同じ（int・floor は小さい方へ、log は底 10・log(x, 底)、ln は自然対数、
--           round・rounddown・roundup は 2 つ目の引数で桁を指定できる）。int・floor・ceil・round 系は 0.000001 の誤差を見込んで丸める
--   定数    pi（π・PI() も同じ）
--   変数    a      動的値の level・counter・size・countParty で決まる値（level は offset を足した後）
--           level  レベル（動的値の level で指す相手。無ければ自分）
--           floor  階層（「階層」とも書ける。鉱山・グラバト。ほかのクエストは 1）
--           size   Grow のサイズ（Grow が無ければ 1）
--           count  共有カウンタの回数（動的値の counter を書いたときだけ。maxCount まで）
--           use    onUse の使用回数（onUse の外は 0）
--   先頭の = は読み飛ばす（Excel の式を貼ったとき）
-- 書けない物: %（値は % を付けずに書く。70% なら 70）、桁区切りのカンマ（, は関数の引数の区切り）
------
local _NAME = 'summoner.Choreo.Formula'
local _M = {}
local _G = _G

local EPS = 0.000001

-- 記号の読み替え（UTF-8 のバイト列 → ASCII）。全角の ASCII（U+FF01〜FF5E）は normalize で別に読み替える
local REPLACE = {
    { '\195\151', '*' },         -- ×
    { '\195\183', '/' },         -- ÷
    { '\226\136\146', '-' },     -- −（U+2212）
    { '\207\128', ' pi ' },      -- π
    { '\227\128\128', ' ' },     -- 全角スペース
    { '\226\136\154', '#' },     -- √（前に置く平方根。# は字句で使わないので印にする）
    { '\194\178', '^2' },        -- ²
    { '\194\179', '^3' },        -- ³
}

-- 変数名 → 正式名
local VARS = {
    a = 'a', level = 'level', floor = 'floor', size = 'size', count = 'count', use = 'use',
    ['\233\154\142\229\177\164'] = 'floor',   -- 階層
}

local function sign(x)
    if x < 0 then return -1 end
    return 1
end

local function log10(x)
    return math.log10(x)
end

-- 関数名 → { 引数の最小数, 最大数, 本体 }
local FUNCS = {
    int = { 1, 1, function(x) return math.floor(x + EPS) end },
    floor = { 1, 1, function(x) return math.floor(x + EPS) end },
    ceil = { 1, 1, function(x) return math.ceil(x - EPS) end },
    ceiling = { 1, 1, function(x) return math.ceil(x - EPS) end },
    round = { 1, 2, function(x, d)
        local m = 10 ^ (d or 0)
        return sign(x) * math.floor(math.abs(x) * m + 0.5 + EPS) / m
    end },
    rounddown = { 1, 2, function(x, d)
        local m = 10 ^ (d or 0)
        return sign(x) * math.floor(math.abs(x) * m + EPS) / m
    end },
    trunc = { 1, 2, function(x, d)
        local m = 10 ^ (d or 0)
        return sign(x) * math.floor(math.abs(x) * m + EPS) / m
    end },
    roundup = { 1, 2, function(x, d)
        local m = 10 ^ (d or 0)
        return sign(x) * math.ceil(math.abs(x) * m - EPS) / m
    end },
    sqrt = { 1, 1, function(x) return math.sqrt(x > 0 and x or 0) end },
    abs = { 1, 1, function(x) return math.abs(x) end },
    exp = { 1, 1, function(x) return math.exp(x) end },
    ln = { 1, 1, function(x) return math.log(x) end },
    log = { 1, 2, function(x, b)
        if b == nil then return log10(x) end
        return math.log(x) / math.log(b)
    end },
    log10 = { 1, 1, log10 },
    pow = { 2, 2, function(x, y) return x ^ y end },
    power = { 2, 2, function(x, y) return x ^ y end },
    atan = { 1, 1, function(x) return math.atan(x) end },
    min = { 1, 99, math.min },
    max = { 1, 99, math.max },
    mod = { 2, 2, function(x, y) return x - y * math.floor(x / y) end },
    pi = { 0, 0, function() return math.pi end },
}

local function fail(src, msg)
    error('Choreo formula: ' .. msg .. '（式: ' .. tostring(src) .. '）', 0)
end

------
-- 全角・記号を ASCII に読み替える
------
function _M.normalize(src)
    -- 全角の ASCII（U+FF01〜U+FF5E。UTF-8 は EF BC 81〜EF BD 9E）→ 半角
    local s = src:gsub('\239([\188\189])([\128-\191])', function(b2, b3)
        local cp = 0xF000 + (b2:byte() - 0x80) * 64 + (b3:byte() - 0x80)
        if cp >= 0xFF01 and cp <= 0xFF5E then
            return string.char(cp - 0xFEE0)
        end
        return '\239' .. b2 .. b3
    end)
    for i = 1, #REPLACE do
        local from, to = REPLACE[i][1], REPLACE[i][2]
        s = s:gsub(from, to)
    end
    s = s:gsub('%[', '('):gsub('%]', ')'):gsub('%*%*', '^')
    s = s:gsub('^%s*=', '')
    return s
end

local function tokenize(s, src)
    local tokens = {}
    local i, n = 1, #s
    while i <= n do
        local c = s:sub(i, i)
        if c:match('%s') then
            i = i + 1
        elseif c:match('%d') or (c == '.' and s:sub(i + 1, i + 1):match('%d')) then
            local num = s:match('^%d*%.?%d*', i)
            tokens[#tokens + 1] = { k = 'num', v = tonumber(num), text = num }
            i = i + #num
        elseif c:match('[%a_]') then
            local id = s:match('^[%a_][%w_]*', i)
            tokens[#tokens + 1] = { k = 'id', v = id:lower(), text = id }
            i = i + #id
        elseif c:byte() >= 128 then
            local id = s:match('^[\128-\255]+', i)
            tokens[#tokens + 1] = { k = 'id', v = id, text = id }
            i = i + #id
        elseif c:match('[%+%-%*/%^%(%),#]') then
            tokens[#tokens + 1] = { k = c, text = c }
            i = i + 1
        elseif c == '%' then
            fail(src, '% は書かない（値は % を付けずに書く。70% なら 70）')
        else
            fail(src, '使えない文字「' .. c .. '」')
        end
    end
    tokens[#tokens + 1] = { k = 'eof', text = '（式の終わり）' }
    return tokens
end

------
-- 式を解析して、変数の表を受け取って数を返す関数にする
-- @return function(vars), table used（使っている変数の正式名 → true）
------
local function build(src)
    local toks = tokenize(_M.normalize(src), src)
    local pos = 1
    local used = {}

    local function peek()
        return toks[pos]
    end
    local function take()
        local t = toks[pos]
        pos = pos + 1
        return t
    end
    local function expect(k)
        local t = toks[pos]
        if t.k ~= k then
            fail(src, '「' .. k .. '」が要る所に「' .. t.text .. '」がある')
        end
        pos = pos + 1
        return t
    end
    local function startsPrimary(t)
        return t.k == 'num' or t.k == 'id' or t.k == '(' or t.k == '#'
    end

    local parseExpr, parseUnary, parsePower

    local function parseCall(name)
        local spec = FUNCS[name]
        expect('(')
        local args = {}
        if peek().k ~= ')' then
            args[#args + 1] = parseExpr()
            while peek().k == ',' do
                take()
                args[#args + 1] = parseExpr()
            end
        end
        expect(')')
        local n = #args
        if n < spec[1] or n > spec[2] then
            if spec[1] == spec[2] then
                fail(src, name .. ' の引数は ' .. spec[1] .. ' 個（' .. n .. ' 個ある）')
            end
            fail(src, name .. ' の引数は ' .. spec[1] .. '〜' .. spec[2] .. ' 個（' .. n .. ' 個ある）')
        end
        local fn = spec[3]
        if n == 0 then
            return function() return fn() end
        end
        if n == 1 then
            local a1 = args[1]
            return function(vars) return fn(a1(vars)) end
        end
        if n == 2 then
            local a1, a2 = args[1], args[2]
            return function(vars) return fn(a1(vars), a2(vars)) end
        end
        return function(vars)
            local vals = {}
            for i = 1, n do
                vals[i] = args[i](vars)
            end
            return fn(unpack(vals, 1, n))
        end
    end

    local function parsePrimary()
        local t = take()
        if t.k == 'num' then
            local v = t.v
            return function() return v end
        end
        if t.k == '(' then
            local f = parseExpr()
            expect(')')
            return f
        end
        if t.k == '#' then
            local f = parsePower()
            return function(vars)
                local x = f(vars)
                return math.sqrt(x > 0 and x or 0)
            end
        end
        if t.k == 'id' then
            local name = t.v
            if FUNCS[name] ~= nil and peek().k == '(' then
                return parseCall(name)
            end
            if name == 'pi' then
                return function() return math.pi end
            end
            local var = VARS[name]
            if var == nil then
                if FUNCS[name] ~= nil then
                    fail(src, name .. ' は関数（' .. name .. '(…) と書く）')
                end
                fail(src, '知らない名前「' .. t.text .. '」（変数は a・level・floor（階層）・size・count・use）')
            end
            used[var] = true
            return function(vars)
                local x = vars[var]
                if x == nil then
                    fail(src, '変数 ' .. var .. ' の値が決まっていない')
                end
                return x
            end
        end
        if t.k == 'eof' then
            fail(src, '式が途中で終わっている')
        end
        fail(src, '「' .. t.text .. '」の前に数・変数・括弧が要る')
    end

    -- べき乗（右結合。指数は符号つきでよい: 2^-1）
    parsePower = function()
        local base = parsePrimary()
        if peek().k == '^' then
            take()
            local ex = parseUnary()
            return function(vars) return base(vars) ^ ex(vars) end
        end
        return base
    end

    parseUnary = function()
        local t = peek()
        if t.k == '-' then
            take()
            local f = parseUnary()
            return function(vars) return -f(vars) end
        end
        if t.k == '+' then
            take()
            return parseUnary()
        end
        return parsePower()
    end

    -- 掛け算・割り算（並んだ数・変数・括弧も掛け算）
    local function parseTerm()
        local left = parseUnary()
        while true do
            local t = peek()
            if t.k == '*' or t.k == '/' then
                take()
                local right = parseUnary()
                local l = left
                if t.k == '*' then
                    left = function(vars) return l(vars) * right(vars) end
                else
                    left = function(vars) return l(vars) / right(vars) end
                end
            elseif startsPrimary(t) then
                local right = parsePower()
                local l = left
                left = function(vars) return l(vars) * right(vars) end
            else
                break
            end
        end
        return left
    end

    parseExpr = function()
        local left = parseTerm()
        while peek().k == '+' or peek().k == '-' do
            local op = take().k
            local right = parseTerm()
            local l = left
            if op == '+' then
                left = function(vars) return l(vars) + right(vars) end
            else
                left = function(vars) return l(vars) - right(vars) end
            end
        end
        return left
    end

    local f = parseExpr()
    if peek().k ~= 'eof' then
        fail(src, '余分な「' .. peek().text .. '」がある')
    end
    return f, used
end

local cache = {}

------
-- 式を解析する（同じ式は使い回す）。誤りは error（'Choreo formula: …'）
-- @return function(vars), table used
------
function _M.compile(src)
    if type(src) ~= 'string' then
        fail(src, '式は文字列で書く')
    end
    local c = cache[src]
    if c == nil then
        local fn, used = build(src)
        c = { fn = fn, used = used }
        cache[src] = c
    end
    return c.fn, c.used
end

------
-- 式を計算する。結果が数にならない（0 で割った等）ときは error
-- @param string src
-- @param table vars  変数の正式名 → 値
------
function _M.eval(src, vars)
    local fn = _M.compile(src)
    local n = fn(vars or {})
    if type(n) ~= 'number' or n ~= n or n == math.huge or n == -math.huge then
        fail(src, '結果が数にならない（0 で割った・0 以下の log など）')
    end
    return n
end

_G.package.loaded[_NAME] = _M
return _M
