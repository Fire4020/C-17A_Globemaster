-- MFD NAVIGATION DISPLAY, COMPASS format (ND page 1, TO 1C-17A-1 Fig 1-196): a full rotating
dofile(LockOn_Options.common_script_path .. "elements_defs.lua")
MFD_PREFIX  = "mfd_nd"
MFD_PAGE_ID = 5
dofile(LockOn_Options.script_path .. "MFD/indicator/mfd_common.lua")
local A, SC = MFD_A, MFD_SC

local CX, CY = 0, -0.05 * A
local R   = 0.58
local LW  = 0.008
local ROSE_SIGN = 1
local SM  = mfd_textdef(0.040)
local G, GR, CY_F = MFD_FONT.white, MFD_FONT.green, MFD_FONT.cyan
local W, HW, MG = MFD_MAT.white, "mfd_line_halfwhite", "mfd_line_magenta"
local function when(param, lo, hi)
	return mfd_group(0, 0, {element_params = {param}, controllers = {{"parameter_in_range", 0, lo, hi}}})
end

local rose = mfd_group(CX, CY, {element_params = {"HUD_HDG", "HUD_HDG_OK"},
                               controllers = {{"rotate_using_parameter", 0, ROSE_SIGN * math.rad(1)},
                                              {"parameter_in_range", 1, 0.5, 1.5}}})
local P = {parent_element = rose.name}
do  -- all 72 ticks: one element
	local s = {}
	for h = 0, 355, 5 do
		local a = math.rad(90 - h)
		local r0 = R - ((h % 10 == 0) and 0.05 or 0.028)
		s[#s + 1] = {r0 * math.cos(a), r0 * math.sin(a), R * math.cos(a), R * math.sin(a)}
	end
	mfd_lines(s, LW, HW, P)
end
local LABELS = {[0] = "N", [90] = "E", [180] = "S", [270] = "W"}
for h = 0, 330, 30 do
	local a = math.rad(90 - h)
	local s = LABELS[h] or string.format("%02d", math.floor(h / 10))     -- two digits (TO Fig 1-185: 03 06)
	mfd_text(s, (R - 0.10) * math.cos(a), (R - 0.10) * math.sin(a), SM, G, "CenterCenter",
	         {parent_element = rose.name, init_rot = {-h, 0, 0}})
end
-- selected heading marker: rides on the rose, turned by -HDG_SEL
local bug = mfd_group(0, 0, {parent_element = rose.name, element_params = {"HDG_SEL"},
                             controllers = {{"rotate_using_parameter", 0, -ROSE_SIGN * math.rad(1)}}})
mfd_mesh({{-0.03, R + 0.005}, {-0.03, R + 0.035}, {-0.012, R + 0.035}, {0, R + 0.015}, {0.012, R + 0.035}, {0.03, R + 0.035}, {0.03, R + 0.005}},
         {0, 1, 3, 1, 2, 3, 0, 3, 6, 3, 4, 5, 3, 5, 6}, MFD_MAT.cyan, 0, 0, {parent_element = bug.name})

local function off_hdg(param, gate)
	return mfd_group(CX, CY, {element_params = {param, gate, "HUD_HDG_OK"},
		controllers = {{"rotate_using_parameter", 0, -math.rad(1)}, {"parameter_in_range", 1, 0.5, 1.5},
		               {"parameter_in_range", 2, 0.5, 1.5}}}).name
end
do
	local g, d, y = off_hdg("ND_TRK_REL", "ND_TRK_OK"), 0.018, R - 0.075
	mfd_mesh({{0, y + d}, {-d, y}, {0, y - d}, {d, y}}, {0, 1, 2, 0, 2, 3}, MFD_MAT.green, 0, 0, {parent_element = g})
end
-- bearing pointer (cyan): head toward the navaid, tail behind
do
	local g = off_hdg("ND_BRGS_REL", "ND_BRGS_ON")
	local r1, r2 = R - 0.13, 0.20
	mfd_lines({{0, r2, 0, r1}, {0, r1, -0.022, r1 - 0.035}, {0, r1, 0.022, r1 - 0.035}, {0, -r1, 0, -r2}},
	          0.009, MFD_MAT.cyan, {parent_element = g})
end
do
	local g = off_hdg("ND_DTK_REL", "ND_CDI_OK")
	local D = 0.075
	mfd_lines({{0, 0.16, 0, R - 0.14}, {0, R - 0.14, -0.025, R - 0.18}, {0, R - 0.14, 0.025, R - 0.18},
	           {0, -(R - 0.14), 0, -0.16}}, 0.010, MG, {parent_element = g})
	local v, idx = {}, {}
	for _i, k in ipairs({-2, -1, 1, 2}) do                  -- the 4 dots, small squares, one element
		local x, r = k * D, 0.009
		local b = #v
		v[b + 1] = {x - r, -r}; v[b + 2] = {x - r, r}; v[b + 3] = {x + r, r}; v[b + 4] = {x + r, -r}
		for _j, n in ipairs({0, 1, 2, 0, 2, 3}) do idx[#idx + 1] = b + n end
	end
	mfd_mesh(v, idx, W, 0, 0, {parent_element = g})
	local d = mfd_group(0, 0, {parent_element = g, element_params = {"ND_CDI_DEV"},
		controllers = {{"move_left_right_using_parameter", 0, D * SC}}}).name
	mfd_line(0, -0.14, 0, 0.14, 0.010, MG, {parent_element = d})
	mfd_lines({{-0.03, -0.03, 0.03, -0.03}, {0.03, -0.03, 0.03, 0.03}, {0.03, 0.03, -0.03, 0.03}, {-0.03, 0.03, -0.03, -0.03},
	           {-0.03, -0.03, 0, 0.03}, {0, -0.03, 0.03, 0.03}}, 0.007, MFD_MAT.amber,
	          {parent_element = g, element_params = {"ND_CDI_FLAG"}, controllers = {{"parameter_in_range", 0, 0.5, 1.5}}})
	mfd_lines({{0, R - 0.06, 0, R + 0.02}, {-0.025, R - 0.02, 0.025, R - 0.02}}, 0.009, MFD_MAT.cyan, {parent_element = g})
end

-- fixed: lubber line, heading box, aircraft
mfd_mesh({{0, CY + R + 0.005}, {-0.018, CY + R + 0.04}, {0.018, CY + R + 0.04}}, {0, 1, 2}, MFD_MAT.green)
local HB = CY + R + 0.10
mfd_frame(-0.09, HB - 0.045, 0.09, HB + 0.045, LW, HW)
mfd_ptext("HUD_HDG", "%03.0f", 0, HB, mfd_textdef(0.055), GR, "CenterCenter", {"HUD_HDG_OK", 0.5, 1.5})
mfd_text("HDG", 0, HB, mfd_textdef(0.055), MFD_FONT.amber, "CenterCenter",
         {element_params = {"HUD_HDG_OK"}, controllers = {{"parameter_in_range", 0, -0.5, 0.5}}})
mfd_text("NO TAXI", CX, CY - 0.18, mfd_textdef(0.055), MFD_FONT.amber, "CenterCenter",
         {element_params = {"HUD_NO_TAXI"}, controllers = {{"parameter_in_range", 0, 0.5, 1.5}}})
mfd_aircraft(CX, CY, 1.0, MFD_MAT.white)
do
	local g = when("ND_CRSBOX_ON", 0.5, 1.5).name
	mfd_frame(-0.47, HB - 0.04, -0.31, HB + 0.04, LW, HW, {parent_element = g})
	mfd_ptext("ND_DTK", "%03.0f", -0.39, HB, mfd_textdef(0.050), GR, "CenterCenter", nil, {parent_element = g})
end
for i, t in ipairs({"M", "T", "G"}) do
	mfd_text(t, 0.11, HB, SM, G, "LeftCenter", {element_params = {"HUD_HDG_OK", "PFD_HDG_REF"},
	         controllers = {{"parameter_in_range", 0, 0.5, 1.5}, {"parameter_in_range", 1, i - 1.5, i - 0.5}}})
end

-- zone 5: vertical deviation
do
	local X, Y, D = 0.88, CY, 0.10
	local g = when("PFD_VNAV_DEV_ON", 0.5, 1.5).name
	local s = {{X - 0.025, Y, X + 0.025, Y}}
	for _i, k in ipairs({-2, -1, 1, 2}) do s[#s + 1] = {X - 0.012, Y + k * D, X + 0.012, Y + k * D} end
	mfd_lines(s, LW, W, {parent_element = g})
	local d = mfd_group(X, Y, {parent_element = g, element_params = {"PFD_VNAV_DEV"},
		controllers = {{"move_up_down_using_parameter", 0, D * SC}}}).name
	local q = 0.022
	mfd_mesh({{0, q}, {-q, 0}, {0, -q}, {q, 0}}, {0, 1, 2, 0, 2, 3}, MG, 0, 0, {parent_element = d})
end

-- zone 8 (bottom left):
local ZX, ZY = -0.93, -0.62
local GD = mfd_textdef(0.038)
local function arrow(x, y, dx, dy, parent)
	local L, H = 0.026, 0.012
	local x1, y1, x2, y2 = x - dx * L, y - dy * L, x + dx * L, y + dy * L
	local px, py = -dy, dx
	mfd_lines({{x1, y1, x2, y2}, {x2, y2, x2 - dx * H + px * H, y2 - dy * H + py * H},
	           {x2, y2, x2 - dx * H - px * H, y2 - dy * H - py * H}}, 0.007, MFD_MAT.green, {parent_element = parent})
end
do
	local tfg = mfd_group(0, 0, {element_params = {"ND_TOFROM"}, controllers = {{"parameter_in_range", 0, 0.5, 2.5}}}).name
	mfd_frame(ZX - 0.02, ZY + 0.035, ZX + 0.16, ZY + 0.095, 0.006, "mfd_line_halfwhite", {parent_element = tfg})
	for i, t in ipairs({"TO", "FROM"}) do
		mfd_text(t, ZX + 0.07, ZY + 0.065, GD, MFD_FONT.cyan, "CenterCenter",
		         {element_params = {"ND_TOFROM"}, controllers = {{"parameter_in_range", 0, i - 0.5, i + 0.5}}})
	end
	local ht = when("ND_HT_ON", 0.5, 1.5).name
	arrow(ZX + 0.02, ZY, 0, 1, mfd_group(0, 0, {parent_element = ht, element_params = {"ND_HT_TAIL"},
	      controllers = {{"parameter_in_range", 0, 0.5, 1.5}}}).name)          -- tailwind: up
	arrow(ZX + 0.02, ZY, 0, -1, mfd_group(0, 0, {parent_element = ht, element_params = {"ND_HT_TAIL"},
	      controllers = {{"parameter_in_range", 0, -0.5, 0.5}}}).name)         -- headwind: down
	mfd_ptext("ND_HT", "%.0f", ZX + 0.07, ZY, GD, GR, "LeftCenter", nil, {parent_element = ht})
	local xw = when("ND_XW_ON", 0.5, 1.5).name
	arrow(ZX + 0.02, ZY - 0.06, 1, 0, mfd_group(0, 0, {parent_element = xw, element_params = {"ND_XW_R"},
	      controllers = {{"parameter_in_range", 0, 0.5, 1.5}}}).name)
	arrow(ZX + 0.02, ZY - 0.06, -1, 0, mfd_group(0, 0, {parent_element = xw, element_params = {"ND_XW_R"},
	      controllers = {{"parameter_in_range", 0, -0.5, 0.5}}}).name)
	mfd_ptext("ND_XW", "%.0f", ZX + 0.07, ZY - 0.06, GD, GR, "LeftCenter", nil, {parent_element = xw})
	local da = when("ND_TRK_OK", 0.5, 1.5).name
	mfd_text("DA", ZX, ZY - 0.12, GD, GR, "LeftCenter", {parent_element = da})
	mfd_ptext("ND_DA", "%.0f", ZX + 0.17, ZY - 0.12, GD, GR, "RightCenter", nil, {parent_element = da})
	da = mfd_group(0, 0, {parent_element = da, element_params = {"ND_DA"}, controllers = {{"parameter_in_range", 0, 0.5, 91}}}).name
	mfd_text("R", ZX + 0.18, ZY - 0.12, GD, GR, "LeftCenter", {parent_element = da,
	         element_params = {"ND_DA_R"}, controllers = {{"parameter_in_range", 0, 0.5, 1.5}}})
	mfd_text("L", ZX + 0.18, ZY - 0.12, GD, GR, "LeftCenter", {parent_element = da,
	         element_params = {"ND_DA_R"}, controllers = {{"parameter_in_range", 0, -0.5, 0.5}}})
	mfd_text("GS", ZX, ZY - 0.18, GD, GR, "LeftCenter")
	mfd_ptext("ND_GS", "%.0f", ZX + 0.09, ZY - 0.18, GD, GR, "LeftCenter")
end

-- zone 6 (bottom right):
do
	local WD, X = mfd_textdef(0.038), 0.93
	local WF = MFD_FONT.white
	-- nav source: the AFCSCP NAV SELECT (Systems/hud.lua ND_SRC)
	for i, t in ipairs({"MSN", "VOR 1", "VOR 2", "TAC", "ILS 1", "SKE"}) do
		for eng, font in pairs({[0] = WF, [1] = MFD_FONT.green}) do
			mfd_text(t, X, ZY, WD, font, "RightCenter",
			         {element_params = {"ND_SRC", "ND_SRC_ENG"}, controllers = {{"parameter_in_range", 0, i - 1.5, i - 0.5},
			                                                                    {"parameter_in_range", 1, eng - 0.5, eng + 0.5}}})
		end
	end
	local act = when("ND_CRS_ON", 0.5, 1.5).name
	local dst = when("ND_DIST_ON", 0.5, 1.5).name
	for i, t in ipairs({"C", "H", "T"}) do
		mfd_text(t, X - 0.24, ZY - 0.06, WD, WF, "LeftCenter", {parent_element = act, element_params = {"ND_CRS_TYPE"},
		         controllers = {{"parameter_in_range", 0, i - 1.5, i - 0.5}}})
	end
	mfd_ptext("ND_DTK", "%03.0f", X, ZY - 0.06, WD, WF, "RightCenter", nil, {parent_element = act})
	mfd_text("D", X - 0.24, ZY - 0.12, WD, WF, "LeftCenter", {parent_element = dst})
	mfd_ptext("ND_SRC_DIST", "%.1f", X, ZY - 0.12, WD, WF, "RightCenter", nil, {parent_element = dst})
	local ete = when("ND_ETE_ON", 0.5, 1.5).name
	mfd_text("T", X - 0.24, ZY - 0.18, WD, WF, "LeftCenter", {parent_element = ete})
	local sec = when("ND_ETE_LT1", 0.5, 1.5).name           -- under a minute: 0M<seconds> in a box
	mfd_ptext("ND_ETE_S", "0M%02.0f", X, ZY - 0.18, WD, MFD_FONT.amber, "RightCenter", nil, {parent_element = sec})
	mfd_frame(X - 0.135, ZY - 0.18 - 0.03, X + 0.012, ZY - 0.18 + 0.03, 0.006, W, {parent_element = sec})
	ete = mfd_group(0, 0, {parent_element = ete, element_params = {"ND_ETE_LT1"}, controllers = {{"parameter_in_range", 0, -0.5, 0.5}}}).name
	mfd_ptext("ND_ETE_M", "%02.0f", X, ZY - 0.18, WD, WF, "RightCenter", {"ND_ETE_YEL", -0.5, 0.5}, {parent_element = ete})
	mfd_ptext("ND_ETE_M", "%02.0f", X, ZY - 0.18, WD, MFD_FONT.amber, "RightCenter", {"ND_ETE_YEL", 0.5, 1.5}, {parent_element = ete})
	mfd_rect(X - 0.086, ZY - 0.18 + 0.007, X - 0.075, ZY - 0.18 + 0.018, W, {parent_element = ete})
	mfd_rect(X - 0.086, ZY - 0.18 - 0.018, X - 0.075, ZY - 0.18 - 0.007, W, {parent_element = ete})
	mfd_ptext("ND_ETE_H", "%.0f", X - 0.095, ZY - 0.18, WD, WF, "RightCenter", {"ND_ETE_YEL", -0.5, 0.5}, {parent_element = ete})
	mfd_ptext("ND_ETE_H", "%.0f", X - 0.095, ZY - 0.18, WD, MFD_FONT.amber, "RightCenter", {"ND_ETE_YEL", 0.5, 1.5}, {parent_element = ete})
end

-- TO Fig 1-196: the rest
do
	local function show(p, lo, hi, more)
		local x = {element_params = {p}, controllers = {{"parameter_in_range", 0, lo, hi}}}
		if more then for k, v in pairs(more) do x[k] = v end end
		return x
	end
	-- a slashed box (fault flag): one element
	local function flag_box(x1, y1, x2, y2, mat, extra)
		local s = {{x1, y1, x2, y1}, {x2, y1, x2, y2}, {x2, y2, x1, y2}, {x1, y2, x1, y1}}
		local n = math.max(2, math.floor((x2 - x1) / (y2 - y1) + 0.5) + 1)
		for i = 0, n - 1 do s[#s + 1] = {x1 + (x2 - x1) * i / n, y1, x1 + (x2 - x1) * (i + 1) / n, y2} end
		mfd_lines(s, 0.007, mat, extra)
	end
	do
		local g = when("ND_CRSBOX_ON", 0.5, 1.5).name
		mfd_frame(-0.93, HB - 0.04, -0.67, HB + 0.04, LW, HW, {parent_element = g})
		mfd_ptext("ND_SRC_DIST", "%.1f", -0.69, HB, mfd_textdef(0.050), GR, "RightCenter", {"ND_DIST_ON", 0.5, 1.5}, {parent_element = g})
		mfd_text("---", -0.69, HB, mfd_textdef(0.050), GR, "RightCenter", show("ND_DIST_ON", -0.5, 0.5, {parent_element = g}))
		flag_box(-0.93, HB - 0.04, -0.67, HB + 0.04, MFD_MAT.amber, show("ND_DIST_FLAG", 0.5, 1.5, {parent_element = g}))
	end
	do
		local WD, X, y = mfd_textdef(0.038), 0.93, ZY + 0.06
		mfd_ptext("ND_DELTA_MIN", "%+03.0fM", X - 0.066, y, WD, MFD_FONT.white, "RightCenter", {"ND_DELTA_ON", 0.5, 1.5})
		mfd_ptext("ND_DELTA_SEC", "%02.0f", X - 0.066, y, WD, MFD_FONT.white, "LeftCenter", {"ND_DELTA_ON", 0.5, 1.5})
		mfd_text("--M--", X, y, WD, MFD_FONT.white, "RightCenter", show("ND_DELTA_ON", 1.5, 2.5))
	end
	flag_box(0.93 - 0.20, ZY - 0.12 - 0.026, 0.93, ZY - 0.12 + 0.026, MFD_MAT.amber, show("ND_DIST_FLAG", 0.5, 1.5))
	flag_box(0.88 - 0.022, CY - 0.022, 0.88 + 0.022, CY + 0.022, MFD_MAT.amber, show("PFD_VDI_FLAG", 0.5, 1.5))
	mfd_text("ATC MSG", 0.93, ZY + 0.13, SM, MFD_FONT.amber, "RightCenter", show("ATC_MSG", 0.5, 1.5))
end
