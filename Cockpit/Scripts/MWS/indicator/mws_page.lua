-- Missile Warning System Control Indicator display (TO 1C-17A-1 Fig 1-226, items 2 and 3)
dofile(LockOn_Options.common_script_path .. "elements_defs.lua")
SetScale(FOV)

local A  = GetAspect()
local sc = GetScale()

-- layout (tune in game)
local STATUS_X = -0.50            -- centre of the STATUS half
local THREAT_X =  0.45
local LINE_Y   =  0.46
local CAPS     =  0.50
local R_ARROW  = {0.84, 1.14}
local ARROW_W  =  0.17            -- arrow base half width (fraction of A)
local R_TICK   = {0.50, 0.66}
local TICK_W   =  0.022           -- tick half width (fraction of A)
local TICKS    =  16              -- 4 a quadrant
local CLASS_Y  =  0.27
local CLASS_CAPS = 0.17

local FONT             = "mws_green"
local BRIGHT, DIM      = "mws_bright", "mws_dim"
local FONT_A, FONT_A_DIM = "mws_amber", "mws_amber_dim"

local MSG = {
	[1] = {"CI", "V1.0"},   [2] = {"MWS", "(V)2"},  [3] = {"OFP", "0001"},  [4] = {"C-17", ""},
	[5] = {"UDF", "001"},   [6] = {"MWS", "BIT"},   [7] = {"BIT", "PASS"},  [8] = {"MWS", "RDY"},
	[9] = {"IBIT", "RQST"}, [10] = {"OLFT", "RQST"}, [11] = {"OLST", "RQST"}, [12] = {"SAVE", "LOG"},
	[13] = {"CANC", "RQST"}, [14] = {"OLFT", "TEST"}, [15] = {"OLST", "TEST"}, [16] = {"LOG", "SAVD"},
	[17] = {"MW", nil},     [18] = {"8888", "8888"},
}

local function def(caps)
	local h = caps * A / 0.625
	return {h * sc, h * 0.5 * sc, 0.06 * caps * A * sc, 0}
end
local TXT = def(CAPS)

local root = CreateElement "ceSimple"
root.name           = "mws_root"
root.element_params = {"MWS_POWER"}
root.controllers    = {{"parameter_in_range", 0, 0.5, 1.5}}
Add(root)

local n = 0
local function text(value, y, params, ctl, fmt)
	if value == "" then return end
	n = n + 1
	local t = CreateElement "ceStringPoly"
	t.name           = "mws_txt_" .. n
	t.material       = FONT
	t.stringdefs     = TXT
	t.alignment      = "CenterCenter"
	t.init_pos       = {STATUS_X, y * A, 0}
	t.additive_alpha = true
	t.use_mipfilter  = true
	t.parent_element = "mws_root"
	t.element_params = params
	t.controllers    = ctl
	if fmt then t.formats = {fmt} else t.value = value end
	Add(t)
end
for id, m in pairs(MSG) do
	local show = {"parameter_in_range", 0, id - 0.5, id + 0.5}
	text(m[1], LINE_Y, {"MWS_MSG"}, {show})
	if m[2] then
		text(m[2], -LINE_Y, {"MWS_MSG"}, {show})
	else                                    -- MW: the angle of arrival, degrees
		text(nil, -LINE_Y, {"MWS_MSG", "MWS_AOA"}, {show, {"text_using_parameter", 1, 0}}, "%03.0f")
	end
end

local function mesh(verts, idx, mat, param, lo, hi)
	n = n + 1
	local e = CreateElement "ceMeshPoly"
	e.name           = "mws_mesh_" .. n
	e.primitivetype  = "triangles"
	e.vertices       = verts
	e.indices        = idx
	e.material       = mat
	e.init_pos       = {THREAT_X, 0, 0}
	e.additive_alpha = true
	e.parent_element = "mws_root"
	e.element_params = {param}
	e.controllers    = {{"parameter_in_range", 0, lo, hi}}
	Add(e)
end

local QUAD_DEG = {315, 45, 225, 135}
local function polar(r, deg)
	local a = math.rad(deg)
	return r * A * math.sin(a), r * A * math.cos(a)
end
for q = 1, 4 do
	local d = QUAD_DEG[q]
	local tx, ty = polar(R_ARROW[2], d)
	local bx, by = polar(R_ARROW[1], d)
	local px, py = polar(ARROW_W, d + 90)   -- across the arrow
	local verts = {{tx, ty}, {bx + px, by + py}, {bx - px, by - py}}
	mesh(verts, {0, 1, 2}, DIM,    "MWS_Q" .. q, 0.5, 1.5)
	mesh(verts, {0, 1, 2}, BRIGHT, "MWS_Q" .. q, 1.5, 2.5)
end
local function class(letter, y)
	for _, v in ipairs({{FONT_A_DIM, 0.5, 1.5}, {FONT_A, 1.5, 2.5}}) do
		n = n + 1
		local t = CreateElement "ceStringPoly"
		t.name           = "mws_cls_" .. n
		t.material       = v[1]
		t.stringdefs     = def(CLASS_CAPS)
		t.alignment      = "CenterCenter"
		t.init_pos       = {THREAT_X, y * A, 0}
		t.additive_alpha = true
		t.use_mipfilter  = true
		t.parent_element = "mws_root"
		t.element_params = {"MWS_ROSE"}
		t.controllers    = {{"parameter_in_range", 0, v[2], v[3]}}
		t.value          = letter
		Add(t)
	end
end
class("D",  CLASS_Y)       -- designator
class("BR", 0)             -- beam rider
class("R", -CLASS_Y)       -- rangefinder

for i = 0, TICKS - 1 do
	local d = (i + 0.5) * 360 / TICKS
	local ix, iy = polar(R_TICK[1], d)
	local ox, oy = polar(R_TICK[2], d)
	local px, py = polar(TICK_W, d + 90)
	local verts = {{ix + px, iy + py}, {ox + px, oy + py}, {ox - px, oy - py}, {ix - px, iy - py}}
	mesh(verts, {0, 1, 2, 0, 2, 3}, DIM,    "MWS_ROSE", 0.5, 1.5)
	mesh(verts, {0, 1, 2, 0, 2, 3}, BRIGHT, "MWS_ROSE", 1.5, 2.5)
end
