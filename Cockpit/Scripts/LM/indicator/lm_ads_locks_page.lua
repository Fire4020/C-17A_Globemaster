-- LM FWD CONTR ADS LOCK STATUS window, as TO 1C-17A-1 Fig 1-303 item 13
local PREFIX, ROOT, DARK = "lm_ads", "lm_ads_root", "lm_ads_dark"
local POWER_PARAM, DIM_PARAM = "LM_W_POWER", "LM_W_DIM_STEP"
local FIG_CX, FIG_CY, FIG_HALF = 540, 154, 370
local LINE_PX = 3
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

local BIG = size(32, 26)   -- L / A
local NUM = size(20, 13)   -- lock numbers

-- pair centres: index 1 = 2/1 .. 12 = 24/23
local CX = {872, 810, 750, 688, 625, 565, 500, 440, 380, 320, 255, 193}
local Y_L, Y_EVEN, Y_ODD, Y_R, Y_A = 90, 133, 152, 190, 245

print_line(286, 62, 286, 268); print_line(293, 62, 293, 268)
print_line(178, 62, 902, 62)
for i = 1, 12 do
	local c = CX[i]
	local l = c - 30   -- the cell's left edge
	if i ~= 11 then
		print_line(l, 62, l, 75); print_line(l, 115, l, 125); print_line(l, 168, l, 180); print_line(l, 220, l, 232)
	end
	print_line(l + 4, 115, l + 22, 115); print_line(l + 38, 115, l + 56, 115)
	print_line(l + 4, 168, l + 22, 168); print_line(l + 38, 168, l + 56, 168)
	print_line(l + 4, 220, l + 22, 220); print_line(l + 38, 220, l + 56, 220)
	local even = 2 * i
	print_text(tostring(even), c - 8, Y_EVEN, NUM)
	print_text(tostring(even - 1), c + 20, Y_ODD, NUM)
end
-- R ARM 24 .. 21: hatched
print_line(182, 266, 210, 238); print_line(228, 266, 286, 222)

for i = 1, 12 do
	local c = CX[i]
	ann_text("L", c, Y_L, BIG, "LM_W_ADS_L_" .. i)
	if i >= 11 then
		ann_text("L", c + 5, Y_R, BIG, "LM_W_ADS_R_" .. i)
	else
		ann_text("L", c - 15, Y_R - 6, BIG, "LM_W_ADS_R_" .. i)
		ann_text("L", c + 18, Y_R + 8, BIG, "LM_W_ADS_R_" .. i)
		ann_text("A", c + 8, Y_A, BIG, "LM_W_ADS_A_" .. i)
	end
end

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
