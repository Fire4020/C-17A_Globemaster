dofile(LockOn_Options.common_script_path .. "elements_defs.lua")
dofile(LockOn_Options.script_path .. "Paper/paper_menu.lua")
if SetCustomScale then SetCustomScale(1.0) end

local SCREEN = (ScreenType and ScreenType.SCREENSPACE_TRUE) or 1
local R_HUB, R_IN, R_OUT = PAPER_R_HUB, PAPER_R_IN, PAPER_R_OUT
local R_ITEM  = 0.5 * (R_IN + R_OUT)
local STEP    = 2 * math.pi / PAPER_SLOTS
local TXT     = 0.0040                        -- text height (0.004: ~20 px at 1080p)
local CHAR_W  = 0.0210 * TXT / 0.004
local ICON    = 0.040
local TEX     = LockOn_Options.script_path .. "../IndicationTextures/"

local function mat(r, g, b, a) return MakeMaterial(nil, {r, g, b, a}) end
local function font(r, g, b, a) return MakeFont({used_DXUnicodeFontData = "font_dejavu_lgc_sans_22"}, {r, g, b, a or 255}) end

local CYAN     = mat(80, 200, 255, 255)
local GLASS    = mat(5, 6, 8, 225)            -- reply bar
local F_WHITE, F_DIM, F_CYAN = font(232, 235, 238), font(140, 146, 152), font(130, 215, 255)
local F_SHADOW = font(0, 0, 0, 190)

local n = 0
local function add(e, parent)
	n = n + 1
	e.name          = "paper_" .. n
	e.screenspace   = SCREEN
	e.use_mipfilter = true
	if parent then e.parent_element = parent end
	Add(e)
	return e.name
end
local function group(param, lo, hi, parent)
	local g = CreateElement "ceSimple"
	g.element_params = {param}
	g.controllers    = {{"parameter_in_range", 0, lo, hi}}
	return add(g, parent)
end
local function mesh(verts, idx, m, parent)
	local e = CreateElement "ceMeshPoly"
	e.primitivetype = "triangles"
	e.vertices      = verts
	e.indices       = idx
	e.material      = m
	return add(e, parent)
end
local function sector(r1, r2, a1, a2, segs, m, parent)
	local v, idx = {}, {}
	for i = 0, segs do
		local a = a1 + (a2 - a1) * i / segs
		local s, c = math.sin(a), math.cos(a)
		v[#v + 1] = {r1 * s, r1 * c}
		v[#v + 1] = {r2 * s, r2 * c}
	end
	for i = 0, segs - 1 do
		local k = 2 * i
		idx[#idx + 1] = k; idx[#idx + 1] = k + 1; idx[#idx + 1] = k + 3
		idx[#idx + 1] = k; idx[#idx + 1] = k + 3; idx[#idx + 1] = k + 2
	end
	return mesh(v, idx, m, parent)
end
local function ring(r, w, m, parent) return sector(r - w / 2, r + w / 2, 0, 2 * math.pi, 96, m, parent) end
local function radials(list, w, m, parent)
	local v, idx = {}, {}
	for _i, t in ipairs(list) do
		local a, r1, r2 = t[1], t[2], t[3]
		local s, c = math.sin(a), math.cos(a)
		local px, py = c * w / 2, -s * w / 2
		local k = #v
		v[k + 1] = {r1 * s - px, r1 * c - py}; v[k + 2] = {r2 * s - px, r2 * c - py}
		v[k + 3] = {r2 * s + px, r2 * c + py}; v[k + 4] = {r1 * s + px, r1 * c + py}
		idx[#idx + 1] = k; idx[#idx + 1] = k + 1; idx[#idx + 1] = k + 2
		idx[#idx + 1] = k; idx[#idx + 1] = k + 2; idx[#idx + 1] = k + 3
	end
	return mesh(v, idx, m, parent)
end
local function box(x1, y1, x2, y2, m, parent)
	return mesh({{x1, y1}, {x1, y2}, {x2, y2}, {x2, y1}}, {0, 1, 2, 0, 2, 3}, m, parent)
end
local function frame(x1, y1, x2, y2, w, m, parent)
	box(x1, y1, x2, y1 + w, m, parent); box(x1, y2 - w, x2, y2, m, parent)
	box(x1, y1, x1 + w, y2, m, parent); box(x2 - w, y1, x2, y2, m, parent)
end
local function text(str, x, y, f, parent, size, align)
	local t = CreateElement "ceStringPoly"
	t.value      = str
	t.material   = f
	t.alignment  = align or "CenterCenter"
	t.stringdefs = {size or TXT, 0.25 * (size or TXT), 0, 0}
	t.init_pos   = {x, y}
	return add(t, parent)
end
local function tex(file, u1, u2, x, y, half, color, parent)
	local e = CreateElement "ceTexPoly"
	e.vertices   = {{x - half, y - half}, {x - half, y + half}, {x + half, y + half}, {x + half, y - half}}
	e.indices    = {0, 1, 2, 0, 2, 3}
	e.tex_coords = {{u1, 1}, {u1, 0}, {u2, 0}, {u2, 1}}
	e.material   = MakeMaterial(TEX .. file, color)
	return add(e, parent)
end
local WHITE_RGBA, CYAN_RGBA = {235, 235, 235, 255}, {60, 200, 255, 255}

-- the wheel
local wheel = group("PAPER_OPEN", 0.5, 1.5)
local EXT = R_OUT + 0.07
tex("paper_wheel_base.tga", 0, 1, 0, 0, EXT, {255, 255, 255, 255}, wheel)
local TB = R_OUT * math.sin(STEP / 2) + 0.004
local function tile(file, a, parent)
	local c, s = math.cos(a), math.sin(a)
	local function rot(x, y) return {x * c + y * s, -x * s + y * c} end
	local e = CreateElement "ceTexPoly"
	e.vertices   = {rot(-TB, R_OUT - 2 * TB), rot(-TB, R_OUT), rot(TB, R_OUT), rot(TB, R_OUT - 2 * TB)}
	e.indices    = {0, 1, 2, 0, 2, 3}
	e.tex_coords = {{0, 1}, {0, 0}, {1, 0}, {1, 1}}
	e.material   = MakeMaterial(TEX .. file, {255, 255, 255, 255})
	return add(e, parent)
end
local function slot_group(p, s, parent) return group("PAPER_SLOT_" .. p .. "_" .. s, -0.5, 99, parent) end
local function alt_group(p, s, k, parent)
	if k == 1 then return group("PAPER_SLOT_" .. p .. "_" .. s, -0.5, 1.5, parent) end
	return group("PAPER_SLOT_" .. p .. "_" .. s, k - 0.5, k + 0.5, parent)
end
for p, page in pairs(PAPER_MENU) do                  -- tiles for the items each page has
	local g = group("PAPER_PAGE", p - 0.5, p + 0.5, wheel)
	for s = 1, #page.items do tile("paper_tile.tga", (s - 1) * STEP, slot_group(p, s, g)) end
end
-- selected tile: the lit sprite, turned to the selection
do
	local rot = CreateElement "ceSimple"
	rot.element_params = {"PAPER_SEL"}
	rot.controllers    = {{"rotate_using_parameter", 0, -STEP}}
	tile("paper_tile_sel.tga", 0, add(rot, group("PAPER_SEL", -0.5, PAPER_SLOTS, wheel)))
end
for p, page in pairs(PAPER_MENU) do
	local pg = group("PAPER_PAGE", p - 0.5, p + 0.5, wheel)
	for s, slot in ipairs(page.items) do
		local a = (s - 1) * STEP
		local sg = slot_group(p, s, pg)
		local x, y = R_ITEM * math.sin(a), R_ITEM * math.cos(a)
		for k, it in ipairs(slot.alts or {slot}) do
			local g = alt_group(p, s, k, sg)
			local hi = group("PAPER_SEL", s - 1.5, s - 0.5, g)
			local ly = it.icon and y - 0.030 or y
			if it.icon then
				tex("paper_icons.tga", it.icon / 8, (it.icon + 1) / 8, x, y + 0.035, ICON, {230, 233, 236, 255}, g)
				tex("paper_icons.tga", it.icon / 8, (it.icon + 1) / 8, x, y + 0.035, ICON, {80, 200, 255, 255}, hi)
			end
			text(it[1], x + 0.0028, ly - 0.0028, F_SHADOW, g)                              -- soft shadow
			text(it[1], x, ly, F_WHITE, g); text(it[1], x + 0.0012, ly, F_WHITE, g)
			text(it[1], x, ly, F_CYAN, hi); text(it[1], x + 0.0012, ly, F_CYAN, hi)
		end
		local rn = R_HUB + 0.025
		text(tostring(s), rn * math.sin(a), rn * math.cos(a), F_DIM, sg, TXT * 0.75)
	end
end
for p, page in pairs(PAPER_MENU) do
	local g = group("PAPER_PAGE", p - 0.5, p + 0.5, wheel)
	local head = page.header or "PAPERWEIGHT"
	text(head, 0.0028, 0.0132, F_SHADOW, g, TXT * 1.05)
	text(head, 0, 0.016, F_WHITE, g, TXT * 1.05); text(head, 0.0012, 0.016, F_WHITE, g, TXT * 1.05)
	text(page.shown or page.title, 0, -0.026, F_DIM, g, TXT * 0.8)
end

do
	local look = group("PAPER_LOOK_ON", 1.5, 2.5, wheel)
	local function ring(r1, r2, m, parent) return sector(r1, r2, 0, 2 * math.pi, 28, m, parent) end
	local function ctl_mesh(v, idx, m, parent, param, lo, hi)
		local e = CreateElement "ceMeshPoly"
		e.primitivetype  = "triangles"
		e.vertices       = v
		e.indices        = idx
		e.material       = m
		e.element_params = {param}
		e.controllers    = {{"parameter_in_range", 0, lo, hi}}
		return add(e, parent)
	end

	-- the beam
	local R0, R1   = R_HUB + 0.012, R_OUT
	local SEGS     = 18
	local L        = (R1 - R0) / SEGS
	local DOT      = 0.0065                        -- the pointer dot's radius
	local RET      = DOT + 0.004                   -- the beam stops this short of the pointer
	local rot = CreateElement "ceSimple"
	rot.element_params = {"PAPER_LOOK_A"}
	rot.controllers    = {{"rotate_using_parameter", 0, -1}}
	local beam = add(rot, look)
	-- the notch on the rim: a small triangle pointing out
	mesh({{-0.009, R_HUB - 0.002}, {0, R_HUB + 0.012}, {0.009, R_HUB - 0.002}}, {0, 1, 2}, mat(80, 200, 255, 230), beam)
	for k = 0, SEGS - 1 do
		local a, b = R0 + k * L, R0 + (k + 1) * L
		local f    = (k + 0.5) / SEGS                          -- 0 at the hub .. 1 out at the rim
		local wc   = 0.0020 + 0.0016 * f                       -- core half width: tapers out
		local wg   = 0.0060 + 0.0030 * f                       -- glow half width
		local quad = function(w) return {{-w, a}, {-w, b}, {w, b}, {w, a}} end
		local Q    = {0, 1, 2, 0, 2, 3}
		ctl_mesh(quad(wg), Q, mat(80, 200, 255, math.floor(20 + 45 * f)), beam, "PAPER_LOOK_R", b + RET - 0.008, 99)
		ctl_mesh(quad(wc), Q, mat(150, 225, 255, math.floor(70 + 175 * f)), beam, "PAPER_LOOK_R", b + RET - 0.008, 99)
	end

	local d = CreateElement "ceSimple"
	d.element_params = {"PAPER_LOOK_X", "PAPER_LOOK_Y"}
	d.controllers    = {{"move_left_right_using_parameter", 0, 1}, {"move_up_down_using_parameter", 1, 1}}
	local g = add(d, look)
	ring(0, DOT + 0.0025, mat(0, 0, 0, 110), g)
	ring(0, DOT, mat(150, 225, 255, 255), g)
end

-- the reply bar
if PAPER_SUBTITLES then
	local B = PAPER_BAR
	local Y, H = B.Y, B.H
	local boxes = {}
	local function line(str, x, f, size, align, id)
		local t = CreateElement "ceStringPoly"
		t.value          = str
		t.material       = f
		t.alignment      = align
		t.stringdefs     = {size, 0.25 * size, 0, 0}
		t.init_pos       = {x, Y}
		t.element_params = {"PAPER_MSG"}
		t.controllers    = {{"parameter_in_range", 0, id - 0.5, id + 0.5}}
		add(t)
	end
	for id, m in pairs(PAPER_REPLY) do
		local n, x1, xdiv = PAPER_BAR_BOX(id)
		if not boxes[n] then
			boxes[n] = true
			local g = group("PAPER_MSG_BOX", n - 0.5, n + 0.5)
			box(x1, Y - H / 2, x1 + n * B.BOX_STEP, Y + H / 2, GLASS, g)
			box(x1, Y - H / 2, x1 + 0.008, Y + H / 2, CYAN, g)
			box(xdiv - 0.0015, Y - H * 0.3, xdiv + 0.0015, Y + H * 0.3, mat(80, 200, 255, 140), g)
		end
		line(m[1], xdiv - B.GAP, F_CYAN, B.TXT * 0.8, "RightCenter", id)
		line(m[2], xdiv + B.GAP, F_WHITE, B.TXT, "LeftCenter", id)
	end
end
