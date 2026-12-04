-- C-17A CNC (Communication Navigation Control) display, laid out from real cockpit photos
dofile(LockOn_Options.common_script_path .. "elements_defs.lua")
SetScale(METERS)

local PFX = CNC_PFX or "CNC_"

local W = 0.0441    -- half width  (centre -> CNC_Left_Right)
local H = 0.0367    -- half height (centre -> CNC_Left_Bottom)

local AMBER      = "cnc_amber"
local GREEN      = "cnc_green"
local AMBER_LINE = "cnc_amber_line"
local BLACK      = "cnc_black"

local SIDE  = {0.0030, 0.00157, 0, 0}
local SMALL = {0.0034, 0.00180, 0, 0}   -- STBY / ACT
local TITLE = {0.0062, 0.0033, 0, 0}
local BIG   = {0.0072, 0.0038, 0, 0}
local MID   = {0.0060, 0.00305, 0, 0}  -- STBY value (a bit smaller than ACT)
local SK    = {0.0030, 0.00165, 0, 0}   -- softkey labels / info line

local ROWS = {0.0243, 0.0126, 0.0006, -0.0113, -0.0229}

local FMTS = {"%.1f", "%.2f", "%.3f", "%.0f", "%04.0f", "%.0fX", "%.0fY", "CH%02.0f", "CH--", "%02.0f"}

-- root (power gate)
local root = CreateElement "ceSimple"
root.name           = "cnc_root"
root.element_params = {PFX .. "POWER"}
root.controllers    = {{"parameter_in_range", 0, 0.5, 1.5}}
Add(root)

local PARENT = root.name

local function quad(name, x1, y1, x2, y2, mat, hidden, params, ctl)
	local e = CreateElement "ceMeshPoly"
	e.name           = name
	e.primitivetype  = "triangles"
	e.vertices       = {{x1, y1}, {x1, y2}, {x2, y2}, {x2, y1}}
	e.indices        = {0, 1, 2, 0, 2, 3}
	e.material       = mat
	e.additive_alpha = true
	if hidden then e.isvisible = false end
	if params then e.element_params = params; e.controllers = ctl end
	e.parent_element = PARENT
	Add(e)
	return e
end

local NVG_GREEN = {40 / 255, 230 / 255, 60 / 255}
local function nvg_ctl(params, ctl)
	params[#params + 1] = PFX .. "NVG"
	ctl[#ctl + 1] = {"change_color_when_parameter_equal_to_number", #params - 1, 1, NVG_GREEN[1], NVG_GREEN[2], NVG_GREEN[3]}
end
local function text(name, x, y, value, defs, font, align, show, live, nvg)
	local t = CreateElement "ceStringPoly"
	t.name           = name
	t.material       = font
	t.stringdefs     = defs
	t.alignment      = align or "LeftCenter"
	t.init_pos       = {x, y, 0}
	t.value          = value
	t.additive_alpha = true
	t.use_mipfilter  = true      -- smoother small text (as the AH-64 does)
	t.parent_element = PARENT
	local params, ctl = {}, {}
	for _, c in ipairs(show or {}) do
		params[#params + 1] = c[1]
		if c[3] then
			ctl[#ctl + 1] = {"parameter_in_range", #params - 1, c[2] - 0.01, c[3] + 0.01}
		else
			ctl[#ctl + 1] = {"parameter_in_range", #params - 1, c[2] - 0.5, c[2] + 0.5}
		end
	end
	if live then
		params[#params + 1] = live[1]
		t.formats = {live[2]}
		ctl[#ctl + 1] = {"text_using_parameter", #params - 1, 0}
	end
	if nvg then nvg_ctl(params, ctl) end
	if #params > 0 then
		t.element_params = params
		t.controllers    = ctl
	end
	Add(t)
	return t
end

-- background
quad("cnc_bg", -W, -H, W, H, BLACK, true)

-- power-up sequence
local boot_amber = CreateElement "ceMeshPoly"
boot_amber.name           = "cnc_boot_amber"
boot_amber.primitivetype  = "triangles"
boot_amber.vertices       = {{-W, -H}, {-W, H}, {W, H}, {W, -H}}
boot_amber.indices        = {0, 1, 2, 0, 2, 3}
boot_amber.material       = AMBER_LINE
boot_amber.additive_alpha = true
boot_amber.element_params = {PFX .. "BOOT"}
boot_amber.controllers    = {{"parameter_in_range", 0, 0.5, 1.5}}
boot_amber.parent_element = root.name
Add(boot_amber)

local TCOLS, TROWS = 11, 9
local TEST_COLOURS = {
	{250, 240, 150}, {150, 240, 110}, {240, 140, 140}, {245, 205, 95},
	{ 90, 200,  60}, {235,  85,  60}, "split",      -- "split" = blue top half, red bottom half
}
local TBLUE = MakeMaterial(nil, {40, 110, 150, 255})
local TRED  = MakeMaterial(nil, {235, 85, 60, 255})
local tmat = {}
for i, col in ipairs(TEST_COLOURS) do
	if col ~= "split" then tmat[i] = MakeMaterial(nil, {col[1], col[2], col[3], 255}) end
end
local test = CreateElement "ceSimple"
test.name           = "cnc_test"
test.element_params = {PFX .. "TEST"}
test.controllers    = {{"parameter_in_range", 0, 0.5, 1.5}}
test.parent_element = root.name
Add(test)
local function cmask(name, x1, y1, x2, y2, level, params, ctl)
	local e = CreateElement "ceMeshPoly"
	e.name = name; e.primitivetype = "triangles"
	e.vertices = {{x1, y1}, {x1, y2}, {x2, y2}, {x2, y1}}; e.indices = {0, 1, 2, 0, 2, 3}
	e.material = AMBER_LINE; e.isvisible = false; e.isdraw = true
	e.h_clip_relation = h_clip_relations.REWRITE_LEVEL; e.level = level
	if params then e.element_params = params; e.controllers = ctl end
	e.parent_element = "cnc_test"
	Add(e)
end
local cw, ch = 2 * W / TCOLS, 2 * H / TROWS
cmask("cnc_tm0", -W - 0.01, -H - 0.01, W + 0.01, H + 0.01, 1)
cmask("cnc_tm1", -W, H, W, H + 2 * H, 3, {PFX .. "TEST_ROWS"}, {{"move_up_down_using_parameter", 0, -ch}})
cmask("cnc_tm2", -3 * W, H - ch, -W, H, 3, {PFX .. "TEST_ROWS", PFX .. "TEST_COLS"},
      {{"move_up_down_using_parameter", 0, -ch}, {"move_left_right_using_parameter", 1, cw}})
local lists = {}
local function addq(key, mat, x1, y1, x2, y2)
	lists[key] = lists[key] or {mat = mat, v = {}, i = {}}
	local L_ = lists[key]
	local b = #L_.v
	L_.v[b + 1] = {x1, y1}; L_.v[b + 2] = {x1, y2}; L_.v[b + 3] = {x2, y2}; L_.v[b + 4] = {x2, y1}
	for _, n in ipairs({0, 1, 2, 0, 2, 3}) do L_.i[#L_.i + 1] = b + n end
end
for r = 0, TROWS - 1 do
	for c = 0, TCOLS - 1 do
		local ci = (c + 3 * r) % #TEST_COLOURS + 1      -- diagonal colour bands like the photo
		local x1, x2 = -W + c * cw, -W + (c + 1) * cw
		local y1, y2 =  H - (r + 1) * ch, H - r * ch
		if TEST_COLOURS[ci] == "split" then
			addq("blue", TBLUE, x1, (y1 + y2) / 2, x2, y2)
			addq("red", TRED, x1, y1, x2, (y1 + y2) / 2)
		else
			addq(ci, tmat[ci], x1, y1, x2, y2)
		end
	end
end
for key, L_ in pairs(lists) do
	local e = CreateElement "ceMeshPoly"
	e.name = "cnc_tp_" .. tostring(key); e.primitivetype = "triangles"
	e.vertices = L_.v; e.indices = L_.i; e.material = L_.mat; e.additive_alpha = true
	e.h_clip_relation = h_clip_relations.COMPARE; e.level = 3
	e.parent_element = "cnc_test"
	Add(e)
end

local main = CreateElement "ceSimple"
main.name           = "cnc_main"
main.element_params = {PFX .. "BOOT", PFX .. "TEST"}        -- hidden during boot and lamp test
main.controllers    = {{"parameter_in_range", 0, -0.5, 0.5}, {"parameter_in_range", 1, -0.5, 0.5}}
main.parent_element = root.name
Add(main)
PARENT = main.name

-- SKE flight command area
do
	local FY = 0.0322
	quad("cnc_fci_line", -W + 0.0010, 0.0281, W - 0.0010, 0.0285, "cnc_green_line", false,
	     {"SKE_ON"}, {{"parameter_in_range", 0, 0.5, 1.5}})
	text("cnc_fci_rec", -W + 0.0030, FY, "REC", SK, GREEN, "LeftCenter", {{"SKE_ON", 1}})
	text("cnc_fci_xmit", 0.0020, FY, "XMIT", SK, GREEN, "LeftCenter", {{"SKE_ON", 1}})
	text("cnc_fci_e", 0.0150, FY, "E", SK, GREEN, "LeftCenter", {{"SKE_ON", 1}, {"SKE_XMIT_E", 1}})
	local SX = 0.0215                                  -- symbol centre
	text("cnc_fci_minus", SX, FY, "-", SK, GREEN, "CenterCenter", {{"SKE_ON", 1}, {"SKE_XMIT_PREP", 2}})
	text("cnc_fci_plus",  SX, FY, "+", SK, GREEN, "CenterCenter", {{"SKE_ON", 1}, {"SKE_XMIT_PREP", 6}})
	-- arrows: a stem and a head (meshes)
	local function arrow(id, code, dx, dy, SX, prm)
		local params = {"SKE_ON", prm}
		local ctl = {{"parameter_in_range", 0, 0.5, 1.5}, {"parameter_in_range", 1, code - 0.5, code + 0.5}}
		local L, T, Hh = 0.0022, 0.00035, 0.0011
		local x1, y1, x2, y2 = SX - dx * L, FY - dy * L, SX + dx * L, FY + dy * L
		if dx ~= 0 then quad("cnc_fci_s" .. id, math.min(x1, x2), FY - T, math.max(x1, x2), FY + T, "cnc_green_line", false, params, ctl)
		else quad("cnc_fci_s" .. id, SX - T, math.min(y1, y2), SX + T, math.max(y1, y2), "cnc_green_line", false, params, ctl) end
		local e = CreateElement "ceMeshPoly"
		e.name = "cnc_fci_h" .. id; e.primitivetype = "triangles"
		local px, py = -dy, dx                          -- perpendicular
		e.vertices = {{x2 + dx * Hh * 0.6, y2 + dy * Hh * 0.6}, {x2 - dx * Hh + px * Hh, y2 - dy * Hh + py * Hh},
		              {x2 - dx * Hh - px * Hh, y2 - dy * Hh - py * Hh}}
		e.indices = {0, 1, 2}; e.material = "cnc_green_line"; e.additive_alpha = true
		e.element_params = params; e.controllers = ctl; e.parent_element = PARENT
		Add(e)
	end
	arrow("l", 1, -1, 0, SX, "SKE_XMIT_PREP"); arrow("d", 3, 0, -1, SX, "SKE_XMIT_PREP")
	arrow("u", 5, 0, 1, SX, "SKE_XMIT_PREP"); arrow("r", 7, 1, 0, SX, "SKE_XMIT_PREP")
	-- received: the same symbols after REC
	local RX = -W + 0.0170
	text("cnc_fci_re", -W + 0.0105, FY, "E", SK, GREEN, "LeftCenter", {{"SKE_ON", 1}, {"SKE_REC_E", 1}})
	text("cnc_fci_rminus", RX, FY, "-", SK, GREEN, "CenterCenter", {{"SKE_ON", 1}, {"SKE_REC_PREP", 2}})
	text("cnc_fci_rplus",  RX, FY, "+", SK, GREEN, "CenterCenter", {{"SKE_ON", 1}, {"SKE_REC_PREP", 6}})
	arrow("rl", 1, -1, 0, RX, "SKE_REC_PREP"); arrow("rd", 3, 0, -1, RX, "SKE_REC_PREP")
	arrow("ru", 5, 0, 1, RX, "SKE_REC_PREP"); arrow("rr", 7, 1, 0, RX, "SKE_REC_PREP")
end

-- LSK labels (fixed, green)
local LEFT  = {"COM", "UHF", "VHF", "HF", ""}
local RIGHT = {"NAV", "TAC", "ADF", "IFF", ""}
for i = 1, 5 do
	if LEFT[i]  ~= "" then text("cnc_lk" .. i, -W + 0.0025, ROWS[i], LEFT[i],  SIDE, GREEN, "LeftCenter")  end
	if RIGHT[i] ~= "" then text("cnc_rk" .. i,  W - 0.0025, ROWS[i], RIGHT[i], SIDE, GREEN, "RightCenter") end
end

-- title area
local TY, TX = 0.0218, -0.0285
local TITLES = {"COM1", "COM2", "UHF", "VHF", "HF1", "NAV1", "TAC", "LF-ADF", "IFF-M3A", "HF2", "NAV2", "IFF-M1"}
for m, t in ipairs(TITLES) do
	text("cnc_title" .. m, TX, TY, t, TITLE, AMBER, "LeftCenter", {{PFX .. "MODE", m}}, nil, true)
end
local STATS = {"GRD", "STB", "NML", "EMR", "DF", "ANT", "REC", "T/R", "A/REC", "AT/R", "MAN"}
for k, t in ipairs(STATS) do
	text("cnc_stat" .. k, 0.0330, TY, t, TITLE, (t == "EMR") and AMBER or GREEN, "RightCenter", {{PFX .. "STAT", k}})
end
text("cnc_crs", 0.0030, 0.0152, nil, SK, GREEN, "CenterCenter", {{PFX .. "CRS_SHOW", 1}}, {PFX .. "CRS", "%03.0f"})

-- STBY (left) and ACT (boxed, right)
local BX1, BY1, BX2, BY2, T = -0.0057, 0.0111, 0.0338, -0.0135, 0.0008
local function value_line(slot, x, y, defs)
	for i, f in ipairs(FMTS) do
		text("cnc_" .. slot .. "_f" .. i, x, y, nil, defs, AMBER, "CenterCenter",
		     {{PFX .. slot .. "_FMT", i}}, {PFX .. slot, f}, true)
	end
end
value_line("STBY_UP", -0.0224,  0.0060, MID)
value_line("STBY_LO", -0.0224, -0.0067, MID)
value_line("ACT_UP",   0.0140,  0.0062, BIG)
value_line("ACT_LO",   0.0140, -0.0078, BIG)
do
	local adv = 0.0046
	for i = 1, 4 do
		text("cnc_id" .. i, 0.0140 + (i - 2.5) * adv, 0.0062, nil, BIG, AMBER, "CenterCenter",
		     {{PFX .. "ID_ON", 1}}, {PFX .. "ID_" .. i, "%c"}, true)
	end
end
text("cnc_stby_lbl", -0.0224, -0.0004, "STBY", SMALL, GREEN, "CenterCenter")   -- fixed green labels
text("cnc_act_lbl",   0.0140, -0.0008, "ACT",  SMALL, GREEN, "CenterCenter")
-- a rectangle outline as ONE mesh (four edge quads)
local function frame(name, x1, y1, x2, y2, t, mat, params, ctl)
	local e = CreateElement "ceMeshPoly"
	e.name = name; e.primitivetype = "triangles"
	local v, idx = {}, {}
	for _, r in ipairs({{x1, y2 - t, x2, y2}, {x1, y1, x2, y1 + t}, {x1, y1, x1 + t, y2}, {x2 - t, y1, x2, y2}}) do
		local b = #v
		v[b + 1] = {r[1], r[2]}; v[b + 2] = {r[1], r[4]}; v[b + 3] = {r[3], r[4]}; v[b + 4] = {r[3], r[2]}
		for _, k in ipairs({0, 1, 2, 0, 2, 3}) do idx[#idx + 1] = b + k end
	end
	e.vertices = v; e.indices = idx; e.material = mat; e.additive_alpha = true
	if params then e.element_params = params; e.controllers = ctl end
	e.parent_element = PARENT
	Add(e)
end
do
	local params, ctl = {}, {}
	nvg_ctl(params, ctl)
	frame("cnc_box", BX1, BY2, BX2, BY1, T, AMBER_LINE, params, ctl)
end

-- special annunciation line
local AY = -0.0188
text("cnc_ann_ident", -0.0230, AY, "IDENT", SK, GREEN, "LeftCenter", {{PFX .. "ANN_IDENT", 1}})
text("cnc_ann_code",  -0.0050, AY, nil,     SK, GREEN, "LeftCenter", {{PFX .. "ANN_IDENT", 1}}, {PFX .. "ANN_CODE", "%04.0f"})
text("cnc_ann_emerg", -0.0050, AY, "EMERG", SK, AMBER, "LeftCenter", {{PFX .. "ANN_EMERG", 1}})

-- Mode Select Key labels
local function skx(i) return -0.0369 + (i - 1) * 0.0153 end
local SKY = -0.0315
local MSK_LABELS = {"MODE", "ECCM", "8.33", "SQL", "GRD", "DF", "MUTE", "SQL LO", "SQL MED",
                    "SQL HI", "V/L", "MLS", "REC", "T/R", "A/REC", "AT/R", "ADF", "ANT", "S/N",
                    "M3A", "M1", "EMR"}
local KEY_LABELS = {{1, 11, 17, 19}, {2, 6, 7, 12, 13, 18, 20}, {3, 14, 21}, {4, 8, 9, 10, 15}, {16}, {5, 22}}
for i = 1, 6 do
	for _k, j in ipairs(KEY_LABELS[i]) do
		text("cnc_msk" .. i .. "_" .. j, skx(i), SKY, MSK_LABELS[j], SK, GREEN, "CenterCenter", {{PFX .. "MSK_LBL_" .. i, j}})
	end
end
local function skbox(i)
	local x, y = skx(i), SKY
	local bw, bh, t = 0.0070, 0.0034, 0.0006
	local params, ctl = {PFX .. "MSK_BOX_" .. i}, {{"parameter_in_range", 0, 0.5, 1.5}}
	local xl, xr = math.max(x - bw, -W + 0.0004), math.min(x + bw, W - 0.0004)   -- keep on the glass
	frame("cnc_skbox" .. i, xl, y - bh, xr, y + bh, t, "cnc_green_line", params, ctl)
end
for i = 1, 6 do skbox(i) end

-- brightness
for k = 1, 30 do
	local e = CreateElement "ceMeshPoly"
	e.name            = "cnc_dim_" .. k
	e.primitivetype   = "triangles"
	e.vertices        = {{-W, -H}, {-W, H}, {W, H}, {W, -H}}
	e.indices         = {0, 1, 2, 0, 2, 3}
	e.material        = "mfd_dim"
	e.additive_alpha  = false
	e.element_params  = {PFX .. "DIM"}
	e.controllers     = {{"parameter_in_range", 0, k - 0.5, 99}}
	e.parent_element  = root.name
	Add(e)
end
