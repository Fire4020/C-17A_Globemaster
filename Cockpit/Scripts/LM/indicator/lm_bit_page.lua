-- Maintenance monitor (BUILT IN TEST PANEL, TO 1C-17A-1 Figs 1-65 / 1-360)
local PREFIX, ROOT, DARK = "lm_bit", "lm_bit_root", "lm_bit_dark"
local POWER_PARAM, DIM_PARAM = "LM_BIT_POWER", "LM_BIT_DIM_STEP"
local FIG_CX, FIG_CY, FIG_HALF = 0, 0, 1
local LINE_PX = 0.01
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

local PITCH = 2 / 16
local Y1, Y2 = A * 0.47, -A * 0.47
local CELL_H = A * 0.78
local F = {CELL_H * 0.85 * sc, PITCH * 0.74 * sc, PITCH * 0.26 * sc, 0}
local X0 = -1 + PITCH * 0.13
-- the cells : dark grey, always
for row = 0, 1 do
	local y = row == 0 and Y1 or Y2
	for i = 0, 15 do
		local x = -1 + i * PITCH
		rect(x + PITCH * 0.08, y - CELL_H / 2, x + PITCH * 0.92, y + CELL_H / 2, "lm_mat_cell", nil, DARK)
	end
end
local function row_text(str, y, gate, parent)
	local t = CreateElement "ceStringPoly"
	t.name = uname("r"); t.material = M_font("lm_white"); t.stringdefs = F; t.alignment = M_align("LeftCenter")
	t.init_pos = {X(X0), y, 0}; t.value = M_str(str); t.additive_alpha = true; t.use_mipfilter = true
	t.parent_element = parent or ROOT
	if gate then t.element_params = {gate[1]}; t.controllers = {{"parameter_in_range", 0, gate[2], gate[3]}} end
	Add(t)
end
local function page(name, n)
	local p = CreateElement "ceSimple"
	p.name = name; p.parent_element = ROOT
	p.element_params = {"LM_BIT_PAGE"}; p.controllers = {{"parameter_in_range", 0, n - 0.5, n + 0.5}}
	Add(p)
end
-- test: every cell
page("lm_bit_p0", 0)
for _, y in ipairs({Y1, Y2}) do
	for i = 0, 15 do
		local x = -1 + i * PITCH
		rect(x + PITCH * 0.08, y - CELL_H / 2, x + PITCH * 0.92, y + CELL_H / 2, "lm_mat_white", nil, "lm_bit_p0")
	end
end
-- 1: LFCP BIT
page("lm_bit_p1", 1)
row_text("LFCP BIT     1/2", Y1, nil, "lm_bit_p1")
row_text("NO FAULTS", Y2, {"LM_BIT_VRFY", -0.5, 0.5}, "lm_bit_p1")
row_text("VERIFY PASS", Y2, {"LM_BIT_VRFY", 0.5, 1.5}, "lm_bit_p1")
-- 2: OBIGGS pressures
page("lm_bit_p2", 2)
row_text("OBIGGS PSI   2/2", Y1, nil, "lm_bit_p2")
row_text("L", Y2, nil, "lm_bit_p2")
local function num(name, cell)
	for d = 1, 4 do
		local t = CreateElement "ceStringPoly"
		t.name = uname("v"); t.material = M_font("lm_white"); t.stringdefs = F; t.alignment = M_align("LeftCenter")
		t.init_pos = {X(-1 + (cell - d) * PITCH + PITCH * 0.13), Y2, 0}
		t.additive_alpha = true; t.use_mipfilter = true; t.parent_element = "lm_bit_p2"
		t.element_params = {"LM_BIT_" .. name .. "_D" .. d}
		t.controllers = {{"text_using_parameter", 0, 0}, {"parameter_in_range", 0, -0.5, 9.5}}
		t.formats = {"%.0f"}
		Add(t)
	end
end
num("OBIGGS_L", 6)
row_text("        R", Y2, nil, "lm_bit_p2")
num("OBIGGS_R", 15)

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
