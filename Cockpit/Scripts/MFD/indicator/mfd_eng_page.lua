-- MFD ENGINE page (extended, ENG page 2): thrust LIMIT / RATING, then N1 % RPM, N2 % RPM and
dofile(LockOn_Options.common_script_path .. "elements_defs.lua")
MFD_PREFIX = "mfd_eng"
MFD_PAGE_ID = 2
dofile(LockOn_Options.script_path .. "MFD/indicator/mfd_common.lua")
local A = MFD_A

local SIZE  = 1.0
local R     = 0.185 * SIZE
local O = {r = R, w = 0.011 * SIZE, a0 = 205, sweep = 170, rot_sign = -1,
           val_def = mfd_textdef(0.052 * SIZE)}
local COL_X = {-0.76, -0.31, 0.31, 0.76}
local LBL   = mfd_textdef(0.045 * SIZE)
local LINE  = 0.075 * SIZE          -- centre-label line spacing

local ROWS = {
	{y =  0.27, g = {param = "ENG_N1",  max = 110, fmt = "%.1f", marks = {{100.5, "red"}}},  l = {"N1", "%", "RPM"}},
	{y = -0.11, g = {param = "ENG_N2",  max = 110, fmt = "%.1f", marks = {{100, "red"}, {54, "amber", {"ENG_START", 0.5, 1.5}}}}, l = {"N2", "%", "RPM"}},
	{y = -0.48, g = {param = "ENG_EGT", max = 720, fmt = "%.0f", marks = {{625, "amber"}, {655, "red", {"ENG_START", -0.5, 0.5}}, {495, "red", {"ENG_START", 0.5, 1.5}}}}, l = {"EGT", "C"}, deg = true},
}
local FF_Y = -0.715

local HDR_Y = 0.73
local HDR = mfd_textdef(0.046 * SIZE)
mfd_text("LIMIT",  -0.80, HDR_Y * A, HDR, MFD_FONT.white, "LeftCenter")
mfd_ptext("EPR_LIMIT", "%.2f", -0.52, HDR_Y * A, HDR, MFD_FONT.white, "LeftCenter")
mfd_text("RATING", -0.80, HDR_Y * A - 0.07, HDR, MFD_FONT.cyan, "LeftCenter")
mfd_ptext("EPR_RATING", "%.2f", -0.47, HDR_Y * A - 0.07, HDR, MFD_FONT.cyan, "LeftCenter")
for i, m in ipairs({"MAX", "INT", "MCT", "DRT", "MAN"}) do      -- thrust rating mode (ESD)
	mfd_text(m,    -0.25, HDR_Y * A - 0.07, HDR, MFD_FONT.cyan, "LeftCenter", {element_params = {"ESD_MODE"},
	         controllers = {{"parameter_in_range", 0, i - 0.5, i + 0.5}}})
end
mfd_text("***", -0.25, HDR_Y * A - 0.07, HDR, MFD_FONT.cyan, "LeftCenter", {element_params = {"ESD_MODE"},
         controllers = {{"parameter_in_range", 0, -0.5, 0.5}}})
local function max_time(x, y, d)
	local cy, y2 = MFD_FONT.cyan, y - 0.07
	local function when(p) return {element_params = {p}, controllers = {{"parameter_in_range", 0, 0.5, 1.5}}} end
	mfd_text("MAX THR TIME", x, y, d, cy, "LeftCenter", when("MAX_TIME_SHOW"))
	mfd_text("REM",  x, y2, d, cy, "LeftCenter", when("MAX_TIME_ACT"))
	mfd_text("OVER", x, y2, d, cy, "LeftCenter", when("MAX_TIME_OUT"))
	mfd_ptext("MAX_TIME_MIN", "%.0f:", x + 0.20, y2, d, cy, "LeftCenter", {"MAX_TIME_SHOW", 0.5, 1.5})
	mfd_ptext("MAX_TIME_SEC", "%02.0f", x + 0.275, y2, d, cy, "LeftCenter", {"MAX_TIME_SHOW", 0.5, 1.5})
end
max_time(0.38, HDR_Y * A, HDR)
local function brake_max(x, y, d)
	for _i, c in ipairs({{199.5, 650.5, MFD_FONT.green}, {650.5, 750.5, MFD_FONT.amber}, {750.5, 9999, MFD_FONT.red}}) do
		mfd_ptext("BRAKE_TEMP_MAX", "BRAKE %.0f C", x, y, d, c[3], "LeftCenter", {"BRAKE_TEMP_MAX", c[1], c[2]})
	end
end
brake_max(-0.20, HDR_Y * A, HDR)

for _, row in ipairs(ROWS) do
	local cy = row.y * A
	for e = 1, 4 do mfd_gauge(row.g, e, COL_X[e], cy, O) end
	local n = #row.l
	for i, s in ipairs(row.l) do
		local y = cy + R * 0.35 + (n - 1) * LINE / 2 - (i - 1) * LINE
		mfd_text(s, (row.deg and i == n) and 0.010 or 0, y, LBL, MFD_FONT.white)
		if row.deg and i == n then mfd_text("o", -0.028, y + 0.02, mfd_textdef(0.026 * SIZE), MFD_FONT.white) end
	end
end

do
	local REV_R = 0.058
	local REV_Y = ((ROWS[1].y * A + R) + (HDR_Y * A - 0.07 - 0.023)) / 2
	local d = mfd_textdef(0.030 * SIZE)
	local LW = 0.008 * SIZE
	local REV_RNG = {[1] = {0.001, 0.999}, [2] = {0.999, 1.5}}
	for e = 1, 4 do
		for st, sym in pairs({[1] = {txt = "UNLK", font = MFD_FONT.amber, mat = MFD_MAT.amber},
		                      [2] = {txt = "REV",  font = MFD_FONT.cyan,  mat = MFD_MAT.cyan}}) do
			local g = mfd_group(COL_X[e] + 0.125, REV_Y, {element_params = {"REV_POS_" .. e},
			                                      controllers = {{"parameter_in_range", 0, REV_RNG[st][1], REV_RNG[st][2]}}})
			local ex = {parent_element = g.name}
			mfd_arc(0, 0, REV_R, LW * 1.4, 235, 110, sym.mat, ex)     -- left arc
			mfd_arc(0, 0, REV_R, LW * 1.4, 55, 110, sym.mat, ex)      -- right arc
			mfd_text(sym.txt, 0, 0, d, sym.font, "CenterCenter", ex)
		end
	end
end

do
	local y = ((ROWS[1].y * A + R) + (HDR_Y * A - 0.07 - 0.023)) / 2
	local small = mfd_textdef(0.034 * SIZE)
	mfd_text("EPR", 0, y, LBL, MFD_FONT.white)
	for e = 1, 4 do
		local x = COL_X[e] - 0.07
		for st, col in pairs({[0] = "green", [1] = "amber"}) do
			mfd_ptext("EPR_" .. e, "%.2f", x, y, HDR, MFD_FONT[col], "CenterCenter", {"EPR_ST_" .. e, st - 0.5, st + 0.5},
			          {element_params = {"EPR_" .. e, "EPR_ST_" .. e, "EEC_MODE_" .. e, "ENG_RPM_" .. e},
			           controllers = {{"text_using_parameter", 0, 0}, {"parameter_in_range", 1, st - 0.5, st + 0.5},
			                          {"parameter_in_range", 2, -0.5, 0.5}, {"parameter_in_range", 3, 0.5, 1.5}}})
		end
		for m, s in ipairs({"N1 MODE", "N2 MODE"}) do
			mfd_text(s, x, y, small, MFD_FONT.cyan, "CenterCenter", {element_params = {"EEC_MODE_" .. e},
			         controllers = {{"parameter_in_range", 0, m - 0.5, m + 0.5}}})
		end
	end
end

do
	local d = mfd_textdef(0.034 * SIZE)
	local cy = ROWS[3].y * A
	for e = 1, 4 do
		for st, col in ipairs({"green", "amber", "red"}) do
			local c = {"EGT_TIME_ST_" .. e, st - 0.5, st + 0.5}
			mfd_ptext("EGT_TIME_MIN_" .. e, "%02.0f:", COL_X[e] - R * 0.15, cy + R * 0.42, d, MFD_FONT[col], "RightCenter", c)
			mfd_ptext("EGT_TIME_SEC_" .. e, "%02.0f", COL_X[e] - R * 0.15, cy + R * 0.42, d, MFD_FONT[col], "LeftCenter", c)
		end
	end
end

local FF_BIG   = mfd_textdef(0.060 * SIZE)
local FF_SMALL = mfd_textdef(0.036 * SIZE)
mfd_text("FF",  0, FF_Y * A + LINE / 2, LBL, MFD_FONT.white)
mfd_text("PPH", 0, FF_Y * A - LINE / 2, LBL, MFD_FONT.white)
for e = 1, 4 do
	local x = COL_X[e] + 0.02
	local on = {"ENG_RPM_" .. e, 0.5, 1.5}                      -- blank with the engine stopped
	mfd_ptext("ENG_FF_K_" .. e, "%.0f", x, FF_Y * A, FF_BIG, MFD_FONT.green, "RightCenter", on)
	mfd_ptext("ENG_FF_R_" .. e, "%03.0f", x + 0.005, FF_Y * A + 0.012, FF_SMALL, MFD_FONT.green, "LeftCenter", on)
end
