-- LM FWD CONTR annunciator window, as TO 1C-17A-1 Fig 1-17 (and Fig 1-152 for the hydraulic box)
local PREFIX, ROOT, DARK = "lm_ann", "lm_ann_root", "lm_ann_dark"
local POWER_PARAM, DIM_PARAM = "LM_W_POWER", "LM_W_DIM_STEP"
local FIG_CX, FIG_CY, FIG_HALF = 615, 347, 585
local LINE_PX = 4
dofile(LockOn_Options.common_script_path .. "elements_defs.lua")
SetScale(FOV)
local sc = GetScale()
local A  = GetAspect()

local MIRROR = true
local function X(px) local x = (px - FIG_CX) / FIG_HALF; return MIRROR and -x or x end
local function M_font(font) return MIRROR and (font .. "_m") or font end
local function M_align(a)
	a = a or "CenterCenter"
	if not MIRROR then return a end
	return (a:gsub("^Left", "\1"):gsub("^Right", "Left"):gsub("^\1", "Right"))
end
local function M_str(str) return MIRROR and string.reverse(str) or str end
local function Y(py) return -(py - FIG_CY) / FIG_HALF end
local function S(px) return px / FIG_HALF end

local n_el = 0
local function uname(s) n_el = n_el + 1; return PREFIX .. "_" .. s .. "_" .. n_el end
local function size(cap_px, pitch_px)
	local h, p = S(cap_px) / 0.70, S(pitch_px)
	return {h * sc, p * 0.88 * sc, p * 0.12 * sc, 0}   -- {cell h, cell w, gap, line gap}
end

local function text(str, px, py, sz, font, gate, align, parent)
	local t = CreateElement "ceStringPoly"
	t.name           = uname("t")
	t.material       = M_font(font)
	t.stringdefs     = sz
	t.alignment      = M_align(align)
	t.init_pos       = {X(px), Y(py), 0}
	t.value          = M_str(str)
	t.additive_alpha = true
	t.use_mipfilter  = true
	t.parent_element = parent or ROOT
	if gate then
		t.element_params = {gate[1]}
		t.controllers    = {{"parameter_in_range", 0, gate[2], gate[3]}}
	end
	Add(t)
end

local function number(param, fmt, px, py, sz, font, align, parent)
	local t = CreateElement "ceStringPoly"
	t.name           = uname("n")
	t.material       = M_font(font)
	t.stringdefs     = sz
	t.alignment      = M_align(align or "RightCenter")
	t.init_pos       = {X(px), Y(py), 0}
	t.additive_alpha = true
	t.use_mipfilter  = true
	t.parent_element = parent or ROOT
	t.element_params = {param}
	t.controllers    = {{"text_using_parameter", 0, 0}}
	t.formats        = {fmt}
	Add(t)
end

-- a polygon , filled
local function poly(pts, mat, gate, parent, additive)
	local b = CreateElement "ceMeshPoly"
	b.name           = uname("p")
	b.primitivetype  = "triangles"
	local v, idx = {}, {}
	for i, q in ipairs(pts) do v[i] = {X(q[1]), Y(q[2])} end
	for i = 1, #pts - 2 do idx[#idx + 1] = 0; idx[#idx + 1] = i; idx[#idx + 1] = i + 1 end
	b.vertices       = v
	b.indices        = idx
	b.material       = mat
	b.additive_alpha = additive ~= false
	b.parent_element = parent or ROOT
	if gate then
		b.element_params = {gate[1]}
		b.controllers    = {{"parameter_in_range", 0, gate[2], gate[3]}}
	end
	Add(b)
end
local function rect(x1, y1, x2, y2, mat, gate, parent) poly({{x1, y1}, {x1, y2}, {x2, y2}, {x2, y1}}, mat, gate, parent) end
-- a line , LINE_PX wide, horizontal or vertical
local function line(x1, y1, x2, y2, mat, parent)
	local w = LINE_PX / 2
	if y1 == y2 then rect(x1 - w, y1 - w, x2 + w, y1 + w, mat, nil, parent)
	elseif x1 == x2 then rect(x1 - w, y1 - w, x1 + w, y2 + w, mat, nil, parent)
	else
		local dx, dy = x2 - x1, y2 - y1
		local l = math.sqrt(dx * dx + dy * dy)
		local nx, ny = -dy / l * w, dx / l * w
		poly({{x1 + nx, y1 + ny}, {x2 + nx, y2 + ny}, {x2 - nx, y2 - ny}, {x1 - nx, y1 - ny}}, mat, nil, parent)
	end
end

local root = CreateElement "ceSimple"
root.name           = ROOT
root.element_params = {POWER_PARAM}
root.controllers    = {{"parameter_in_range", 0, 0.5, 1.5}}
Add(root)
local dark = CreateElement "ceSimple"
dark.name           = DARK
dark.element_params = {POWER_PARAM}
dark.controllers    = {{"parameter_in_range", 0, 0.5, 1.5}}
Add(dark)

local function lit(param) return {param, 0.5, 1.5} end
local function print_text(str, px, py, sz, align)
	text(str, px, py, sz, "lm_off", nil, align, DARK)
	text(str, px, py, sz, "lm_white", nil, align)
end
local function print_line(x1, y1, x2, y2)
	line(x1, y1, x2, y2, "lm_mat_white", ROOT)
end
local function ann_text(str, px, py, sz, param, align)
	text(str, px, py, sz, "lm_off", nil, align, DARK)
	text(str, px, py, sz, "lm_anvis", lit(param), align)
end

local T = size(38, 19.6)   -- legend / heading letters

local function box(x1, y1, x2, y2, head, hx, gap)
	print_line(x1, y1, x1, y2); print_line(x2, y1, x2, y2); print_line(x1, y2, x2, y2)
	print_line(x1, y1, hx - gap, y1); print_line(hx + gap, y1, x2, y1)
	print_text(head, hx, y1, T)
end

-- HYDRAULIC: "2  HYDRAULIC  3" in the top line
print_line(97, 75, 97, 320); print_line(548, 75, 548, 320); print_line(97, 320, 548, 320)
print_line(97, 75, 140, 75); print_line(500, 75, 548, 75)
print_text("2", 160, 75, T); print_text("HYDRAULIC", 325, 75, T); print_text("3", 482, 75, T)
for _, l in ipairs({{"AUX", 130, "AUX"}, {"PRESS", 183, "PRESS"}, {"HOT", 235, "HOT"}, {"QTY LOW", 288, "QTY_LOW"}}) do
	ann_text(l[1], 110, l[2], T, "LM_W_HYD_" .. l[3] .. "_2", "LeftCenter")
	ann_text(l[1], 540, l[2], T, "LM_W_HYD_" .. l[3] .. "_3", "RightCenter")
end
ann_text("XFER", 330, 130, T, "LM_W_HYD_XFER")

-- CARGO DOOR/RAMP
box(680, 75, 1103, 320, "CARGO DOOR/RAMP", 912, 195)
ann_text("DOOR SYS ARMED", 905, 130, T, "LM_W_DOOR_SYS_ARMED")
ann_text("DOOR NOT LKD", 727, 183, T, "LM_W_DOOR_NOT_LKD", "LeftCenter")
ann_text("UP/LKD", 1090, 183, T, "LM_W_DOOR_UP_LKD", "RightCenter")
ann_text("RAMP NOT LOCKED", 905, 235, T, "LM_W_RAMP_NOT_LOCKED")
ann_text("RAMP AIRDROP POS", 905, 288, T, "LM_W_RAMP_AIRDROP_POS")

-- ELECTRICAL
box(95, 385, 405, 588, "ELECTRICAL", 252, 125)
ann_text("AVAIL", 250, 437, T, "LM_W_ELEC_AVAIL")
ann_text("ON", 250, 485, T, "LM_W_ELEC_ON")
ann_text("AFT PNL ON", 250, 527, T, "LM_W_ELEC_AFT_PNL_ON")

-- TROOP DOOR
box(428, 385, 775, 588, "TROOP DOOR", 600, 140)
ann_text("NOT LOCKED", 605, 432, T, "LM_W_TROOP_NOT_LOCKED")
ann_text("DFTR NOT STOWED", 605, 478, T, "LM_W_TROOP_DFTR_NOT_STOWED")
ann_text("JUMP POS", 605, 525, T, "LM_W_TROOP_JUMP_POS")

-- ARMING
box(795, 385, 1135, 612, "ARMING", 965, 115)
ann_text("L CHUTE ARMED", 968, 437, T, "LM_W_ARM_L_CHUTE")
ann_text("R CHUTE ARMED", 968, 487, T, "LM_W_ARM_R_CHUTE")
ann_text("TOW REL ARMED", 968, 533, T, "LM_W_ARM_TOW_REL")
ann_text("CDS ARMED", 968, 578, T, "LM_W_ARM_CDS")

for k = 1, 5 do
	local b = CreateElement "ceMeshPoly"
	b.name           = PREFIX .. "_dim_" .. k
	b.primitivetype  = "triangles"
	b.vertices       = {{-1, -A}, {-1, A}, {1, A}, {1, -A}}
	b.indices        = {0, 1, 2, 0, 2, 3}
	b.material       = (k == 5) and "ro_black" or "ro_dim"
	b.additive_alpha = false
	b.parent_element = ROOT
	b.element_params = {DIM_PARAM}
	b.controllers    = {{"parameter_in_range", 0, k - 0.5, 99}}
	Add(b)
end
