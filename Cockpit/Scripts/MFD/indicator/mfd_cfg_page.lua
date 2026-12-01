dofile(LockOn_Options.common_script_path .. "elements_defs.lua")
MFD_PREFIX  = "mfd_cfg"
MFD_PAGE_ID = 4
dofile(LockOn_Options.script_path .. "MFD/indicator/mfd_common.lua")
local YS = 1.09
local _mesh, _text, _group = mfd_mesh, mfd_text, mfd_group
local stretched = {}
local function stretch_ctl(extra)
	if not extra or not extra.controllers or stretched[extra.controllers] then return end
	stretched[extra.controllers] = true
	for _i, c in ipairs(extra.controllers) do
		if c[1] == "move_up_down_using_parameter" then c[3] = c[3] * YS end
	end
end
mfd_mesh = function(v, idx, mat, x, y, extra)
	local v2 = {}
	for i, q in ipairs(v) do v2[i] = {q[1], q[2] * YS} end
	stretch_ctl(extra)
	return _mesh(v2, idx, mat, x, (y or 0) * YS, extra)
end
mfd_text = function(str, x, y, def, font, align, extra)
	stretch_ctl(extra)
	return _text(str, x, y * YS, def, font, align, extra)
end
mfd_group = function(x, y, extra)
	stretch_ctl(extra)
	return _group(x, (y or 0) * YS, extra)
end

local SC = MFD_SC

local LW  = 0.008
local SM  = mfd_textdef(0.034)            -- small labels / scale numbers
local LBL = mfd_textdef(0.040)            -- FLAPS / INDEX / SLATS / BRAKE TEMP
local VAL = mfd_textdef(0.046)            -- brake temperatures
local W, G, GR, CY = MFD_MAT.white, MFD_FONT.white, MFD_FONT.green, MFD_FONT.cyan
local HW = "mfd_line_halfwhite"
local GRN = MFD_MAT.green

-- deflection directions (flip one if a panel moves the wrong way)
local AIL_SIGN, ELEV_SIGN, RUD_SIGN = 1, 1, 1

local function deg_label(s, x, y, caps, font)
	local pitch = caps / 0.625 / 2 + 0.12 * caps
	local w = #s * pitch
	mfd_text(s, x, y, mfd_textdef(caps), font)
	local xo = x - w / 2 + (#s - 1.5) * pitch
	mfd_text("o", xo + 0.25 * pitch, y + 0.35 * caps, mfd_textdef(caps * 0.45), font)
end
local function quad(v, idx, x1, y1, x2, y2)       -- add a rectangle to a mesh's lists
	local b = #v
	v[b + 1] = {x1, y1}; v[b + 2] = {x1, y2}; v[b + 3] = {x2, y2}; v[b + 4] = {x2, y1}
	for _, k in ipairs({0, 1, 2, 0, 2, 3}) do idx[#idx + 1] = b + k end
end
local function rects(list, mat, extra)             -- several rectangles as one element
	local v, idx = {}, {}
	for _, r in ipairs(list) do quad(v, idx, r[1], r[2], r[3], r[4]) end
	return mfd_mesh(v, idx, mat, 0, 0, extra)
end
local function when(param, lo, hi) return {element_params = {param}, controllers = {{"parameter_in_range", 0, lo, hi}}} end

-- aircraft from behind
local WY   = 0.05
local WT   = 0.76                            -- wing tip x
local TY, TS = 0.53, 0.32                    -- horizontal stabilizer: y, half span
local MAXD = 0.10                            -- full deflection (units)
-- surface spans (x, each side)
local SPL = {0.14, 0.52}                     -- spoilers / flaps (inboard)
local AIL = {0.56, 0.70}                     -- ailerons
local ELV = {{0.03, 0.15}, {0.17, 0.29}}     -- elevators: inboard / outboard panel
local RUD = {{0.19, 0.29}, {0.31, 0.41}}
                                             -- spoiler area (a full-left rudder bar reached into it)
do
	local s = {}
	local h = 0.012                                       -- half thickness of wing / tail lines
	for _, k in ipairs({-1, 1}) do
		-- wing: top and bottom lines, the tip turned up
		s[#s + 1] = {k * h, WY + h, k * (WT - 0.06), WY + h}
		s[#s + 1] = {k * (WT - 0.06), WY + h, k * WT, WY + h + 0.035}
		s[#s + 1] = {k * 0.13, WY - h, k * (WT - 0.06), WY - h}
		s[#s + 1] = {k * (WT - 0.06), WY - h, k * (WT + 0.012), WY - h + 0.035}
		s[#s + 1] = {k * WT, WY + h + 0.035, k * (WT + 0.012), WY - h + 0.035}
		-- stabilizer with turned-down tips, fin
		s[#s + 1] = {k * h, TY + h, k * TS, TY + h}
		s[#s + 1] = {k * h, TY - h, k * (TS - 0.012), TY - h}
		s[#s + 1] = {k * TS, TY + h, k * TS, TY - h - 0.025}
		s[#s + 1] = {k * (TS - 0.012), TY - h, k * (TS - 0.012), TY - h - 0.025}
		s[#s + 1] = {k * h, WY + h, k * h, TY - h}
	end
	s[#s + 1] = {-h, TY + h, h, TY + h}
	-- the U of the fuselage underside
	local n, r, d = 10, 0.13, 0.15
	local px, py
	for i = 0, n do
		local a = math.pi * i / n
		local x, y = -r * math.cos(a), WY - h - d * math.sin(a)
		if px then s[#s + 1] = {px, py, x, y} end
		px, py = x, y
	end
	mfd_lines(s, LW, HW)
end

local LA, LB = 2, 3            -- wing: spoilers, flaps, ailerons
local EA, EB = 4, 5            -- elevators
local RA, RB = 6, 7            -- rudder
local function clip(level, extra)
	local x = {h_clip_relation = h_clip_relations.COMPARE, level = level}
	if extra then for k, v in pairs(extra) do x[k] = v end end
	return x
end
rects({{-1, -0.95, 1, 0.95}}, W, {isvisible = false, isdraw = true, h_clip_relation = h_clip_relations.REWRITE_LEVEL, level = 9})
do
	local A, B, EAl, EBl, RAl, RBl = {}, {}, {}, {}, {}, {}
	for _, k in ipairs({-1, 1}) do
		local function sp(r, y1, y2, t) local a, b = k * r[1], k * r[2]; t[#t + 1] = {math.min(a, b), y1, math.max(a, b), y2} end
		sp(SPL, WY + 0.012, WY + 0.012 + MAXD + 0.01, A)        -- spoilers up
		sp(SPL, WY - 0.012 - 0.13, WY - 0.012, B)              -- flaps down
		sp(AIL, WY + 0.012, WY + 0.012 + MAXD + 0.01, A)        -- ailerons up / down
		sp(AIL, WY - 0.012 - MAXD - 0.01, WY - 0.012, B)
		for _i, e in ipairs(ELV) do
			sp(e, TY + 0.012, TY + 0.012 + MAXD + 0.01, EAl)    -- elevators up / down
			sp(e, TY - 0.012 - MAXD - 0.01, TY - 0.012, EBl)
		end
	end
	for _i, r in ipairs(RUD) do
		RAl[#RAl + 1] = {0.012, r[1], 0.012 + MAXD + 0.01, r[2]}    -- rudder right / left of the fin
		RBl[#RBl + 1] = {-0.012 - MAXD - 0.01, r[1], -0.012, r[2]}
	end
	for lvl, list in pairs({[LA] = A, [LB] = B, [EA] = EAl, [EB] = EBl, [RA] = RAl, [RB] = RBl}) do
		rects(list, W, {isvisible = false, isdraw = true, h_clip_relation = h_clip_relations.REWRITE_LEVEL, level = lvl})
	end
end

local function panel(spans, hinge, horiz, side, param, gain, level)
	local L = math.abs(gain) + 0.01
	local list = {}
	for _, sp in ipairs(spans) do
		if horiz then list[#list + 1] = {(side > 0) and hinge - L or hinge, sp[1], (side > 0) and hinge or hinge + L, sp[2]}
		else list[#list + 1] = {sp[1], (side > 0) and hinge - L or hinge, sp[2], (side > 0) and hinge or hinge + L} end
	end
	local ctl = horiz and "move_left_right_using_parameter" or "move_up_down_using_parameter"
	rects(list, GRN, clip(level, {element_params = {param}, controllers = {{ctl, 0, gain * SC}}}))
end
local function both(r) return {{-r[2], -r[1]}, {r[1], r[2]}} end
-- spoilers (up) and flaps (down), both wings
panel(both(SPL), WY + 0.012, false, 1, "SPOILERS_POS", MAXD, LA)
panel(both(SPL), WY - 0.012, false, -1, "FLAPS_POS", -0.12, LB)
-- ailerons: right wing up with + roll, left wing down
for _, k in ipairs({-1, 1}) do
	local sp = (k < 0) and {{-AIL[2], -AIL[1]}} or {{AIL[1], AIL[2]}}
	local g = k * AIL_SIGN * MAXD
	panel(sp, WY + 0.012, false, 1, "CTRL_AILERON", g, LA)
	panel(sp, WY - 0.012, false, -1, "CTRL_AILERON", g, LB)
end
local elv = {}
for _i, e in ipairs(ELV) do for _j, b in ipairs(both(e)) do elv[#elv + 1] = b end end
panel(elv, TY + 0.012, false, 1, "CTRL_ELEVATOR", ELEV_SIGN * MAXD, EA)
panel(elv, TY - 0.012, false, -1, "CTRL_ELEVATOR", ELEV_SIGN * MAXD, EB)
panel(RUD, 0.012, true, 1, "CTRL_RUDDER", RUD_SIGN * MAXD, RA)
panel(RUD, -0.012, true, -1, "CTRL_RUDDER", RUD_SIGN * MAXD, RB)

local function bracket(x, y0, dir, horiz, param, lo, hi, out)
	out = out or 1                 -- -1: ticks point the other way
	local s = {}
	local function seg(a1, b1, a2, b2)
		if horiz then s[#s + 1] = {b1, a1, b2, a2} else s[#s + 1] = {a1, b1, a2, b2} end
	end
	seg(x, y0, x, y0 + dir * MAXD)
	for i = 1, 4 do local y = y0 + dir * MAXD * i / 4; seg(x, y, x + out * ((i % 2 == 0) and 0.018 or 0.010), y) end
	mfd_lines(s, LW * 0.8, HW, when(param, lo, hi))
end
for _, k in ipairs({-1, 1}) do
	local bx = k * (AIL[2] + 0.025)
	local up = k * AIL_SIGN
	bracket(bx, WY + 0.012, 1, false, "CTRL_AILERON", up > 0 and 0.02 or -9, up > 0 and 9 or -0.02)
	bracket(bx, WY - 0.012, -1, false, "CTRL_AILERON", up > 0 and -9 or 0.02, up > 0 and -0.02 or 9)
end
bracket(-(TS + 0.03), TY + 0.012, 1, false, "CTRL_ELEVATOR", ELEV_SIGN > 0 and 0.02 or -9, ELEV_SIGN > 0 and 9 or -0.02, -1)
bracket(-(TS + 0.03), TY - 0.012, -1, false, "CTRL_ELEVATOR", ELEV_SIGN > 0 and -9 or 0.02, ELEV_SIGN > 0 and -0.02 or 9, -1)
bracket(RUD[1][1] - 0.025, 0.012, 1, true, "CTRL_RUDDER", RUD_SIGN > 0 and 0.02 or -9, RUD_SIGN > 0 and 9 or -0.02)
bracket(RUD[1][1] - 0.025, -0.012, -1, true, "CTRL_RUDDER", RUD_SIGN > 0 and -9 or 0.02, RUD_SIGN > 0 and -0.02 or 9)
bracket(SPL[2] + 0.015, WY + 0.012, 1, false, "SPOILERS_POS", 0.02, 9)
bracket(-(SPL[2] + 0.015), WY - 0.012, -1, false, "FLAPS_POS", 0.02, 9)

-- spoiler mode, cyan, over the spoiler panels on both sides
for i, m in ipairs({"GND", "SPD BR", "DLC"}) do
	for _, x in ipairs({-0.32, 0.32}) do
		mfd_text(m, x, WY + 0.17, SM, CY, "CenterCenter", when("SPOILER_MODE", i - 0.5, i + 0.5))
	end
end

-- trim
local function pointer(verts, param, gain, horiz)
	mfd_mesh(verts, {0, 1, 2}, GRN, 0, 0, {element_params = {param},
		controllers = {{horiz and "move_left_right_using_parameter" or "move_up_down_using_parameter", 0, gain * SC}}})
end
do
	local X, Y, H = 0, 0.69, 0.09
	mfd_text("RUD TRIM", X, Y + 0.11, SM, G)
	local s = {{X - H, Y, X + H, Y}}
	for i = -2, 2 do s[#s + 1] = {X + i * H / 2, Y, X + i * H / 2, Y - 0.025} end
	mfd_lines(s, LW, W)
	mfd_text("NL", X - H - 0.06, Y, SM, G); mfd_text("NR", X + H + 0.06, Y, SM, G)
	mfd_text("10", X - H, Y - 0.06, SM, G); mfd_text("0", X, Y - 0.06, SM, G); mfd_text("10", X + H, Y - 0.06, SM, G)
	pointer({{X, Y + 0.005}, {X - 0.018, Y + 0.035}, {X + 0.018, Y + 0.035}}, "RUD_TRIM", H * 1.29, true)
end
do
	local X, T, B = 0.46, 0.72, 0.42
	local per = (T - B) / 20
	local s = {{X, T, X, B}}
	for i = 0, 4 do local y = T + (B - T) * i / 4; s[#s + 1] = {X, y, X - 0.025, y} end
	mfd_lines(s, LW, W)
	mfd_text("15", X - 0.05, T, SM, G, "RightCenter"); mfd_text("NU", X + 0.06, T, SM, G, "LeftCenter")
	mfd_text("0",  X - 0.05, B + 5 * per, SM, G, "RightCenter")
	mfd_text("5",  X - 0.05, B, SM, G, "RightCenter"); mfd_text("ND", X + 0.06, B, SM, G, "LeftCenter")
	mfd_text("STAB", X + 0.22, 0.60, SM, G); mfd_text("TRIM", X + 0.22, 0.54, SM, G)
	local y0 = B + 5 * per                              -- 0 deg
	pointer({{X + 0.005, y0}, {X + 0.04, y0 + 0.018}, {X + 0.04, y0 - 0.018}}, "STAB_TRIM", per, false)
end
do
	local X, T, B = 0.90, 0.13, -0.11              -- right of the wing tip
	local s = {{X, T, X, B}}
	for i = 0, 4 do local y = T + (B - T) * i / 4; s[#s + 1] = {X, y, X - 0.025, y} end
	mfd_lines(s, LW, W)
	mfd_text("AIL", X - 0.02, T + 0.19, SM, G); mfd_text("TRIM", X - 0.02, T + 0.13, SM, G); mfd_text("RWD", X - 0.02, T + 0.06, SM, G)
	mfd_text("10", X - 0.05, T, SM, G, "RightCenter"); mfd_text("0", X - 0.05, (T + B) / 2, SM, G, "RightCenter")
	mfd_text("10", X - 0.05, B, SM, G, "RightCenter"); mfd_text("LWD", X - 0.02, B - 0.06, SM, G)
	local y0 = (T + B) / 2
	pointer({{X + 0.005, y0}, {X + 0.04, y0 + 0.018}, {X + 0.04, y0 - 0.018}}, "AIL_TRIM", (T - B) / 2, false)
end

-- flaps / slats / gear
for i, s in ipairs({"FLAPS UP", "FLAPS 1/2", "FLAPS 3/4", "FLAPS FULL"}) do
	mfd_text(s, 0, -0.17, LBL, G, "CenterCenter", when("FLAPS_TEXT", i - 1.5, i - 0.5))
end
mfd_ptext("FLAP_INDEX", "INDEX %.0f", 0, -0.24, LBL, G, "CenterCenter")
local SL_Y = -0.32
mfd_text("SLATS", 0, SL_Y, LBL, G)
do
	local filled, boxes = {}, {}
	for _, s in ipairs({-1, 1}) do
		for k = 0, 3 do
			local x = s * (0.17 + k * 0.07)
			local x1, x2, y1, y2 = x - 0.025, x + 0.025, SL_Y - 0.018, SL_Y + 0.018
			filled[#filled + 1] = {x1, y1, x2, y2}
			boxes[#boxes + 1] = {x1, y1, x2, y1}; boxes[#boxes + 1] = {x2, y1, x2, y2}
			boxes[#boxes + 1] = {x2, y2, x1, y2}; boxes[#boxes + 1] = {x1, y2, x1, y1}
		end
	end
	rects(filled, GRN, when("SLATS_POS", 0.98, 9))
	mfd_lines(boxes, LW, GRN, when("SLATS_POS", 0.02, 0.98))
end
mfd_text("GEAR", 0, -0.40, LBL, G)
local SQ = {{0, -0.48, 0.028, 0.028}, {-0.04, -0.61, 0.03, 0.06}, {0.04, -0.61, 0.03, 0.06},
            {-0.04, -0.75, 0.03, 0.06}, {0.04, -0.75, 0.03, 0.06}}
for st, col in pairs({[1] = "red", [2] = "green"}) do
	local list = {}
	for _i, c in ipairs(SQ) do list[#list + 1] = {c[1] - c[3], c[2] - c[4], c[1] + c[3], c[2] + c[4]} end
	rects(list, MFD_MAT[col], when("GEAR_ST", st - 0.5, st + 0.5))
end

-- brake temps
local BT_Y = -0.50
local COLS = {{-0.66, -0.45, -0.24}, {0.24, 0.45, 0.66}}
for side = 1, 2 do
	local cx = (COLS[side][1] + COLS[side][3]) / 2
	deg_label("BRAKE TEMP  C", cx, BT_Y, 0.040, G)
	for row = 1, 2 do
		for col = 1, 3 do
			local n = (side - 1) * 6 + (row - 1) * 3 + col
			local p, x, y = "BRAKE_TEMP_" .. n, COLS[side][col], BT_Y - 0.11 - (row - 1) * 0.14
			mfd_ptext(p, "%.0f", x, y, VAL, GR, nil, {p, -999, 650.5})
			mfd_ptext(p, "%.0f", x, y, VAL, MFD_FONT.amber, nil, {p, 650.5, 750.5})
			mfd_ptext(p, "%.0f", x, y, VAL, MFD_FONT.red, nil, {p, 750.5, 9999})
		end
	end
end

mfd_mesh, mfd_text, mfd_group = _mesh, _text, _group
