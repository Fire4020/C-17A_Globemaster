-- LM FWD CONTR LOGISTIC PALLET POS window, as TO 1C-17A-1 Fig 1-303 / Fig 1-312 item 5
local PREFIX, ROOT, DARK = "lm_pal", "lm_pal_root", "lm_pal_dark"
local POWER_PARAM, DIM_PARAM = "LM_W_POWER", "LM_W_DIM_STEP"
local FIG_CX, FIG_CY, FIG_HALF = 286, 281, 254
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

local NUM = size(24, 22)
local LK  = size(22, 20)
local CX  = {[9] = 83, [8] = 133, [7] = 198, [6] = 248, [5] = 300, [4] = 350, [3] = 400, [2] = 452, [1] = 502}

-- printed grid and numbers
for pos = 1, 9 do
	local c = CX[pos]
	local l = c - 28
	-- left half
	print_line(l, 150, l, 185); print_line(l, 185, l + 26, 185)
	print_line(l, 212, l, 236); print_line(l, 236, l + 26, 236)
	-- right half
	print_line(l, 345, l + 26, 345); print_line(l, 345, l, 376)
	print_line(l, 396, l + 26, 396); print_line(l, 396, l, 424)
	if pos <= 6 then print_line(l, 134, l + 24, 134); print_line(l, 445, l + 24, 445) end
	print_text(tostring(pos), c, 162, NUM)
	print_text(tostring(pos), c, 372, NUM)
end
print_line(525, 135, 525, 160); print_line(525, 185, 525, 210)
print_line(525, 345, 525, 375); print_line(525, 395, 525, 425)

-- lock marks
for pos = 1, 9 do
	ann_text("L", CX[pos], 212, LK, "LM_W_LOG_L_" .. pos)
	ann_text("L", CX[pos], 420, LK, "LM_W_LOG_R_" .. pos)
end

-- arrows : tip point, direction
local function arrow(tx, ty, dir, param, lo, hi)
	local L, Wh, Hd = 24, 6, 10   -- length, head half-width, head length
	local shaft, head
	if dir == "down" then
		shaft = {{tx - 1.5, ty - L}, {tx - 1.5, ty - Hd}, {tx + 1.5, ty - Hd}, {tx + 1.5, ty - L}}
		head  = {{tx - Wh, ty - Hd}, {tx, ty}, {tx + Wh, ty - Hd}}
	elseif dir == "up" then
		shaft = {{tx - 1.5, ty + L}, {tx - 1.5, ty + Hd}, {tx + 1.5, ty + Hd}, {tx + 1.5, ty + L}}
		head  = {{tx - Wh, ty + Hd}, {tx, ty}, {tx + Wh, ty + Hd}}
	else
		L = 28
		shaft = {{tx + Hd, ty - 1.5}, {tx + L, ty - 1.5}, {tx + L, ty + 1.5}, {tx + Hd, ty + 1.5}}
		head  = {{tx + Hd, ty - Wh}, {tx, ty}, {tx + Hd, ty + Wh}}
	end
	for _, pts in ipairs({shaft, head}) do
		poly(pts, "lm_mat_off", nil, DARK)
		poly(pts, "lm_mat_anvis", {param, lo, hi})   -- lips: "illuminated (green)"
	end
end
for pos = 7, 9 do
	local c = CX[pos]
	local pl, pr = "LM_W_LIP_L_" .. pos, "LM_W_LIP_R_" .. pos
	-- L OUTBD LIPS: left arrow over a down arrow
	arrow(c - 15, 86, "left", pl, 0.5, 2.5);  arrow(c - 3, 124, "down", pl, 1.5, 3.5)
	-- L INBD LIPS: up arrow over a left arrow
	arrow(c - 3, 238, "up", pl, 1.5, 3.5);    arrow(c - 15, 272, "left", pl, 0.5, 2.5)
	-- R INBD LIPS: left arrow over a down arrow
	arrow(c - 15, 302, "left", pr, 0.5, 2.5); arrow(c - 3, 336, "down", pr, 1.5, 3.5)
	-- R OUTBD LIPS: up arrow over a left arrow
	arrow(c - 3, 450, "up", pr, 1.5, 3.5);    arrow(c - 15, 485, "left", pr, 0.5, 2.5)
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
