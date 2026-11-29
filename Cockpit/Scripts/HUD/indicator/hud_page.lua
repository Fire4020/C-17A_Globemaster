-- C-17A pilot HUD symbology, laid out from a photo of the real HUD in cruise and built the
dofile(LockOn_Options.common_script_path .. "elements_defs.lua")
SetScale(MILLYRADIANS)

local sc      = GetScale()        -- metres per milliradian
local D       = 17.4533           -- milliradians per degree
local MOVE    = sc
local TXT     = 1.0
local GLASS_FX_TOP, GLASS_FX_BOT = 0.68, 1.15   -- half width at the top / bottom edge
local GLASS_FY = 1.150                          -- half height
local GLASS_OX, GLASS_OY = -0.02, -0.07   -- centre offset (+ = right / up)
local GLASS_DZ = 0.004
local SHOW_MASKS = false
                                  -- and print the frame size DCS reports at the centre
local CLIP    = true
local TEST    = false
                                  -- "HUD TEST" text

local S    = 0.72
                                  -- fit this glass; conformal parts (ladder spacing, FPM) aren't
local DL   = (HUD_SIDE == "CP") and 13 or 11
local MAT  = "hud_green"
                                  -- DL to DL + 1 where they overlap the glass (tape contents).
local FONT = "hud_stroke"

local CP    = (HUD_SIDE == "CP")
local P_PWR = CP and "HUD_CP_POWER" or "HUD_POWER"
local P_BRT = CP and "HUD_CP_BRT" or "HUD_BRT"
local function side(n) return (CP and "HUD_CP_" or "HUD_") .. n end
local P_GFPV, P_TAPES_ON, P_RABA, P_ALT_PRI = side("GFPV"), side("TAPES_ON"), side("RABA"), side("ALT_PRI")
local P_FD_VERT, P_FD_LAT, P_WORM_ON, P_DCLT = side("FD_VERT"), side("FD_LAT"), side("WORM_ON"), side("DCLT")

-- helpers
local uid = 0
local function nm(p) uid = uid + 1; return p .. "_" .. uid end

local HUD_BRT_OPACITY = true

local function common(e, parent, params, ctl, level)
	if HUD_BRT_OPACITY then
		local p, c = {}, {}
		for i, v in ipairs(params or {}) do p[i] = v end
		for i, v in ipairs(ctl or {}) do c[i] = v end
		p[#p + 1] = P_BRT
		c[#c + 1] = {"opacity_using_parameter", #p - 1}
		params, ctl = p, c
	end
	e.collimated      = true
	e.additive_alpha  = true
	e.isdraw          = true
	e.z_enabled       = false
	e.use_mipfilter   = true
	if CLIP then
		e.h_clip_relation = h_clip_relations.COMPARE
		e.level           = level or DL
	end
	if params then e.element_params = params end
	if ctl    then e.controllers    = ctl    end
	e.parent_element  = parent
	Add(e)
end

local function group(name, parent, x, y, params, ctl)
	local g = CreateElement "ceSimple"
	g.name       = name
	g.init_pos   = {x * D, y * D, 0}
	g.collimated = true
	if params then g.element_params = params end
	if ctl    then g.controllers    = ctl    end
	if parent then g.parent_element = parent end
	Add(g)
	return name
end

local function lines(parent, segs, level, params, ctl)
	local v, idx = {}, {}
	for _, s in ipairs(segs) do
		v[#v + 1] = {s[1] * D, s[2] * D}
		v[#v + 1] = {s[3] * D, s[4] * D}
		idx[#idx + 1] = #v - 2
		idx[#idx + 1] = #v - 1
	end
	local e = CreateElement "ceSMultiLine"
	e.name     = nm("hud_l")
	e.material = MAT
	e.vertices = v
	e.indices  = idx
	common(e, parent, params, ctl, level)
end

local function dashed(segs, x1, x2, y, dash, gap)       -- horizontal dashed line
	local x = x1
	while x < x2 - 1e-6 do
		segs[#segs + 1] = {x, y, math.min(x + dash, x2), y}
		x = x + dash + gap
	end
end

local function circle(parent, cx, cy, r, level)
	local e = CreateElement "ceSCircle"
	e.name           = nm("hud_c")
	e.material       = MAT
	e.init_pos       = {cx * D, cy * D, 0}
	e.radius         = {r * D, r * D}
	e.arc            = {0, math.pi * 2}
	e.segment        = math.pi * 4 / 64
	e.gap            = math.pi * 4 / 64
	e.segment_detail = 4
	e.dashed         = false
	common(e, parent, nil, nil, level)
end

local function text(parent, x, y, value, size, align, level, live, hide, only)
	local h = size * TXT * D / 0.65 * sc
	local t = CreateElement "ceStringSLine"
	t.name       = nm("hud_t")
	t.material   = FONT
	t.stringdefs = {h, h * 0.55, -h * 0.05, 0}
	t.alignment  = align or "CenterCenter"
	t.init_pos   = {x * D, y * D, 0}
	local params, ctl
	if live then
		params, ctl = {live[1]}, {}
		if hide then ctl[#ctl + 1] = {"parameter_in_range", 0, hide[1], hide[2]} end
		ctl[#ctl + 1] = {"text_using_parameter", 0, 0}
		t.formats = {live[2]}
	else
		t.value = value
		if only then
			params = {only[1]}
			local lo, hi = only[2] - 0.5, only[2] + 0.5
			if only[3] then lo, hi = only[2], only[3] end
			ctl    = {{"parameter_in_range", 0, lo, hi}}
		end
	end
	common(t, parent, params, ctl, level)
end

local function mask(parent, x1, y1, x2, y2, level, collimated, relation)
	if not CLIP then return end
	local m = CreateElement "ceMeshPoly"
	m.name            = nm("hud_mask")
	m.primitivetype   = "triangles"
	m.vertices        = {{x1, y1}, {x1, y2}, {x2, y2}, {x2, y1}}
	m.indices         = {0, 1, 2, 0, 2, 3}
	m.material        = MAT
	m.isvisible       = SHOW_MASKS
	if SHOW_MASKS then m.material = "hud_mask_dbg" end
	m.isdraw          = true
	m.change_opacity  = false
	m.collimated      = collimated
	m.z_enabled       = not collimated
	m.h_clip_relation = relation or h_clip_relations.REWRITE_LEVEL
	m.level           = level
	m.parent_element  = parent
	Add(m)
end

-- root + clip areas
local CON_C = {0.550194, -0.007649, -0.014041}
local CON_R = {0.550194, -0.074163, -0.014042}   -- HUD_LEFT_Right
local CON_B = {0.635077, -0.007649, -0.100259}   -- HUD_LEFT_Bottom
if CP then
	if type(HUD_CP_CON) == "table" and #HUD_CP_CON == 3 then
		CON_C, CON_R, CON_B = HUD_CP_CON[1], HUD_CP_CON[2], HUD_CP_CON[3]
	else
		local shift = tonumber(HUD_CP_SHIFT) or 1.06
		local function m(v) return {v[1], v[2] - shift, v[3]} end
		CON_C, CON_R, CON_B = m(CON_C), m(CON_R), m(CON_B)
	end
end
do
	local function add3(a, b, k) return {a[1] + b[1] * k, a[2] + b[2] * k, a[3] + b[3] * k} end
	local rgt = {CON_R[1] - CON_C[1], CON_R[2] - CON_C[2], CON_R[3] - CON_C[3]}   -- centre -> right edge
	local up  = {CON_C[1] - CON_B[1], CON_C[2] - CON_B[2], CON_C[3] - CON_B[3]}   -- bottom edge -> centre
	local c   = add3(add3(CON_C, rgt, GLASS_OX), up, GLASS_OY)
	local n = {rgt[2] * up[3] - rgt[3] * up[2], rgt[3] * up[1] - rgt[1] * up[3], rgt[1] * up[2] - rgt[2] * up[1]}
	local nl = math.sqrt(n[1] ^ 2 + n[2] ^ 2 + n[3] ^ 2)
	if n[1] > 0 then nl = -nl end                       -- point it aft, at the pilot
	c = add3(c, n, GLASS_DZ / nl)
	local corners = {
		add3(add3(c, rgt, -GLASS_FX_TOP), up,  GLASS_FY),     -- top left
		add3(add3(c, rgt,  GLASS_FX_TOP), up,  GLASS_FY),     -- top right
		add3(add3(c, rgt,  GLASS_FX_BOT), up, -GLASS_FY),     -- bottom right
		add3(add3(c, rgt, -GLASS_FX_BOT), up, -GLASS_FY),     -- bottom left
	}
	local v = {}
	for i, p in ipairs(corners) do v[i] = {-p[2] / sc, p[3] / sc, p[1] / sc} end   -- like from3dsMaxVertex
	local g = CreateElement "ceMeshPoly"
	g.name            = "hud_glass_mask"
	g.primitivetype   = "triangles"
	g.vertices        = v
	g.indices         = {0, 1, 2, 0, 2, 3, 0, 2, 1, 0, 3, 2}   -- both faces (a mirrored box turns round)
	g.material        = SHOW_MASKS and "hud_mask_dbg" or MAT
	g.isvisible       = SHOW_MASKS
	g.isdraw          = true
	g.change_opacity  = false
	g.collimated      = false
	g.z_enabled       = true
	                              -- hides the box, so symbols are clipped by them too
	g.h_clip_relation = h_clip_relations.REWRITE_LEVEL
	g.level           = DL
	g.controllers     = {{"set_origin_to_cockpit_shape"}, {"parameter_in_range", 0, 0.5, 1.5}}
	g.element_params  = {P_PWR}
	Add(g)
end

local ROOT = group("hud_root", nil, 0, 0, {P_PWR}, {{"parameter_in_range", 0, 0.5, 1.5}})

-- layout (degrees)
local TAPE_Y = -1.0 * S           -- tape pointer height
local TAPE_H =  3.5 * S           -- half height of the tape windows
local SPD_X  = -6.8 * S
local ALT_X  =  6.7 * S
local HDG_Y  = -8.6
local HDG_W  =  6.4 * S           -- half width of the heading window

local function win(x1, y1, x2, y2)
	mask(ROOT, x1 * D, y1 * D, x2 * D, y2 * D, DL, true, h_clip_relations.INCREASE_IF_LEVEL)
end
win(SPD_X - 1.6, TAPE_Y + TAPE_H, SPD_X + 0.05, TAPE_Y - TAPE_H)
win(ALT_X - 0.05, TAPE_Y + TAPE_H, ALT_X + 2.0, TAPE_Y - TAPE_H)
win(-HDG_W, HDG_Y + 0.15, HDG_W, HDG_Y - 1.6)
local TL = DL + 1                 -- tape contents clip level

-- test pattern
if TEST then
	lines(ROOT, {{-4, 0, 4, 0}, {0, -4, 0, 4}})
	circle(ROOT, 0, 0, 2)
	text(ROOT, 0, 3, "HUD TEST", 0.8, "CenterCenter")
end

-- aircraft reference (gull wing)
lines(ROOT, {
	{-1.3 * S, 0, -0.55 * S, 0}, {-0.55 * S, 0, -0.3 * S, -0.35 * S}, {-0.3 * S, -0.35 * S, 0, 0},
	{ 1.3 * S, 0,  0.55 * S, 0}, { 0.55 * S, 0,  0.3 * S, -0.35 * S}, { 0.3 * S, -0.35 * S, 0, 0},
})

-- pitch ladder + horizon
local ATT_OK = {"parameter_in_range", 1, 0.5, 1.5}
local LAD_R = group("hud_ladder_roll", ROOT, 0, 0, {"HUD_ROLL", "HUD_ATT_OK"}, {{"rotate_using_parameter", 0, 1}, ATT_OK})
local LAD_P = group("hud_ladder_pitch", LAD_R, 0, 0, {"HUD_PITCH"}, {{"move_up_down_using_parameter", 0, -D * MOVE}})
local RI, RO = 1.8 * S, 4.9 * S   -- rung inner / outer end
local LADDER_FOV = 6.2            -- deg above / below the boresight
local function fov(a) return {"HUD_PITCH"}, {{"parameter_in_range", 0, a - LADDER_FOV, a + LADDER_FOV}} end
local fp, fc = fov(0)
lines(LAD_P, {{-5.9 * S, 0, -RI, 0}, {RI, 0, 5.9 * S, 0}}, nil, fp, fc)   -- horizon
for a = -30, 30, 5 do
	if a ~= 0 then
		local segs = {}
		local tab = (a > 0) and -0.35 * S or 0.35 * S
		if a > 0 then
			segs[#segs + 1] = {-RO, a, -RI, a}
			segs[#segs + 1] = { RI, a,  RO, a}
		else
			dashed(segs, -RO, -RI, a, 0.45 * S, 0.3 * S)
			dashed(segs,  RI,  RO, a, 0.45 * S, 0.3 * S)
		end
		segs[#segs + 1] = {-RO, a, -RO, a + tab}
		segs[#segs + 1] = { RO, a,  RO, a + tab}
		local rp, rc = fov(a)
		lines(LAD_P, segs, nil, rp, rc)
		local s = tostring(math.abs(a))
		local only = {"HUD_PITCH", a - LADDER_FOV, a + LADDER_FOV}
		text(LAD_P, -RO - 0.25, a + tab * 0.5, s, 0.36, "RightCenter", nil, nil, nil, only)
		text(LAD_P,  RO + 0.25, a + tab * 0.5, s, 0.36, "LeftCenter",  nil, nil, nil, only)
	end
end

do
	local g = group("hud_api", LAD_P, 0, 0, {"AFCS_APPR_PATH", "HUD_API_ON"},
	                {{"move_up_down_using_parameter", 0, -D * MOVE}, {"parameter_in_range", 1, 0.5, 1.5}})
	lines(g, {{-3.6 * S, 0, -1.0 * S, 0}, {1.0 * S, 0, 3.6 * S, 0}})
end
for _i, dk in ipairs({0, 2, 5}) do
	lines(LAD_P, {{-3.2 * S, dk, -1.6 * S, dk}, {1.6 * S, dk, 3.2 * S, dk}}, nil,
	      {"HUD_AD_DECK_ON", "AD_DECK"}, {{"parameter_in_range", 0, 0.5, 1.5}, {"parameter_in_range", 1, dk - 0.5, dk + 0.5}})
end

-- airdrop (A/D mode)
do
	local ip = group("hud_ad_ip", ROOT, 0, 0, {"HUD_AD_IP_X", "HUD_AD_IP_Y", "HUD_AD_IP_ON"},
		{{"move_left_right_using_parameter", 0, D * MOVE}, {"move_up_down_using_parameter", 1, D * MOVE},
		 {"parameter_in_range", 2, 0.5, 1.5}})
	local q = 0.35
	lines(ip, {{-q, -q, q, -q}, {q, -q, q, q}, {q, q, -q, q}, {-q, q, -q, -q}})
	local cp = group("hud_ad_carp", ROOT, 0, 0, {"HUD_AD_CARP_X", "HUD_AD_CARP_Y", "HUD_AD_CARP_ON"},
		{{"move_left_right_using_parameter", 0, D * MOVE}, {"move_up_down_using_parameter", 1, D * MOVE},
		 {"parameter_in_range", 2, 0.5, 1.5}})
	lines(cp, {{-0.4, -0.3, 0.4, -0.3}, {0.4, -0.3, 0, 0.4}, {0, 0.4, -0.4, -0.3}})
	local tk = group("hud_ad_trk", ROOT, 0, 0, {"HUD_AD_TRK_X", "HUD_AD_TRK_Y", "HUD_AD_TRK_ROT", "HUD_AD_TRK_ON"},
		{{"move_left_right_using_parameter", 0, D * MOVE}, {"move_up_down_using_parameter", 1, D * MOVE},
		 {"rotate_using_parameter", 2, 1}, {"parameter_in_range", 3, 0.5, 1.5}})
	lines(tk, {{0, 0, 30, 0}})
	local dg = group("hud_ad_data", ROOT, 0, 0, {"HUD_AD_DATA"}, {{"parameter_in_range", 0, 0.5, 1.5}})
	local X, Y1, Y2, Y3, H = 6.9, -5.4, -6.0, -6.6, 0.32
	text(dg, X, Y1, "MC", H, "RightCenter", DL, nil, nil, {"HUD_AD_TGO", 60.5, 1e6})
	text(dg, X, Y1, "T 1M00", H, "RightCenter", DL, nil, nil, {"HUD_AD_TGO", 59.5, 60.5})
	text(dg, X, Y1, nil, H, "RightCenter", DL, {"HUD_AD_TGO", "T 0M%02.0f"}, {-1, 59.5})
	for _i, m in ipairs({{-0.5, 0.5, "S %.0f"}, {0.5, 1.5, "L %.0f"}}) do
		local g = group(nm("hud_ad_al"), dg, 0, 0, {"AD_ALONG_L"}, {{"parameter_in_range", 0, m[1], m[2]}})
		text(g, X, Y2, nil, H, "RightCenter", DL, {"AD_ALONG_YD", m[3]})
	end
	for _i, m in ipairs({{-0.5, 0.5, "LT %.0f"}, {0.5, 1.5, "RT %.0f"}}) do
		local g = group(nm("hud_ad_lt"), dg, 0, 0, {"AD_LAT_R"}, {{"parameter_in_range", 0, m[1], m[2]}})
		text(g, X, Y3, nil, H, "RightCenter", DL, {"AD_LAT_YD", m[3]})
	end
end

-- flight path marker
local FPM = group("hud_fpm", ROOT, 0, 0, {"HUD_FPM_X", "HUD_FPM_Y", "HUD_HDG_OK", "HUD_FPM_VIS"},
	{{"move_left_right_using_parameter", 0, D * MOVE}, {"move_up_down_using_parameter", 1, D * MOVE},
	 {"parameter_in_range", 2, 0.5, 1.5}, {"parameter_in_range", 3, 0.5, 1.5}})
circle(FPM, 0, 0, 0.4 * S)
lines(FPM, {{-1.2 * S, 0, -0.4 * S, 0}, {0.4 * S, 0, 1.2 * S, 0}, {0, 0.4 * S, 0, 0.9 * S}})
do
	local thr = math.max(2, 1.75 * 2.4 * S)
	local G = group("hud_gfpv", ROOT, 0, 0, {"HUD_FPM_Y", "HUD_FPV_ON", "HUD_HDG_OK", P_GFPV},
		{{"move_up_down_using_parameter", 0, D * MOVE}, {"parameter_in_range", 1, 0.5, 1.5},
		 {"parameter_in_range", 2, 0.5, 1.5}, {"parameter_in_range", 3, 0.5, 1.5}})
	for _i, r in ipairs({{-99, -thr}, {thr, 99}}) do
		local side = group(nm("hud_gfpv_s"), G, 0, 0, {"HUD_FPM_X"}, {{"parameter_in_range", 0, r[1], r[2]}})
		local segs, N = {}, 12
		for k = 0, N - 1, 2 do
			local a1, a2 = 2 * math.pi * k / N, 2 * math.pi * (k + 1) / N
			segs[#segs + 1] = {0.4 * S * math.cos(a1), 0.4 * S * math.sin(a1), 0.4 * S * math.cos(a2), 0.4 * S * math.sin(a2)}
		end
		lines(side, segs)
	end
end

-- roll scale (top)
do
	local TOP = 4.3 * S
	local RR  = 5.0 * S
	local RC  = TOP - RR
	local segs = {}
	for _, a in ipairs({-30, -20, -10, 10, 20, 30}) do
		local r = math.rad(a)
		local len = (math.abs(a) == 30) and 0.55 * S or 0.3 * S
		local sx, sy = math.sin(r), math.cos(r)
		segs[#segs + 1] = {RR * sx, RC + RR * sy, (RR + len) * sx, RC + (RR + len) * sy}
	end
	local w, h = 0.3 * S, 0.55 * S
	segs[#segs + 1] = {0, TOP + 0.02, -w, TOP + h}               -- fixed index (points down)
	segs[#segs + 1] = {0, TOP + 0.02,  w, TOP + h}
	segs[#segs + 1] = {-w, TOP + h, w, TOP + h}
	lines(ROOT, segs)
	local PTR = group("hud_roll_ptr", ROOT, 0, RC, {"HUD_ROLL", "HUD_ATT_OK"}, {{"rotate_using_parameter", 0, 1}, ATT_OK})
	lines(PTR, {{0, RR - 0.02, -w, RR - h}, {0, RR - 0.02, w, RR - h}, {-w, RR - h, w, RR - h}})
end

-- vector tapes
local TAPE_TXT = 0.34             -- label size (deg)
local function vtape(name, x0, y0, params, vertical, sign, kmin, kmax, unit, nminor,
                     tick_dir, label_off, label_align, fmt, hide, gate)
	local axis = vertical and "move_up_down_using_parameter" or "move_left_right_using_parameter"
	local gp, gc = {params .. "_FRAC"}, {{axis, 0, -sign * unit * D * MOVE}}
	if gate then gp[2] = gate; gc[2] = {"parameter_in_range", 1, 0.5, 1.5} end
	local G = group(name, ROOT, x0, y0, gp, gc)
	local segs = {}
	for k = kmin, kmax do
		local p = sign * k * unit
		for j = 0, nminor - 1 do
			local q = p + sign * j * unit / nminor
			local len = (j == 0) and 0.32 or 0.16
			if vertical then segs[#segs + 1] = {0, q, tick_dir * len, q}
			else             segs[#segs + 1] = {q, 0, q, tick_dir * len} end
		end
	end
	lines(G, segs, TL)
	for k = kmin, kmax do
		local p = sign * k * unit
		local lx, ly
		if vertical then lx, ly = label_off, p else lx, ly = p, label_off end
		text(G, lx, ly, nil, TAPE_TXT, label_align, TL, {params .. "_L" .. k, fmt}, hide)
	end
end

vtape("hud_spd", SPD_X, TAPE_Y, "HUD_SPD", true, -1, -3, 3, 1.25, 5, -1, -0.55, "RightCenter", "%.0f", {0, 2000}, P_TAPES_ON)
vtape("hud_alt", ALT_X, TAPE_Y, "HUD_ALT", true, 1, -3, 3, 1.25, 5, 1, 0.55, "LeftCenter", "%.0f", {-2000, 99999}, P_TAPES_ON)
do
	local ptr = group("hud_tape_ptrs", ROOT, 0, 0, {P_TAPES_ON}, {{"parameter_in_range", 0, 0.5, 1.5}})
	circle(ptr, SPD_X + 0.35, TAPE_Y, 0.25)                      -- pointers
	circle(ptr, ALT_X - 0.35, TAPE_Y, 0.25)
end
vtape("hud_hdg", 0, HDG_Y, "HUD_HDG", false, 1, -4, 4, 1.8, 2, -1, -0.75, "CenterCenter", "%02.0f", nil, "HUD_HDG_OK")
text(ROOT, 0, HDG_Y - 0.75, "HDG", 0.40, "CenterCenter", DL, nil, nil, {"HUD_HDG_OK", 0})
text(ROOT, 0, 2.2, "ATT", 0.45, "CenterCenter", DL, nil, nil, {"HUD_ATT_OK", 0})
text(ROOT, 0, -3.2, "DO NOT TAXI", 0.45, "CenterCenter", DL, nil, nil, {"HUD_NO_TAXI", 1})
do
	local y = HDG_Y + 0.12                                         -- index (points down)
	lines(ROOT, {{0, y, -0.25, y + 0.45}, {0, y, 0.25, y + 0.45}, {-0.25, y + 0.45, 0.25, y + 0.45}})
end

-- digital readouts
text(ROOT, -1.6, -0.6, nil, 0.42, "RightCenter", DL, {"HUD_IAS", "%.0f"})
for _i, m in ipairs({{-0.5, 0.5, "%.0f"}, {0.5, 1.5, "%.0fR"}}) do
	local g = group(nm("hud_alt_pri"), ROOT, 0, 0, {P_RABA}, {{"parameter_in_range", 0, m[1], m[2]}})
	text(g, 1.25, -0.6, nil, 0.42, "LeftCenter", DL, {P_ALT_PRI, m[3]})
end
text(ROOT, 0, 2.15, "APPR", 0.36, "CenterCenter", DL, nil, nil, {"AFCS_APPR", 1})
text(ROOT, 0, 2.15, "A/D", 0.36, "CenterCenter", DL, nil, nil, {"AFCS_AD", 1})
text(ROOT, 0, 2.15, "TOGA", 0.36, "CenterCenter", DL, nil, nil, {"AFCS_TOGA", 1})
text(ROOT,  2.3, -1.25, nil, 0.36, "LeftCenter",  DL, {"HUD_VS",  "%.0f"})
-- MC figure of merit (item 10, HUD only): approach / airdrop modes
text(ROOT, -6.9, -6.1, "FOM 1", 0.36, "LeftCenter", DL, nil, nil, {"HUD_FOM_ON", 1})
text(ROOT, -6.9, -6.8, nil, 0.36, "LeftCenter", DL, {"HUD_MACH1000", "M.%03.0f"}, {399.5, 999})   -- TO: from .400

-- autopilot mode boxes (1, 3, 8)
local SPD_MODES  = {"SPD HOLD", "MACH HOLD", "SPD NAV", "EPR", "THR CLB", "THR IDLE", "TOGA"}
local VERT_MODES = {"ALT HOLD", "ALT CAP", "VERT SPD", "VNAV", "GS", "SPD", "ALT SEL", "TOGA"}
local LAT_MODES  = {"ROLL", "HDG HOLD", "LNAV", "LOC", "TOGA", "VOR 1", "VOR 2", "TACAN"}
local BOX_W, BOX_H = 2.45, 0.55          -- deg: box width, height of ONE row
local function mode_box(cx, cy, list, p_active, p_armed)
	local x1, x2 = cx - BOX_W / 2, cx + BOX_W / 2
	local y0, y1, y2 = cy + BOX_H, cy, cy - BOX_H
	lines(ROOT, {{x1, y0, x2, y0}, {x1, y2, x2, y2}, {x1, y0, x1, y2}, {x2, y0, x2, y2},
	             {x1, y1, x2, y1}})                                       -- two rows
	for i, m in ipairs(list) do
		text(ROOT, cx, cy + BOX_H / 2, m, 0.34, "CenterCenter", DL, nil, nil, {p_active, i})
		text(ROOT, cx, cy - BOX_H / 2, m, 0.30, "CenterCenter", DL, nil, nil, {p_armed, i})
	end
end
mode_box(-5.2, 3.0, SPD_MODES,  "HUD_SPD_MODE",  "HUD_SPD_ARM")
mode_box( 5.2, 3.0, VERT_MODES, "HUD_VERT_MODE", "HUD_VERT_ARM")
mode_box(-5.6, HDG_Y + 0.85, LAT_MODES, "HUD_LAT_MODE", "HUD_LAT_ARM")

-- vertical speed scale (6)
do
	local X = ALT_X - 0.9            -- clear of the vertical speed readout
	for _, k in ipairs({-2, -1, 1, 2}) do circle(ROOT, X, TAPE_Y + k * 0.92, 0.12) end
	local V = group("hud_vs_ptr", ROOT, X, TAPE_Y, {"HUD_VS_PTR"}, {{"move_up_down_using_parameter", 0, D * MOVE}})
	local r = 0.22
	lines(V, {{-r, 0, 0, r}, {0, r, r, 0}, {r, 0, 0, -r}, {0, -r, -r, 0}})
end

-- selected heading bug (9)
do
	local B = group("hud_hdg_bug", ROOT, 0, HDG_Y, {"HUD_HDG_BUG", "HUD_HDG_OK"},
		{{"move_left_right_using_parameter", 0, D * MOVE}, {"parameter_in_range", 1, 0.5, 1.5}})
	local w, h = 0.28, 0.32
	lines(B, {{-w, 0.04, -w, -h}, {-w, -h, w, -h}, {w, -h, w, 0.04}, {-w * 0.4, 0.04, w * 0.4, 0.04}}, TL)
end

-- flight director / LNAV
do
	local F = group("hud_fd", ROOT, 0, 0, {"HUD_FPM_X", "HUD_FPM_Y", "HUD_HDG_OK"},
		{{"move_left_right_using_parameter", 0, D * MOVE}, {"move_up_down_using_parameter", 1, D * MOVE},
		 {"parameter_in_range", 2, 0.5, 1.5}})
	local L = 1.7 * S
	local pb = group("hud_fd_p", F, 0, 0, {"HUD_FD_PITCH", P_FD_VERT},
		{{"move_up_down_using_parameter", 0, D * MOVE}, {"parameter_in_range", 1, 0.5, 1.5}})
	lines(pb, {{-L, 0, L, 0}})
	local rb = group("hud_fd_r", F, 0, 0, {"HUD_FD_ROLL", P_FD_LAT},
		{{"move_left_right_using_parameter", 0, D * MOVE}, {"parameter_in_range", 1, 0.5, 1.5}})
	lines(rb, {{0, -L, 0, L}})
	local WMAX, N = 1.0, 8
	local st = WMAX / N
	local wo = group("hud_worm", F, 0, 0, {P_WORM_ON}, {{"parameter_in_range", 0, 0.5, 1.5}})
	for side, x0 in ipairs({-0.8 * S, 0.8 * S}) do
		local sg = group(nm("hud_worm_s"), wo, 0, 0, {"HUD_WORM_SIDE"}, {{"parameter_in_range", 0, side - 1.5, side - 0.5}})
		for k = 1, N do
			for _i, dir in ipairs({1, -1}) do
				local y1, y2 = dir * (k - 1) * st, dir * k * st
				local lo, hi = (dir > 0) and (k / N - 0.001) or -99, (dir > 0) and 99 or (-k / N + 0.001)
				lines(sg, {{x0 - 0.07 * S, y1, x0 - 0.07 * S, y2}, {x0 + 0.07 * S, y1, x0 + 0.07 * S, y2}},
				      nil, {"HUD_WORM"}, {{"parameter_in_range", 0, lo, hi}})
			end
		end
	end
end
do
	local B = group("hud_dtk_bug", ROOT, 0, HDG_Y, {"HUD_DTK_BUG", "HUD_HDG_OK", "FMS_XTK_OK"},
		{{"move_left_right_using_parameter", 0, D * MOVE}, {"parameter_in_range", 1, 0.5, 1.5},
		 {"parameter_in_range", 2, 0.5, 1.5}})
	local r = 0.2
	lines(B, {{0, 0.1, -r, 0.1 + r}, {-r, 0.1 + r, 0, 0.1 + 2 * r}, {0, 0.1 + 2 * r, r, 0.1 + r}, {r, 0.1 + r, 0, 0.1}}, TL)
end
do
	local g = group("hud_dtg", ROOT, 0, 0, {P_DCLT}, {{"parameter_in_range", 0, -0.5, 1.5}})
	text(g, 5.6, HDG_Y + 0.85, nil, 0.32, "CenterCenter", DL, {"FMS_DTG", "%.1f NM"}, {0.01, 99999})
end
