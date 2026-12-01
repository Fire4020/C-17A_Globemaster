-- MFD NAVIGATION DISPLAY, map format (ND page 2)
dofile(LockOn_Options.common_script_path .. "elements_defs.lua")
MFD_PREFIX  = "mfd_ndmap"
MFD_PAGE_ID = 6
dofile(LockOn_Options.script_path .. "MFD/indicator/mfd_common.lua")
dofile(LockOn_Options.script_path .. "MFD/indicator/mfd_route.lua")
dofile(LockOn_Options.script_path .. "MFD/indicator/mfd_radar_grid.lua")
dofile(LockOn_Options.script_path .. "Systems/mcd_charset.lua")
local A, SC = MFD_A, MFD_SC
local LW, SM = 0.008, mfd_textdef(0.040)
local W = MFD_MAT.white
local LEVEL = 6

mfd_mesh({{-1.0, -0.94}, {-1.0, 0.94}, {1.0, 0.94}, {1.0, -0.94}}, {0, 1, 2, 0, 2, 3}, W, 0, 0,
         {isvisible = false, isdraw = true, h_clip_relation = h_clip_relations.REWRITE_LEVEL, level = LEVEL})
local function clip(parent, extra)
	local x = {h_clip_relation = h_clip_relations.COMPARE, level = LEVEL, parent_element = parent}
	if extra then for k, v in pairs(extra) do x[k] = v end end
	return x
end
mfd_radar_texture(clip, "mfd_wxr_radar_nd")
local function when(param, lo, hi)
	return mfd_group(0, 0, {element_params = {param}, controllers = {{"parameter_in_range", 0, lo, hi}}})
end
local function aircraft(x, y, parent)
	local e = {parent_element = parent}
	mfd_line(x, y + 0.06, x, y - 0.06, 0.012, W, e)
	mfd_line(x - 0.045, y + 0.01, x + 0.045, y + 0.01, 0.012, W, e)
	mfd_line(x - 0.02, y - 0.05, x + 0.02, y - 0.05, 0.010, W, e)
end
local REF_Y, K = 0.44, 1.16
for _i, pos in ipairs({{0, -REF_Y, false}, {2, REF_Y, true}}) do
	local g = when(MFCP_P .. "NDREF", pos[1] - 0.5, pos[1] + 0.5).name
	local cy, flip = pos[2], pos[3]
	local function a1(a, sw) if flip then return sw - a end return a end   -- mirrored below
	mfd_arc(0, cy, K, LW, a1(140, 100), 100, W, clip(g))
	for _j, set in ipairs({{n = 5, lo = 0, hi = 15}, {n = 4, lo = 15, hi = 999}}) do
		local gs = mfd_group(0, 0, {parent_element = g, element_params = {MFCP_P .. "MAPRNG"},
		                            controllers = {{"parameter_in_range", 0, set.lo, set.hi}}}).name
		for k = 1, set.n - 1 do
			local r = K * k / set.n
			local dash = math.deg(0.035 / r)
			mfd_dashed_arc(0, cy, r, LW, a1(160, 140), 140, dash, dash, W, clip(gs))
			local la = math.rad(flip and -160 or 160)
			mfd_ptext("PPI" .. SIDE_SFX .. "_RL" .. k, "%.0f", math.cos(la) * r - 0.015, cy + math.sin(la) * r + (flip and -0.035 or 0.035),
			          SM, MFD_FONT.white, "RightCenter", nil, clip(gs))
		end
	end
	local la = math.rad(flip and -125 or 140)
	mfd_ptext(MFCP_P .. "MAPRNG", "%.0f", math.cos(la) * K + 0.02, cy + math.sin(la) * K + (flip and -0.05 or 0.05),
	          SM, MFD_FONT.white, "RightCenter", nil, clip(g))
	aircraft(0, cy, g)
end
do
	local g = when(MFCP_P .. "NDREF", 0.5, 1.5).name
	mfd_arc(0, 0, K / 2, LW, 360, 360, W, clip(g))
	local dq = math.deg(0.035 / (K / 4))
	mfd_dashed_arc(0, 0, K / 4, LW, 360, 360, dq, dq, W, clip(g))
	local c45 = math.cos(math.rad(45))
	mfd_ptext(MFCP_P .. "MAPRNG", "%.0f", -K / 2 * c45 - 0.015, K / 2 * c45 + 0.03, SM, MFD_FONT.white, "RightCenter", nil, clip(g))
	local ix, iy = -K / 4 * c45 - 0.015, K / 4 * c45 + 0.03
	mfd_ptext("MAP" .. SIDE_SFX .. "_RNG_HALF", "%.0f", ix, iy, SM, MFD_FONT.white, "RightCenter", {"MAP" .. SIDE_SFX .. "_RNG_HALF", 2.9, 1000}, clip(g))
	mfd_text("2.5", ix, iy, SM, MFD_FONT.white, "RightCenter",
	         clip(g, {element_params = {"MAP" .. SIDE_SFX .. "_RNG_HALF"}, controllers = {{"parameter_in_range", 0, 2.4, 2.6}}}))
	aircraft(0, 0, g)
end
-- flight plan, under the reference point
local ref = mfd_group(0, 0, {element_params = {"MAP" .. SIDE_SFX .. "_REF"},
                             controllers = {{"move_up_down_using_parameter", 0, REF_Y * SC}}}).name
if ROUTE_IN_TEXTURE then
else
	mfd_route("MAP" .. SIDE_SFX .. "M", ref, clip, nil, true)
	mfd_route("MAP" .. SIDE_SFX, ref, clip)
end

local HB = 0.84                     -- heading box, top centre (TO Fig 1-197)
mfd_rect(-0.10, HB - 0.045, 0.10, HB + 0.045, "mfd_black", {additive_alpha = false})
mfd_frame(-0.09, HB - 0.045, 0.09, HB + 0.045, LW, W)
mfd_ptext("HUD_HDG", "%03.0f", 0, HB, mfd_textdef(0.055), MFD_FONT.green, "CenterCenter", {"HUD_HDG_OK", 0.5, 1.5})
mfd_text("HDG", 0, HB, mfd_textdef(0.055), MFD_FONT.amber, "CenterCenter",
         {element_params = {"HUD_HDG_OK"}, controllers = {{"parameter_in_range", 0, -0.5, 0.5}}})
-- radar status (RDR / BCN) and TCAS
mfd_radar_status(0.20, HB + 0.02, "LeftCenter", 0.95, -0.40)
for v, txt in ipairs({"TCAS STBY", "TCAS TA", "TCAS FAIL", "TCAS TA/RA", "TCAS TEST"}) do
	mfd_text(txt, 0.20, HB - 0.05, SM, (v == 3) and MFD_FONT.amber or MFD_FONT.cyan, "LeftCenter",
	         {element_params = {"NDT" .. SIDE_SFX .. "_MODE"}, controllers = {{"parameter_in_range", 0, v - 0.5, v + 0.5}}})
end
do
	local s, LWT = 0.020, 0.007
	local dp = {{0, s}, {-s, 0}, {0, -s}, {s, 0}}
	local cv, ci = {{0, 0}}, {}
	for k = 0, 11 do
		local a = 2 * math.pi * k / 12
		cv[#cv + 1] = {0.019 * math.cos(a), 0.019 * math.sin(a)}
		ci[#ci + 1] = 0; ci[#ci + 1] = k + 1; ci[#ci + 1] = (k + 1) % 12 + 1
	end
	local function cnd(param, lo, hi, parent)
		return clip(parent, {element_params = {param}, controllers = {{"parameter_in_range", 0, lo, hi}}})
	end
	for i = 1, 8 do
		local p, q = "TCAS_T" .. i .. "_", "NDT" .. SIDE_SFX .. "_T" .. i .. "_"
		local t = mfd_group(0, 0, {parent_element = ref, element_params = {q .. "X", q .. "Y", p .. "CLS", q .. "ON"},
			controllers = {{"move_left_right_using_parameter", 0, SC}, {"move_up_down_using_parameter", 1, SC},
			               {"parameter_in_range", 2, 0.5, 3.5}, {"parameter_in_range", 3, 0.5, 1.5}}}).name
		mfd_lines({{0, s, -s, 0}, {-s, 0, 0, -s}, {0, -s, s, 0}, {s, 0, 0, s}}, LWT, W, cnd(p .. "CLS", 0.5, 1.5, t))
		mfd_mesh(dp, {0, 1, 2, 0, 2, 3}, W, 0, 0, cnd(p .. "CLS", 1.5, 2.5, t))
		mfd_mesh(cv, ci, "mfd_line_amber", 0, 0, cnd(p .. "CLS", 2.5, 3.5, t))
		mfd_text(nil, 0, -0.042, mfd_textdef(0.030), MFD_FONT.white, "CenterCenter", clip(t, {formats = {"%+03.0f"},
			element_params = {p .. "ALT", p .. "ABV"},
			controllers = {{"text_using_parameter", 0, 0}, {"move_up_down_using_parameter", 1, 0.084 * SC}}}))
		for _k, d in ipairs({1, -1}) do
			mfd_lines({{0.034, -0.016 * d, 0.034, 0.016 * d}, {0.034, 0.016 * d, 0.026, 0.006 * d},
			           {0.034, 0.016 * d, 0.042, 0.006 * d}}, LWT, W, cnd(p .. "TRD", d - 0.5, d + 0.5, t))
		end
	end
end
do
	local q = "NDZ" .. SIDE_SFX .. "_"
	local lbl = mfd_group(0, 0, {element_params = {q .. "LBL"}, controllers = {{"parameter_in_range", 0, 0.5, 1.5}}}).name
	local d = mfd_textdef(0.040)
	mfd_text("TACAN", -0.95, 0.46, d, MFD_FONT.white, "LeftCenter", {parent_element = lbl})
	mfd_ptext("TAC_AA_DME", "%.1f", -0.95, 0.39, d, MFD_FONT.white, "LeftCenter", {"TAC_AA_DME_OK", 0.5, 1.5}, {parent_element = lbl})
	mfd_text("---", -0.95, 0.39, d, MFD_FONT.white, "LeftCenter", {parent_element = lbl,
	         element_params = {"TAC_AA_DME_OK"}, controllers = {{"parameter_in_range", 0, -0.5, 0.5}}})
	local t = mfd_group(0, 0, {parent_element = ref, element_params = {q .. "X", q .. "Y", q .. "ON"},
		controllers = {{"move_left_right_using_parameter", 0, SC}, {"move_up_down_using_parameter", 1, SC},
		               {"parameter_in_range", 2, 0.5, 1.5}}}).name
	mfd_frame(-0.026, -0.026, 0.026, 0.026, 0.007, MFD_MAT.cyan, clip(t))
	mfd_text("T", 0, 0, mfd_textdef(0.032), MFD_FONT.cyan, "CenterCenter", clip(t))
	mfd_ptext("CNC_TAC_CHAN", "%.0f", 0.04, 0, mfd_textdef(0.030), MFD_FONT.cyan, "LeftCenter", nil, clip(t))
end
do
	local g = when("MAP" .. SIDE_SFX .. "_ACT_ON", 0.5, 1.5).name
	local HBN = 0.62
	if not ROUTE_IN_TEXTURE then
		local caps = 0.042
		local def, adv = mfd_textdef(caps), ((caps / 0.625) * 0.5 + 0.12 * caps) * 1.05
		for i = 1, 6 do
			local x = -0.95 + (i - 1) * adv
			for code = 1, MCD_NAME_CHARS do
				mfd_text(MCD_CHARSET[code], x, HBN + 0.02, def, MFD_FONT.white, "LeftCenter",
				         {parent_element = g, element_params = {"MAP" .. SIDE_SFX .. "_ACT_C" .. i},
				          controllers = {{"parameter_in_range", 0, code - 0.5, code + 0.5}}})
			end
		end
	end
	mfd_ptext("MAP" .. SIDE_SFX .. "_ACT_DIST", "%.1f NM", -0.95, HBN - 0.05, SM, MFD_FONT.white, "LeftCenter", nil, {parent_element = g})
end

mfd_mfc_legend(-0.82, 0.84, true)

-- zone 8 (bottom left):
local G = MFD_FONT.green
local GD = mfd_textdef(0.038)
local function arrow(x, y, dx, dy, parent)
	local L, H = 0.026, 0.012
	local x1, y1, x2, y2 = x - dx * L, y - dy * L, x + dx * L, y + dy * L
	local px, py = -dy, dx
	mfd_lines({{x1, y1, x2, y2}, {x2, y2, x2 - dx * H + px * H, y2 - dy * H + py * H},
	           {x2, y2, x2 - dx * H - px * H, y2 - dy * H - py * H}}, 0.007, MFD_MAT.green, {parent_element = parent})
end
local ZX, ZY = -0.93, -0.62
do
	local tfg = mfd_group(0, 0, {element_params = {"ND_TOFROM"}, controllers = {{"parameter_in_range", 0, 0.5, 2.5}}}).name
	mfd_frame(ZX + 0.24, ZY - 0.03, ZX + 0.42, ZY + 0.03, 0.006, "mfd_line_halfwhite", {parent_element = tfg})
	for i, t in ipairs({"TO", "FROM"}) do
		mfd_text(t, ZX + 0.33, ZY, GD, MFD_FONT.cyan, "CenterCenter",
		         {element_params = {"ND_TOFROM"}, controllers = {{"parameter_in_range", 0, i - 0.5, i + 0.5}}})
	end
	local ht = when("ND_HT_ON", 0.5, 1.5).name
	arrow(ZX + 0.02, ZY, 0, 1, mfd_group(0, 0, {parent_element = ht, element_params = {"ND_HT_TAIL"},
	      controllers = {{"parameter_in_range", 0, 0.5, 1.5}}}).name)          -- tailwind: up
	arrow(ZX + 0.02, ZY, 0, -1, mfd_group(0, 0, {parent_element = ht, element_params = {"ND_HT_TAIL"},
	      controllers = {{"parameter_in_range", 0, -0.5, 0.5}}}).name)         -- headwind: down
	mfd_ptext("ND_HT", "%.0f", ZX + 0.07, ZY, GD, G, "LeftCenter", nil, {parent_element = ht})
	local xw = when("ND_XW_ON", 0.5, 1.5).name
	arrow(ZX + 0.02, ZY - 0.06, 1, 0, mfd_group(0, 0, {parent_element = xw, element_params = {"ND_XW_R"},
	      controllers = {{"parameter_in_range", 0, 0.5, 1.5}}}).name)
	arrow(ZX + 0.02, ZY - 0.06, -1, 0, mfd_group(0, 0, {parent_element = xw, element_params = {"ND_XW_R"},
	      controllers = {{"parameter_in_range", 0, -0.5, 0.5}}}).name)
	mfd_ptext("ND_XW", "%.0f", ZX + 0.07, ZY - 0.06, GD, G, "LeftCenter", nil, {parent_element = xw})
	local da = when("ND_TRK_OK", 0.5, 1.5).name
	mfd_text("DA", ZX, ZY - 0.12, GD, G, "LeftCenter", {parent_element = da})
	mfd_ptext("ND_DA", "%.0f", ZX + 0.17, ZY - 0.12, GD, G, "RightCenter", nil, {parent_element = da})
	da = mfd_group(0, 0, {parent_element = da, element_params = {"ND_DA"}, controllers = {{"parameter_in_range", 0, 0.5, 91}}}).name
	mfd_text("R", ZX + 0.18, ZY - 0.12, GD, G, "LeftCenter", {parent_element = da,
	         element_params = {"ND_DA_R"}, controllers = {{"parameter_in_range", 0, 0.5, 1.5}}})
	mfd_text("L", ZX + 0.18, ZY - 0.12, GD, G, "LeftCenter", {parent_element = da,
	         element_params = {"ND_DA_R"}, controllers = {{"parameter_in_range", 0, -0.5, 0.5}}})
	mfd_text("GS", ZX, ZY - 0.18, GD, G, "LeftCenter")
	mfd_ptext("ND_GS", "%.0f", ZX + 0.09, ZY - 0.18, GD, G, "LeftCenter")
end

-- zone 6 (bottom right):
do
	local WD, X = mfd_textdef(0.038), 0.93
	-- nav source: the AFCSCP NAV SELECT (Systems/hud.lua ND_SRC)
	for i, t in ipairs({"MSN", "VOR 1", "VOR 2", "TAC", "ILS 1", "SKE"}) do
		for eng, font in pairs({[0] = MFD_FONT.white, [1] = MFD_FONT.green}) do
			mfd_text(t, X, ZY, WD, font, "RightCenter",
			         {element_params = {"ND_SRC", "ND_SRC_ENG"}, controllers = {{"parameter_in_range", 0, i - 1.5, i - 0.5},
			                                                                    {"parameter_in_range", 1, eng - 0.5, eng + 0.5}}})
		end
	end
	local act = when("ND_CRS_ON", 0.5, 1.5).name
	local dst = when("ND_DIST_ON", 0.5, 1.5).name
	for i, t in ipairs({"C", "H", "T"}) do
		mfd_text(t, X - 0.24, ZY - 0.06, WD, MFD_FONT.white, "LeftCenter", {parent_element = act, element_params = {"ND_CRS_TYPE"},
		         controllers = {{"parameter_in_range", 0, i - 1.5, i - 0.5}}})
	end
	mfd_ptext("ND_DTK", "%03.0f", X, ZY - 0.06, WD, MFD_FONT.white, "RightCenter", nil, {parent_element = act})
	mfd_text("D", X - 0.24, ZY - 0.12, WD, MFD_FONT.white, "LeftCenter", {parent_element = dst})
	mfd_ptext("ND_SRC_DIST", "%.1f", X, ZY - 0.12, WD, MFD_FONT.white, "RightCenter", nil, {parent_element = dst})
	local ete = when("ND_ETE_ON", 0.5, 1.5).name
	mfd_text("T", X - 0.24, ZY - 0.18, WD, MFD_FONT.white, "LeftCenter", {parent_element = ete})
	-- under a minute: 0M<seconds> in a box (COMPASS format 6d)
	local sec = when("ND_ETE_LT1", 0.5, 1.5).name
	mfd_ptext("ND_ETE_S", "0M%02.0f", X, ZY - 0.18, WD, MFD_FONT.amber, "RightCenter", nil, {parent_element = sec})
	mfd_frame(X - 0.135, ZY - 0.18 - 0.03, X + 0.012, ZY - 0.18 + 0.03, 0.006, W, {parent_element = sec})
	ete = mfd_group(0, 0, {parent_element = ete, element_params = {"ND_ETE_LT1"}, controllers = {{"parameter_in_range", 0, -0.5, 0.5}}}).name
	mfd_ptext("ND_ETE_M", "%02.0f", X, ZY - 0.18, WD, MFD_FONT.white, "RightCenter", {"ND_ETE_YEL", -0.5, 0.5}, {parent_element = ete})
	mfd_ptext("ND_ETE_M", "%02.0f", X, ZY - 0.18, WD, MFD_FONT.amber, "RightCenter", {"ND_ETE_YEL", 0.5, 1.5}, {parent_element = ete})
	mfd_rect(X - 0.086, ZY - 0.18 + 0.007, X - 0.075, ZY - 0.18 + 0.018, W, {parent_element = ete})
	mfd_rect(X - 0.086, ZY - 0.18 - 0.018, X - 0.075, ZY - 0.18 - 0.007, W, {parent_element = ete})
	mfd_ptext("ND_ETE_H", "%.0f", X - 0.095, ZY - 0.18, WD, MFD_FONT.white, "RightCenter", {"ND_ETE_YEL", -0.5, 0.5}, {parent_element = ete})
	mfd_ptext("ND_ETE_H", "%.0f", X - 0.095, ZY - 0.18, WD, MFD_FONT.amber, "RightCenter", {"ND_ETE_YEL", 0.5, 1.5}, {parent_element = ete})
end

-- CDI (item 4g)
do
	local g = mfd_group(0, 0, {parent_element = ref, element_params = {"ND_DTK_REL", "ND_CDI_OK", MFCP_P .. "CDI"},
		controllers = {{"rotate_using_parameter", 0, -math.rad(1)}, {"parameter_in_range", 1, 0.5, 1.5},
		               {"parameter_in_range", 2, 0.5, 1.5}}}).name
	local MG, D = "mfd_line_magenta", 0.06
	-- course pointer: arrow ahead, tail behind (one element)
	mfd_lines({{0, 0.13, 0, 0.26}, {0, 0.26, -0.018, 0.235}, {0, 0.26, 0.018, 0.235}, {0, -0.26, 0, -0.13}},
	          0.009, MG, clip(g))
	-- the 4 dots as small squares (one element)
	local v, idx = {}, {}
	for _i, k in ipairs({-2, -1, 1, 2}) do
		local x, r = k * D, 0.008
		local b = #v
		v[b + 1] = {x - r, -r}; v[b + 2] = {x - r, r}; v[b + 3] = {x + r, r}; v[b + 4] = {x + r, -r}
		for _j, n in ipairs({0, 1, 2, 0, 2, 3}) do idx[#idx + 1] = b + n end
	end
	mfd_mesh(v, idx, W, 0, 0, clip(g))
	local d = mfd_group(0, 0, {parent_element = g, element_params = {"ND_CDI_DEV"},
		controllers = {{"move_left_right_using_parameter", 0, D * SC}}}).name
	mfd_line(0, -0.12, 0, 0.12, 0.009, MG, clip(d))
end

-- deviation scales
do
	local MG = "mfd_line_magenta"
	local function scale(x, y, horiz, dev, ok)
		local g = when(ok, 0.5, 1.5).name
		local segs = {}
		for _i, k in ipairs({-2, -1, 1, 2}) do
			local o = k * 0.10
			if horiz then segs[#segs + 1] = {x + o, y - 0.012, x + o, y + 0.012}
			else segs[#segs + 1] = {x - 0.012, y + o, x + 0.012, y + o} end
		end
		if horiz then segs[#segs + 1] = {x, y - 0.025, x, y + 0.025} else segs[#segs + 1] = {x - 0.025, y, x + 0.025, y} end
		mfd_lines(segs, 0.007, W, {parent_element = g})
		local d = mfd_group(x, y, {parent_element = g, element_params = {dev},
			controllers = {{horiz and "move_left_right_using_parameter" or "move_up_down_using_parameter", 0, 0.10 * SC}}}).name
		local s = 0.020
		mfd_mesh({{0, s}, {-s, 0}, {0, -s}, {s, 0}}, {0, 1, 2, 0, 2, 3}, MG, 0, 0, {parent_element = d})
	end
	scale(0.88, 0.05, false, "PFD_VNAV_DEV", "PFD_VNAV_DEV_ON")
	scale(0, -0.79, true, "PFD_LNAV_DEV", "PFD_LNAV_DEV_ON")
end

-- compass segment + track
for _i, v in ipairs({{0, -REF_Y, K, 45}, {1, 0, K / 2, 60}}) do
	local view = when(MFCP_P .. "NDREF", v[1] - 0.5, v[1] + 0.5).name
	local cy, R, half = v[2], v[3], v[4]
	local at = mfd_group(0, cy, {parent_element = view}).name
	local trk = mfd_group(0, 0, {parent_element = at, element_params = {"ND_TRK_REL", "ND_TRK_OK"},
		controllers = {{"rotate_using_parameter", 0, -math.rad(1)}, {"parameter_in_range", 1, 0.5, 1.5}}}).name
	mfd_line(0, 0.07, 0, R - 0.03, 0.006, MFD_MAT.green, clip(trk))
	local d = 0.022
	mfd_lines({{0, R - d, d * 0.8, R}, {d * 0.8, R, 0, R + d}, {0, R + d, -d * 0.8, R}, {-d * 0.8, R, 0, R - d}},
	          0.007, MFD_MAT.green, clip(trk))
	local r0, r1, N, mv, mi = R * 0.78, R + 0.08, 24, {}, {}
	for k = 0, N do
		local a = math.rad(90 - half + 2 * half * k / N)
		mv[#mv + 1] = {r0 * math.cos(a), r0 * math.sin(a)}
		mv[#mv + 1] = {r1 * math.cos(a), r1 * math.sin(a)}
		if k > 0 then
			local b = 2 * k
			mi[#mi + 1] = b - 2; mi[#mi + 1] = b - 1; mi[#mi + 1] = b + 1
			mi[#mi + 1] = b - 2; mi[#mi + 1] = b + 1; mi[#mi + 1] = b
		end
	end
	mfd_mesh(mv, mi, W, 0, 0, {parent_element = at, isvisible = false, isdraw = true,
	                           h_clip_relation = h_clip_relations.REWRITE_LEVEL, level = LEVEL + 1})
	local seg = {h_clip_relation = h_clip_relations.COMPARE, level = LEVEL + 1}
	local rose = mfd_group(0, 0, {parent_element = at, element_params = {"HUD_HDG", "HUD_HDG_OK"},
		controllers = {{"rotate_using_parameter", 0, math.rad(1)}, {"parameter_in_range", 1, 0.5, 1.5}}}).name
	local ticks = {}
	for deg = 0, 355, 5 do
		local a = math.rad(90 - deg)
		local l = (deg % 10 == 0) and 0.035 or 0.018
		ticks[#ticks + 1] = {math.cos(a) * R, math.sin(a) * R, math.cos(a) * (R + l), math.sin(a) * (R + l)}
	end
	local e = {parent_element = rose}; for k, x in pairs(seg) do e[k] = x end
	mfd_lines(ticks, LW, W, e)
	local LR = R - ((R > 0.6) and 0.07 or 0.055)
	local def = mfd_textdef((R > 0.6) and 0.040 or 0.032)
	for i = 1, 5 do
		local L = "ND_L" .. i .. "_"
		local t = {parent_element = at, formats = {"%02.0f"},          -- two digits (03 06 ...)
			element_params = {L .. "V", L .. "S", L .. "C", L .. "REL", "HUD_HDG_OK"},
			controllers = {{"text_using_parameter", 0, 0}, {"move_left_right_using_parameter", 1, LR * SC},
			               {"move_up_down_using_parameter", 2, LR * SC}, {"parameter_in_range", 3, -half, half},
			               {"parameter_in_range", 4, 0.5, 1.5}}}
		for k, x in pairs(seg) do t[k] = x end
		mfd_text(nil, 0, 0, def, MFD_FONT.white, "CenterCenter", t)
	end
	do
		local e = {parent_element = at, element_params = {(half == 45) and "ND_DTK_F" or "ND_DTK_C", "ND_CDI_OK"},
			controllers = {{"rotate_using_parameter", 0, -math.rad(1)}, {"parameter_in_range", 1, 0.5, 1.5}}}
		local cg = mfd_group(0, 0, e).name
		local c = {parent_element = cg}; for k, x in pairs(seg) do c[k] = x end
		mfd_lines({{0, R - 0.035, 0, R + 0.035}, {-0.022, R, 0.022, R}}, 0.008, "mfd_line_magenta", c)
	end
	do
		local hg = mfd_group(0, 0, {parent_element = at, element_params = {(half == 45) and "ND_HSEL_F" or "ND_HSEL_C"},
			controllers = {{"rotate_using_parameter", 0, -math.rad(1)}}}).name
		local c = {parent_element = hg}; for k, x in pairs(seg) do c[k] = x end
		mfd_lines({{-0.035, R + 0.005, -0.035, R + 0.04}, {-0.035, R + 0.04, -0.012, R + 0.04}, {-0.012, R + 0.04, 0, R + 0.012},
		           {0, R + 0.012, 0.012, R + 0.04}, {0.012, R + 0.04, 0.035, R + 0.04}, {0.035, R + 0.04, 0.035, R + 0.005},
		           {0.035, R + 0.005, -0.035, R + 0.005}}, 0.008, "mfd_line_cyan", c)
	end
	for k, sel in ipairs({"CRS1", "CRS2", "TAC"}) do
		local bg = mfd_group(0, 0, {parent_element = at, element_params = {"ND_BRG" .. k .. "_REL", "ND_BRG" .. k .. "_ON", MFCP_P .. sel},
			controllers = {{"rotate_using_parameter", 0, -math.rad(1)}, {"parameter_in_range", 1, 0.5, 1.5},
			               {"parameter_in_range", 2, 0.5, 1.5}}}).name
		local r1, r0, h = R - 0.012, R - 0.13, 0.018
		local segs = {{0, r1, -h, r1 - h * 1.4}, {0, r1, h, r1 - h * 1.4}}
		if k == 2 then segs[#segs + 1] = {-0.007, r0, -0.007, r1 - 0.004}; segs[#segs + 1] = {0.007, r0, 0.007, r1 - 0.004}
		else segs[#segs + 1] = {0, r0, 0, r1} end
		if k == 3 then segs[#segs + 1] = {-0.014, r0 + 0.03, 0.014, r0 + 0.03} end
		local c = {parent_element = bg}; for kk, x in pairs(seg) do c[kk] = x end
		mfd_lines(segs, 0.007, "mfd_line_cyan", c)
	end
end

-- TO Fig 1-198: the rest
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
	local YEL, WHT = MFD_FONT.amber, MFD_FONT.white
	-- heading reference letter right of the heading box
	for i, t in ipairs({"M", "T", "G"}) do
		mfd_text(t, 0.11, HB, SM, WHT, "LeftCenter", {element_params = {"HUD_HDG_OK", "PFD_HDG_REF"},
		         controllers = {{"parameter_in_range", 0, 0.5, 1.5}, {"parameter_in_range", 1, i - 1.5, i - 0.5}}})
	end
	mfd_text("EXCESS", 0.20, HB - 0.10, SM, YEL, "LeftCenter", show("ND_EXCESS", 0.5, 1.5))
	local bcn = mfd_group(0, 0, show(MFCP_P .. "BCN", 1.5, 3.5)).name
	mfd_text("RANGE", 0.95, HB - 0.10, SM, WHT, "RightCenter", show("ND_BCN_RNG_ON", 0.5, 2.5, {parent_element = bcn}))
	mfd_ptext("ND_BCN_RNG", "%.1f", 0.95, HB - 0.15, SM, WHT, "RightCenter", nil,
	          {parent_element = bcn, element_params = {"ND_BCN_RNG", "ND_BCN_RNG_ON", "ND_BCN_RNG"}, controllers = {{"text_using_parameter", 0, 0},
	           {"parameter_in_range", 1, 0.5, 1.5}, {"parameter_in_range", 2, -1, 29.95}}})
	mfd_ptext("ND_BCN_RNG", "%.0f", 0.95, HB - 0.15, SM, WHT, "RightCenter", nil,
	          {parent_element = bcn, element_params = {"ND_BCN_RNG", "ND_BCN_RNG_ON", "ND_BCN_RNG"}, controllers = {{"text_using_parameter", 0, 0},
	           {"parameter_in_range", 1, 0.5, 1.5}, {"parameter_in_range", 2, 29.95, 9999}}})
	mfd_text("---", 0.95, HB - 0.15, SM, WHT, "RightCenter", show("ND_BCN_RNG_ON", 1.5, 2.5, {parent_element = bcn}))
	do
		local WD, X, y = mfd_textdef(0.038), 0.93, ZY + 0.06
		mfd_ptext("ND_DELTA_MIN", "%+03.0fM", X - 0.066, y, WD, MFD_FONT.white, "RightCenter", {"ND_DELTA_ON", 0.5, 1.5})
		mfd_ptext("ND_DELTA_SEC", "%02.0f", X - 0.066, y, WD, MFD_FONT.white, "LeftCenter", {"ND_DELTA_ON", 0.5, 1.5})
		mfd_text("--M--", X, y, WD, MFD_FONT.white, "RightCenter", show("ND_DELTA_ON", 1.5, 2.5))
		mfd_ptext("ND_AD_TMR_MIN", "%.0fM", X - 0.066, y, WD, WHT, "RightCenter", {"ND_AD_TMR_ON", 0.5, 1.5})
		mfd_ptext("ND_AD_TMR_SEC", "%02.0f", X - 0.066, y, WD, WHT, "LeftCenter", {"ND_AD_TMR_ON", 0.5, 1.5})
		mfd_text("-M-", X, y, WD, WHT, "RightCenter", show("ND_AD_TMR_ON", 1.5, 2.5))
		mfd_frame(X - 0.135, y - 0.03, X + 0.012, y + 0.03, 0.006, "mfd_line_halfwhite", show("ND_AD_TMR_ACT", 0.5, 1.5))
	end
	flag_box(0.93 - 0.20, ZY - 0.12 - 0.026, 0.93, ZY - 0.12 + 0.026, MFD_MAT.amber, show("ND_DIST_FLAG", 0.5, 1.5))
	flag_box(0.88 - 0.022, 0.05 - 0.022, 0.88 + 0.022, 0.05 + 0.022, MFD_MAT.amber, show("PFD_VDI_FLAG", 0.5, 1.5))
	flag_box(-0.022, -0.79 - 0.022, 0.022, -0.79 + 0.022, MFD_MAT.amber, show("PFD_LDI_FLAG", 0.5, 1.5))
	flag_box(-0.03, -0.03, 0.03, 0.03, MFD_MAT.amber, show("ND_CDI_FLAG", 0.5, 1.5, {parent_element = ref}))
	-- zone 7: ATC MSG
	mfd_text("ATC MSG", -0.14, -0.79, SM, YEL, "RightCenter", show("ATC_MSG", 0.5, 1.5))
end
