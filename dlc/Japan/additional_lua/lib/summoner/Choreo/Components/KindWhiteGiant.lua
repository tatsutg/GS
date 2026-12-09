------
-- summoner.Choreo.Components.KindWhiteGiant
--
-- ボス種プリセット: 白亜の巨神（unit 501601013。22章のクオ・ヴァディス・堕天神獣、メイン39章HARD クオ・ヴァディス）。
-- 種で共有される「これを書かないと見た目が崩れる」定型を1行に畳む薄い皿。
--
--   1. 立ち位置（LockPosition）: 位置 (-20, -30)・zOrder 1・スケルトン位置 (0, 0)・相手のユニットを X 35 まで押し戻す。
--      出典: unit/501601013.lua・enemy/2205021.lua・2205022.lua・2053570.lua・2053580.lua の update の setPosition / checkUnitPosition。
--   2. 足場（scaffold_down / scaffold_up / scaffold_up_b）を状態異常の色から外す（UntintedSlots）。
--      足場は味方が立つ岩場で、Spine の一部なので、気絶などで本体と一緒に色が変わる。色が付く間だけ足場をコピーで描く。
--      HIDE は 501601013.json の初期で絵のあるスロット 85 個から足場の 3 個を除いた 82 個（Spine を差し替えたら作り直す）。
--
-- 設定:
--   lockPosition  bool  false で立ち位置の固定をしない（既定 true）
--   scaffold      bool  false で足場をコピーにしない（既定 true）
--   file          string 足場のコピーに使う Spine（既定 '501601013'）
--
-- @example
--     boss:add(KindWhiteGiant{})
------
local _NAME = 'summoner.Choreo.Components.KindWhiteGiant'
local _G = _G

local LockPosition = require('summoner.Choreo.Components.LockPosition')
local UntintedSlots = require('summoner.Choreo.Components.UntintedSlots')

local SCAFFOLD = { 'scaffold_down', 'scaffold_up', 'scaffold_up_b' }

-- 501601013.json で初期に絵のあるスロットのうち、足場以外（コピーで消す）
local HIDE = {
    'tail', 'L_littlefinger_3', 'L_littlefinger_2', 'L_littlefinger_1', 'L_ringfinger_3', 'L_ringfinger_2',
    'L_ringfinger_1', 'L_middlefinger_3', 'L_middlefinger_2', 'L_middlefinger_1', 'L_hand', 'L_indexfinger_3',
    'L_indexfinger_2', 'L_indexfinger_1', 'L_thumb_1', 'L_thumb_2', 'L_arm_1', 'L_elbow', 'L_arm_2',
    'L_leg_thigh_in', 'L_leg_thigh', 'L_leg_shin', 'L_leg_toes', 'L_leg_knee', 't/L_wing_00', 't/L_wing_01',
    't/L_wing_02', 't/L_wing_03', 't/L_wing_04', 't/R_wing_00', 't/R_wing_01', 't/R_wing_02', 't/R_wing_03',
    't/R_wing_04', 'L_backhead_wing', 'L_backhead_chin', 'L_backhead_cheek', 'L_head_2', 'L_head_4', 'L_head_3',
    'L_head_1', 'body_L_breast', 'body_core', 'body_3_in', 'body_2_in', 'body_1_in', 'body_Belly_D', 'body_Belly_U',
    'body_crotch', 'R_leg_in_sin', 'R_leg_thigh_sin', 'R_leg_shin', 'R_leg_knee', 'R_leg_toes', 'neck_main',
    'R_neck_connection', 'R_backhead_cheek', 'R_backhead_chin', 'R_backhead_wing', 'R_head_1', 'R_head_2',
    'R_head_3', 'body_R_breast', 'R_arm_1', 'R_shoulder', 'R_arm_2', 'R_thumb_2', 'R_thumb_3', 'R_thumb_1',
    'R_littlefinger_3', 'R_littlefinger_2', 'R_littlefinger_1', 'R_ringfinger_3', 'R_ringfinger_2', 'R_ringfinger_1',
    'R_fmiddlefinger_3', 'R_middlefinger_2', 'R_middlefinger_1', 'R_indexfinger_3', 'R_indexfinger_2',
    'R_indexfinger_1', 'R_hand'
}

local function KindWhiteGiant(config)
    config = config or {}
    local component = { name = 'KindWhiteGiant' }

    function component.initialize(dispatcher)
        if config.lockPosition ~= false then
            dispatcher:add(LockPosition{ x = -20, y = -30, zOrder = 1, resetSkeleton = true, pushPlayers = 35 })
        end
        if config.scaffold ~= false then
            dispatcher:add(UntintedSlots{ file = config.file or '501601013', anim = 'idle', slots = SCAFFOLD, hide = HIDE })
        end
    end

    return component
end

_G.package.loaded[_NAME] = KindWhiteGiant
return KindWhiteGiant
