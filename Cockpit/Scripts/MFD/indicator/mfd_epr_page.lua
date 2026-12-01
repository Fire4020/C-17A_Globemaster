-- MFD ENGINE (EPR) page, ENG page 1 (MSFS C-17 manual 4.4)
dofile(LockOn_Options.common_script_path .. "elements_defs.lua")
MFD_PREFIX  = "mfd_epr"
MFD_PAGE_ID = 1
dofile(LockOn_Options.script_path .. "MFD/indicator/mfd_common.lua")
local A = MFD_A

local SIZE  = 1.0
local TAPE_X = {-0.62, -0.30, 0.30, 0.62}
local TAPE_W = 0.07 * SIZE
local Y_BOT, Y_TOP = -0.50, 0.56                  -- EPR 0.9 at the bottom, 1.8 at the top
local E_MIN, E_MAX = 0.9, 1.8
local STEP = 0.02                                 -- tape fill resolution (EPR)
local function y_of(epr) return Y_BOT + (epr - E_MIN) / (E_MAX - E_MIN) * (Y_TOP - Y_BOT) end

local LBL = mfd_textdef(0.045 * SIZE)
local VAL = mfd_textdef(0.052 * SIZE)
local LW  = 0.008 * SIZE

-- header
local HDR_Y = 0.80
mfd_text("LIMIT",  -0.80, HDR_Y - 0.06, mfd_textdef(0.046), MFD_FONT.white, "LeftCenter")
mfd_ptext("EPR_LIMIT", "%.2f", -0.52, HDR_Y - 0.06, mfd_textdef(0.046), MFD_FONT.white, "LeftCenter")
mfd_text("RATING", -0.80, HDR_Y - 0.13, mfd_textdef(0.046), MFD_FONT.cyan, "LeftCenter")
mfd_ptext("EPR_RATING", "%.2f", -0.47, HDR_Y - 0.13, mfd_textdef(0.046), MFD_FONT.cyan, "LeftCenter")
for i, m in ipairs({"MAX", "INT", "MCT", "DRT", "MAN"}) do      -- thrust rating mode (ESD)
	mfd_text(m, -0.25, HDR_Y - 0.13, mfd_textdef(0.046), MFD_FONT.cyan, "LeftCenter", {element_params = {"ESD_MODE"},
	         controllers = {{"parameter_in_range", 0, i - 0.5, i + 0.5}}})
end

mfd_text("***", -0.25, HDR_Y - 0.13, mfd_textdef(0.046), MFD_FONT.cyan, "LeftCenter", {element_params = {"ESD_MODE"},
         controllers = {{"parameter_in_range", 0, -0.5, 0.5}}})
do
	local d, x = mfd_textdef(0.036), 0.73
	for st, col in ipairs({"amber", "red"}) do
		local c = {element_params = {"EGT_MAX_ST"}, controllers = {{"parameter_in_range", 0, st - 0.5, st + 0.5}}}
		mfd_text("MAX EGT", x, 0.40, d, MFD_FONT[col], "LeftCenter", c)
		mfd_ptext("EGT_MAX", "%.0f", x, 0.33, d, MFD_FONT[col], "LeftCenter", {"EGT_MAX_ST", st - 0.5, st + 0.5})
	end
	for st, t in ipairs({{"green", "TIME REM"}, {"amber", "TIME OVER"}, {"red", "TIME OVER"}}) do
		local c = {"EGT_TIME_ST", st - 0.5, st + 0.5}
		mfd_text(t[2], x, 0.23, d, MFD_FONT[t[1]], "LeftCenter", {element_params = {c[1]}, controllers = {{"parameter_in_range", 0, c[2], c[3]}}})
		mfd_ptext("EGT_TIME_MIN", "%02.0f:", x + 0.10, 0.16, d, MFD_FONT[t[1]], "RightCenter", c)
		mfd_ptext("EGT_TIME_SEC", "%02.0f", x + 0.10, 0.16, d, MFD_FONT[t[1]], "LeftCenter", c)
	end
end

local function max_time(x, y, d)
	local cy, y2 = MFD_FONT.cyan, y - 0.07
	local function when(p) return {element_params = {p}, controllers = {{"parameter_in_range", 0, 0.5, 1.5}}} end
	mfd_text("MAX THR TIME", x, y, d, cy, "LeftCenter", when("MAX_TIME_SHOW"))
	mfd_text("REM",  x, y2, d, cy, "LeftCenter", when("MAX_TIME_ACT"))
	mfd_text("OVER", x, y2, d, cy, "LeftCenter", when("MAX_TIME_OUT"))
	mfd_ptext("MAX_TIME_MIN", "%.0f:", x + 0.20, y2, d, cy, "LeftCenter", {"MAX_TIME_SHOW", 0.5, 1.5})
	mfd_ptext("MAX_TIME_SEC", "%02.0f", x + 0.275, y2, d, cy, "LeftCenter", {"MAX_TIME_SHOW", 0.5, 1.5})
end
max_time(0.38, HDR_Y - 0.06, mfd_textdef(0.046))
local function brake_max(x, y, d)
	for _i, c in ipairs({{199.5, 650.5, MFD_FONT.green}, {650.5, 750.5, MFD_FONT.amber}, {750.5, 9999, MFD_FONT.red}}) do
		mfd_ptext("BRAKE_TEMP_MAX", "BRAKE %.0f C", x, y, d, c[3], "LeftCenter", {"BRAKE_TEMP_MAX", c[1], c[2]})
	end
end
brake_max(0.38, HDR_Y - 0.22, mfd_textdef(0.046))

mfd_text("FF PPH", 0.04, HDR_Y + 0.02, LBL, MFD_FONT.white)
mfd_frame(-0.06, HDR_Y - 0.12, 0.17, HDR_Y - 0.03, LW, MFD_MAT.green)
mfd_ptext("FF_TOT_K", "%02.0f", 0.04, HDR_Y - 0.075, mfd_textdef(0.055), MFD_FONT.green, "RightCenter")
mfd_ptext("FF_TOT_R", "%03.0f", 0.045, HDR_Y - 0.065, mfd_textdef(0.032), MFD_FONT.green, "LeftCenter")

local REV_Y, REV_R = 0.855, 0.065
local REV_RNG = {[1] = {0.001, 0.999}, [2] = {0.999, 1.5}}
for e = 1, 4 do
	for st, sym in pairs({[1] = {txt = "UNLK", font = MFD_FONT.amber, mat = MFD_MAT.amber},
	                      [2] = {txt = "REV",  font = MFD_FONT.cyan,  mat = MFD_MAT.cyan}}) do
		local g = mfd_group(TAPE_X[e], REV_Y, {element_params = {"REV_POS_" .. e},
		                                       controllers = {{"parameter_in_range", 0, REV_RNG[st][1], REV_RNG[st][2]}}})
		local ex = {parent_element = g.name}
		mfd_arc(0, 0, REV_R, LW * 1.4, 235, 110, sym.mat, ex)     -- left arc  (235 -> 125 deg)
		mfd_arc(0, 0, REV_R, LW * 1.4, 55, 110, sym.mat, ex)      -- right arc (55 -> -55 deg)
		mfd_text(sym.txt, 0, 0, mfd_textdef(0.034), sym.font, "CenterCenter", ex)
	end
end

-- centre scale (ticks and line: one element)
do
	local segs = {{0.09, Y_BOT, 0.09, Y_TOP}}
	for i = 0, 9 do
		local e = E_MIN + 0.1 * i
		local s = (i == 0) and ".9" or string.format("%.1f", e)
		mfd_text(s, 0.02, y_of(e), mfd_textdef(0.036), MFD_FONT.white, "RightCenter")
		segs[#segs + 1] = {0.05, y_of(e), 0.09, y_of(e)}
	end
	mfd_lines(segs, LW, MFD_MAT.white)
end
local L_TAPE = 7
local function mask_rects(list, level)
	local v, idx = {}, {}
	for _i, r in ipairs(list) do
		local b = #v
		v[b + 1] = {r[1], r[2]}; v[b + 2] = {r[1], r[4]}; v[b + 3] = {r[3], r[4]}; v[b + 4] = {r[3], r[2]}
		for _j, k in ipairs({0, 1, 2, 0, 2, 3}) do idx[#idx + 1] = b + k end
	end
	mfd_mesh(v, idx, MFD_MAT.white, 0, 0, {isvisible = false, isdraw = true,
		h_clip_relation = h_clip_relations.REWRITE_LEVEL, level = level})
end
mask_rects({{-1, -0.95, 1, 0.95}}, 9)
do
	local list = {}
	for e = 1, 4 do list[e] = {TAPE_X[e] - TAPE_W / 2 + LW, Y_BOT, TAPE_X[e] + TAPE_W / 2 - LW, Y_TOP} end
	mask_rects(list, L_TAPE)
end

local SC = MFD_SC
local K = (Y_TOP - Y_BOT) / (E_MAX - E_MIN)      -- units per EPR
local Y_ZERO = Y_BOT - E_MIN * K
local function at_param(param, lo, hi, parent)
	local x = {element_params = {param}, controllers = {{"move_up_down_using_parameter", 0, K * SC}}}
	if lo then
		x.element_params[2] = param
		x.controllers[2] = {"parameter_in_range", 1, lo, hi}
	end
	x.parent_element = parent
	return mfd_group(0, Y_ZERO, x).name
end
for e = 1, 4 do
	local x = TAPE_X[e]
	local live = mfd_group(0, 0, {element_params = {"ENG_RPM_" .. e},
	                              controllers = {{"parameter_in_range", 0, 0.5, 1.5}}})
	local x1, x2 = x - TAPE_W / 2, x + TAPE_W / 2
	local tx = (e <= 2) and x2 or x1
	local td = (e <= 2) and 0.03 or -0.03
	local segs = {{x1, Y_BOT, x2, Y_BOT}, {x2, Y_BOT, x2, Y_TOP}, {x2, Y_TOP, x1, Y_TOP}, {x1, Y_TOP, x1, Y_BOT}}
	for i = 0, 9 do segs[#segs + 1] = {tx, y_of(E_MIN + 0.1 * i), tx + td, y_of(E_MIN + 0.1 * i)} end
	mfd_lines(segs, LW, MFD_MAT.white)
	local bar = at_param("EPR_" .. e, nil, nil, live.name)
	for st, col in pairs({[0] = "green", [1] = "amber"}) do
		mfd_rect(x1 + LW, -(Y_TOP - Y_BOT) - 0.05, x2 - LW, 0, MFD_MAT[col], {
			parent_element = bar, additive_alpha = false,
			h_clip_relation = h_clip_relations.COMPARE, level = L_TAPE,
			element_params = {"EPR_ST_" .. e}, controllers = {{"parameter_in_range", 0, st - 0.5, st + 0.5}}})
	end
	local cx = (e <= 2) and (x1 - 0.015) or (x2 + 0.015)
	local d  = (e <= 2) and -0.03 or 0.03
	local chev = at_param("EPR_CMD_" .. e, E_MIN, E_MAX)
	mfd_line(cx, 0, cx + d, 0.025, LW * 1.4, MFD_MAT.cyan, {parent_element = chev})
	mfd_line(cx, 0, cx + d, -0.025, LW * 1.4, MFD_MAT.cyan, {parent_element = chev})
	for st, col in pairs({[0] = "green", [1] = "amber"}) do
		mfd_ptext("EPR_" .. e, "%.2f", x, Y_BOT - 0.10, VAL, MFD_FONT[col], "CenterCenter", nil,
		          {element_params = {"EPR_" .. e, "EPR_ST_" .. e, "EEC_MODE_" .. e},
		           controllers = {{"text_using_parameter", 0, 0}, {"parameter_in_range", 1, st - 0.5, st + 0.5},
		                          {"parameter_in_range", 2, -0.5, 0.5}}})
	end
	for m, t in ipairs({"N1 MODE", "N2 MODE"}) do
		mfd_text(t, x, Y_BOT - 0.10, LBL, MFD_FONT.cyan, "CenterCenter",
		         {element_params = {"EEC_MODE_" .. e}, controllers = {{"parameter_in_range", 0, m - 0.5, m + 0.5}}})
	end
	for st, col in pairs({[0] = "green", [1] = "amber", [2] = "red"}) do
		mfd_ptext("ENG_N1_" .. e, "%.1f", x, Y_BOT - 0.22, VAL, MFD_FONT[col], "CenterCenter", nil,
		          {parent_element = live.name, element_params = {"ENG_N1_" .. e, "ENG_N1_ST_" .. e, "ENG_N1_SHOW"},
		           controllers = {{"text_using_parameter", 0, 0}, {"parameter_in_range", 1, st - 0.5, st + 0.5},
		                          {"parameter_in_range", 2, 0.5, 1.5}}})
	end
end

local lim = at_param("EPR_LIMIT", 0.995, 1.805)
mfd_line(TAPE_X[1] - 0.12, 0, TAPE_X[4] + 0.06, 0, LW, MFD_MAT.amber, {parent_element = lim})
mfd_text("L", TAPE_X[1] - 0.15, 0, LBL, MFD_FONT.amber, "RightCenter", {parent_element = lim})

local rtg = mfd_group(0, 0, {element_params = {"EPR_RTG_LINE_SHOW"}, controllers = {{"parameter_in_range", 0, 0.5, 1.5}}})
local rl = at_param("EPR_RATING", 0.895, 1.805, rtg.name)
mfd_line(TAPE_X[1] - 0.12, 0, TAPE_X[4] + 0.06, 0, LW, MFD_MAT.cyan, {parent_element = rl})
mfd_text("R", TAPE_X[1] - 0.15, 0, LBL, MFD_FONT.cyan, "RightCenter", {parent_element = rl})

mfd_text("EPR", 0, Y_BOT - 0.10, LBL, MFD_FONT.white)
local any = mfd_group(0, 0, {element_params = {"ENG_ANY_RPM", "ENG_N1_SHOW"},
                             controllers = {{"parameter_in_range", 0, 0.5, 1.5}, {"parameter_in_range", 1, 0.5, 1.5}}})
mfd_text("N1",   0, Y_BOT - 0.19, LBL, MFD_FONT.white, "CenterCenter", {parent_element = any.name})
mfd_text("%RPM", 0, Y_BOT - 0.27, LBL, MFD_FONT.white, "CenterCenter", {parent_element = any.name})
