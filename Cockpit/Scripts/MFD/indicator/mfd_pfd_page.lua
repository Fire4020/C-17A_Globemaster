-- MFD PRIMARY FLIGHT DISPLAY (PFD), MSFS C-17 manual 4.1
dofile(LockOn_Options.common_script_path .. "elements_defs.lua")
MFD_PREFIX  = "mfd_pfd"
MFD_PAGE_ID = 8
dofile(LockOn_Options.script_path .. "MFD/indicator/mfd_common.lua")
local SC = MFD_SC

local LW  = 0.008
local SM  = mfd_textdef(0.034)
local MD  = mfd_textdef(0.042)
local BIG = mfd_textdef(0.052)
local W, G, GR, CY = MFD_MAT.white, MFD_FONT.white, MFD_FONT.green, MFD_FONT.cyan

-- clip levels
local L_ADI, L_SPD, L_ALT, L_HDG = 2, 3, 4, 5
local function clip(level, extra)
	local x = {h_clip_relation = h_clip_relations.COMPARE, level = level}
	if extra then for k, v in pairs(extra) do x[k] = v end end
	return x
end
local function mask(verts, level)
	return mfd_mesh(verts, buildConvexPolyIndices(#verts), MFD_MAT.white, 0, 0, {
		isvisible = false, isdraw = true, h_clip_relation = h_clip_relations.REWRITE_LEVEL, level = level})
end
local function box(x1, y1, x2, y2) return {{x1, y1}, {x1, y2}, {x2, y2}, {x2, y1}} end
-- rounded rectangle (convex), corner radius r
local function rounded_unused(x1, y1, x2, y2, r)
	local v = {}
	local corners = {{x2 - r, y2 - r, 0}, {x1 + r, y2 - r, 90}, {x1 + r, y1 + r, 180}, {x2 - r, y1 + r, 270}}
	for _, c in ipairs(corners) do
		for i = 0, 6 do
			local a = math.rad(c[3] + 90 * i / 6)
			v[#v + 1] = {c[1] + r * math.cos(a), c[2] + r * math.sin(a)}
		end
	end
	return v
end

local XS = 1.0
local function dome(hw, peak, side)                      -- -> centre y, rx, ry of the ellipse
	local h  = math.abs(peak - side)
	local hu = hw / XS
	local r  = (hu * hu + h * h) / (2 * h)
	return (peak > side) and (peak - r) or (peak + r), r * XS, r
end
local function adi_shape(hw, top, side_top, side_bot, bottom)
	local v = {}
	local tcy, trx, try = dome(hw, top, side_top)
	local bcy, brx, bry = dome(hw, bottom, side_bot)
	local ta = math.deg(math.acos(hw / trx))
	for i = 0, 24 do                                     -- top dome, right -> left
		local a = math.rad(ta + (180 - 2 * ta) * i / 24)
		v[#v + 1] = {trx * math.cos(a), tcy + try * math.sin(a)}
	end
	local ba = math.deg(math.acos(hw / brx))
	for i = 0, 24 do                                     -- bottom dome, left -> right
		local a = math.rad(180 + ba + (180 - 2 * ba) * i / 24)
		v[#v + 1] = {brx * math.cos(a), bcy + bry * math.sin(a)}
	end
	return v, tcy, trx, try
end

-- ADI
local AX, AY = 0, 0.18                      -- attitude reference (aircraft symbol)
local PILOT = (MFD_N or 1) <= 2
local ALT_PFX = PILOT and "PFD_ALT_" or "PFDR_ALT_"
local P_RABA, P_CAGE = PILOT and "AFCS_RABA_L" or "AFCS_RABA_R", PILOT and "AFCS_CAGE_L" or "AFCS_CAGE_R"
local PPD = 0.029                           -- units per degree of pitch
local ADI_HW, ADI_TOP, ADI_ST, ADI_SB, ADI_BOT = 0.50, AY + 0.50, AY + 0.20, AY - 0.32, AY - 0.59
local adi_v, DCY, DRX, DRY = adi_shape(ADI_HW, ADI_TOP, ADI_ST, ADI_SB, ADI_BOT)
mask(adi_v, L_ADI)

local roll  = mfd_group(AX, AY, {element_params = {"HUD_ROLL", "HUD_ATT_OK"},
                                 controllers = {{"rotate_using_parameter", 0, 1}, {"parameter_in_range", 1, 0.5, 1.5}}})
local pitch = mfd_group(0, 0, {parent_element = roll.name, element_params = {"HUD_PITCH"},
                               controllers = {{"move_up_down_using_parameter", 0, -PPD * SC}}})
local PP = {parent_element = pitch.name}
mfd_rect(-2, 0, 2, 3, "mfd_sky",    clip(L_ADI, {parent_element = pitch.name, additive_alpha = false}))
mfd_rect(-2, -3, 2, 0, "mfd_ground", clip(L_ADI, {parent_element = pitch.name, additive_alpha = false}))
mfd_line(-2, 0, 2, 0, LW, W, clip(L_ADI, PP))
local GAP, OUT, SHORT = 0.10, 0.33, 0.06
local ladder_segs = {}
local function seg(x1, x2, y, dashed)
	if not dashed then ladder_segs[#ladder_segs + 1] = {x1, y, x2, y}; return end
	local n = 3
	for k = 0, n - 1 do
		local a = x1 + (x2 - x1) * k / n
		local b = a + (x2 - x1) / n * 0.6
		ladder_segs[#ladder_segs + 1] = {a, y, b, y}
	end
end
for p = -30, 30, 5 do
	if p ~= 0 then
		local y = p * PPD
		local below = p < 0
		if p % 10 == 0 then
			for _, s in ipairs({-1, 1}) do
				seg(s * GAP, s * OUT, y, below)
				ladder_segs[#ladder_segs + 1] = {s * OUT, y, s * OUT, y + (below and 0.025 or -0.025)}
				mfd_text(tostring(math.abs(p)), s * (OUT + 0.065), y, SM, G, "CenterCenter", clip(L_ADI, PP))
			end
		else
			if below then
				seg(-SHORT * 1.6, -SHORT * 0.3, y, true); seg(SHORT * 0.3, SHORT * 1.6, y, true)
			else
				seg(-SHORT, SHORT, y, false)
			end
		end
	end
end
mfd_lines(ladder_segs, LW, W, clip(L_ADI, PP))
do
	local g = mfd_group(0, 0, {parent_element = pitch.name, element_params = {"AFCS_APPR_PATH", "HUD_API_ON"},
		controllers = {{"move_up_down_using_parameter", 0, -PPD * SC}, {"parameter_in_range", 1, 0.5, 1.5}}}).name
	mfd_lines({{-0.36, 0, -0.10, 0}, {0.10, 0, 0.36, 0}}, LW * 1.3, W, clip(L_ADI, {parent_element = g}))
end
for _i, dk in ipairs({0, 2, 5}) do
	mfd_lines({{-0.30, dk * PPD, -0.13, dk * PPD}, {0.13, dk * PPD, 0.30, dk * PPD}}, LW * 1.3, W,
	          clip(L_ADI, {parent_element = pitch.name, element_params = {"AFCS_AD", "AD_DECK"},
	          controllers = {{"parameter_in_range", 0, 0.5, 1.5}, {"parameter_in_range", 1, dk - 0.5, dk + 0.5}}}))
end

local function on_dome(a_deg, d)
	local t = math.rad(90 + a_deg)
	return (DRX + d) * math.cos(t), DCY + (DRY + d) * math.sin(t)
end
local ticks = {}
for _, a in ipairs({-60, -45, -30, -20, -10, 10, 20, 30, 45, 60}) do
	local long = (a % 30 == 0)
	local x1, y1 = on_dome(a, 0.015)
	local x2, y2 = on_dome(a, long and 0.07 or 0.045)
	ticks[#ticks + 1] = {x1, y1, x2, y2}
end
mfd_lines(ticks, LW, W)
local function limit_arcs(a1, a2, state)
	local segs = {}
	for _, s in ipairs({-1, 1}) do
		for _, d in ipairs({0.020, 0.038}) do
			local px, py
			for i = 0, 6 do
				local x, y = on_dome(s * (a1 + (a2 - a1) * i / 6), d)
				if px then segs[#segs + 1] = {px, py, x, y} end
				px, py = x, y
			end
		end
	end
	mfd_lines(segs, LW, MFD_MAT.amber, {element_params = {"PFD_BANKLIM"},
	          controllers = {{"parameter_in_range", 0, state - 0.5, state + 0.5}}})
end
limit_arcs(52, 60, 0)
limit_arcs(33.25, 45, 1)
local TOPY = DCY + DRY                         -- top of the dome
mfd_mesh({{AX, TOPY + 0.015}, {AX - 0.025, TOPY + 0.06}, {AX + 0.025, TOPY + 0.06}}, {0, 1, 2}, W)   -- fixed index
local SP = TOPY - AY - 0.02                    -- sky pointer, just inside the dome top
mfd_mesh({{0, SP}, {-0.025, SP - 0.045}, {0.025, SP - 0.045}}, {0, 1, 2}, W, 0, 0,
         {parent_element = roll.name})
mfd_mesh({{-0.025, SP - 0.050}, {0.025, SP - 0.050}, {0.035, SP - 0.065}, {-0.035, SP - 0.065}},
         {0, 1, 2, 0, 2, 3}, W, 0, 0, {parent_element = roll.name, element_params = {"PFD_SLIP"},
         controllers = {{"move_left_right_using_parameter", 0, 0.045 * SC}}})
-- aircraft symbol (white gull wing) + centre dot
mfd_lines({{AX - 0.10, AY, AX - 0.045, AY}, {AX + 0.045, AY, AX + 0.10, AY},
           {AX - 0.045, AY, AX - 0.02, AY - 0.03}, {AX - 0.02, AY - 0.03, AX, AY},
           {AX + 0.045, AY, AX + 0.02, AY - 0.03}, {AX + 0.02, AY - 0.03, AX, AY}}, LW * 1.4, W)
mfd_arc(AX, AY + 0.012, 0.012, LW, 0, 360, W)

local GSX, LOCY = 0.545, -0.46
-- ILS deviation scales (no ILS yet: empty dots)
for k = -2, 2 do
	if k == 0 then
		mfd_frame(GSX - 0.01, AY - 0.01, GSX + 0.01, AY + 0.01, LW, W)
		mfd_frame(-0.01, LOCY - 0.01, 0.01, LOCY + 0.01, LW, W)
	else
		mfd_arc(GSX, AY + k * 0.10, 0.011, LW, 0, 360, W)
		mfd_arc(k * 0.10, LOCY, 0.011, LW, 0, 360, W)
	end
end

do
	local g = mfd_group(0, 0, {element_params = {"SKE_GUIDE"}, controllers = {{"parameter_in_range", 0, 0.5, 1.5}}}).name
	local function dia(x, y, param, ok, horiz)
		local ctl = horiz and "move_left_right_using_parameter" or "move_up_down_using_parameter"
		local d = mfd_group(x, y, {parent_element = g, element_params = {param, ok},
			controllers = {{ctl, 0, 0.10 * SC}, {"parameter_in_range", 1, 0.5, 1.5}}}).name
		local s = 0.022
		mfd_mesh({{0, s}, {-s, 0}, {0, -s}, {s, 0}}, {0, 1, 2, 0, 2, 3}, "mfd_line_magenta", 0, 0, {parent_element = d})
	end
	dia(GSX, AY, "SKE_DEV_V", "SKE_DEV_V_OK", false)
	dia(0, LOCY, "SKE_DEV_X", "SKE_DEV_X_OK", true)
	local X = -0.47
	for _i, k in ipairs({-2, -1, 1, 2}) do
		mfd_text(k > 0 and "+" or "-", X, AY + k * 0.10, MD, G, "CenterCenter", {parent_element = g})
	end
	mfd_frame(X - 0.010, AY - 0.01, X + 0.010, AY + 0.01, LW, W, {parent_element = g})
	dia(X, AY, "SKE_DEV_L", "SKE_DEV_L_OK", false)
end

-- airspeed tape (left)
local SX, STEP_S = -0.62, 0.222             -- tick line x, units per 20 kt
mask(box(-0.96, AY + 0.075, -0.56, 0.64), L_SPD)
mask(box(-0.96, -0.26, -0.56, AY - 0.075), L_SPD)
local spd = mfd_group(0, AY, {element_params = {"PFD_SPD_FRAC"},
                              controllers = {{"move_up_down_using_parameter", 0, STEP_S * SC}}})
local SP = {parent_element = spd.name}
local spd_segs = {{SX, -6 * STEP_S, SX, 6 * STEP_S}}           -- all tape lines: one element
for k = -5, 5 do
	local y = -k * STEP_S
	spd_segs[#spd_segs + 1] = {SX, y, SX - 0.04, y}
	spd_segs[#spd_segs + 1] = {SX, y - STEP_S / 2, SX - 0.025, y - STEP_S / 2}
	mfd_ptext("PFD_SPD_L" .. k, "%.0f", SX - 0.08, y, MD, G, "RightCenter",
	          {"PFD_SPD_L" .. k, -0.5, 1e6}, clip(L_SPD, SP))
end
mfd_lines(spd_segs, LW, W, clip(L_SPD, SP))
-- current speed: white arrow box
local ab = {{-0.96, AY + 0.065}, {-0.70, AY + 0.065}, {-0.70, AY + 0.11}, {-0.59, AY}, {-0.70, AY - 0.11}, {-0.70, AY - 0.065}, {-0.96, AY - 0.065}}
local function outline(v, w)                   -- closed outline as one element
	local segs = {}
	for i = 1, #v do local a, b = v[i], v[i % #v + 1]; segs[i] = {a[1], a[2], b[1], b[2]} end
	mfd_lines(segs, w, W)
end
outline(ab, LW * 1.3)
mfd_ptext("HUD_IAS", "%.0f", -0.73, AY, BIG, GR, "RightCenter", {"PFD_IAS_RED", -0.5, 0.5})
mfd_ptext("HUD_IAS", "%.0f", -0.73, AY, BIG, MFD_FONT.red, "RightCenter", {"PFD_IAS_RED", 0.5, 1.5})
do
	local KT = -STEP_S / 20 * SC
	local X1, X2 = SX + 0.006, SX + 0.034
	local function pole(top, mat, param, gate, lo, hi)
		local y0, y1 = top and AY or AY - 1.6, top and AY + 1.6 or AY     -- the edge at AY
		local s = {{X1, y0, X1, y1}, {X2, y0, X2, y1}, {X1, AY, X2, AY}}
		for y = y0, y1 - 0.03, 0.045 do s[#s + 1] = {X1, y, X2, y + 0.03} end      -- slashes
		mfd_lines(s, LW, mat, clip(L_SPD, {element_params = {param, gate},
			controllers = {{"move_up_down_using_parameter", 0, KT}, {"parameter_in_range", 1, lo, hi}}}))
	end
	pole(true, MFD_MAT.amber, "PFD_SHK_KT", "PFD_SHK_ON", 0.5, 1.5)
	pole(false, MFD_MAT.amber, "PFD_VMAX_KT", "PFD_VMAX_ST", 0.5, 1.5)
	pole(false, MFD_MAT.red, "PFD_VMAX_KT", "PFD_VMAX_ST", 1.5, 2.5)
	for _i, b in ipairs({{"R", "PFD_BUG_R"}, {"A", "PFD_BUG_A"}, {"F", "PFD_BUG_F"}, {"S", "PFD_BUG_S"}, {"M", "PFD_BUG_M"}}) do
		local e = {element_params = {b[2] .. "_KT", b[2] .. "_ON"},
		           controllers = {{"move_up_down_using_parameter", 0, KT}, {"parameter_in_range", 1, 0.5, 1.5}}}
		local my = b[1] == "M"
		mfd_lines({{SX, AY, SX + 0.045, AY}}, LW * 1.4, my and MFD_MAT.amber or MFD_MAT.cyan, clip(L_SPD, e))
		mfd_text(b[1], SX + 0.055, AY, SM, my and MFD_FONT.amber or CY, "LeftCenter", clip(L_SPD, e))
	end
end
do
	local KT = -STEP_S / 20 * SC
	mfd_lines({{SX + 0.012, AY, SX + 0.05, AY + 0.025}, {SX + 0.012, AY, SX + 0.05, AY - 0.025}}, LW * 1.4, MFD_MAT.cyan,
	          clip(L_SPD, {element_params = {"PFD_SSEL_KT"},
	          controllers = {{"move_up_down_using_parameter", 0, KT}, {"parameter_in_range", 0, -38, 38}}}))
	for _i, p in ipairs({{-0.31, 38, 9999}, {0.66, -9999, -38}}) do       -- parked: faster below, slower above
		local e = {element_params = {"PFD_SSEL_KT"}, controllers = {{"parameter_in_range", 0, p[2], p[3]}}}
		mfd_text("<<", -0.72, p[1], MD, CY, "LeftCenter", e)
		mfd_ptext("SPD_SEL", "%.0f", -0.94, p[1], MD, CY, "LeftCenter", {"PFD_SSEL_KT", p[2], p[3]})
	end
end

-- altitude tape (right)
local TX, STEP_A = 0.58, 0.22
mask(box(0.56, AY + 0.075, 0.96, 0.62), L_ALT)
mask(box(0.56, -0.27, 0.96, AY - 0.075), L_ALT)
local alt = mfd_group(0, AY, {element_params = {ALT_PFX .. "FRAC"},
                              controllers = {{"move_up_down_using_parameter", 0, -STEP_A * SC}}})
local AP = {parent_element = alt.name}
local alt_segs = {{TX, -5 * STEP_A, TX, 5 * STEP_A}}           -- all tape lines: one element
for k = -4, 4 do
	local y = k * STEP_A
	alt_segs[#alt_segs + 1] = {TX, y, TX + 0.05, y}
	for j = 1, 4 do alt_segs[#alt_segs + 1] = {TX, y + j * STEP_A / 5, TX + 0.025, y + j * STEP_A / 5} end
	mfd_ptext(ALT_PFX .. "L" .. k, "%.0f", 0.92, y, MD, G, "RightCenter", nil, clip(L_ALT, AP))
end
mfd_lines(alt_segs, LW, W, clip(L_ALT, AP))
-- current altitude: green box, hundreds big, last two digits small
local bx = {{0.59, AY}, {0.65, AY + 0.07}, {0.95, AY + 0.07}, {0.95, AY - 0.07}, {0.65, AY - 0.07}}
outline(bx, LW * 1.3)
mfd_ptext(ALT_PFX .. "HUND", "%.0f", 0.84, AY, BIG, GR, "RightCenter")
mfd_ptext(ALT_PFX .. "TENS", "%02.0f", 0.85, AY, mfd_textdef(0.036), GR, "LeftCenter")
mfd_text("BA", 0.52, 0.69, MD, GR, "LeftCenter", {element_params = {P_RABA}, controllers = {{"parameter_in_range", 0, 0.5, 1.5}}})
mfd_ptext("HUD_ALT", "%.0f", 0.92, 0.69, MD, GR, "RightCenter", {P_RABA, 0.5, 1.5})
-- selected altitude (cyan)
do
	local FT = STEP_A / 500 * SC
	mfd_lines({{TX + 0.055, AY, TX + 0.095, AY + 0.025}, {TX + 0.055, AY, TX + 0.095, AY - 0.025}}, LW * 1.4, MFD_MAT.cyan,
	          clip(L_ALT, {element_params = {"PFD_ASEL_FT", P_RABA},
	          controllers = {{"move_up_down_using_parameter", 0, FT}, {"parameter_in_range", 0, -950, 950},
	                         {"parameter_in_range", 1, -0.5, 0.5}}}))
	for _i, p in ipairs({{0.68, 950, 1e6}, {-0.30, -1e6, -950}}) do
		local e = {element_params = {"PFD_ASEL_FT", P_RABA}, controllers = {{"parameter_in_range", 0, p[2], p[3]},
		           {"parameter_in_range", 1, -0.5, 0.5}}}
		mfd_text(">>", 0.56, p[1], MD, CY, "LeftCenter", e)
		mfd_ptext("ALT_SEL", "%.0f", 0.92, p[1], MD, CY, "RightCenter", nil,
		          {element_params = {"ALT_SEL", "PFD_ASEL_FT", P_RABA}, controllers = {{"text_using_parameter", 0, 0},
		           {"parameter_in_range", 1, p[2], p[3]}, {"parameter_in_range", 2, -0.5, 0.5}}})
	end
end

-- heading tape (bottom)
local HY, STEP_H = -0.70, 0.149             -- tick line y, units per 10 deg
local HW = 2.5 * STEP_H                       -- the scale is 50 deg wide (TO item 11)
mask(box(-HW, -0.86, HW, -0.64), L_HDG)
local hdg = mfd_group(0, 0, {element_params = {"HUD_HDG_FRAC", "HUD_HDG_OK"},
                             controllers = {{"move_left_right_using_parameter", 0, -STEP_H * SC},
                                            {"parameter_in_range", 1, 0.5, 1.5}}})
local HP = {parent_element = hdg.name}
local hdg_segs = {}                           -- all scale ticks: one element
for k = -4, 4 do
	local x = k * STEP_H
	hdg_segs[#hdg_segs + 1] = {x, HY, x, HY - 0.05}
	hdg_segs[#hdg_segs + 1] = {x + STEP_H / 2, HY, x + STEP_H / 2, HY - 0.03}
	mfd_ptext("HUD_HDG_L" .. k, "%02.0f", x, HY - 0.10, MD, G, "CenterCenter", nil, clip(L_HDG, HP))   -- two digits (TO: 03 04 05)
end
mfd_lines(hdg_segs, LW, W, clip(L_HDG, HP))
mfd_mesh({{0, HY + 0.005}, {-0.022, HY + 0.05}, {0.022, HY + 0.05}}, {0, 1, 2}, MFD_MAT.green)   -- heading pointer
mfd_mesh({{-0.032, HY}, {0.032, HY}, {0.032, HY + 0.012}, {-0.032, HY + 0.012},
          {-0.032, HY + 0.012}, {-0.012, HY + 0.012}, {-0.012, HY + 0.040}, {-0.032, HY + 0.040},
          {0.012, HY + 0.012}, {0.032, HY + 0.012}, {0.032, HY + 0.040}, {0.012, HY + 0.040}},
         {0, 1, 2, 0, 2, 3, 4, 5, 6, 4, 6, 7, 8, 9, 10, 8, 10, 11}, "mfd_line_cyan", 0, 0,
         {element_params = {"HUD_HDG_BUG", "HUD_HDG_OK"},
          controllers = {{"move_left_right_using_parameter", 0, STEP_H / 1.8 * SC}, {"parameter_in_range", 1, 0.5, 1.5}}})
mfd_text(nil, 0, HY + 0.085, SM, CY, "CenterCenter", {element_params = {"HDG_SEL", "HUD_HDG_BUG", "PFD_HDGSEL_CHG"},
         controllers = {{"text_using_parameter", 0, 0}, {"move_left_right_using_parameter", 1, STEP_H / 1.8 * SC},
                        {"parameter_in_range", 2, 0.5, 1.5}}, formats = {"%03.0f"}})
local function flag(str, x, y, param, lo, hi, caps)
	mfd_text(str, x, y, mfd_textdef(caps or 0.055), MFD_FONT.amber, "CenterCenter",
	         {element_params = {param}, controllers = {{"parameter_in_range", 0, lo, hi}}})
end
flag("HDG", 0, HY - 0.10, "HUD_HDG_OK", -0.5, 0.5)
flag("ATT", AX, AY + 0.15, "HUD_ATT_OK", -0.5, 0.5, 0.07)
flag("NO TAXI", 0, 0.74, "HUD_NO_TAXI", 0.5, 1.5)
mfd_text("DH", AX, AY + 0.22, mfd_textdef(0.075), G, "CenterCenter",
         {element_params = {"PFD_MINS_ANN"}, controllers = {{"parameter_in_range", 0, 0.5, 1.5}}})

-- mode boxes / data
do
	local SPD_L  = {"SPD HOLD", "MACH HOLD", "SPD NAV", "EPR", "THR CLB", "THR IDLE", "TOGA"}
	local VERT_L = {"ALT HOLD", "ALT CAP", "VERT SPD", "VNAV", "GS", "SPD", "ALT SEL", "TOGA"}
	local LAT_L  = {"ROLL", "HDG HOLD", "LNAV", "LOC", "TOGA", "VOR 1", "VOR 2", "TACAN"}
	local FMA = {
		{-0.88, 0.74, -0.46, 0.90, "AFCS_FMA_T",  "AFCS_ATS_BOX", SPD_L,  "AP_SPD_MODE",  nil,           {}},
		{ 0.46, 0.74,  0.88, 0.90, "AFCS_FMA_PR", "AFCS_AP_BOX",  VERT_L, "AP_VERT_MODE", "AP_VERT_ARM", {[5] = true, [7] = true}},
		{-0.88, -0.82, -0.46, -0.66, "AFCS_FMA_PR", "AFCS_AP_BOX", LAT_L,  "AP_LAT_MODE",  "AP_LAT_ARM",  {[3] = true, [4] = true, [6] = true, [7] = true, [8] = true}},
	}
	local function on(p) return {element_params = {p}, controllers = {{"parameter_in_range", 0, 0.5, 1.5}}} end
	for _i, f in ipairs(FMA) do
		local x1, y1, x2, y2 = f[1], f[2], f[3], f[4]
		local ym, xc = (y1 + y2) / 2, (x1 + x2) / 2
		mfd_line(x1, ym, x2, ym, LW, W, on(f[5]))
		mfd_lines({{x1, y1, x2, y1}, {x2, y1, x2, y2}, {x2, y2, x1, y2}, {x1, y2, x1, y1}}, LW, W, on(f[6]))
		for k, m in ipairs(f[7]) do
			if k ~= 7 or f[7] ~= VERT_L then      -- ALT SEL is only ever armed
				mfd_text(m, xc, ym + 0.04, MD, GR, "CenterCenter",
				         {element_params = {f[8], f[5]}, controllers = {{"parameter_in_range", 0, k - 0.5, k + 0.5}, {"parameter_in_range", 1, 0.5, 1.5}}})
			end
			if f[9] and f[10][k] then
				mfd_text(m, xc, ym - 0.04, MD, G, "CenterCenter",
				         {element_params = {f[9], f[5]}, controllers = {{"parameter_in_range", 0, k - 0.5, k + 0.5}, {"parameter_in_range", 1, 0.5, 1.5}}})
			end
		end
	end
end
-- VV / RA / DH (bottom right)
local DX, VX = 0.52, 0.92                   -- labels / right edge of the values
mfd_text("VV", DX, -0.39, MD, GR, "LeftCenter");  mfd_ptext("HUD_VS", "%.0f", VX, -0.39, MD, GR, "RightCenter")
mfd_text("TCAS", 0, AY + 0.13, mfd_textdef(0.060), MFD_FONT.red, "CenterCenter",
         {element_params = {"TCAS_RA_ON", "TCAS_GUIDE"}, controllers = {{"parameter_in_range", 0, 0.5, 1.5}, {"parameter_in_range", 1, -0.5, 0.5}}})
mfd_text("CLIMB", DX, -0.32, MD, MFD_FONT.amber, "LeftCenter",
         {element_params = {"TCAS_RA", "TCAS_RA_TXT"}, controllers = {{"parameter_in_range", 0, 0.5, 1.5}, {"parameter_in_range", 1, -0.5, 0.5}}})
mfd_text("DESCEND", DX, -0.32, MD, MFD_FONT.amber, "LeftCenter",
         {element_params = {"TCAS_RA", "TCAS_RA_TXT"}, controllers = {{"parameter_in_range", 0, -1.5, -0.5}, {"parameter_in_range", 1, -0.5, 0.5}}})
mfd_ptext("HUD_MACH1000", "M.%03.0f", -0.86, -0.55, MD, GR, "LeftCenter", {"HUD_MACH1000", 399.5, 824.5})
mfd_ptext("HUD_MACH1000", "M.%03.0f", -0.86, -0.55, MD, MFD_FONT.red, "LeftCenter", {"HUD_MACH1000", 824.5, 999})
mfd_ptext("PFD_G", "%.1f G", VX, HY - 0.02, MD, GR, "RightCenter", {"PFD_G_ST", 0.5, 1.5})
mfd_ptext("PFD_G", "%.1f G", VX, HY - 0.02, MD, MFD_FONT.amber, "RightCenter", {"PFD_G_ST", 1.5, 2.5})
mfd_text("M", HW + 0.06, HY - 0.10, MD, G, "LeftCenter", {element_params = {"HUD_HDG_OK", "PFD_HDG_REF"},
         controllers = {{"parameter_in_range", 0, 0.5, 1.5}, {"parameter_in_range", 1, -0.5, 0.5}}})
-- RA readout (BA primary; with RA primary it's on the scale)
mfd_text("RA", DX, -0.47, MD, GR, "LeftCenter", {element_params = {P_RABA}, controllers = {{"parameter_in_range", 0, -0.5, 0.5}}})
mfd_ptext("RADAR_ALT_FT", "%.0f", VX, -0.47, MD, GR, "RightCenter", nil,
          {element_params = {"RADAR_ALT_FT", P_RABA, "PFD_RA_LOW", "PFD_RA_FAIL"}, controllers = {{"text_using_parameter", 0, 0},
           {"parameter_in_range", 1, -0.5, 0.5}, {"parameter_in_range", 2, -0.5, 0.5}, {"parameter_in_range", 3, -0.5, 0.5}}})
mfd_text("APPR", 0, 0.86, MD, CY, "CenterCenter", {element_params = {"AFCS_APPR"}, controllers = {{"parameter_in_range", 0, 0.5, 1.5}}})
mfd_text("A/D", 0, 0.86, MD, CY, "CenterCenter", {element_params = {"AFCS_AD"}, controllers = {{"parameter_in_range", 0, 0.5, 1.5}}})
mfd_text("TOGA", 0, 0.86, MD, CY, "CenterCenter", {element_params = {"AFCS_TOGA"}, controllers = {{"parameter_in_range", 0, 0.5, 1.5}}})
mfd_text("DH", DX, -0.55, MD, CY, "LeftCenter")
mfd_ptext("APP_MINS_FT", "%.0f B", VX, -0.55, MD, CY, "RightCenter", {"PFD_MINS_STATE", 0.5, 1.5})
mfd_text("--- B", VX, -0.55, MD, CY, "RightCenter",
         {element_params = {"PFD_MINS_STATE"}, controllers = {{"parameter_in_range", 0, -0.5, 0.5}}})
mfd_ptext("APP_MINS_FT", "%.0f B", VX, -0.55, MD, MFD_FONT.amber, "RightCenter", {"PFD_MINS_STATE", 1.5, 2.5})
do
	local g = mfd_group(0, 0, {element_params = {"PFD_MKR"}, controllers = {{"parameter_in_range", 0, 0.5, 3.5}}}).name
	mfd_frame(-0.035, HY + 0.075, 0.035, HY + 0.145, LW, W, {parent_element = g})
	for i, m in ipairs({{"O", CY}, {"M", MFD_FONT.amber}}) do
		mfd_text(m[1], 0, HY + 0.11, MD, m[2], "CenterCenter",
		         {element_params = {"PFD_MKR"}, controllers = {{"parameter_in_range", 0, i - 0.5, i + 0.5}}})
	end
end
mfd_text("MSN", -0.56, -0.42, MD, GR, "LeftCenter",
         {element_params = {"PFD_GID"}, controllers = {{"parameter_in_range", 0, 0.5, 1.5}}})
mfd_text("SKE", -0.56, -0.42, MD, GR, "LeftCenter",
         {element_params = {"PFD_GID"}, controllers = {{"parameter_in_range", 0, 1.5, 2.5}}})
mfd_ptext("FMS_DTG", "D%.1f", -0.56, -0.49, MD, GR, "LeftCenter", {"PFD_GID", 0.5, 1.5})
for i, t in ipairs({"VOR1", "VOR2", "TAC", "ILS1"}) do
	mfd_text(t, -0.56, -0.42, MD, GR, "LeftCenter",
	         {element_params = {"PFD_GID"}, controllers = {{"parameter_in_range", 0, i + 1.5, i + 2.5}}})
end
mfd_ptext("ND_SRC_DIST", "D%.1f", -0.56, -0.49, MD, GR, "LeftCenter", {"PFD_GID", 2.5, 6.5})

-- flight director / LNAV / VNAV
do
	local MG = "mfd_line_magenta"
	local FPV_MV = {"move_left_right_using_parameter", 0, PPD * SC}
	local fpv = mfd_group(AX, AY, {element_params = {"PFD_FPV_X", "PFD_FPV_Y", "HUD_HDG_OK", "PFD_FPV_VIS"},
		controllers = {FPV_MV, {"move_up_down_using_parameter", 1, PPD * SC},
		               {"parameter_in_range", 2, 0.5, 1.5}, {"parameter_in_range", 3, 0.5, 1.5}}}).name
	local R, WG = 0.016, 0.050
	mfd_arc(0, 0, R, LW * 1.4, 0, 360, W, clip(L_ADI, {parent_element = fpv}))
	mfd_line(-WG, 0, -R, 0, LW * 1.4, W, clip(L_ADI, {parent_element = fpv}))
	mfd_line(R, 0, WG, 0, LW * 1.4, W, clip(L_ADI, {parent_element = fpv}))
	mfd_line(0, R, 0, R + 0.022, LW * 1.4, W, clip(L_ADI, {parent_element = fpv}))
	local thr = math.max(2, 1.75 * 2 * WG / PPD)
	local gh = mfd_group(AX, AY, {element_params = {"PFD_FPV_Y", "PFD_FPV_VIS", "HUD_HDG_OK", P_CAGE},
		controllers = {{"move_up_down_using_parameter", 0, PPD * SC}, {"parameter_in_range", 1, 0.5, 1.5},
		               {"parameter_in_range", 2, 0.5, 1.5}, {"parameter_in_range", 3, 0.5, 1.5}}}).name
	for _i, r in ipairs({{-99, -thr}, {thr, 99}}) do
		local sg = mfd_group(0, 0, {parent_element = gh, element_params = {"PFD_FPV_X"},
			controllers = {{"parameter_in_range", 0, r[1], r[2]}}}).name
		mfd_dashed_arc(0, 0, R, LW * 1.4, 90, 360, 30, 30, W, clip(L_ADI, {parent_element = sg}))
	end
	-- the director symbols ride on the FPV (not flashing with it)
	local fdg = mfd_group(AX, AY, {element_params = {"PFD_FPV_X", "PFD_FPV_Y", "HUD_HDG_OK"},
		controllers = {FPV_MV, {"move_up_down_using_parameter", 1, PPD * SC},
		               {"parameter_in_range", 2, 0.5, 1.5}}}).name
	local WLEN, NW = 0.06, 5
	local wo = mfd_group(0, 0, {parent_element = fdg, element_params = {PILOT and "HUD_WORM_ON" or "HUD_CP_WORM_ON"},
		controllers = {{"parameter_in_range", 0, 0.5, 1.5}}}).name
	for side, x0 in ipairs({-0.033, 0.033}) do
		local sg = mfd_group(0, 0, {parent_element = wo, element_params = {"HUD_WORM_SIDE"},
			controllers = {{"parameter_in_range", 0, side - 1.5, side - 0.5}}}).name
		for k = 1, NW do
			for _i, dir in ipairs({1, -1}) do
				local y1, y2 = dir * (k - 1) * WLEN / NW, dir * k * WLEN / NW
				local lo, hi = (dir > 0) and (k / NW - 0.001) or -99, (dir > 0) and 99 or (-k / NW + 0.001)
				local pg = mfd_group(0, 0, {parent_element = sg, element_params = {"HUD_WORM"},
					controllers = {{"parameter_in_range", 0, lo, hi}}}).name
				-- both lines of the pair in one mesh
				local h = LW / 2
				mfd_mesh({{x0 - 0.006 - h, y1}, {x0 - 0.006 - h, y2}, {x0 - 0.006 + h, y2}, {x0 - 0.006 + h, y1},
				          {x0 + 0.006 - h, y1}, {x0 + 0.006 - h, y2}, {x0 + 0.006 + h, y2}, {x0 + 0.006 + h, y1}},
				         {0, 1, 2, 0, 2, 3, 4, 5, 6, 4, 6, 7}, MG, 0, 0, clip(L_ADI, {parent_element = pg}))
			end
		end
	end
	-- pitch / roll command bars, crossed on the FPV
	local function bar(param, flag, horiz)
		local ctl = horiz and "move_up_down_using_parameter" or "move_left_right_using_parameter"
		local g = mfd_group(0, 0, {parent_element = fdg, element_params = {param, flag},
			controllers = {{ctl, 0, SC}, {"parameter_in_range", 1, 0.5, 1.5}}}).name
		if horiz then mfd_line(-0.16, 0, 0.16, 0, 0.010, MG, clip(L_ADI, {parent_element = g}))
		else mfd_line(0, -0.14, 0, 0.14, 0.010, MG, clip(L_ADI, {parent_element = g})) end
	end
	bar("PFD_FD_X", PILOT and "PFD_FD_LAT" or "PFD_CP_FD_LAT", false)
	bar("PFD_FD_Y", PILOT and "PFD_FD_VERT" or "PFD_CP_FD_VERT", true)
	local function dia(x, y, param, ok, horiz)
		local ctl = horiz and "move_left_right_using_parameter" or "move_up_down_using_parameter"
		local d = mfd_group(x, y, {element_params = {param, ok},
			controllers = {{ctl, 0, 0.10 * SC}, {"parameter_in_range", 1, 0.5, 1.5}}}).name
		local s = 0.022
		mfd_mesh({{0, s}, {-s, 0}, {0, -s}, {s, 0}}, {0, 1, 2, 0, 2, 3}, MG, 0, 0, {parent_element = d})
	end
	dia(GSX, AY, "PFD_VNAV_DEV", "PFD_VNAV_DEV_ON", false)
	dia(0, LOCY, "PFD_LNAV_DEV", "PFD_LNAV_DEV_ON", true)
	local b = mfd_group(0, 0, {element_params = {"PFD_DTK_REL", "FMS_XTK_OK", "HUD_HDG_OK"},
		controllers = {{"move_left_right_using_parameter", 0, STEP_H * SC},
		               {"parameter_in_range", 1, 0.5, 1.5}, {"parameter_in_range", 2, 0.5, 1.5}}}).name
	local s = 0.02
	mfd_mesh({{0, HY - 0.005}, {-s, HY - 0.005 - s}, {0, HY - 0.005 - 2 * s}, {s, HY - 0.005 - s}},
	         {0, 1, 2, 0, 2, 3}, MG, 0, 0, clip(L_HDG, {parent_element = b}))
end

-- TO Fig 1-193: the rest
do
	local function when(p, lo, hi, more)
		local x = {element_params = {p}, controllers = {{"parameter_in_range", 0, lo, hi}}}
		if more then for k, v in pairs(more) do x[k] = v end end
		return x
	end
	local AMB, RED = MFD_FONT.amber, MFD_FONT.red
	-- a slashed box (warning / fault flag): one element
	local function flag_box(x1, y1, x2, y2, mat, extra)
		local s = {{x1, y1, x2, y1}, {x2, y1, x2, y2}, {x2, y2, x1, y2}, {x1, y2, x1, y1}}
		local n = math.max(2, math.floor((x2 - x1) / (y2 - y1) + 0.5) + 1)
		for i = 0, n - 1 do
			local xa, xb = x1 + (x2 - x1) * i / n, x1 + (x2 - x1) * (i + 1) / n
			s[#s + 1] = {xa, y1, xb, y2}
		end
		mfd_lines(s, LW, mat, extra)
	end

	local ALERT = mfd_textdef(0.060)
	for i, t in ipairs({"ALS", "TERRAIN", "WINDSHEAR", "EOCS"}) do
		mfd_text(t, 0, AY + 0.13, ALERT, RED, "CenterCenter", when("PFD_WARN", i - 0.5, i + 0.5))
	end
	mfd_text("SLOWDOWN", 0, AY + 0.13, ALERT, G, "CenterCenter", when("PFD_AD_MSG", 0.5, 1.5))
	mfd_ptext("PFD_AD_TTG", "%.0f SEC", 0, AY + 0.13, ALERT, G, "CenterCenter", {"PFD_AD_MSG", 1.5, 2.5})
	mfd_text("GREEN LIGHT", 0, AY + 0.13, ALERT, GR, "CenterCenter", when("PFD_AD_MSG", 2.5, 3.5))
	mfd_text("RED LIGHT", 0, AY + 0.13, ALERT, RED, "CenterCenter", when("PFD_AD_MSG", 3.5, 4.5))
	-- ALT REF alerts (white, 10 s): MDA / TOO LOW beside the DH above
	mfd_text("MDA", AX, AY + 0.22, mfd_textdef(0.075), G, "CenterCenter", when("PFD_MINS_ANN", 1.5, 2.5))
	mfd_text("TOO LOW", AX, AY + 0.22, mfd_textdef(0.075), G, "CenterCenter", when("PFD_MINS_ANN", 2.5, 3.5))

	mfd_mesh({{AX - 0.105, AY}, {AX - 0.145, AY + 0.018}, {AX - 0.145, AY - 0.018}}, {0, 1, 2}, W, 0, 0,
	         {element_params = {"PFD_ACCEL", "PFD_ACCEL_ON"},
	          controllers = {{"move_up_down_using_parameter", 0, 0.10 * SC}, {"parameter_in_range", 1, 0.5, 1.5}}})

	-- EFCS mode
	mfd_text("ATT", 0.38, 0.82, MD, CY, "CenterCenter", when("EFCS_ATT_MODE", 0.5, 1.5))

	do
		local FT = STEP_A / 500 * SC
		local mk = mfd_group(0, AY, {element_params = {"PFD_AREF_FT", "PFD_AREF_ON"},
			controllers = {{"move_up_down_using_parameter", 0, FT}, {"parameter_in_range", 1, 0.5, 1.5}}}).name
		mfd_lines({{TX + 0.03, 0, 0.95, 0}}, LW * 1.4, MFD_MAT.cyan, clip(L_ALT, {parent_element = mk}))
		for i, t in ipairs({"M", "D", "T"}) do
			mfd_text(t, TX + 0.012, 0, SM, CY, "CenterCenter",
			         clip(L_ALT, when("PFD_AREF_LTR", i - 0.5, i + 0.5, {parent_element = mk})))
		end
		local s = {{TX, 0, 0.95, 0}}
		for y = -0.045, -1.2, -0.045 do s[#s + 1] = {TX, y, TX + 0.05, y + 0.03} end
		mfd_lines(s, LW, MFD_MAT.amber, clip(L_ALT, {init_pos = {0, AY, 0}, element_params = {"RADAR_ALT_FT", P_RABA},
			controllers = {{"move_up_down_using_parameter", 0, -FT}, {"parameter_in_range", 1, 0.5, 1.5}}}))
	end

	flag_box(VX - 0.17, -0.47 - 0.028, VX, -0.47 + 0.028, MFD_MAT.red, when("PFD_RA_FAIL", 0.5, 1.5))
	mfd_ptext("RADAR_ALT_FT", "%.0f", VX, -0.47, MD, AMB, "RightCenter", nil,
	          {element_params = {"RADAR_ALT_FT", P_RABA, "PFD_RA_LOW", "PFD_RA_FAIL"}, controllers = {{"text_using_parameter", 0, 0},
	           {"parameter_in_range", 1, -0.5, 0.5}, {"parameter_in_range", 2, 0.5, 1.5}, {"parameter_in_range", 3, -0.5, 0.5}}})

	flag_box(GSX - 0.022, AY - 0.022, GSX + 0.022, AY + 0.022, MFD_MAT.amber, when("PFD_VDI_FLAG", 0.5, 1.5))
	flag_box(-0.022, LOCY - 0.022, 0.022, LOCY + 0.022, MFD_MAT.amber, when("PFD_LDI_FLAG", 0.5, 1.5))
	flag_box(-0.47 - 0.022, AY - 0.022, -0.47 + 0.022, AY + 0.022, MFD_MAT.amber, when("PFD_LTRK_FLAG", 0.5, 1.5))
	flag_box(-0.86, -0.55 - 0.028, -0.86 + 0.20, -0.55 + 0.028, MFD_MAT.red, when("PFD_MACH_FLAG", 0.5, 1.5))

	-- special annunciations (yellow), where CLIMB / DESCEND show
	for i, t in ipairs({"TRAFFIC", "MONITOR", "MAINTAIN", "ADJUST", "HEADING", "ATTITUDE", "ALTITUDE", "AIRSPEED",
	                    "RAD ALT", "NO CAT II", "OBST AHEAD", "OBST LEFT", "OBST RIGHT", "TER AHEAD", "WINDSHEAR"}) do
		mfd_text(t, DX, -0.32, MD, AMB, "LeftCenter", when("PFD_SPCL", i - 0.5, i + 0.5))
	end

	-- inner marker
	mfd_text("I", 0, HY + 0.11, MD, G, "CenterCenter", when("PFD_MKR", 2.5, 3.5))
	-- heading reference: T / G (M above)
	for i, t in ipairs({"T", "G"}) do
		mfd_text(t, HW + 0.06, HY - 0.10, MD, G, "LeftCenter", {element_params = {"HUD_HDG_OK", "PFD_HDG_REF"},
		         controllers = {{"parameter_in_range", 0, 0.5, 1.5}, {"parameter_in_range", 1, i - 0.5, i + 0.5}}})
	end

	do
		local KT = -STEP_S / 20 * SC
		for _i, b in ipairs({{"G", "PFD_BUG_G"}, {"C", "PFD_BUG_C"}}) do
			local e = {element_params = {b[2] .. "_KT", b[2] .. "_ON"},
			           controllers = {{"move_up_down_using_parameter", 0, KT}, {"parameter_in_range", 1, 0.5, 1.5}}}
			mfd_lines({{SX, AY, SX + 0.045, AY}}, LW * 1.4, MFD_MAT.cyan, clip(L_SPD, e))
			mfd_text(b[1], SX + 0.055, AY, SM, CY, "LeftCenter", clip(L_SPD, e))
		end
		for _i, b in ipairs({"G", "R", "C", "F", "S", "A", "M"}) do
			local p = "PFD_STK_" .. b
			mfd_ptext(p .. "_KT", "%.0f " .. b, -0.94, -0.31, SM, (b == "M") and AMB or CY, "LeftCenter", nil,
			          {element_params = {p .. "_KT", p, p}, controllers = {{"text_using_parameter", 0, 0},
			           {"move_up_down_using_parameter", 1, -0.06 * SC}, {"parameter_in_range", 2, 0.5, 3.5}}})
		end
		local e = {element_params = {"PFD_GSREF_KT", "PFD_GSREF_ON"},
		           controllers = {{"move_up_down_using_parameter", 0, KT}, {"parameter_in_range", 1, 0.5, 1.5}}}
		mfd_lines({{SX - 0.10, AY, SX + 0.045, AY}}, LW * 1.4, MFD_MAT.green, clip(L_SPD, e))
		mfd_text("GS", SX - 0.11, AY, SM, GR, "RightCenter", clip(L_SPD, e))
	end
end
