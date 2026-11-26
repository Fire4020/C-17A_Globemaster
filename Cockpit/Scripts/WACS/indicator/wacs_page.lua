-- One WACS window
dofile(LockOn_Options.common_script_path .. "elements_defs.lua")
dofile(LockOn_Options.script_path .. "WACS/wacs_messages.lua")
SetScale(FOV)

local A  = GetAspect()
local sc = GetScale()

-- layout
local SIZE  = 0.85
local LEFT  = -0.78               -- x of the start of each line
local TOP   = A - 0.095           -- y of the top of the first line
local PITCH = 0.109 * SIZE        -- line spacing
local ROWS = (WACS_SCREEN == 2) and WACS_MID_ROWS or ((WACS_SCREEN == 4) and 1 or WACS_CAUTION_ROWS)
local room = (2 * A - 0.095 - 0.04) / ROWS
local K = SIZE
if room < PITCH then K = SIZE * room / PITCH; PITCH = room end
local LETTER = 0.8
if WACS_SCREEN == 4 then
	local CUE_HEIGHT = 0.22
	K = 2 * A * CUE_HEIGHT / (0.1408 * LETTER)
	PITCH = 0.109 * K
	TOP = 0.1408 * K * LETTER / 2
end
local L = K * LETTER
local TEXT = {0.1408 * L * sc, 0.0704 * L * sc, 0.0132 * L * sc, 0}

local MIPFILTER = true

local FONT = {red = "wacs_red", amber = "wacs_amber", green = "wacs_green", white = "wacs_white"}

-- power gate + panel
local root = CreateElement "ceSimple"
root.name           = "wacs_root"
root.element_params = {"WACS_POWER"}
root.controllers    = {{"parameter_in_range", 0, 0.5, 1.5}}
Add(root)

local bg = CreateElement "ceMeshPoly"
bg.name           = "wacs_bg"
bg.primitivetype  = "triangles"
bg.vertices       = {{-1, -A}, {-1, A}, {1, A}, {1, -A}}
bg.indices        = {0, 1, 2, 0, 2, 3}
bg.material       = "wacs_black"
bg.isvisible      = false
bg.parent_element = "wacs_root"
Add(bg)

-- messages
local CHAR = 0.0836 * L
local TEXT_X = LEFT + CHAR
local function rows_for(zone)
	if zone == "L" or zone == "R" then
		local t = {}; for r = 0, WACS_CAUTION_ROWS - 1 do t[#t + 1] = r end; return t
	elseif zone == "ADV" then
		local t = {}; for r = 0, WACS_ADV_ROWS - 1 do t[#t + 1] = r end; return t
	elseif zone == "WARN" then
		local t = {}; for r = WACS_WARN_FIRST, WACS_WARN_FIRST + WACS_WARN_ROWS - 1 do t[#t + 1] = r end; return t
	elseif zone == "CUE" then
		return {WACS_CUE_ROW}
	end
	return {}
end
local ZONE_SCREEN = {L = 1, R = 3, ADV = 2, WARN = 2, CUE = 4}
local ZONE_FONT   = {L = "amber", R = "amber", ADV = "green", WARN = "red", CUE = "amber"}

for n, m in ipairs(WACS_MESSAGES) do
	if ZONE_SCREEN[m.zone] == WACS_SCREEN and not wacs_pending(m) then   -- placeholders: no elements
		local font = FONT[ZONE_FONT[m.zone]]
		for v = 1, wacs_variants(m) do
			local text = wacs_text(m, v)
			for _, r in ipairs(rows_for(m.zone)) do
				local t = CreateElement "ceStringPoly"
				t.name           = "wacs_msg_" .. n .. "_v" .. v .. "_r" .. r
				t.material       = font
				t.stringdefs     = TEXT
				local cue = (m.zone == "CUE")
				t.alignment      = cue and "CenterTop" or "LeftTop"
				t.init_pos       = {cue and 0 or TEXT_X, TOP - r * PITCH, 0}
				t.value          = text
				t.additive_alpha = true
				t.use_mipfilter  = MIPFILTER
				t.element_params = {"WACS_POS_" .. n}
				local code = v * 100 + r
				t.controllers    = {{"parameter_in_range", 0, code - 0.5, code + 0.5}}
				t.parent_element = "wacs_root"
				Add(t)
			end
		end
	end
end

-- triangles
local TRI_RIGHT, TRI_LEFT = "`", "~"
local function triangle(name, x, row, glyph, font, param)
	local t = CreateElement "ceStringPoly"
	t.name           = name
	t.material       = font
	t.stringdefs     = TEXT
	t.alignment      = "LeftTop"
	t.init_pos       = {x, TOP - row * PITCH, 0}
	t.value          = glyph
	t.additive_alpha = true
	t.use_mipfilter  = MIPFILTER
	t.element_params = {param}
	t.controllers    = {{"parameter_in_range", 0, 0.5, 1.5}}
	t.parent_element = "wacs_root"
	Add(t)
end
if WACS_SCREEN == 1 or WACS_SCREEN == 3 then
	for r = 0, WACS_CAUTION_ROWS - 1 do
		triangle("wacs_ack_r" .. r, LEFT, r, TRI_RIGHT, FONT.amber, "WACS_ACK_" .. WACS_SCREEN .. "_" .. r)
	end
elseif WACS_SCREEN == 2 then
	for r = WACS_WARN_FIRST, WACS_WARN_FIRST + WACS_WARN_ROWS - 1 do   -- warnings: both ends
		triangle("wacs_wtri_l_r" .. r, LEFT, r, TRI_RIGHT, FONT.red, "WACS_WTRI_" .. r)
		triangle("wacs_wtri_r_r" .. r, -LEFT - CHAR, r, TRI_LEFT, FONT.red, "WACS_WTRI_" .. r)
	end
end

-- ANN/DIGT TEST sweep
local function block(name, x1, y1, x2, y2, mat, code)
	local b = CreateElement "ceMeshPoly"
	b.name           = name
	b.primitivetype  = "triangles"
	b.vertices       = {{x1, y1}, {x1, y2}, {x2, y2}, {x2, y1}}
	b.indices        = {0, 1, 2, 0, 2, 3}
	b.material       = mat
	b.element_params = {"WACS_SWEEP"}
	b.controllers    = {{"parameter_in_range", 0, code - 0.5, code + 0.5}}
	b.parent_element = "wacs_root"
	Add(b)
end
local SWEEP_ORDER = {[1] = 0, [2] = 1, [3] = 2}           -- screen -> which third of the sweep
if SWEEP_ORDER[WACS_SCREEN] then
	local N  = WACS_SWEEP_STEPS
	local BW = 2 / N
	local Y1, Y2 = -A + 0.02, A - 0.02
	local SPLIT = TOP - (WACS_WARN_FIRST - 0.5) * PITCH
	for k = 1, N do
		local code = SWEEP_ORDER[WACS_SCREEN] * N + k
		local x1 = -1 + (k - 1) * BW
		if WACS_SCREEN == 2 then
			block("wacs_sweep_g" .. k, x1, SPLIT, x1 + BW, Y2, "wacs_led_green", code)
			block("wacs_sweep_r" .. k, x1, Y1, x1 + BW, SPLIT, "wacs_led_red", code)
		else
			block("wacs_sweep_" .. k, x1, Y1, x1 + BW, Y2, "wacs_led_amber", code)
		end
	end
elseif WACS_SCREEN == 4 then
	block("wacs_sweep_cue", -0.98, -A + 0.02, 0.98, A - 0.02, "wacs_led_amber", 3 * WACS_SWEEP_STEPS + 1)
end
