-- MFD PPI TCAS format (page 11), TO 1C-17A-1 Fig 1-224, from Systems/tcas.lua
dofile(LockOn_Options.common_script_path .. "elements_defs.lua")
MFD_PREFIX  = "mfd_tcas"
MFD_PAGE_ID = 11
dofile(LockOn_Options.script_path .. "MFD/indicator/mfd_common.lua")
local A, SC = MFD_A, MFD_SC
local LW = 0.008
local W, Y, R, G = MFD_MAT.white, MFD_MAT.amber, MFD_MAT.red, MFD_MAT.green
local SM, MD = mfd_textdef(0.036), mfd_textdef(0.044)
local RING_U = 0.17                       -- units per ring (Systems/tcas.lua RING_U)
local LEVEL = 6
local S = (MFD_SIDE == 1) and "" or "R"   -- this side's ring interval / positions

-- clip everything below to the visible glass
mfd_mesh({{-1.0, -0.94}, {-1.0, 0.94}, {1.0, 0.94}, {1.0, -0.94}}, {0, 1, 2, 0, 2, 3}, W, 0, 0,
         {isvisible = false, isdraw = true, h_clip_relation = h_clip_relations.REWRITE_LEVEL, level = LEVEL})
local function clip(parent, extra)
	local x = {h_clip_relation = h_clip_relations.COMPARE, level = LEVEL, parent_element = parent}
	if extra then for k, v in pairs(extra) do x[k] = v end end
	return x
end
local function cond(param, lo, hi, parent)
	return clip(parent, {element_params = {param}, controllers = {{"parameter_in_range", 0, lo, hi}}})
end

local ref = mfd_group(0, 0, {element_params = {"TCAS" .. S .. "_REF"},
                             controllers = {{"move_up_down_using_parameter", 0, 0.45 * A * SC}}}).name
-- range rings + labels along the lower-left diagonal
for k = 1, 4 do
	mfd_dashed_arc(0, 0, k * RING_U, LW * 0.8, 360, 360, 5, 5, W, clip(ref))
	local a = math.rad(225)
	mfd_ptext("TCAS" .. S .. "_RL" .. k, "%.0f", math.cos(a) * k * RING_U, math.sin(a) * k * RING_U - 0.03, SM,
	          MFD_FONT.white, "CenterCenter", nil, clip(ref))
end
for _i, iv in ipairs({4000, 8000, 16000}) do
	local g = mfd_group(0, 0, cond("TCAS" .. S .. "_INTVL", iv - 1, iv + 1, ref)).name
	local r = 2 * 6076.12 / iv * RING_U
	mfd_arc(0, 0, r, LW, 360, 360, Y, clip(g))
	local ticks = {}
	for h = 0, 11 do
		local a = math.rad(90 - 30 * h)
		ticks[#ticks + 1] = {math.cos(a) * (r - 0.018), math.sin(a) * (r - 0.018), math.cos(a) * (r + 0.018), math.sin(a) * (r + 0.018)}
	end
	mfd_lines(ticks, LW, Y, clip(g))
end
do
	local rose = mfd_group(0, 0, {parent_element = ref, element_params = {"HUD_HDG", "HUD_HDG_OK"},
		controllers = {{"rotate_using_parameter", 0, math.rad(1)}, {"parameter_in_range", 1, 0.5, 1.5}}}).name
	local RR = 0.80
	mfd_arc(0, 0, RR, LW, 360, 360, W, clip(rose))
	local ticks = {}
	for d = 0, 355, 5 do
		local a = math.rad(90 - d)
		local l = (d % 10 == 0) and 0.040 or 0.022
		ticks[#ticks + 1] = {math.cos(a) * RR, math.sin(a) * RR, math.cos(a) * (RR - l), math.sin(a) * (RR - l)}
	end
	mfd_lines(ticks, LW, W, clip(rose))
	for d = 0, 330, 30 do
		local a = math.rad(90 - d)
		mfd_text(string.format("%02d", d / 10), math.cos(a) * (RR - 0.085), math.sin(a) * (RR - 0.085), SM,
		         MFD_FONT.white, "CenterCenter", clip(rose))
	end
	local trk = mfd_group(0, 0, {parent_element = ref, element_params = {"ND_TRK_REL", "ND_TRK_OK"},
		controllers = {{"rotate_using_parameter", 0, -math.rad(1)}, {"parameter_in_range", 1, 0.5, 1.5}}}).name
	local d = 0.022
	mfd_lines({{0, 0.07, 0, RR - d}, {0, RR - d, d * 0.8, RR}, {d * 0.8, RR, 0, RR + d}, {0, RR + d, -d * 0.8, RR},
	           {-d * 0.8, RR, 0, RR - d}}, LW, MFD_MAT.green, clip(trk))
end
-- aircraft reference symbol
do
	local e = clip(ref)
	mfd_line(0, 0.05, 0, -0.05, 0.010, W, e)
	mfd_line(-0.04, 0.01, 0.04, 0.01, 0.010, W, e)
	mfd_line(-0.018, -0.04, 0.018, -0.04, 0.008, W, e)
end

-- traffic
local function diamond_pts(s) return {{0, s}, {-s, 0}, {0, -s}, {s, 0}} end
local function circle_mesh(r, n)
	local v, idx = {{0, 0}}, {}
	for i = 0, n - 1 do
		local a = 2 * math.pi * i / n
		v[#v + 1] = {r * math.cos(a), r * math.sin(a)}
		idx[#idx + 1] = 0; idx[#idx + 1] = i + 1; idx[#idx + 1] = (i + 1) % n + 1
	end
	return v, idx
end
local function arrow(x, up, mat, extra)
	local d = up and 1 or -1
	local segs = {{x, -0.022 * d, x, 0.022 * d}, {x, 0.022 * d, x - 0.010, 0.010 * d}, {x, 0.022 * d, x + 0.010, 0.010 * d}}
	mfd_lines(segs, LW, mat, extra)
end
for i = 1, 8 do
	local p = "TCAS_T" .. i .. "_"
	local PS = "TCAS" .. S .. "_T" .. i .. "_"
	local t = mfd_group(0, 0, clip(ref, {element_params = {PS .. "X", PS .. "Y", p .. "CLS", PS .. "ON"},
		controllers = {{"move_left_right_using_parameter", 0, SC}, {"move_up_down_using_parameter", 1, SC},
		               {"parameter_in_range", 2, 0.5, 4.5}, {"parameter_in_range", 3, 0.5, 1.5}}})).name
	local function sym(lo, hi, out_lo, out_hi)        -- gated by class and by out-of-range
		return clip(t, {element_params = {p .. "CLS", PS .. "OUT"},
			controllers = {{"parameter_in_range", 0, lo, hi}, {"parameter_in_range", 1, out_lo, out_hi}}})
	end
	local s = 0.022
	local dpts = diamond_pts(s)
	mfd_lines({{dpts[1][1], dpts[1][2], dpts[2][1], dpts[2][2]}, {dpts[2][1], dpts[2][2], dpts[3][1], dpts[3][2]},
	           {dpts[3][1], dpts[3][2], dpts[4][1], dpts[4][2]}, {dpts[4][1], dpts[4][2], dpts[1][1], dpts[1][2]}},
	          LW, W, cond(p .. "CLS", 0.5, 1.5, t))
	mfd_mesh(dpts, {0, 1, 2, 0, 2, 3}, W, 0, 0, cond(p .. "CLS", 1.5, 2.5, t))
	local cv, ci = circle_mesh(0.020, 12)
	mfd_mesh(cv, ci, Y, 0, 0, sym(2.5, 3.5, -0.5, 0.5))
	local q = 0.018
	mfd_mesh({{-q, -q}, {-q, q}, {q, q}, {q, -q}}, {0, 1, 2, 0, 2, 3}, R, 0, 0, sym(3.5, 4.5, -0.5, 0.5))
	local hb = mfd_group(0, 0, clip(t, {element_params = {p .. "BRG", PS .. "OUT"},
		controllers = {{"rotate_using_parameter", 0, -1}, {"parameter_in_range", 1, 0.5, 1.5}}})).name
	do
		local v, idx = {{0, 0}}, {}
		for k = 0, 6 do local a = math.pi + math.pi * k / 6; v[#v + 1] = {0.020 * math.cos(a), 0.020 * math.sin(a)} end
		for k = 1, 6 do idx[#idx + 1] = 0; idx[#idx + 1] = k; idx[#idx + 1] = k + 1 end
		mfd_mesh(v, idx, Y, 0, 0, cond(p .. "CLS", 2.5, 3.5, hb))
		mfd_mesh({{-q, -q}, {-q, 0}, {q, 0}, {q, -q}}, {0, 1, 2, 0, 2, 3}, R, 0, 0, cond(p .. "CLS", 3.5, 4.5, hb))
	end
	-- altitude / flight level and trend arrow, in the symbol's colour
	for _k, c in ipairs({{0.5, 2.5, W, MFD_FONT.white}, {2.5, 3.5, Y, MFD_FONT.amber}, {3.5, 4.5, R, MFD_FONT.red}}) do
		mfd_text(nil, 0, 0, SM, c[4], "CenterCenter", clip(t, {element_params = {p .. "ALT", p .. "AY", p .. "CLS", "TCAS_ALT_ACT"},
			controllers = {{"text_using_parameter", 0, 0}, {"move_up_down_using_parameter", 1, SC},
			               {"parameter_in_range", 2, c[1], c[2]}, {"parameter_in_range", 3, -0.5, 0.5}},
			formats = {"%+03.0f"}}))
		mfd_text(nil, 0, -0.045, SM, c[4], "CenterCenter", clip(t, {element_params = {p .. "FL", p .. "CLS", "TCAS_ALT_ACT"},
			controllers = {{"text_using_parameter", 0, 0}, {"parameter_in_range", 1, c[1], c[2]}, {"parameter_in_range", 2, 0.5, 1.5}},
			formats = {"%03.0f"}}))
		local ag = {element_params = {p .. "TRR", p .. "TRO", p .. "CLS"},
			controllers = {{"rotate_using_parameter", 0, 1}, {"parameter_in_range", 1, 0.5, 1.5}, {"parameter_in_range", 2, c[1], c[2]}}}
		local ar = mfd_group(0.038, 0, clip(t, ag)).name
		mfd_lines({{0, -0.022, 0, 0.022}, {0, 0.022, -0.010, 0.010}, {0, 0.022, 0.010, 0.010}}, LW, c[3], clip(ar))
	end
end

-- heading box
local HB = 0.70 * A
mfd_rect(-0.10, HB - 0.045, 0.10, HB + 0.045, "mfd_black", {additive_alpha = false})
mfd_frame(-0.09, HB - 0.045, 0.09, HB + 0.045, LW, W)
mfd_ptext("HUD_HDG", "%03.0f", 0, HB, mfd_textdef(0.055), MFD_FONT.white, "CenterCenter", {"HUD_HDG_OK", 0.5, 1.5})
for i, t in ipairs({"M", "T", "G"}) do
	mfd_text(t, 0.12, HB, SM, MFD_FONT.white, "LeftCenter", {element_params = {"PFD_HDG_REF"},
	         controllers = {{"parameter_in_range", 0, i - 1.5, i - 0.5}}})
end

-- mode (top left), altitude zone, special annunciation
do
	local X, Y0 = -0.95, HB + 0.02
	local on = mfd_group(0, 0, {element_params = {"TCAS_MODE"}, controllers = {{"parameter_in_range", 0, 0.5, 4.5}}}).name
	local function mode(lo, hi) return {parent_element = on, element_params = {"TCAS_MODE"}, controllers = {{"parameter_in_range", 0, lo, hi}}} end
	local function on_if(param, lo, hi) return {parent_element = on, element_params = {param}, controllers = {{"parameter_in_range", 0, lo, hi}}} end
	mfd_text("TCAS", X, Y0, SM, MFD_FONT.cyan, "LeftCenter", mode(0.5, 2.5))
	mfd_text("TCAS", X, Y0, SM, MFD_FONT.amber, "LeftCenter", mode(2.5, 3.5))
	mfd_text("TCAS", X, Y0, SM, MFD_FONT.white, "LeftCenter", mode(3.5, 4.5))
	for v, txt in ipairs({"STBY", "TA ONLY", "FAIL", "TA/RA"}) do
		mfd_text(txt, X, Y0 - 0.06, SM, (v == 3) and MFD_FONT.amber or ((v == 4) and MFD_FONT.white or MFD_FONT.cyan),
		         "LeftCenter", mode(v - 0.5, v + 0.5))
	end
	for v, txt in ipairs({"NORM", "ABV", "BLW"}) do
		mfd_text(txt, X, Y0 - 0.13, SM, MFD_FONT.white, "LeftCenter", on_if("TCAS_ZONE", v - 1.5, v - 0.5))
	end
	mfd_ptext("TCAS_FL", "FL%03.0f", X, Y0 - 0.20, SM, MFD_FONT.white, "LeftCenter", {"TCAS_ALT_ACT", 0.5, 1.5}, {parent_element = on})
end
mfd_text("TRAFFIC", 0, 0.45 * A, MD, MFD_FONT.white, "CenterCenter",
         {element_params = {"TCAS_TA"}, controllers = {{"parameter_in_range", 0, 0.5, 1.5}}})

do
	local X = 0.88
	local g = mfd_group(0, 0, {element_params = {"TCAS_VV_OK"}, controllers = {{"parameter_in_range", 0, 0.5, 1.5}}}).name
	local function yv(v) local a = math.abs(v); local y = (a <= 1000) and a / 1000 * 0.16 or ((a <= 2000) and 0.16 + (a - 1000) / 1000 * 0.10 or 0.26 + (a - 2000) / 2000 * 0.10); return (v < 0) and -y or y end
	local segs = {{X, yv(-4000), X, yv(4000)}}
	for v = -4000, 4000, 100 do
		local a = math.abs(v)
		local major = (a % 1000 == 0)
		if a <= 1000 or (a <= 2000 and a % 500 == 0) or major then
			local l = major and 0.030 or 0.016
			segs[#segs + 1] = {X - l, yv(v), X, yv(v)}
		end
	end
	mfd_lines(segs, LW * 0.8, W, {parent_element = g})
	for _i, v in ipairs({1, 2, 4}) do
		mfd_text(tostring(v), X + 0.025, yv(v * 1000), SM, MFD_FONT.white, "LeftCenter", {parent_element = g})
		mfd_text(tostring(v), X + 0.025, yv(-v * 1000), SM, MFD_FONT.white, "LeftCenter", {parent_element = g})
	end
	local function zone(z) return mfd_group(0, 0, {parent_element = g, element_params = {"TCAS_RA_ZONE"},
		controllers = {{"parameter_in_range", 0, z - 0.5, z + 0.5}}}).name end
	local function bar(v1, v2, mat, w, parent)
		local y1, y2 = yv(v1), yv(v2)
		mfd_mesh({{X - w, y1}, {X - w, y2}, {X + 0.004, y2}, {X + 0.004, y1}}, {0, 1, 2, 0, 2, 3}, mat, 0, 0, {parent_element = parent})
	end
	bar(-4000, 0, R, 0.014, zone(3)); bar(0, 4000, R, 0.014, zone(4))
	do local z5 = zone(5); bar(-4000, -50, R, 0.014, z5); bar(0, 500, G, 0.014, z5) end
	do local z6 = zone(6); bar(50, 4000, R, 0.014, z6); bar(-500, 0, G, 0.014, z6) end
	for _i, sg in ipairs({1, -1}) do
		local ra = zone(sg)
		bar(-sg * 4000, sg * 1400, R, 0.014, ra)
		bar(sg * 1500, sg * 2000, G, 0.014, ra)
		mfd_text(sg > 0 and "CLIMB" or "DESCEND", 0, -0.45 * A, MD, MFD_FONT.white, "CenterCenter", {parent_element = ra,
		         element_params = {"TCAS_RA_TXT"}, controllers = {{"parameter_in_range", 0, -0.5, 0.5}}})
	end
	local ptr = mfd_group(X - 0.035, 0, {parent_element = g, element_params = {"TCAS_VV_Y"},
		controllers = {{"move_up_down_using_parameter", 0, SC}}}).name
	mfd_mesh({{0, 0}, {-0.03, 0.015}, {-0.03, -0.015}}, {0, 1, 2}, W, 0, 0, {parent_element = ptr})
end

-- TO Fig 1-224: the rest
do
	local REFP = "TCAS" .. S .. "_REF"
	local function show(p, lo, hi, more)
		local x = {element_params = {p}, controllers = {{"parameter_in_range", 0, lo, hi}}}
		if more then for k, v in pairs(more) do x[k] = v end end
		return x
	end
	local function flag_box(x1, y1, x2, y2, mat, extra)     -- a slashed box (fault flag): one element
		local s = {{x1, y1, x2, y1}, {x2, y1, x2, y2}, {x2, y2, x1, y2}, {x1, y2, x1, y1}}
		local n = math.max(2, math.floor((x2 - x1) / (y2 - y1) + 0.5) + 1)
		for i = 0, n - 1 do s[#s + 1] = {x1 + (x2 - x1) * i / n, y1, x1 + (x2 - x1) * (i + 1) / n, y2} end
		mfd_lines(s, 0.007, mat, extra)
	end
	do
		local g = mfd_group(0, 0, {parent_element = ref, element_params = {"ND_TRK_REL", "ND_TRK_OK", "HUD_HDG_OK", REFP},
			controllers = {{"rotate_using_parameter", 0, -math.rad(1)}, {"parameter_in_range", 1, 0.5, 1.5},
			               {"parameter_in_range", 2, 0.5, 1.5}, {"parameter_in_range", 3, -1.5, 0.5}}}).name
		local y, d = 0.80 - 0.022, 0.022
		mfd_lines({{0, 0.07, 0, y - d}, {0, y + d, -d, y}, {-d, y, 0, y - d}, {0, y - d, d, y}, {d, y, 0, y + d}},
		          LW, MFD_MAT.green, clip(g))
	end
	-- TEST
	mfd_text("TCAS", -0.95, HB + 0.02, SM, MFD_FONT.cyan, "LeftCenter", show("TCAS_MODE", 4.5, 5.5))
	mfd_text("TEST", -0.95, HB - 0.04, SM, MFD_FONT.cyan, "LeftCenter", show("TCAS_MODE", 4.5, 5.5))
	-- RA special annunciations
	for i, t in ipairs({"MONITOR", "MAINTAIN", "ADJUST"}) do
		mfd_text(t, 0, -0.45 * A, MD, MFD_FONT.white, "CenterCenter", show("TCAS_RA_TXT", i - 0.5, i + 0.5))
	end
	for i, pos in ipairs({{-0.62, 0.035}, {-0.62, -0.035}, {0.62, 0.035}, {0.62, -0.035}}) do
		local p = "TCAS_NB" .. i
		for st, font in ipairs({MFD_FONT.amber, MFD_FONT.red}) do
			local c = {p .. "_ON", st - 0.5, st + 0.5}
			mfd_ptext(p .. "_RNG", "%.1f NM", pos[1] - 0.04, -0.45 * A + pos[2], SM, font, "RightCenter", c)
			mfd_ptext(p .. "_ALT", "%+03.0f", pos[1], -0.45 * A + pos[2], SM, font, "LeftCenter", c)
		end
	end
	for _i, sg in ipairs({1, -1}) do
		local X, y0, y1, y2 = 0.88, sg * 0.31, sg * 0.335, sg * 0.36
		local g = mfd_group(0, 0, show("TCAS_DOG", sg - 0.5, sg + 0.5)).name
		mfd_lines({{X - 0.05, y0, X - 0.012, y0}, {X - 0.05, y0, X - 0.05, y1}, {X - 0.012, y0, X - 0.012, y1}},
		          LW, G, {parent_element = g})
		for met, mat in pairs({[0] = R, [1] = G}) do
			mfd_lines({{X - 0.05, y1, X - 0.031, y2}, {X - 0.031, y2, X - 0.012, y1}}, LW, mat,
			          show("TCAS_DOG_MET", met - 0.5, met + 0.5, {parent_element = g}))
		end
	end
end
