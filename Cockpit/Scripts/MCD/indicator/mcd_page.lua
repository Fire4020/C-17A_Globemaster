dofile(LockOn_Options.common_script_path .. "elements_defs.lua")
SetScale(FOV)

local N   = MCD_N or 1
local PFX = "MCD_" .. N .. "_"
local A   = GetAspect()
local sc  = GetScale()

-- layout
local ROWS   = 14
local MARGIN = 0.05                            -- in from the glass edges
local PITCH  = 2 * A / ROWS
local function row_y(r) return A - (r - 0.5) * PITCH end
local MENU_CAPS = math.min(0.95 * PITCH, (2 - 2 * MARGIN) / 23 / (0.5 / 0.625 + 0.10))
local CAPS   = math.min(0.72 * PITCH, MENU_CAPS)
local function def(caps)
	local h = caps / 0.625
	return {h * sc, h * 0.5 * sc, 0.10 * caps * sc, 0}
end
local function adv(caps) return ((caps / 0.625) * 0.5 + 0.10 * caps) * 1.05 end   -- per character
local MENU = def(MENU_CAPS)
local BIG, MED, SMALL = def(CAPS), def(0.85 * CAPS), def(0.70 * CAPS)
local function char_w(caps) return (caps / 0.625) * 0.5 + 0.10 * caps end
local GREEN, BLACK, BOX = "mcd_green", "mcd_black", "mcd_box_green"
local XL, XR = -1 + MARGIN, 1 - MARGIN
local function label_y(i) return row_y(2 * i) end      -- LSK pair i: small label line
local function data_y(i)  return row_y(2 * i + 1) end  --             large data line

-- helpers
local root = CreateElement "ceSimple"
root.name           = "mcd" .. N .. "_root"
root.element_params = {PFX .. "POWER"}
root.controllers    = {{"parameter_in_range", 0, 0.5, 1.5}}
Add(root)

local count = 0
local function name() count = count + 1; return "mcd" .. N .. "_e" .. count end
local function group(parent, param, lo, hi)
	local g = CreateElement "ceSimple"
	g.name           = name()
	g.element_params = {param}
	g.controllers    = {{"parameter_in_range", 0, lo, hi}}
	g.parent_element = parent
	Add(g)
	return g.name
end
-- fixed text, or a numeric parameter with a format (fmt / param)
local function text(str, x, y, d, align, parent, o)
	o = o or {}
	local t = CreateElement "ceStringPoly"
	t.name           = name()
	t.material       = o.font or GREEN
	t.stringdefs     = d
	t.alignment      = align
	t.init_pos       = {x, y, 0}
	t.additive_alpha = o.font ~= BLACK
	t.use_mipfilter  = true
	t.parent_element = parent
	if o.param then
		t.element_params = {o.param}
		t.formats        = {str}
		t.controllers    = {{"text_using_parameter", 0, 0}}
	else
		t.value = str
	end
	Add(t)
end
local function box(x1, y1, x2, y2, parent)
	local e = CreateElement "ceMeshPoly"
	e.name           = name()
	e.primitivetype  = "triangles"
	e.vertices       = {{x1, y1}, {x1, y2}, {x2, y2}, {x2, y1}}
	e.indices        = {0, 1, 2, 0, 2, 3}
	e.material       = BOX
	e.parent_element = parent
	Add(e)
end
local function item(str, side, y, parent, inverse, menu)
	local d, caps = menu and MENU or BIG, menu and MENU_CAPS or CAPS
	local x, al = (side == "L") and XL or XR, (side == "L") and "LeftCenter" or "RightCenter"
	if inverse then
		local w, pad = (#str + 0.5) * char_w(caps), 0.25 * caps
		local x1 = (side == "L") and x - pad or x - w - pad
		box(x1, y - 0.62 * caps, x1 + w + 2 * pad, y + 0.62 * caps, parent)
		text(str, x, y, d, al, parent, {font = BLACK})
	else
		text(str, x, y, d, al, parent)
	end
end
local function new_page(id, title, num, menu)
	local g = group(root.name, PFX .. "PAGE", id - 0.5, id + 0.5)
	if title then text(title, 0, row_y(menu and 1.4 or 1.2), menu and MENU or BIG, "CenterCenter", g) end
	if num then text(num, XR, row_y(14), SMALL, "RightCenter", g) end
	return g
end
local function menu_page(id, title, num, Lm, Rm)
	local g = new_page(id, title, num, true)
	for _i, s in ipairs({"L", "R"}) do
		local list = (s == "L") and Lm or Rm
		for i = 1, 6 do
			local it = list and list[i]
			if it then
				if type(it) == "table" then item(it[1], s, data_y(i), g, it.inverse, true)
				else item(it, s, data_y(i), g, false, true) end
			end
		end
	end
	return g
end
local function placeholder(id, title)
	local g = new_page(id, title)
	text("NOT AVAILABLE", 0, row_y(7), BIG, "CenterCenter", g)
	item("RETURN>", "R", data_y(6), g)
end

local function latlon(x, y, d, caps, style, parent, pre)
	pre = pre or "MCD_"
	local g = group(parent, pre .. "POS_OK", 0.5, 1.5)
	local w = adv(caps)
	local col = 0
	local function at(c) return x + c * w end
	local function piece(str, param, c)
		text(str, at(c), y, d, "LeftCenter", g, {param = param})
	end
	local function hemi(param, pos, neg, c)
		text(pos, at(c), y, d, "LeftCenter", group(g, param, 0.5, 1.5))
		text(neg, at(c), y, d, "LeftCenter", group(g, param, -0.5, 0.5))
	end
	local function degree(c)                     -- small raised o in its own character cell
		text("o", at(c) + 0.15 * w, y + 0.32 * caps, def(0.55 * caps), "LeftCenter", g)
	end
	local function coord(hp, pos, neg, dparam, ddig, c)
		hemi(hp, pos, neg, c); c = c + 1
		local dpar = (style == "dm") and dparam .. "DMD" or dparam .. "D"
		piece("%0" .. ddig .. ".0f", dpar, c); c = c + ddig
		degree(c); c = c + 1
		if style == "dms" then
			piece("%02.0f'", dparam .. "M", c); c = c + 3
			piece("%04.1f", dparam .. "S", c); c = c + 4
		else
			piece("%04.1f", dparam .. "MD", c); c = c + 4
		end
		return c
	end
	local c = coord(pre .. "LAT_N", "N", "S", pre .. "LAT_", 2, 0)
	coord(pre .. "LON_E", "E", "W", pre .. "LON_", 3, c + 1)
	return (style == "dms") and 24 or 18
end

-- 1 MSN INDEX 1 (photo)
local MSN1_L = {"<MSN INIT", "<NAV SENSOR", {"<ROUTE DATA", inverse = true}, "<WT-CG", "<FUEL PLAN", "<GPWS/TAWS"}
local MSN1_R = {{"TOLD MENU>", inverse = true}, "APPROACH>", "A/D MENU>", "R/Z MENU>", "AOC MENU>", "ATS MENU>"}
menu_page(1, "MSN INDEX 1", "1/2", MSN1_L, MSN1_R)
menu_page(2, "MSN INDEX 2", "2/2", {"<DTC LOAD", "<NAV EMIT", "<TACAN/ADF", "<MAG VAR"},
          {"COMM EMIT>", "IFF MODES>", "PERF>"})

-- 3 COMM INDEX 1
do
	local g = menu_page(3, "COMM INDEX 1", "1/2", {"<COM RADIOS", "<UHF/VHF RADIOS", "<HF RADIOS", "<TCAS MODES"},
		{"COM 1>", "COM 2>", "UHF>", "VHF>", "HF 1>", "HF 2>"})
	text("PRESETS", XR, label_y(1), SMALL, "RightCenter", g)
	text("*QUICK OFF", XL, data_y(6), MENU, "LeftCenter", group(g, PFX .. "QUICK", 0.5, 1.5))
	text("*QUICK ON",  XL, data_y(6), MENU, "LeftCenter", group(g, PFX .. "QUICK", -0.5, 0.5))
end

-- 5 COMM/NAV SUMMARY
do
	local g = new_page(5, "COMM/NAV SUMMARY")
	local rows = {
		{"COM 1", "CNC_COM1_MHZ", "%.3f", "COM 2", "CNC_COM2_MHZ", "%.3f"},
		{"UHF", "CNC_UHF_MHZ", "%.3f", "VHF", "CNC_VHF_MHZ", "%.3f"},
		{"HF 1", "CNC_HF_MHZ", "%.3f", "HF 2", "CNC_HF2_MHZ", "%.3f"},
		{"NAV 1", "CNC_VL_MHZ", "%.2f", "NAV 2", "CNC_VL2_MHZ", "%.2f"},
		{"ADF", "CNC_ADF_KHZ", "%.0f", "IFF M3A", "CNC_IFF_CODE", "%04.0f"},
	}
	for i, r in ipairs(rows) do
		text(r[1], XL, label_y(i), SMALL, "LeftCenter", g)
		text(r[2 + 0] and r[3], XL, data_y(i), BIG, "LeftCenter", g, {param = r[2]})
		text(r[4], XR, label_y(i), SMALL, "RightCenter", g)
		text(r[6], XR, data_y(i), BIG, "RightCenter", g, {param = r[5]})
	end
	text("TACAN", XL, label_y(6), SMALL, "LeftCenter", g)
	text("%.0fX", XL, data_y(6), BIG, "LeftCenter", group(g, "CNC_TAC_Y", -0.5, 0.5), {param = "CNC_TAC_CHAN"})
	text("%.0fY", XL, data_y(6), BIG, "LeftCenter", group(g, "CNC_TAC_Y", 0.5, 1.5), {param = "CNC_TAC_CHAN"})
end

-- 6 MSN INITIALIZE (Fig 1-266)
do
	local g = new_page(6, "MSN INITIALIZE")
	text("C-17A F117-PW-100", XL, label_y(1), MED, "LeftCenter", g)
	text("FLT", XR, label_y(1), SMALL, "RightCenter", g)
	text("AD1334", XR, data_y(1), BIG, "RightCenter", g)
	text("NAV DB", XL, label_y(2), SMALL, "LeftCenter", g)
	text("WNDB200104", XL, data_y(2), BIG, "LeftCenter", g)
	text("ACTIVE", XR, label_y(2), SMALL, "RightCenter", g)
	text("0104-2804", XR, data_y(2), BIG, "RightCenter", g)
	text("OPS PROG", XL, label_y(3), SMALL, "LeftCenter", g)
	text("P7101J", XL, data_y(3), BIG, "LeftCenter", g)
	text("ALTN", XR, label_y(3), SMALL, "RightCenter", g)
	text("2904-2605*", XR, data_y(3), BIG, "RightCenter", g)
	text("GMT/DDMMYY", XR, label_y(4), SMALL, "RightCenter", g)
	local dg = group(g, "MCD_DATE_OK", 0.5, 1.5)
	text("/%06.0f", XR, data_y(4), BIG, "RightCenter", dg, {param = "MCD_DATE"})
	text("%06.0fz", XR - 7 * adv(CAPS), data_y(4), BIG, "RightCenter", dg, {param = "MCD_GMT"})
	text("%06.0fz", XR, data_y(4), BIG, "RightCenter", group(g, "MCD_DATE_OK", -0.5, 0.5), {param = "MCD_GMT"})
	text("PPOS", XL, label_y(5), SMALL, "LeftCenter", g)
	latlon(XL, data_y(5), MED, 0.85 * CAPS, "dms", g)
	text("DATABASE", XL, label_y(6), SMALL, "LeftCenter", g)
	item("<LOADING", "L", data_y(6), g)
	item("RETURN>", "R", data_y(6), g)
end

-- 7 NAV SENSORS - IRS (Fig 1-265)
do
	local g = new_page(7, "NAV SENSORS - IRS", "1/5")
	local lw = adv(0.70 * CAPS)                           -- label character width
	local pw = adv(0.85 * CAPS)                           -- position character width
	local STAT = {"OFF", "ALN", "ALN*", "NAV*", "NAV", "DNAV", "ATT"}
	for i = 1, 4 do
		local lx = XL + 0.5 * lw
		text("IRU" .. i .. "  FOM-", lx, label_y(i), SMALL, "LeftCenter", g)
		text("%.0f", lx + 10 * lw, label_y(i), SMALL, "LeftCenter",
		     group(g, "IRS_FOM_" .. i, 0.5, 99), {param = "IRS_FOM_" .. i})
		local on = group(g, "IRS_MODE_" .. i, 0.5, 9)
		latlon(XL + pw, data_y(i), MED, 0.85 * CAPS, "dm", on)
		local br = group(on, "IRS_PRE_" .. i, 0.5, 1.5)     -- PRE-ALIGN brackets
		text("[", XL, data_y(i), MED, "LeftCenter", br)
		text("]", XL + 19 * pw, data_y(i), MED, "LeftCenter", br)
		for v, w in ipairs(STAT) do
			text(w, XR, data_y(i), MED, "RightCenter", group(g, "IRS_STAT_" .. i, v - 0.5, v + 0.5))
		end
	end
	local gps = group(g, "IRS_MODE_1", 0.5, 9)              -- GPS 1 is embedded in IRU 1
	text("GPS1  ERR-1  HE-32FT", XL + 0.5 * lw, label_y(5), SMALL, "LeftCenter", gps)
	latlon(XL + pw, data_y(5), MED, 0.85 * CAPS, "dm", gps)
	text("ALN*", XR, data_y(5), MED, "RightCenter", group(g, "IRS_SELECT_ALL", 2.5, 3.5))
	text("NAV*", XR, data_y(5), MED, "RightCenter", group(g, "IRS_SELECT_ALL", 3.5, 4.5))
	text("OVHT PROTECT", XL + 0.5 * lw, label_y(6), SMALL, "LeftCenter", g)
	text(">ON",  XL, data_y(6), BIG, "LeftCenter", group(g, PFX .. "OVHT", 0.5, 1.5))
	text(">OFF", XL, data_y(6), BIG, "LeftCenter", group(g, PFX .. "OVHT", -0.5, 0.5))
	item("RETURN>", "R", data_y(6), g)
	text("REALIGN IRU %.0f", XL, row_y(14), SMALL, "LeftCenter", group(g, "IRS_REALIGN", 0.5, 4.5),
	     {param = "IRS_REALIGN"})
end

-- 40 INDEX
local IDX_L = {"<COMM", "<MSN", "<SKE", "<POS FIX", "<SEC PLN", "<DTC LOAD"}
local IDX_R = {"FLT PLN>", "PROG>", "DEP ARR>", "PRFM>", "TOLD>", "FPL OPTS>"}
menu_page(40, "INDEX", nil, IDX_L, IDX_R)
for id, t in pairs({[53] = "ATC", [55] = "FMC COMM"}) do placeholder(id, t) end
for _i, i in ipairs({1, 5}) do placeholder(46 + i, (IDX_R[i]:gsub(">", ""))) end

-- 60 DTC LOAD (our page)
do
	local g = new_page(60, "DTC LOAD")
	text("SLOT", XL, label_y(1), SMALL, "LeftCenter", g)
	local SRC = {[0] = "EMPTY", [1] = "MISSION", [3] = "TEST", [4] = "FILE", [5] = "STANDARD",
	             [6] = "EXPORT", [7] = "SEND"}
	for v, w in pairs(SRC) do
		text(w, XL, data_y(1), BIG, "LeftCenter", group(g, "DTC_SLOT_SRC", v - 0.5, v + 0.5))
	end
	text("STATUS", XR, label_y(1), SMALL, "RightCenter", g)
	text("LOADED", XR, data_y(1), BIG, "RightCenter", group(g, "DTC_SLOT_LOADED", 0.5, 1.5))
	text("NOT LOADED", XR, data_y(1), BIG, "RightCenter", group(g, "DTC_SLOT_LOADED", -0.5, 0.5))
	local rows = {
		{"COM 1", "DTC_COM1_ACT", "%.3f", "COM 2", "DTC_COM2_ACT", "%.3f"},
		{"UHF", "DTC_UHF_ACT", "%.3f", "VHF", "DTC_VHF_ACT", "%.3f"},
		{"IFF M3A", "DTC_IFF_M3A", "%04.0f", "FLT PLAN", "DTC_FPLN_COUNT", "%.0f WPTS"},
	}
	for i, r in ipairs(rows) do
		text(r[1], XL, label_y(i + 1), SMALL, "LeftCenter", g)
		text(r[3], XL, data_y(i + 1), BIG, "LeftCenter", g, {param = r[2]})
		text(r[4], XR, label_y(i + 1), SMALL, "RightCenter", g)
		text(r[6], XR, data_y(i + 1), BIG, "RightCenter", g, {param = r[5]})
	end
	text("TACAN", XL, label_y(5), SMALL, "LeftCenter", g)
	text("%.0fX", XL, data_y(5), BIG, "LeftCenter", group(g, "DTC_TACAN_Y", -0.5, 0.5), {param = "DTC_TACAN_CH"})
	text("%.0fY", XL, data_y(5), BIG, "LeftCenter", group(g, "DTC_TACAN_Y", 0.5, 1.5), {param = "DTC_TACAN_CH"})
	local ST = {"LOADING", "COMPLETE", "FAILED"}
	for v, w in ipairs(ST) do
		text(w, XL, label_y(6), SMALL, "LeftCenter", group(g, PFX .. "DTC_STAT", v - 0.5, v + 0.5))
	end
	item("<LOAD", "L", data_y(6), g)
	item("RETURN>", "R", data_y(6), g)
end

-- text cells
dofile(LockOn_Options.script_path .. "Systems/mcd_charset.lua")
local function cells(prefix, n, x, y, d, caps, parent, _max_code, font)
	local w = adv(caps)
	for i = 1, n do
		text("%c", x + (i - 1) * w, y, d, "LeftCenter", parent, {param = prefix .. i, font = font})
	end
end
cells(PFX .. "SP_", MCD_SCRATCH_LEN, XL, row_y(14), BIG, CAPS, root.name)

do
	local tx = group(root.name, PFX .. "TXON", 0.5, 1.5)    -- LEGS, WPT DATA, FIX, PROG, HOLD, VNAV
	for r = 1, MCD_TEXT_ROWS do cells(PFX .. "TX_" .. r .. "_", MCD_TEXT_LEN, XL, data_y(r), BIG, CAPS, tx, MCD_NAME_CHARS) end
end
do
	local m = group(root.name, "MCD_FPL_MOD", 0.5, 1.5)
	local c = 0.70 * CAPS
	local y, w, pad = row_y(1.2), 3.5 * char_w(c), 0.25 * c
	box(XL - pad, y - 0.62 * c, XL + w + pad, y + 0.62 * c, m)
	text("MOD", XL, y, SMALL, "LeftCenter", m, {font = BLACK})
end

local function options(list, x, y, param, values, parent)
	local w, col = adv(CAPS), 0
	for i, o in ipairs(list) do
		text(o, x + col * w, y, BIG, "LeftCenter", parent)
		if i < #list then text("/", x + (col + #o) * w, y, BIG, "LeftCenter", parent) end
		col = col + #o + 1
	end
	col = 0
	for i, o in ipairs(list) do
		local v = values[i]
		local g = group(parent, param, v - 0.5, v + 0.5)
		local x1 = x + col * w - 0.15 * CAPS
		box(x1, y - 0.62 * CAPS, x1 + #o * w + 0.2 * CAPS, y + 0.62 * CAPS, g)
		text(o, x + col * w, y, BIG, "LeftCenter", g, {font = BLACK})
		col = col + #o + 1
	end
end
local function lbl(s, side, i, g)               -- small label above LSK pair i
	text(s, side == "L" and XL or XR, label_y(i), SMALL, side == "L" and "LeftCenter" or "RightCenter", g)
end
local function val(fmt, param, side, i, g, cond)  -- value on data line i
	local p = g
	if cond then p = group(g, cond[1], cond[2], cond[3]) end
	text(fmt, side == "L" and XL or XR, data_y(i), BIG, side == "L" and "LeftCenter" or "RightCenter", p, {param = param})
end
local function dashes(s, side, i, g, cond)        -- shown instead while cond holds
	text(s, side == "L" and XL or XR, data_y(i), BIG, side == "L" and "LeftCenter" or "RightCenter",
	     group(g, cond[1], cond[2], cond[3]))
end
local function bottom(list, g)
	for _i, b in ipairs(list) do
		text(b[1], b[3], label_y(6), SMALL, "LeftCenter", g, b[2] and {param = b[2]} or nil)
	end
end

-- 70-74 TOLD
do
	local g = menu_page(70, "TOLD INDEX", nil, {"<T/O DATA 1", "<TOLD DATA 2", "<LDG DATA 3", "<T/O PERF"}, {})
	local w = adv(CAPS)
	local X0 = XR - 8 * w
	local function slot_cells(pfx, y, parent, font)
		local k = 0
		for col = 1, 8 do
			if col == 5 then
				text("/", X0 + 4 * w, y, BIG, "LeftCenter", parent, {font = font})
			else
				k = k + 1
				text("%c", X0 + (col - 1) * w, y, BIG, "LeftCenter", parent, {param = pfx .. k, font = font})
			end
		end
	end
	for i = 1, 6 do
		local y = data_y(i)
		text("-----/---", XR, y, BIG, "RightCenter", group(g, "TOLD_S" .. i .. "_ON", -0.5, 0.5))
		slot_cells("TOLD_S" .. i .. "_C", y, group(g, "TOLD_S" .. i .. "_ON", 0.5, 1.5))
	end
	local act = CreateElement "ceSimple"
	act.name           = name()
	act.parent_element = group(g, "TOLD_SLOT_ACT", 0.5, 6.5)
	act.element_params = {"TOLD_SLOT_ACT"}
	act.controllers    = {{"move_up_down_using_parameter", 0, -2 * PITCH * sc}}
	act.init_pos       = {0, 2 * PITCH, 0}
	Add(act)
	local pad = 0.25 * CAPS
	box(X0 - pad, data_y(1) - 0.62 * CAPS, XR + pad, data_y(1) + 0.62 * CAPS, act.name)
	slot_cells("TOLD_SA_C", data_y(1), act.name, BLACK)
end
-- 25 FUEL PLAN / 28 APPROACH /
local function hhmm(pfx, side, i, parent)          -- hh:mm from <pfx>_H / _M
	local w, y = adv(CAPS), data_y(i)
	if side == "L" then
		text("%02.0f:", XL, y, BIG, "LeftCenter", parent, {param = pfx .. "_H"})
		text("%02.0f", XL + 3 * w, y, BIG, "LeftCenter", parent, {param = pfx .. "_M"})
	else
		text("%02.0f", XR, y, BIG, "RightCenter", parent, {param = pfx .. "_M"})
		text("%02.0f:", XR - 2 * w, y, BIG, "RightCenter", parent, {param = pfx .. "_H"})
	end
end
do
	local g = new_page(25, "FUEL PLAN")
	local ffok, ffno = group(g, "MCD_FP_FF_OK", 0.5, 1.5), group(g, "MCD_FP_FF_OK", -0.5, 0.5)
	local don, doff = group(g, "MCD_FP_DEST_ON", 0.5, 1.5), group(g, "MCD_FP_DEST_ON", -0.5, 0.5)
	lbl("FUEL ON BOARD", "L", 1, g); val("%.1fK", "MCD_FP_FOB", "L", 1, g)
	lbl("FUEL FLOW", "R", 1, g); val("%.0f PPH", "MCD_FP_FF", "R", 1, g)
	lbl("DEST", "L", 2, g); text("NO ROUTE", XL, data_y(2), BIG, "LeftCenter", doff)
	lbl("DIST", "R", 2, g); val("%.0fNM", "MCD_FP_DIST", "R", 2, don)
	lbl("ETE", "L", 3, g); hhmm("MCD_FP_ETE", "L", 3, don)
	lbl("FUEL AT DEST", "R", 3, g); val("%.1fK", "MCD_FP_DEST_FUEL", "R", 3, don)
	lbl("RESERVE", "L", 4, g); val("%.1fK", "MCD_FP_RES", "L", 4, g)
	text("EXTRA", XR, label_y(4), SMALL, "RightCenter", group(g, "MCD_FP_SHORT", -0.5, 0.5))
	text("BELOW RESERVE", XR, label_y(4), SMALL, "RightCenter", group(g, "MCD_FP_SHORT", 0.5, 1.5))
	val("%.1fK", "MCD_FP_EXTRA", "R", 4, don)
	lbl("ENDURANCE", "L", 5, g); hhmm("MCD_FP_END", "L", 5, ffok); dashes("--:--", "L", 5, ffno, {"MCD_FP_FF_OK", -0.5, 0.5})
	lbl("RANGE", "R", 5, g); val("%.0fNM", "MCD_FP_RANGE", "R", 5, ffok); dashes("----NM", "R", 5, ffno, {"MCD_FP_FF_OK", -0.5, 0.5})
	item("<PROGRESS", "L", data_y(6), g)
	item("RETURN>", "R", data_y(6), g)
end
do
	local g = new_page(28, "APPROACH")
	local apt, rwy = group(g, "MCD_AP_APT", 0.5, 1.5), group(g, "MCD_AP_RWY", 0.5, 1.5)
	lbl("ARR AIRPORT", "L", 1, g); text("SELECT ON DEP/ARR", XL, data_y(1), MED, "LeftCenter", group(g, "MCD_AP_APT", -0.5, 0.5))
	lbl("ELEV", "R", 1, g); val("%.0fFT", "MCD_AP_ELEV", "R", 1, apt)
	lbl("RUNWAY", "L", 2, g); text("----", XL, data_y(2), BIG, "LeftCenter", group(apt, "MCD_AP_RWY", -0.5, 0.5))
	lbl("LENGTH", "R", 2, g); val("%.0fFT", "MCD_AP_LEN", "R", 2, rwy)
	lbl("ILS", "L", 3, g)
	val("%.2f", "MCD_AP_ILS", "L", 3, rwy, {"MCD_AP_ILS_ON", 0.5, 1.5})
	text("NONE", XL, data_y(3), BIG, "LeftCenter", group(rwy, "MCD_AP_ILS_ON", -0.5, 0.5))
	lbl("FINAL CRS", "R", 3, g); val("%03.0f", "MCD_AP_CRS", "R", 3, rwy)
	lbl("VREF 3/4", "L", 4, g); val("%.0f", "TOLD_L34_VREF", "L", 4, g)
	lbl("VREF FULL", "R", 4, g); val("%.0f", "TOLD_LF_VREF", "R", 4, g)
	lbl("DIST", "L", 5, g); val("%.1fNM", "MCD_AP_DIST", "L", 5, apt, {"MCD_AP_DIST_ON", 0.5, 1.5})
	lbl("MINIMUMS", "R", 5, g)
	val("%.0fFT", "MCD_AP_MINS", "R", 5, g, {"MCD_AP_MINS_ON", 0.5, 1.5})
	dashes("-----FT", "R", 5, g, {"MCD_AP_MINS_ON", -0.5, 0.5})
	item("<DEP/ARR", "L", data_y(6), g)
	item("LDG DATA>", "R", data_y(6), g)
end
do
	local g = new_page(50, "PERFORMANCE")
	lbl("GROSS WT", "L", 1, g)
	val("%.1fK", "MCD_PF_GW", "L", 1, g, {"MCD_PF_GW_OK", 0.5, 1.5}); dashes("---.-K", "L", 1, g, {"MCD_PF_GW_OK", -0.5, 0.5})
	lbl("FUEL", "R", 1, g); val("%.1fK", "MCD_PROG_FUEL", "R", 1, g)
	lbl("CRZ ALT", "L", 2, g)
	val("FL%03.0f", "MCD_PF_CRZ", "L", 2, g, {"MCD_PF_CRZ_ON", 0.5, 1.5}); dashes("-----", "L", 2, g, {"MCD_PF_CRZ_ON", -0.5, 0.5})
	lbl("ALTITUDE", "R", 2, g); val("%.0fFT", "MCD_PF_ALT", "R", 2, g)
	lbl("MACH", "L", 3, g); val("M%.3f", "MCD_PF_MACH", "L", 3, g)
	lbl("TAS", "R", 3, g); val("%.0fKT", "MCD_PROG_TAS", "R", 3, g)
	lbl("GND SPD", "L", 4, g); val("%.0fKT", "MCD_PF_GS", "L", 4, g)
	lbl("WIND", "R", 4, g)
	local w = adv(CAPS)
	local won = group(g, "MCD_PROG_WIND_ON", 0.5, 1.5)
	text("%03.0fKT", XR, data_y(4), BIG, "RightCenter", won, {param = "MCD_PROG_WSPD"})
	text("%03.0f/", XR - 5 * w, data_y(4), BIG, "RightCenter", won, {param = "MCD_PROG_WDIR"})
	dashes("---/---", "R", 4, g, {"MCD_PROG_WIND_ON", -0.5, 0.5})
	lbl("SPEC RANGE NM/KLB", "L", 5, g)
	val("%.1f", "MCD_PF_SR", "L", 5, g, {"MCD_PF_SR_OK", 0.5, 1.5}); dashes("--.-", "L", 5, g, {"MCD_PF_SR_OK", -0.5, 0.5})
	lbl("FUEL FLOW", "R", 5, g); val("%.0f PPH", "MCD_PROG_FF", "R", 5, g)
	item("<VNAV", "L", data_y(6), g)
	item("RETURN>", "R", data_y(6), g)
end
do
	local g = new_page(45, "SEC FLT PLN")
	local cnt = group(g, "MCD_SEC_NPG", 1.5, 99)
	text("%.0f", XR, row_y(1.2), SMALL, "RightCenter", cnt, {param = "MCD_SEC_NPG"})
	text("%.0f/", XR - 1 * adv(0.70 * CAPS), row_y(1.2), SMALL, "RightCenter", cnt, {param = "MCD_SEC_PG"})
	local sw = adv(0.70 * CAPS)
	for r = 1, 5 do
		local p = "MCD_SEC_" .. r .. "_"
		local leg = group(g, p .. "LEG", 0.5, 1.5)
		text("%03.0f", -0.50, label_y(r), SMALL, "LeftCenter", leg, {param = p .. "CRS"})
		text("o", -0.50 + 3 * sw + 0.1 * sw, label_y(r) + 0.25 * CAPS, def(0.4 * CAPS), "LeftCenter", leg)
		text("%.1fNM", XR, label_y(r), SMALL, "RightCenter", leg, {param = p .. "DIST"})
	end
	text("EMPTY - TYPE A WPT INTO 1L", 0, row_y(7), MED, "CenterCenter", group(g, "MCD_SEC_COUNT", -0.5, 0.5))
	text("ACTIVATE = MOD, THEN EXEC", 0, label_y(6), SMALL, "CenterCenter", group(g, "MCD_SEC_COUNT", 0.5, 999))
	item("<COPY ACTIVE", "L", data_y(6), g)
	item("ACTIVATE>", "R", data_y(6), group(g, "MCD_SEC_COUNT", 0.5, 999))
end

-- 56 FLT PLN OPTIONS
do
	local g = new_page(56, "FLT PLN OPTIONS")
	lbl("AUTO SEQ", "L", 1, g)
	options({"ON", "OFF"}, XL, data_y(1), "FPL_OPT_AUTO", {1, 0}, g)
	lbl("WPT TRANSITION", "L", 2, g)
	options({"TURN", "DIST", "OVFLY"}, XL, data_y(2), "FPL_OPT_TRANS", {1, 2, 3}, g)
	lbl("TRANS DIST", "L", 3, g)
	val("%.1fNM", "FPL_OPT_DIST", "L", 3, g)
	lbl("MAX LEAD", "L", 4, g)
	val("%.1fNM", "FPL_OPT_MAXLEAD", "L", 4, g)
	lbl("BANK LIMIT", "R", 1, g); val("%.0f DEG", "FPL_OPT_BANK", "R", 1, g)
	lbl("MAX INTCPT", "R", 2, g); val("%.0f DEG", "FPL_OPT_ICPT", "R", 2, g)
	item("NEXT WPT>", "R", data_y(3), group(g, "FPL_OPT_NEXT", 0.5, 1.5))
	text("SEQ OFF: NEXT WPT ADVANCES", 0, label_y(5), SMALL, "CenterCenter", group(g, "FPL_OPT_AUTO", -0.5, 0.5))
	item("<LEGS", "L", data_y(6), g)
	item("RETURN>", "R", data_y(6), g)
end

do  -- TOLD INIT 1/2
	local g = new_page(71, "T/O DATA 1", "1/3")
	lbl("SFC WINDS", "L", 1, g)
	text("%03.0f/", XL, data_y(1), BIG, "LeftCenter", g, {param = "TOLD_IN_WIND_DIR"})
	text("%02.0fKT", XL + 4 * adv(CAPS), data_y(1), BIG, "LeftCenter", g, {param = "TOLD_IN_WIND_KT"})
	lbl("OAT", "L", 2, g); val("%.0fC", "TOLD_OAT", "L", 2, g)
	lbl("PRESS ALT", "L", 3, g); val("%.0fFT", "TOLD_PA", "L", 3, g)
	lbl("GWT", "L", 4, g); val("%.1f", "TOLD_GWT", "L", 4, g)
	lbl("RCR", "L", 5, g); val("%.0f", "TOLD_IN_RCR", "L", 5, g)
	lbl("VGO", "R", 1, g)
	val("%.0f", "TOLD_VGO", "R", 1, g, {"TOLD_VGO_OK", 0.5, 1.5})
	dashes("---", "R", 1, g, {"TOLD_VGO_OK", -0.5, 0.5})
	local vok = group(g, "TOLD_VALID", 0.5, 1.5)
	lbl("VROT", "R", 2, g); val("%.0f", "TOLD_VROT", "R", 2, vok)
	lbl("VMCO", "R", 3, g); val("%.0f", "TOLD_VMCO", "R", 3, vok)
	lbl("T/O DATA", "R", 4, g)
	text("COMPUTED", XR, data_y(4), BIG, "RightCenter", group(g, "TOLD_MANUALS", -0.5, 0.5))
	text("MANUALS", XR, data_y(4), BIG, "RightCenter", group(g, "TOLD_MANUALS", 0.5, 1.5))
	text("ICAO/RWY", XR, label_y(5), SMALL, "RightCenter", group(g, "TOLD_RWY_SRC", 2.5, 3.5))
	text("DEP RWY (DEP/ARR)", XR, label_y(5), SMALL, "RightCenter", group(group(g, "TOLD_RWY_SRC", 0.5, 1.5), "TOLD_DB_PHASE", 0.5, 1.5))
	text("ARR RWY (DEP/ARR)", XR, label_y(5), SMALL, "RightCenter", group(group(g, "TOLD_RWY_SRC", 0.5, 1.5), "TOLD_DB_PHASE", 1.5, 2.5))
	text("ICAO/RWY", XR, label_y(5), SMALL, "RightCenter", group(g, "TOLD_RWY_SRC", -0.5, 0.5))
	text("----/--", XR, data_y(5), BIG, "RightCenter", group(g, "TOLD_RWY_SRC", -0.5, 0.5))
	text("RWY TYPED", XR, label_y(5), SMALL, "RightCenter", group(g, "TOLD_RWY_SRC", 1.5, 2.5))
	text("----/--", XR, data_y(5), BIG, "RightCenter", group(g, "TOLD_RWY_SRC", 1.5, 2.5))
	cells(PFX .. "TXR_", MCD_TXR_LEN, XR - MCD_TXR_LEN * adv(CAPS), data_y(5), BIG, CAPS, g, MCD_NAME_CHARS)
	text("EFM NOT ACTIVE", 0, label_y(6), SMALL, "CenterCenter", group(g, "TOLD_VALID", -0.5, 0.5))
	item("<T/O PERF", "L", data_y(6), g)
	item("LDG DATA>", "R", data_y(6), g)
end
do  -- TOLD INIT 2/2
	local g = new_page(72, "TOLD DATA 2", "2/3")
	lbl("T/O THRUST", "L", 1, g); options({"MAX", "INT", "MCT", "DRT"}, XL, data_y(1), "TOLD_IN_RATING", {1, 2, 3, 4}, g)
	lbl("ANTI SKID", "L", 2, g);  options({"ON", "OFF"}, XL, data_y(2), "TOLD_IN_ANTISKID_OFF", {0, 1}, g)
	lbl("REVERSERS (LDG)", "L", 3, g); options({"4", "2", "0"}, XL, data_y(3), "TOLD_IN_REV", {4, 2, 0}, g)
	lbl("FLAP INDEX", "L", 4, g); val("%.0f", "MCD_FLAP_INDEX", "L", 4, g)
	lbl("RWY LENGTH", "R", 1, g)
	val("%.0fFT", "TOLD_IN_RWY_LEN", "R", 1, g, {"TOLD_RWY_SET", 0.5, 1.5})
	dashes("-----FT", "R", 1, g, {"TOLD_RWY_SET", -0.5, 0.5})
	lbl("RWY HDG", "R", 3, g); val("%03.0f", "TOLD_IN_RWY_HDG", "R", 3, g)
	lbl("SLOPE PCT", "R", 4, g); val("%+.1f", "TOLD_IN_SLOPE", "R", 4, g)
	lbl("WING ANTI-ICE", "R", 2, g); options({"OFF", "ON"}, XR - 6 * adv(CAPS), data_y(2), "TOLD_IN_WING_AI", {0, 1}, g)
	text("STD", XL, label_y(5), SMALL, "LeftCenter", group(g, "TOLD_NONSTD", -0.5, 0.5))
	text("NON-STD", XL, label_y(5), SMALL, "LeftCenter", group(g, "TOLD_NONSTD", 0.5, 1.5))
	item("<CONFIG", "L", data_y(5), g)
	item("PERF FACTORS>", "R", data_y(5), g)
	item("<T/O DATA 1", "L", data_y(6), g)
	item("LDG DATA>", "R", data_y(6), g)
end
do  -- TAKEOFF DATA
	local g = new_page(73, "TAKEOFF PERF")
	lbl("T/O FLAPS", "L", 1, g); val("%.1f", "TOLD_TO_FLAPS_DEG", "L", 1, g)
	lbl("THRUST", "R", 1, g)
	for v, w in ipairs({"MAX", "INT", "MCT", "DRT"}) do
		text(w, XR, data_y(1), BIG, "RightCenter", group(g, "TOLD_IN_RATING", v - 0.5, v + 0.5))
	end
	lbl("HEAD/CROSS WIND", "L", 2, g)
	text("%+03.0f/", XL, data_y(2), BIG, "LeftCenter", g, {param = "TOLD_HW"})
	text("%02.0fKT", XL + 4 * adv(CAPS), data_y(2), BIG, "LeftCenter", g, {param = "TOLD_XW_ABS"})
	lbl("REFUSAL", "R", 2, g)
	val("%.0fKT", "TOLD_TO_REFUSAL", "R", 2, g, {"TOLD_REFUSAL_OK", 0.5, 1.5})
	dashes("---KT", "R", 2, g, {"TOLD_REFUSAL_OK", -0.5, 0.5})
	lbl("GND RUN", "L", 3, g); val("%.0fFT", "TOLD_TO_ROLL", "L", 3, g)
	lbl("T/O DIST 50 FT", "R", 3, g); val("%.0fFT", "TOLD_TO_50", "R", 3, g)
	lbl("ACCEL-STOP AT VR", "L", 4, g); val("%.0fFT", "TOLD_TO_ASD", "L", 4, g)
	lbl("RWY EXCESS", "R", 4, g)
	val("%.0fFT", "TOLD_TO_EXCESS", "R", 4, g, {"TOLD_RWY_SET", 0.5, 1.5})
	dashes("-----FT", "R", 4, g, {"TOLD_RWY_SET", -0.5, 0.5})
	lbl("VLOF", "L", 5, g); val("%.0fKT", "TOLD_TO_VLOF", "L", 5, g)
	lbl("VS PWR OFF", "R", 5, g); val("%.0fKT", "TOLD_TO_VS", "R", 5, g)
	item("<T/O DATA 1", "L", data_y(6), g)
	item("LDG DATA>", "R", data_y(6), g)
	text("EFM NOT ACTIVE", 0, row_y(7), BIG, "CenterCenter", group(g, "TOLD_VALID", -0.5, 0.5))
	text("GWT OVER MAX T/O WT", 0, label_y(6), SMALL, "CenterCenter", group(g, "TOLD_LIMIT", 0.5, 1.5))
	text("CHECK WT-CG LIMITS", 0, label_y(6), SMALL, "CenterCenter", group(g, "TOLD_LIMIT", 1.5, 2.5))
end
do
	local g = new_page(74, "LANDING DATA 3", "3/3")
	local XC = 0.30
	text("FLAPS", XL, label_y(1), SMALL, "LeftCenter", g)
	text("3/4", XC, label_y(1), SMALL, "RightCenter", group(g, "TOLD_LDG_FULL", 0.5, 1.5))
	text(">3/4", XC, label_y(1), SMALL, "RightCenter", group(g, "TOLD_LDG_FULL", -0.5, 0.5))
	text("FULL", XR, label_y(1), SMALL, "RightCenter", group(g, "TOLD_LDG_FULL", -0.5, 0.5))
	text("FULL FLAPS<", XR, label_y(1), SMALL, "RightCenter", group(g, "TOLD_LDG_FULL", 0.5, 1.5))
	local rows = {{"DEG", "FLAPS_DEG", "%.1f"}, {"VREF", "VREF", "%.0f"}, {"VTD", "VTD", "%.0f"},
	              {"GND ROLL", "ROLL", "%.0fFT"}, {"FROM 50 FT", "50", "%.0fFT"}}
	for i, r in ipairs(rows) do
		text(r[1], XL, data_y(i), MED, "LeftCenter", g)
		text(r[3], XC, data_y(i), BIG, "RightCenter", g, {param = "TOLD_L34_" .. r[2]})
		text(r[3], XR, data_y(i), BIG, "RightCenter", g, {param = "TOLD_LF_" .. r[2]})
	end
	bottom({{"REV %.0f", "TOLD_IN_REV", XL}, {"RCR %.0f", "TOLD_IN_RCR", -0.35}}, g)
	bottom({{"GWT %.1f", "TOLD_GWT", 0.25}}, group(g, "TOLD_LIMIT", -0.5, 0.5))
	bottom({{"GWT OVER MAX", nil, 0.25}}, group(g, "TOLD_LIMIT", 0.5, 1.5))
	bottom({{"CHECK WT-CG", nil, 0.25}}, group(g, "TOLD_LIMIT", 1.5, 2.5))
	item("<T/O DATA 1", "L", data_y(6), g)
	item("T/O PERF>", "R", data_y(6), g)
	text("EFM NOT ACTIVE", 0, row_y(7), BIG, "CenterCenter", group(g, "TOLD_VALID", -0.5, 0.5))
end

-- 80 ACT LEGS / 81 WAYPOINT DATA
do
	local g = new_page(80, nil)
	text("ACT LEGS", 0, row_y(1.2), BIG, "CenterCenter", group(g, "MCD_FPL_MOD", -0.5, 0.5))
	text("MOD LEGS", 0, row_y(1.2), BIG, "CenterCenter", group(g, "MCD_FPL_MOD", 0.5, 1.5))
	local cnt = group(g, "MCD_LEGS_NPG", 1.5, 99)          -- page counter only with more pages
	text("%.0f", XR, row_y(1.2), SMALL, "RightCenter", cnt, {param = "MCD_LEGS_NPG"})
	text("%.0f/", XR - 1 * adv(0.70 * CAPS), row_y(1.2), SMALL, "RightCenter", cnt, {param = "MCD_LEGS_PG"})
	local sw = adv(0.70 * CAPS)
	for r = 1, 5 do
		local on = group(g, "MCD_LEG_" .. r .. "_ON", 0.5, 1.5)
		local p = "MCD_LEG_" .. r .. "_"
		text("%03.0f", -0.50, label_y(r), SMALL, "LeftCenter", on, {param = p .. "CRS"})
		text("o", -0.50 + 3 * sw + 0.1 * sw, label_y(r) + 0.25 * CAPS, def(0.4 * CAPS), "LeftCenter", on)
		text("%.1fNM", 0.30, label_y(r), SMALL, "RightCenter", on, {param = p .. "DIST"})
		text("%02.0f", XR, label_y(r), SMALL, "RightCenter", on, {param = p .. "ETE_M"})
		text("%02.0f:", XR - 2 * sw, label_y(r), SMALL, "RightCenter", on, {param = p .. "ETE_H"})
		text("%05.0f", XR, data_y(r), BIG, "RightCenter", on, {param = p .. "ALT"})
		text("%03.0f/", XR - 5 * adv(CAPS), data_y(r), BIG, "RightCenter", on, {param = p .. "SPD"})
		text("FO", XL + 6.4 * adv(CAPS), data_y(r), SMALL, "LeftCenter", group(on, p .. "FO", 0.5, 1.5))
		text("CARP", XL, label_y(r), SMALL, "LeftCenter", group(on, p .. "TYP", 0.5, 1.5))
		text("HARP", XL, label_y(r), SMALL, "LeftCenter", group(on, p .. "TYP", 1.5, 2.5))
	end
	text("NO ROUTE LOADED", 0, row_y(7), BIG, "CenterCenter", group(g, "MCD_FPL_COUNT", -0.5, 0.5))
	local mod = group(g, "MCD_FPL_MOD", 0.5, 1.5)
	text("EXEC TO ACTIVATE", 0, label_y(6), SMALL, "CenterCenter", mod)
	item("<ERASE", "L", data_y(6), mod)
	item("RETURN>", "R", data_y(6), g)
end
do
	local g = new_page(81, "WAYPOINT DATA")
	local on = group(g, "MCD_W_ON", 0.5, 1.5)
	lbl("IDENT", "L", 1, on)                                -- name: text row 1
	lbl("WPT NO", "R", 1, on); val("%.0f", "MCD_W_NUM", "R", 1, on)
	lbl("LAT/LON", "L", 2, on)
	latlon(XL, data_y(2), MED, 0.85 * CAPS, "dm", on, "MCD_W_")
	local dtg = group(on, "MCD_W_DTG_ON", 0.5, 1.5)
	lbl("CRS", "L", 3, dtg); val("%03.0f", "MCD_W_CRS", "L", 3, dtg)
	lbl("DTG", "R", 3, dtg); val("%.1fNM", "MCD_W_DTG", "R", 3, dtg)
	lbl("ETE", "L", 4, dtg)
	text("%02.0f:", XL, data_y(4), BIG, "LeftCenter", dtg, {param = "MCD_W_ETE_H"})
	text("%02.0f", XL + 3 * adv(CAPS), data_y(4), BIG, "LeftCenter", dtg, {param = "MCD_W_ETE_M"})
	lbl("ALT", "R", 4, on); val("%.0fFT", "MCD_W_ALT", "R", 4, on)
	lbl("SPD", "R", 5, on); val("%.0fKT", "MCD_W_SPD", "R", 5, on)
	lbl("TYPE", "L", 5, on)
	item("<FLY-OVER", "L", data_y(5), group(on, "MCD_W_FO", 0.5, 1.5))
	item("<FLY-BY", "L", data_y(5), group(on, "MCD_W_FO", -0.5, 0.5))
	text("NO ROUTE LOADED", 0, row_y(7), BIG, "CenterCenter", group(g, "MCD_W_ON", -0.5, 0.5))
	item("<LEGS", "L", data_y(6), g)
end

-- flight plan pages
local function num_at(fmt, param, x, i, g, d, al)        -- a number on data line i at x
	text(fmt, x, data_y(i), d or MED, al or "RightCenter", g, {param = param})
end
local function deg(x, y, caps, g)                       -- the small raised "o" after a course
	text("o", x, y + 0.25 * caps, def(0.4 * caps), "LeftCenter", g)
end

-- 82 AIRDROP DATA
do
	local g = new_page(82, "AIRDROP DATA", "1/3")
	local on = group(g, "MCD_AD_ON", 0.5, 1.5)
	local w = adv(CAPS)
	lbl("WPT", "L", 1, on)                                   -- name: text row 1
	lbl("RELEASE", "R", 1, on)
	options({"OFF", "CARP", "HARP"}, XR - 13 * w, data_y(1), "MCD_AD_MODE", {0, 1, 2}, on)
	lbl("LOAD", "L", 2, on)
	options({"PER", "HE", "CDS"}, XL, data_y(2), "MCD_AD_LOAD", {1, 2, 3}, on)
	lbl("DROP ALT AGL", "R", 2, on)
	val("%.0fFT", "MCD_AD_ALT", "R", 2, on, {"MCD_AD_ALT", 0, 1e6})
	dashes("----", "R", 2, on, {"MCD_AD_ALT", -2, -0.5})
	lbl("DROP SPD", "L", 3, on)
	val("%.0fKT", "MCD_AD_SPD", "L", 3, on, {"MCD_AD_SPD", 0, 1e6})
	dashes("---", "L", 3, on, {"MCD_AD_SPD", -2, -0.5})
	lbl("DZ CRS", "R", 3, on)
	local crs = group(on, "MCD_AD_CRS", 0, 1e6)
	text("%03.0f", XR - w, data_y(3), BIG, "RightCenter", crs, {param = "MCD_AD_CRS"})
	deg(XR - w + 0.1 * w, data_y(3), CAPS, crs)
	dashes("---", "R", 3, on, {"MCD_AD_CRS", -2, -0.5})
	lbl("FTT/TFC", "L", 4, on)
	text("%.1f/", XL, data_y(4), BIG, "LeftCenter", on, {param = "MCD_AD_FTT"})
	text("%.1f", XL + 4 * w, data_y(4), BIG, "LeftCenter", on, {param = "MCD_AD_TFC"})
	lbl("VD/ROF", "R", 4, on)
	text("%.0f", XR, data_y(4), BIG, "RightCenter", on, {param = "MCD_AD_ROF"})
	text("%.0f/", XR - 2 * w, data_y(4), BIG, "RightCenter", on, {param = "MCD_AD_VD"})
	lbl("GREEN", "L", 5, on)
	val("%.0fSEC", "MCD_AD_GREEN", "L", 5, on)
	lbl("DZ WIND", "R", 5, on)
	local wd = group(on, "MCD_AD_WDIR", 0, 1e6)
	text("%02.0f", XR, data_y(5), BIG, "RightCenter", wd, {param = "MCD_AD_WSPD"})
	text("%03.0f/", XR - 2 * w, data_y(5), BIG, "RightCenter", wd, {param = "MCD_AD_WDIR"})
	dashes("---/--", "R", 5, on, {"MCD_AD_WDIR", -2, -0.5})
	text("NO ROUTE LOADED", 0, row_y(7), BIG, "CenterCenter", group(g, "MCD_AD_ON", -0.5, 0.5))
	item("<LEGS", "L", data_y(6), g)
	item("RETURN>", "R", data_y(6), g)
end

do
	local g = new_page(83, "AIRDROP DATA", "2/3")
	local on = group(g, "MCD_AD_ON", 0.5, 1.5)
	local w = adv(CAPS)
	lbl("FUZ STA", "L", 1, on); val("%.0f", "MCD_AD_FS", "L", 1, on)
	lbl("EXIT", "R", 1, on)
	options({"DOOR", "RAMP"}, XR - 9 * w, data_y(1), "MCD_AD_EXIT", {1, 2}, on)
	lbl("EXIT TIME", "L", 2, on); val("%.1fSEC", "MCD_AD_TEX", "L", 2, on)
	lbl("DECK ANGLE", "R", 2, on)
	text("%.0f", XR - w, data_y(2), BIG, "RightCenter", on, {param = "MCD_AD_DECK"})
	deg(XR - w + 0.1 * w, data_y(2), CAPS, on)
	local sol = group(on, "MCD_AD_SOL", 0.5, 1.5)
	lbl("FWD TRAVEL", "L", 3, sol); val("%.0fM", "MCD_AD_FT", "L", 3, sol)
	lbl("DRIFT", "R", 3, sol); val("%.0fM", "MCD_AD_DRIFT", "R", 3, sol)
	lbl("TIME OF FALL", "L", 4, sol); val("%.1fSEC", "MCD_AD_TTF", "L", 4, sol)
	lbl("CARP ALONG", "R", 4, sol)
	val("S%.0fYD", "MCD_AD_ALONG", "R", 4, sol, {"MCD_AD_ALONG_L", -0.5, 0.5})
	val("L%.0fYD", "MCD_AD_ALONG", "R", 4, sol, {"MCD_AD_ALONG_L", 0.5, 1.5})
	lbl("CARP LAT", "R", 5, sol)
	val("LT%.0fYD", "MCD_AD_LAT", "R", 5, sol, {"MCD_AD_LAT_R", -0.5, 0.5})
	val("RT%.0fYD", "MCD_AD_LAT", "R", 5, sol, {"MCD_AD_LAT_R", 0.5, 1.5})
	text("NO ROUTE LOADED", 0, row_y(7), BIG, "CenterCenter", group(g, "MCD_AD_ON", -0.5, 0.5))
	item("<LEGS", "L", data_y(6), g)
	item("RETURN>", "R", data_y(6), g)
end

do
	local g = new_page(84, "AIRDROP DATA", "3/3")
	local on = group(g, "MCD_AD_ON", 0.5, 1.5)
	local function pick(side, i, param, list)
		for _j, o in ipairs(list) do val(o[2], param, side, i, on, {param, o[1] - 0.5, o[1] + 0.5}) end
	end
	lbl("IP DIST", "L", 1, on); val("%.1fNM", "MCD_AD_IPD", "L", 1, on)
	lbl("ESCAPE", "R", 1, on)
	pick("R", 1, "MCD_AD_ESC", {{0, "OFF"}, {1, "STRAIGHT"}, {2, "LEFT"}, {3, "RIGHT"}})
	lbl("RACETRACK", "L", 2, on)
	pick("L", 2, "MCD_AD_RT", {{0, "OFF"}, {2, "LEFT"}, {3, "RIGHT"}})
	lbl("ESC CRS", "R", 2, on)
	local ec = group(on, "MCD_AD_ECRS", 0, 1e6)
	text("%03.0f", XR - adv(CAPS), data_y(2), BIG, "RightCenter", ec, {param = "MCD_AD_ECRS"})
	deg(XR - 0.9 * adv(CAPS), data_y(2), CAPS, ec)
	dashes("---", "R", 2, on, {"MCD_AD_ECRS", -2, -0.5})
	lbl("PASSES", "L", 3, on); val("%.0f", "MCD_AD_PASS", "L", 3, on)
	lbl("ESC DIST", "R", 3, on); val("%.1fNM", "MCD_AD_ESCD", "R", 3, on)
	lbl("RT WIDTH", "L", 4, on); val("%.1fNM", "MCD_AD_RTW", "L", 4, on)
	lbl("RUN-OUT", "R", 4, on); val("%.1fNM", "MCD_AD_RUN", "R", 4, on)
	text("NO ROUTE LOADED", 0, row_y(7), BIG, "CenterCenter", group(g, "MCD_AD_ON", -0.5, 0.5))
	item("<LEGS", "L", data_y(6), g)
	item("RETURN>", "R", data_y(6), g)
end

do
	local g = new_page(48, "PROGRESS")
	local C_DTG, C_ETA, C_FUEL = -0.02, 0.50, XR
	text("DTG", C_DTG, label_y(1), SMALL, "RightCenter", g)
	text("ETA", C_ETA, label_y(1), SMALL, "RightCenter", g)
	text("FUEL", C_FUEL, label_y(1), SMALL, "RightCenter", g)
	for i, r in ipairs({{"TO", "MCD_PROG_TO"}, {"NEXT", "MCD_PROG_NX"}, {"DEST", "MCD_PROG_DS"}}) do
		text(r[1], XL, label_y(i), SMALL, "LeftCenter", g)
		local on = group(g, r[2] .. "_ON", 0.5, 1.5)
		num_at("%.0f", r[2] .. "_DTG", C_DTG, i, on)
		num_at("%04.0fZ", r[2] .. "_ETA", C_ETA, i, on)
		num_at("%.1f", r[2] .. "_FUEL", C_FUEL, i, on)
	end
	local C2 = -0.12
	lbl("DTK", "L", 4, g); text("TRK", C2, label_y(4), SMALL, "LeftCenter", g); lbl("XTK", "R", 4, g)
	text("%03.0f", XL, data_y(4), BIG, "LeftCenter", g, {param = "MCD_PROG_DTK"}); deg(XL + 3.1 * adv(CAPS), data_y(4), CAPS, g)
	text("%03.0f", C2, data_y(4), BIG, "LeftCenter", g, {param = "MCD_PROG_TRK"}); deg(C2 + 3.1 * adv(CAPS), data_y(4), CAPS, g)
	text("%.1fR", XR, data_y(4), BIG, "RightCenter", group(g, "MCD_PROG_XTK_R", 0.5, 1.5), {param = "MCD_PROG_XTK"})
	text("%.1fL", XR, data_y(4), BIG, "RightCenter", group(g, "MCD_PROG_XTK_R", -0.5, 0.5), {param = "MCD_PROG_XTK"})
	lbl("GS", "L", 5, g); text("TAS", C2, label_y(5), SMALL, "LeftCenter", g); lbl("WIND", "R", 5, g)
	val("%.0f", "MCD_PROG_GS", "L", 5, g)
	text("%.0f", C2, data_y(5), BIG, "LeftCenter", g, {param = "MCD_PROG_TAS"})
	local wnd = group(g, "MCD_PROG_WIND_ON", 0.5, 1.5)
	text("%.0f", XR, data_y(5), BIG, "RightCenter", wnd, {param = "MCD_PROG_WSPD"})
	text("%03.0f/", XR - 3 * adv(CAPS), data_y(5), BIG, "RightCenter", wnd, {param = "MCD_PROG_WDIR"})
	dashes("---/--", "R", 5, g, {"MCD_PROG_WIND_ON", -0.5, 0.5})
	text("FUEL", XL, label_y(6), SMALL, "LeftCenter", g)
	text("%.1fK", XL + 9 * adv(0.70 * CAPS), label_y(6), SMALL, "RightCenter", g, {param = "MCD_PROG_FUEL"})
	text("FF", -0.10, label_y(6), SMALL, "LeftCenter", g)
	text("%.0f", -0.10 + 8 * adv(0.70 * CAPS), label_y(6), SMALL, "RightCenter", g, {param = "MCD_PROG_FF"})
	text("NO ROUTE LOADED", 0, row_y(7.6), BIG, "CenterCenter", group(g, "MCD_PROG_TO_ON", -0.5, 0.5))
	item("<VNAV", "L", data_y(6), g)
	item("RETURN>", "R", data_y(6), g)
end

do
	local g = new_page(44, "FIX INFO")
	lbl("FIX", "L", 1, g)
	dashes("-----", "L", 1, g, {"MCD_FIX_ON", -0.5, 0.5})
	local on = group(g, "MCD_FIX_ON", 0.5, 1.5)
	lbl("BRG/DIS FR", "R", 1, on)
	text("%.1fNM", XR, data_y(1), BIG, "RightCenter", on, {param = "MCD_FIX_DIS"})
	text("%03.0f/", XR - 6 * adv(CAPS), data_y(1), BIG, "RightCenter", on, {param = "MCD_FIX_BRG_FR"})
	lbl("BRG TO", "R", 2, on); val("%03.0f", "MCD_FIX_BRG_TO", "R", 2, on)
	lbl("ETE", "L", 2, on); val("%.0f MIN", "MCD_FIX_ETE", "L", 2, on)
	item("<DIR TO", "L", data_y(3), on)
	item("RETURN>", "R", data_y(6), g)
end

do
	local g = new_page(52, nil)
	local titles = {[0] = "HOLD", "ACT HOLD", "ACT HOLD", "MOD HOLD"}
	for v, t in pairs(titles) do text(t, 0, row_y(1.2), BIG, "CenterCenter", group(g, "MCD_HOLD_STATE", v - 0.5, v + 0.5)) end
	lbl("FIX", "L", 1, g)
	lbl("INBD CRS/DIR", "L", 2, g)
	local c = group(g, "MCD_HOLD_CRS_ON", 0.5, 1.5)
	text("%03.0f/", XL, data_y(2), BIG, "LeftCenter", c, {param = "MCD_HOLD_CRS"})
	dashes("---/", "L", 2, g, {"MCD_HOLD_CRS_ON", -0.5, 0.5})
	text("R TURN", XL + 4.2 * adv(CAPS), data_y(2), BIG, "LeftCenter", group(g, "MCD_HOLD_TURN", 0.5, 1.5))
	text("L TURN", XL + 4.2 * adv(CAPS), data_y(2), BIG, "LeftCenter", group(g, "MCD_HOLD_TURN", -0.5, 0.5))
	lbl("LEG TIME", "L", 3, g); val("%.1f MIN", "MCD_HOLD_MINS", "L", 3, g)
	item("<HOLD AT", "L", data_y(5), group(g, "MCD_HOLD_STATE", -0.5, 0.5))
	item("<HOLD AT", "L", data_y(5), group(g, "MCD_HOLD_STATE", 2.5, 3.5))
	item("<EXIT HOLD", "L", data_y(5), group(g, "MCD_HOLD_STATE", 0.5, 2.5))
	text("HOLD ARMED", XL, label_y(6), SMALL, "LeftCenter", group(g, "MCD_HOLD_STATE", 0.5, 1.5))
	text("IN HOLD", XL, label_y(6), SMALL, "LeftCenter", group(g, "MCD_HOLD_STATE", 1.5, 2.5))
	text("EXEC TO HOLD", XL, label_y(6), SMALL, "LeftCenter", group(g, "MCD_HOLD_STATE", 2.5, 3.5))
	item("RETURN>", "R", data_y(6), g)
end

do
	local g = new_page(49, "DEP/ARR")
	local function auto(param, i)
		text("AUTO", XL + 5 * adv(CAPS), data_y(i), SMALL, "LeftCenter", group(g, param, 0.5, 1.5))
	end
	lbl("DEP APT", "L", 1, g); dashes("----", "L", 1, g, {"MCD_DA_DEP_ON", -0.5, 0.5})
	auto("MCD_DA_DEP_AUTO", 1)
	lbl("ELEV", "R", 1, g); val("%.0fFT", "MCD_DA_DEP_ELEV", "R", 1, g, {"MCD_DA_DEP_ON", 0.5, 1.5})
	lbl("DEP RWY", "L", 2, g); dashes("--", "L", 2, g, {"MCD_DA_DEPR_ON", -0.5, 0.5})
	lbl("LENGTH", "R", 2, g); val("%.0fFT", "MCD_DA_DEP_LEN", "R", 2, g, {"MCD_DA_DEPR_ON", 0.5, 1.5})
	text("%03.0f", -0.05, data_y(2), MED, "RightCenter", group(g, "MCD_DA_DEPR_ON", 0.5, 1.5), {param = "MCD_DA_DEP_HDG"})
	lbl("ARR APT", "L", 3, g); dashes("----", "L", 3, g, {"MCD_DA_ARR_ON", -0.5, 0.5})
	auto("MCD_DA_ARR_AUTO", 3)
	lbl("ELEV", "R", 3, g); val("%.0fFT", "MCD_DA_ARR_ELEV", "R", 3, g, {"MCD_DA_ARR_ON", 0.5, 1.5})
	lbl("ARR RWY", "L", 4, g); dashes("--", "L", 4, g, {"MCD_DA_ARRR_ON", -0.5, 0.5})
	lbl("LENGTH", "R", 4, g); val("%.0fFT", "MCD_DA_ARR_LEN", "R", 4, g, {"MCD_DA_ARRR_ON", 0.5, 1.5})
	text("%03.0f", -0.05, data_y(4), MED, "RightCenter", group(g, "MCD_DA_ARRR_ON", 0.5, 1.5), {param = "MCD_DA_ARR_HDG"})
	text("ILS %.2f", XR, label_y(5), SMALL, "RightCenter", group(g, "MCD_DA_ILS_ON", 0.5, 1.5), {param = "MCD_DA_ILS"})
	item("<INSERT DEP", "L", data_y(5), group(g, "MCD_DA_DEPR_ON", 0.5, 1.5))
	item("INSERT ARR>", "R", data_y(5), group(g, "MCD_DA_ARRR_ON", 0.5, 1.5))
	item("RETURN>", "R", data_y(6), g)
end

do
	local g = new_page(54, "VNAV")
	lbl("CRZ ALT", "L", 1, g); val("%.0f", "MCD_VNAV_CRZ", "L", 1, g)
	text("AUTO", XL + 6 * adv(CAPS), data_y(1), SMALL, "LeftCenter", group(g, "MCD_VNAV_CRZ_SET", -0.5, 0.5))
	lbl("DES ANGLE", "R", 1, g); val("%.1f", "MCD_VNAV_ANGLE", "R", 1, g)
	lbl("MODE", "L", 2, g)
	for v, t in pairs({[0] = "---", "CLB", "CRZ", "PTH DES"}) do
		text(t, XL, data_y(2), BIG, "LeftCenter", group(g, "MCD_VNAV_MODE", v - 0.5, v + 0.5))
	end
	lbl("TGT SPD", "R", 2, g); val("%.0fKT", "MCD_VNAV_SPD", "R", 2, g)
	lbl("NEXT ALT", "L", 3, g)
	val("%.0fFT", "MCD_VNAV_NEXT_ALT", "R", 3, g, {"MCD_VNAV_NEXT_ON", 0.5, 1.5})
	lbl("TOD", "L", 4, g)
	val("%.1fNM", "MCD_VNAV_TOD", "L", 4, g, {"MCD_VNAV_TOD_ON", 0.5, 1.5})
	dashes("---", "L", 4, g, {"MCD_VNAV_TOD_ON", -0.5, 0.5})
	lbl("TOD ETA", "R", 4, g)
	val("%04.0fZ", "MCD_VNAV_TOD_ETA", "R", 4, g, {"MCD_VNAV_TOD_ON", 0.5, 1.5})
	lbl("VS REQ", "L", 5, g); val("%.0f", "MCD_VNAV_VS_REQ", "L", 5, g, {"MCD_VNAV_NEXT_ON", 0.5, 1.5})
	lbl("VDEV", "R", 5, g); val("%.0fFT", "MCD_VNAV_VDEV", "R", 5, g, {"MCD_VNAV_MODE", 0.5, 3.5})
	text("UNABLE NEXT ALT", XL, label_y(6), SMALL, "LeftCenter", group(g, "MCD_VNAV_UNABLE", 0.5, 1.5))
	item("RETURN>", "R", data_y(6), g)
end

-- 17 NAV SENSORS - IRS 2/2
do
	local g = new_page(17, "NAV SENSORS - IRS", "2/5")
	local mw = adv(0.85 * CAPS)
	local C_MODE = XL + 3 * mw
	local C_EL   = XL + 14 * mw                              -- right edges
	local C_DNAV = math.min(XR - 6.5 * mw, XL + 20 * mw)
	local C_NAV  = XR
	local function hdr(s, x, al) text(s, x, label_y(1), SMALL, al, g) end
	hdr("IRU", XL, "LeftCenter"); hdr("MODE", C_MODE, "LeftCenter"); hdr("ELAPSED", C_EL, "RightCenter")
	hdr("DNAV", C_DNAV, "RightCenter"); hdr("NAV", C_NAV, "RightCenter")
	local MODES = {[0] = "OFF", "PRE", "ALIGN", "DNAV", "NAV", "ATT"}
	local function mmss(pfx, x, y, parent)                  -- mm:ss right-aligned at x
		text("%02.0f", x, y, MED, "RightCenter", parent, {param = pfx .. "_S"})
		text("%02.0f:", x - 2 * mw, y, MED, "RightCenter", parent, {param = pfx .. "_M"})
	end
	for i = 1, 4 do
		local y = data_y(i)
		text(tostring(i), XL + 0.5 * mw, y, MED, "LeftCenter", g)
		for v, w in pairs(MODES) do
			text(w, C_MODE, y, MED, "LeftCenter", group(g, "IRS_MODE_" .. i, v - 0.5, v + 0.5))
		end
		local al = group(g, "IRS_MODE_" .. i, 1.5, 2.5)        -- aligning
		mmss("IRS_T_" .. i, C_EL, y, al)
		for _j, c in ipairs({{"IRS_DNAV_TGO_" .. i, C_DNAV}, {"IRS_NAV_TGO_" .. i, C_NAV}}) do
			text("--", c[2], y, MED, "RightCenter", group(g, c[1], -1.5, -0.5))
			text("RDY", c[2], y, MED, "RightCenter", group(g, c[1], -0.5, 0.5))
			mmss(c[1], c[2], y, group(g, c[1], 0.5, 99999))
		end
		local ny = label_y(i + 1)
		text("REALIGN - STOP AIRCRAFT", XL + 2 * mw, ny, SMALL, "LeftCenter", group(g, "IRS_REALIGN_" .. i, 0.5, 1.5))
		text("CONFIRM POSITION ON 1/2", XL + 2 * mw, ny, SMALL, "LeftCenter", group(g, "IRS_PRE_" .. i, 0.5, 1.5))
		text("ON BATT", XR, ny, SMALL, "RightCenter", group(g, "IRS_BATT_" .. i, 0.5, 1.5))
	end
	local y5 = data_y(5)
	text("NAV", XL, y5, SMALL, "LeftCenter", g)
	text("%02.0f", XL + 9 * adv(0.70 * CAPS), y5, SMALL, "RightCenter", g, {param = "IRS_FULL_S"})
	text("%02.0f:", XL + 7 * adv(0.70 * CAPS), y5, SMALL, "RightCenter", g, {param = "IRS_FULL_M"})
	local sw = adv(0.70 * CAPS)
	text("DNAV", XL + 11 * sw, y5, SMALL, "LeftCenter", g)
	text("%02.0f", XL + 21 * sw, y5, SMALL, "RightCenter", g, {param = "IRS_DNAV_S"})
	text("%02.0f:", XL + 19 * sw, y5, SMALL, "RightCenter", g, {param = "IRS_DNAV_M"})
	text("LAT %.0f", XR, y5, SMALL, "RightCenter", g, {param = "IRS_LAT"})
	text("GC ALIGN TIMES", XL, label_y(6), SMALL, "LeftCenter", g)
	item("RETURN>", "R", data_y(6), g)
end

-- 90 RADIO / 91 PRESETS
local RADIO_NAMES = {"COM 1", "COM 2", "UHF", "VHF", "HF 1", "HF 2"}
local function sel_title(g, suffix)
	for i, n in ipairs(RADIO_NAMES) do
		text(n .. suffix, 0, row_y(1.2), BIG, "CenterCenter", group(g, "MCD_RAD_SEL", i - 0.5, i + 0.5))
	end
end
local function right_options(list, y, param, values, parent)
	local n = #table.concat(list, "/")
	options(list, XR - n * adv(CAPS), y, param, values, parent)
end
do
	local g = new_page(90, "")
	sel_title(g, " RADIO")
	text("1/2", XR, row_y(14), SMALL, "RightCenter", group(g, "MCD_RAD_SEL", 0.5, 1.5))
	text("1/2", XR, row_y(14), SMALL, "RightCenter", group(g, "MCD_RAD_SEL", 2.5, 3.5))
	text("1/2", XR, row_y(14), SMALL, "RightCenter", group(g, "MCD_RAD_SEL", 4.5, 5.5))
	text("2/2", XR, row_y(14), SMALL, "RightCenter", group(g, "MCD_RAD_SEL", 1.5, 2.5))
	text("2/2", XR, row_y(14), SMALL, "RightCenter", group(g, "MCD_RAD_SEL", 3.5, 4.5))
	text("2/2", XR, row_y(14), SMALL, "RightCenter", group(g, "MCD_RAD_SEL", 5.5, 6.5))
	local sw = adv(0.70 * CAPS)
	for i, n in ipairs({"ACT", "STBY"}) do
		lbl(i == 1 and "ACTIVE" or "STANDBY", "L", i, g)
		text("CH%02.0f", XL + 9 * sw, label_y(i), SMALL, "LeftCenter", group(g, "MCD_RAD_" .. n .. "_CH", 0.5, 99),
		     {param = "MCD_RAD_" .. n .. "_CH"})
		val("%.3f", "MCD_RAD_" .. n, "L", i, g)
	end
	item("<XFER", "L", data_y(3), g)
	lbl("TUNED", "L", 4, g)
	text("(GUARD)", XL + 6 * sw, label_y(4), SMALL, "LeftCenter", group(g, "MCD_RAD_GRD", 0.5, 1.5))
	val("%.3f", "MCD_RAD_ON", "L", 4, g, {"MCD_RAD_ON", 0.001, 1000})
	dashes("OFF", "L", 4, g, {"MCD_RAD_ON", -1, 0.001})
	lbl("PWR", "R", 1, g);   right_options({"OFF", "ON"}, data_y(1), "MCD_RAD_PWR", {0, 1}, g)
	local grd = group(g, "MCD_RAD_GRD", -0.5, 1.5)
	lbl("GUARD", "R", 2, grd); right_options({"OFF", "ON"}, data_y(2), "MCD_RAD_GRD", {0, 1}, grd)
	lbl("SQUELCH", "R", 3, g)
	right_options({"OFF", "ON"}, data_y(3), "MCD_RAD_SQL", {0, 1}, group(g, "MCD_RAD_HF", -0.5, 0.5))
	right_options({"OFF", "LO", "MED", "HI"}, data_y(3), "MCD_RAD_SQL", {0, 1, 2, 3}, group(g, "MCD_RAD_HF", 0.5, 1.5))
	text("ENTER MHZ OR CH NN", XL, label_y(6), SMALL, "LeftCenter", g)
	item("<COMM INDEX", "L", data_y(6), g)
	item("PRESETS>", "R", data_y(6), g)
end
do
	local g = new_page(91, "")
	sel_title(g, " PRESETS")
	text("%.0f/4", XR, row_y(14), SMALL, "RightCenter", g, {param = "MCD_PRE_PG"})
	for slot = 1, 10 do
		local side, i = (slot <= 5) and "L" or "R", (slot - 1) % 5 + 1
		local p = "MCD_PRE_" .. slot .. "_"
		text("CH%02.0f", side == "L" and XL or XR, label_y(i), SMALL, side == "L" and "LeftCenter" or "RightCenter", g,
		     {param = p .. "CH"})
		val("%.3f", p .. "F", side, i, g, {p .. "SET", 0.5, 1.5})
		dashes("-------", side, i, g, {p .. "SET", -0.5, 0.5})
	end
	item("<RADIO", "L", data_y(6), g)
	item("RETURN>", "R", data_y(6), g)
end

-- 92 TCAS MODES
do
	local g = new_page(92, "TCAS MODES")
	lbl("TCAS MODE", "L", 1, g)
	options({"TA/RA", "TA ONLY"}, XL, data_y(1), "TCAS_SEL", {1, 2}, g)
	lbl("ALT DISPLAY", "L", 2, g)
	options({"REL", "ACT"}, XL, data_y(2), "TCAS_ALT_ACT", {0, 1}, g)
	lbl("ALT ZONE", "L", 3, g)
	options({"NORM", "ABV", "BLW"}, XL, data_y(3), "TCAS_ZONE", {0, 1, 2}, g)
	text("+-2700 FT", XR, label_y(3), SMALL, "RightCenter", group(g, "TCAS_ZONE", -0.5, 0.5))
	text("+8700/-2700 FT", XR, label_y(3), SMALL, "RightCenter", group(g, "TCAS_ZONE", 0.5, 1.5))
	text("+2700/-8700 FT", XR, label_y(3), SMALL, "RightCenter", group(g, "TCAS_ZONE", 1.5, 2.5))
	lbl("STATUS", "L", 4, g)
	for v, t in ipairs({"STBY", "TA ONLY", "FAIL", "TA/RA", "TEST"}) do
		text(t, XL, data_y(4), BIG, "LeftCenter", group(g, "TCAS_MODE", v - 0.5, v + 0.5))
	end
	item("<TEST", "L", data_y(5), g)
	item("<COMM INDEX", "L", data_y(6), g)
	item("RETURN>", "R", data_y(6), g)
end

-- 100-104 WT-CG
local function wt_arm(pw, pa, side, i, parent, cond, font)
	local p = parent
	if cond then p = group(parent, cond[1], cond[2], cond[3]) end
	local w, d = adv(CAPS), font or BIG
	if side == "R" then
		text("/%4.0f", XR, data_y(i), d, "RightCenter", p, {param = pa})
		text("%.0f", XR - 5 * w, data_y(i), d, "RightCenter", p, {param = pw})
	else
		text("%6.0f", XL, data_y(i), d, "LeftCenter", p, {param = pw})
		text("/%4.0f", XL + 6 * w, data_y(i), d, "LeftCenter", p, {param = pa})
	end
end
local NO_WA = "------/----"
do
	local g = new_page(100, "WT-CG")
	lbl("WT/ARM", "R", 1, g)
	item("<OPER WT", "L", data_y(1), g); wt_arm("WB_OPER_W", "WB_OPER_A", "R", 1, g)
	item("<FUEL", "L", data_y(2), g);    wt_arm("WB_FUEL_W", "WB_FUEL_A", "R", 2, g)
	item("<PAYLOAD", "L", data_y(3), g)
	wt_arm("WB_PAY_W", "WB_PAY_A", "R", 3, g, {"WB_PAY_SET", 0.5, 1.5})
	dashes(NO_WA, "R", 3, g, {"WB_PAY_SET", -0.5, 0.5})
	item("<LIMITS", "L", data_y(4), g)
	lbl("ZFW/ARM", "R", 4, g); wt_arm("WB_ZFW", "WB_ZFW_A", "R", 4, g)
	lbl("GWT FOR", "L", 5, g); options({"T/O", "LDG"}, XL, data_y(5), "WB_LDG", {0, 1}, g)
	lbl("GWT/ARM", "R", 5, g)
	wt_arm("WB_GWT", "WB_GWT_A", "R", 5, g, {"WB_GWT_OK", 0.5, 1.5})
	dashes(NO_WA, "R", 5, g, {"WB_GWT_OK", -0.5, 0.5})
	lbl("CG % MAC", "R", 6, g)
	val("%.1f", "WB_MAC", "R", 6, g, {"WB_GWT_OK", 0.5, 1.5})
	dashes("--.-", "R", 6, g, {"WB_GWT_OK", -0.5, 0.5})
	text("WITHIN LIMITS", XL, data_y(6), MED, "LeftCenter", group(g, "WB_STAT", -0.5, 0.5))
	text("CHECK LIMITS", XL, data_y(6), MED, "LeftCenter", group(g, "WB_STAT", 0.5, 9))
end
do
	local g = new_page(101, "OPERATING WEIGHT")
	local L = {"BASIC WT/ARM", "CREW", "CREW BAGS", "EQUIP"}
	for i = 1, 4 do
		lbl(L[i], "L", i, g)
		wt_arm("WB_O" .. i .. "_W", "WB_O" .. i .. "_A", "L", i, g, {"WB_O" .. i .. "_SET", 0.5, 1.5})
		dashes(NO_WA, "L", i, g, {"WB_O" .. i .. "_SET", -0.5, 0.5})
	end
	for i = 1, 3 do
		lbl("EXTRA", "R", i, g)
		wt_arm("WB_O" .. (i + 4) .. "_W", "WB_O" .. (i + 4) .. "_A", "R", i, g, {"WB_O" .. (i + 4) .. "_SET", 0.5, 1.5})
		dashes(NO_WA, "R", i, g, {"WB_O" .. (i + 4) .. "_SET", -0.5, 0.5})
	end
	lbl("OPER WT/ARM", "R", 5, g); wt_arm("WB_OPER_W", "WB_OPER_A", "R", 5, g)
	item("<WT-CG", "L", data_y(6), g)
	item("FUEL>", "R", data_y(6), g)
end
do
	local g = new_page(102, "FUEL")
	lbl("T/O OUTBD", "L", 1, g); val("%.0f", "WB_F_OUT", "L", 1, g)
	lbl("INBD", "L", 2, g);      val("%.0f", "WB_F_IN", "L", 2, g)
	lbl("ER", "L", 3, g);        val("%.0f", "WB_F_ER", "L", 3, g)
	lbl("T/O TOTAL/ARM", "L", 5, g); wt_arm("WB_FUEL_W", "WB_FUEL_A", "L", 5, g)
	lbl("EST LDG FUEL", "R", 1, g)
	val("%.0f", "WB_LFUEL_W", "R", 1, g, {"WB_LFUEL_SET", 0.5, 1.5})
	dashes("------", "R", 1, g, {"WB_LFUEL_SET", -0.5, 0.5})
	lbl("LDG TOTAL/ARM", "R", 5, g)
	wt_arm("WB_LFUEL_W", "WB_LFUEL_A", "R", 5, g, {"WB_LFUEL_SET", 0.5, 1.5})
	dashes(NO_WA, "R", 5, g, {"WB_LFUEL_SET", -0.5, 0.5})
	item("<WT-CG", "L", data_y(6), g)
	item("LIMITS>", "R", data_y(6), g)
end
do
	local g = new_page(103, "PAYLOAD")
	lbl("LOAD/ARM", "L", 1, g); lbl("LOAD/ARM", "R", 1, g)
	for j = 1, 10 do
		local side, i = (j <= 5) and "L" or "R", (j - 1) % 5 + 1
		local p = "WB_P" .. j .. "_"
		wt_arm(p .. "W", p .. "A", side, i, g, {p .. "SET", 0.5, 1.5})
		dashes(NO_WA, side, i, g, {p .. "SET", -0.5, 0.5})
	end
	text("ACL %.0f", XL, label_y(6), SMALL, "LeftCenter", g, {param = "WB_ACL"})
	local t = group(g, "WB_PAY_SET", 0.5, 1.5)
	text("/%4.0f", XR, label_y(6), SMALL, "RightCenter", t, {param = "WB_PAY_A"})
	text("TOTAL %.0f", XR - 5 * adv(0.70 * CAPS), label_y(6), SMALL, "RightCenter", t, {param = "WB_PAY_W"})
	item("<WT-CG", "L", data_y(6), g)
	item("RETURN>", "R", data_y(6), g)
end
do
	local g = new_page(104, "LIMITS")
	lbl("MAX T/O GWT", "L", 1, g); val("%.0f", "WB_MAX_TOW", "L", 1, g)
	lbl("T/O GWT", "R", 1, g);     val("%.0f", "WB_TOW", "R", 1, g)
	lbl("MAX LDG GWT", "L", 2, g); val("%.0f", "WB_MAX_LDG", "L", 2, g)
	lbl("LDG GWT", "R", 2, g)
	val("%.0f", "WB_LGW", "R", 2, g, {"WB_LFUEL_SET", 0.5, 1.5})
	dashes("------", "R", 2, g, {"WB_LFUEL_SET", -0.5, 0.5})
	lbl("MAX ZFW", "L", 3, g);     val("%.0f", "WB_MAX_ZFW", "L", 3, g)
	lbl("ZFW", "R", 3, g);         val("%.0f", "WB_ZFW", "R", 3, g)
	local w = adv(CAPS)
	lbl("CG LIMITS", "L", 4, g)
	text("%.1f-", XL, data_y(4), BIG, "LeftCenter", g, {param = "WB_FWD"})
	text("%.1f", XL + 5 * w, data_y(4), BIG, "LeftCenter", g, {param = "WB_AFT"})
	lbl("CG % MAC", "R", 4, g)
	val("%.1f", "WB_MAC", "R", 4, g, {"WB_GWT_OK", 0.5, 1.5})
	dashes("--.-", "R", 4, g, {"WB_GWT_OK", -0.5, 0.5})
	lbl("ZERO FUEL CG LIMITS", "L", 5, g)
	text("%.1f-", XL, data_y(5), BIG, "LeftCenter", g, {param = "WB_ZF_FWD"})
	text("%.1f", XL + 5 * w, data_y(5), BIG, "LeftCenter", g, {param = "WB_ZF_AFT"})
	lbl("ZF CG", "R", 5, g);       val("%.1f", "WB_ZF_MAC", "R", 5, g)
	local ST = {[0] = "WITHIN LIMITS", "GWT OVER MAX", "ZFW OVER MAX", "PAYLOAD OVER MAX",
	            "CG FWD OF LIMIT", "CG AFT OF LIMIT", "ZERO FUEL CG OUT"}
	for v, s2 in pairs(ST) do
		text(s2, XL, label_y(6), SMALL, "LeftCenter", group(g, "WB_STAT", v - 0.5, v + 0.5))
	end
	item("<WT-CG", "L", data_y(6), g)
	item("RETURN>", "R", data_y(6), g)
end

-- 4 / 18 / 19 SKE
local function two(g, param, s, side, i)
	item(s, side, data_y(i), group(g, param, 0.5, 1.5), true)
	item(s, side, data_y(i), group(g, param, -0.5, 0.5))
end
local function slotval(param, side, i, g)
	val("%02.0f", param, side, i, g, {param, 0.5, 99})
	dashes("--", side, i, g, {param, -0.5, 0.5})
end
local function ske_status(g)                        -- small line 6: warm-up / master state
	text("IN TEST", XL, label_y(6), SMALL, "LeftCenter", group(g, "SKE_TEST", 0.5, 1.5))
	text("MASTER", XR, label_y(6), SMALL, "RightCenter", group(g, "SKE_MST", 0.5, 1.5))
	text("MASTER LOST", XR, label_y(6), SMALL, "RightCenter", group(g, "SKE_MST", 1.5, 2.5))
end
do
	local g = new_page(4, "SKE SET-UP", "1/3")
	lbl("POWER", "L", 1, g); options({"OFF", "STBY", "XMIT"}, XL, data_y(1), "SKE_POWER", {0, 1, 2}, g)
	lbl("OWN SLT", "L", 2, g); slotval("SKE_OWN", "L", 2, g)
	lbl("LD SLT", "L", 3, g); slotval("SKE_LD", "L", 3, g)
	lbl("MASTR SLT", "L", 4, g); slotval("SKE_MASTR", "L", 4, g)
	lbl("POSITION", "L", 5, g)
	for v, w in ipairs({"<PRI LEAD", "<ELEM LEAD", "<WINGMAN"}) do
		item(w, "L", data_y(5), group(g, "SKE_ROLE", v - 0.5, v + 0.5))
	end
	lbl("FREQ", "R", 1, g); right_options({"A", "B", "C", "D"}, data_y(1), "SKE_FREQ", {1, 2, 3, 4}, g)
	lbl("ALT DIFF", "R", 2, g); val("%+.0fFT", "SKE_ALTDIFF", "R", 2, g)
	lbl("VERT", "R", 3, g); right_options({"200", "5K"}, data_y(3), "SKE_VERT", {0, 1}, g)
	lbl("PROX WARN", "R", 4, g); val("%.0fFT", "SKE_PROXW", "R", 4, g)
	lbl("PROX TONE", "R", 5, g); right_options({"OFF", "ON"}, data_y(5), "SKE_PROXT", {0, 1}, g)
	ske_status(g)
	item("<SKE PRIMARY", "L", data_y(6), g)
	item("SLOT ENABLE>", "R", data_y(6), g)
end
do
	local g = new_page(18, "SLOT ENABLE", "2/3")
	lbl("SLOTS", "L", 1, g); options({"ALL", "SELECT"}, XL, data_y(1), "SKE_SLOTS_ALL", {1, 0}, g)
	lbl("FORMATION", "R", 1, g); right_options({"C-17", "MIXED"}, data_y(1), "SKE_FORM", {0, 1}, g)
	lbl("ENABLE/DISABLE SLOT", "L", 2, g); dashes("--", "L", 2, g, {"SKE_POWER", -1, 9})
	local mc = 0.85 * CAPS
	local w = adv(mc)
	for r, base in ipairs({0, 10}) do
		local y = data_y(2 + r)
		for c = 1, 9 do
			local sl, x = base + c, XL + (c - 1) * 3 * w
			local s2 = string.format("%02d", sl)
			text(s2, x, y, MED, "LeftCenter", group(g, "SKE_EN_" .. sl, -0.5, 0.5))
			local on = group(g, "SKE_EN_" .. sl, 0.5, 1.5)
			box(x - 0.15 * mc, y - 0.62 * mc, x + 2 * w + 0.1 * mc, y + 0.62 * mc, on)
			text(s2, x, y, MED, "LeftCenter", on, {font = BLACK})
			box(x, y - 0.95 * mc, x + 2 * w - 0.05 * mc, y - 0.80 * mc, group(g, "SKE_RX_" .. sl, 0.5, 1.5))
		end
	end
	text("RECEIVING %.0f", XL, label_y(5), SMALL, "LeftCenter", g, {param = "SKE_NRX"})
	text("BAR = RECEIVED", XR, label_y(5), SMALL, "RightCenter", g)
	ske_status(g)
	item("<SET-UP", "L", data_y(6), g)
	item("SKE PRIMARY>", "R", data_y(6), g)
end
do
	local g = new_page(19, "SKE PRIMARY", "3/3")
	lbl("LTRK", "L", 1, g)
	val("%.0fFT", "SKE_LTRK", "L", 1, g, {"SKE_LTRK", 0.5, 99999})
	dashes("-----FT", "L", 1, g, {"SKE_LTRK", -0.5, 0.5})
	lbl("XTRK", "L", 2, g)
	val("R%.0fFT", "SKE_XTRK_ABS", "L", 2, g, {"SKE_XTRK", 0.5, 99999})
	val("L%.0fFT", "SKE_XTRK_ABS", "L", 2, g, {"SKE_XTRK", -99999, -0.5})
	dashes("0FT", "L", 2, g, {"SKE_XTRK", -0.5, 0.5})
	local ld = group(g, "SKE_LEAD_OK", 0.5, 1.5)
	lbl("ACT LTRK/XTRK", "L", 3, ld)
	text("%.0f/", XL, data_y(3), BIG, "LeftCenter", ld, {param = "SKE_ACT_LTRK"})
	local xc = XL + 6 * adv(CAPS)
	text("R%.0f", xc, data_y(3), BIG, "LeftCenter", group(ld, "SKE_ACT_XTRK", 0, 99999), {param = "SKE_ACT_XTRK_ABS"})
	text("L%.0f", xc, data_y(3), BIG, "LeftCenter", group(ld, "SKE_ACT_XTRK", -99999, 0), {param = "SKE_ACT_XTRK_ABS"})
	lbl("LEAD SLT", "R", 1, g); slotval("SKE_LD", "R", 1, g)
	lbl("RNG/BRG", "R", 2, ld)
	text("%03.0f", XR, data_y(2), BIG, "RightCenter", ld, {param = "SKE_LEAD_BRG"})
	text("%.0f/", XR - 3 * adv(CAPS), data_y(2), BIG, "RightCenter", ld, {param = "SKE_LEAD_RNG"})
	lbl("ACT ALT DIFF", "R", 3, ld); val("%+.0fFT", "SKE_ACT_ALT", "R", 3, ld)
	two(g, "SKE_SPC_1", "*NO DROP", "L", 4)
	two(g, "SKE_SPC_2", "*SLOW PREP", "L", 5)
	two(g, "SKE_SPC_3", "OVERRUN L*", "R", 4)
	two(g, "SKE_SPC_4", "OVERRUN R*", "R", 5)
	ske_status(g)
	item("<SET-UP", "L", data_y(6), g)
	item("SLOT ENABLE>", "R", data_y(6), g)
end

-- navigation / emitters / GPWS
local function choice(side, i, param, words, values, g)
	for v, w in ipairs(words) do
		local s = (side == "L") and (">" .. w) or (w .. "<")
		local x, al = (side == "L") and XL or XR, (side == "L") and "LeftCenter" or "RightCenter"
		text(s, x, data_y(i), BIG, al, group(g, param, values[v] - 0.5, values[v] + 0.5))
	end
end
local SA = {"ACTIVE", "STANDBY"}
do  -- 110 NAV EMITTER CONTROL PG1 (Fig 1-271)
	local g = new_page(110, "NAV EMITTER CONTROL PG1", "1/2")
	for i, r in ipairs({{"RAD ALT1", "EMCON_RA1"}, {"DME1", "EMCON_DME1"}, {"WX RADAR", "EMCON_WX"},
	                    {"TACAN", "EMCON_TAC"}, {"AERO-I", "EMCON_AERO"}}) do
		lbl(r[1], "L", i, g)
		choice("L", i, r[2], (r[1] == "TACAN") and {"ACTIVE", "RECEIVE"} or SA, {0, 1}, g)
	end
	for i, r in ipairs({{"RAD ALT2", "EMCON_RA2"}, {"DME2", "EMCON_DME2"}, {"SKE", "EMCON_SKE"}}) do
		lbl(r[1], "R", i, g); choice("R", i, r[2], SA, {0, 1}, g)
	end
	item("RETURN>", "R", data_y(6), g)
end
do  -- 111 NAV EMITTER CONTROL PG2 (ours)
	local g = new_page(111, "NAV EMITTER CONTROL PG2", "2/2")
	item("*ALL STANDBY", "L", data_y(1), g)
	item("*ALL ACTIVE", "L", data_y(2), g)
	text("EM CON ACTIVE", 0, row_y(9), BIG, "CenterCenter", group(g, "EMCON_ACTIVE", 0.5, 1.5))
	item("RETURN>", "R", data_y(6), g)
end
do
	local g = new_page(112, "COMM EMITTER CONTROL")
	local IA = {"ALLOW", "INHIBIT"}
	for i, r in ipairs({{"IFF", "EMCON_IFF"}, {"TCAS", "EMCON_TCAS"}, {"RADAR BEACON", "EMCON_BCN"},
	                    {"TROOP UHF/SATCOM", "EMCON_TROOP"}, {"HF/COM AUTO XMIT", "EMCON_AUTO"}}) do
		lbl(r[1], "L", i, g); choice("L", i, r[2], IA, {0, 1}, g)
	end
	lbl("MICS", "R", 1, g); choice("R", 1, "EMCON_MICS", IA, {0, 1}, g)
	item("RETURN>", "R", data_y(6), g)
end
do
	local g = new_page(113, "NAV SENSORS-TACAN/ADF", "3/5")
	lbl("TACAN:R,T/R,AR,AT/R,OFF", "L", 1, g)
	choice("L", 1, "TAC_PG_MODE", {"OFF", "R", "T/R", "AR", "AT/R"}, {0, 1, 2, 3, 4}, g)
	lbl("ANT:A,U,L", "L", 2, g); choice("L", 2, "TAC_ANT", {"AUTO", "UPPER", "LOWER"}, {1, 2, 3}, g)
	lbl("AGC:ON,OFF", "L", 3, g); choice("L", 3, "TAC_AGC", {"OFF", "ON"}, {0, 1}, g)
	lbl("ADF:ANT,ADF,OFF", "L", 4, g); choice("L", 4, "ADF_PG_MODE", {"OFF", "ANT", "ADF"}, {0, 1, 2}, g)
	lbl("ADF TONE", "L", 5, g); choice("L", 5, "ADF_TONE", {"OFF", "ON"}, {0, 1}, g)
	lbl("TACAN", "R", 2, g)
	item("TEST*", "R", data_y(2), group(g, "TAC_TEST", -0.5, 0.5))
	text("IN PROGRESS", XR, data_y(2), BIG, "RightCenter", group(g, "TAC_TEST", 0.5, 1.5))
	lbl("ADF", "R", 4, g)
	item("TEST*", "R", data_y(4), group(g, "ADF_TEST", -0.5, 0.5))
	text("IN PROGRESS: TEST", XR, data_y(4), BIG, "RightCenter", group(g, "ADF_TEST", 0.5, 1.5))
	item("ABORT*", "R", data_y(5), g)
	item("RETURN>", "R", data_y(6), g)
end
do  -- 114 NAV SENSORS - MLS 4/5
	local g = new_page(114, "NAV SENSORS-MLS", "4/5")
	text("NOT INSTALLED", 0, row_y(7), BIG, "CenterCenter", g)
	item("RETURN>", "R", data_y(6), g)
end
do  -- 115 NAV SENSORS - CONTROL 5/5 (ours)
	local g = new_page(115, "NAV SENSORS-CONTROL", "5/5")
	lbl("GPS1", "L", 1, g); choice("L", 1, "GPS1_IN", {"OUT", "IN"}, {0, 1}, g)
	lbl("GPS2", "L", 2, g); choice("L", 2, "GPS2_IN", {"OUT", "IN"}, {0, 1}, g)
	lbl("DEAD RECKON", "L", 4, g); item("<MAG VAR", "L", data_y(4), g)
	lbl("MAG VAR", "R", 4, g)
	text("AUTO", XR, data_y(4), BIG, "RightCenter", group(g, "MAGVAR_MAN", -0.5, 0.5))
	text("MANUAL", XR, data_y(4), BIG, "RightCenter", group(g, "MAGVAR_MAN", 0.5, 1.5))
	item("RETURN>", "R", data_y(6), g)
end
do  -- 116 DEAD RECKON - MAG VAR
	local g = new_page(116, "DEAD RECKON-MAG VAR")
	lbl("MAG VAR:AUTO,MAN", "L", 1, g); choice("L", 1, "MAGVAR_MAN", {"AUTO", "MAN"}, {0, 1}, g)
	lbl("MANUAL VARIATION", "L", 2, g)
	local m = group(g, "MAGVAR_MAN", 0.5, 1.5)
	val("E%.1f", "MAGVAR_ABS", "L", 2, m, {"MAGVAR_DEG", 0, 999})
	val("W%.1f", "MAGVAR_ABS", "L", 2, m, {"MAGVAR_DEG", -999, -0.001})
	dashes("----.-", "L", 2, g, {"MAGVAR_MAN", -0.5, 0.5})
	text("ENTER E12.5 / W3", XL, label_y(4), SMALL, "LeftCenter", g)
	item("RETURN>", "R", data_y(6), g)
end
do
	local g = new_page(26, "GPWS/TAWS CONTROL")
	lbl("TAWS MODE", "L", 1, g); options({"NORMAL", "TACTICAL"}, XL, data_y(1), "GPWS_TAC", {0, 1}, g)
	lbl("GPWS TAC ALT", "L", 2, g); val("%.0fFT", "GPWS_TAC_ALT", "L", 2, g)
	lbl("TAWS MCH", "L", 3, g); val("%.0fFT", "TAWS_MCH", "L", 3, g)
	lbl("FLAP OVRD", "L", 4, g); options({"OFF", "ON"}, XL, data_y(4), "GPWS_FLAP_OVRD", {0, 1}, g)
	lbl("GPWS", "L", 5, g); options({"ON", "OFF"}, XL, data_y(5), "GPWS_OFF", {0, 1}, g)
	lbl("GPWS/TAWS WARN", "R", 1, g); right_options({"ON", "OFF"}, data_y(1), "GPWS_WARN_OFF", {0, 1}, g)
	lbl("STATUS", "R", 3, g)
	for v, w in ipairs({"TAWS", "TAWS TAC", "TAWS RWY"}) do
		text(w, XR, data_y(3), BIG, "RightCenter", group(g, "TAWS_MODE", v - 0.5, v + 0.5))
	end
	item("RETURN>", "R", data_y(6), g)
end
do  -- 120 IFF MODES (CCU; ours)
	local g = new_page(120, "IFF MODES")
	lbl("MASTER", "L", 1, g); options({"NORM", "STBY"}, XL, data_y(1), "CNC_IFF_STB", {0, 1}, g)
	lbl("MODE 3A", "L", 2, g); val("%04.0f", "CNC_IFF_CODE", "L", 2, g)
	lbl("MODE C", "L", 3, g); options({"IN", "OUT"}, XL, data_y(3), "IFF_C_OUT", {0, 1}, g)
	lbl("MODE S", "L", 4, g); options({"IN", "OUT"}, XL, data_y(4), "IFF_S_OUT", {0, 1}, g)
	item("*EMERG", "L", data_y(5), group(g, "CNC_IFF_CODE", 7699.5, 7700.5), true)
	item("*EMERG", "L", data_y(5), group(g, "CNC_IFF_CODE", -1, 7699.5))
	item("*EMERG", "L", data_y(5), group(g, "CNC_IFF_CODE", 7700.5, 99999))
	lbl("TCAS", "R", 1, g)
	text("STBY", XR, data_y(1), BIG, "RightCenter", group(g, "TCAS_MODE", 0.5, 1.5))
	text("TA ONLY", XR, data_y(1), BIG, "RightCenter", group(g, "TCAS_MODE", 1.5, 2.5))
	text("TA/RA", XR, data_y(1), BIG, "RightCenter", group(g, "TCAS_MODE", 3.5, 4.5))
	item("RETURN>", "R", data_y(6), g)
end
menu_page(121, "COMM INDEX 2", "2/2", {"<IFF MODES", "<COMM EMITTER", "<NAV EMITTER"},
          {nil, nil, nil, nil, nil, "RETURN>"})
do
	local g = menu_page(30, "R/Z MENU", nil, {"<RZ DATA", "<RZ PROGRESS"}, {})
	item("RETURN>", "R", data_y(6), g)
	g = new_page(117, "RZ DATA")
	lbl("RCVR TACAN CHAN", "L", 1, g)
	val("%.0fX", "CNC_TAC_CHAN", "L", 1, g, {"CNC_TAC_Y", -0.5, 0.5})
	val("%.0fY", "CNC_TAC_CHAN", "L", 1, g, {"CNC_TAC_Y", 0.5, 1.5})
	lbl("A/A MODE", "L", 2, g); options({"AR", "AT/R"}, XL, data_y(2), "TAC_PG_MODE", {3, 4}, g)
	lbl("AID CALLS", "R", 1, g); right_options({"OFF", "ON"}, data_y(1), "RZ_AID_CALLS", {0, 1}, g)
	item("RETURN>", "R", data_y(6), g)
	g = new_page(118, "RZ PROGRESS")
	local lk = group(g, "TAC_AA_LOCK", 0.5, 1.5)
	lbl("RANGE", "L", 1, g)
	val("%.1fNM", "TAC_AA_DME", "L", 1, lk, {"TAC_AA_DME_OK", 0.5, 1.5})
	dashes("---.-NM", "L", 1, g, {"TAC_AA_DME_OK", -0.5, 0.5})
	lbl("BEARING", "R", 1, g)
	val("%03.0f", "TAC_AA_BRG", "R", 1, lk, {"TAC_AA_BRG_OK", 0.5, 1.5})
	dashes("---", "R", 1, g, {"TAC_AA_BRG_OK", -0.5, 0.5})
	lbl("CLOSURE", "L", 2, g); val("%.0fKT", "RZ_CLOSURE", "L", 2, group(lk, "TAC_AA_DME_OK", 0.5, 1.5))
	lbl("TIME TO GO", "R", 2, g); val("%.1fMIN", "RZ_TTG_MIN", "R", 2, group(lk, "RZ_TTG_MIN", 0.05, 9999))
	text("NO TANKER", 0, row_y(9), BIG, "CenterCenter", group(g, "TAC_AA_LOCK", -0.5, 0.5))
	item("RETURN>", "R", data_y(6), g)
end
do  -- 119 PROGRESS 2 (ours)
	local g = new_page(119, "PROGRESS 2", "2/2")
	local ok = group(g, "PG2_SAT_OK", 0.5, 1.5)
	lbl("SAT", "L", 1, g); val("%+.0fC", "PG2_SAT", "L", 1, ok); dashes("---C", "L", 1, g, {"PG2_SAT_OK", -0.5, 0.5})
	lbl("TAT", "R", 1, g); val("%+.0fC", "PG2_TAT", "R", 1, ok); dashes("---C", "R", 1, g, {"PG2_SAT_OK", -0.5, 0.5})
	lbl("ISA DEV", "L", 2, g); val("%+.0fC", "PG2_ISA", "L", 2, ok)
	lbl("MACH", "R", 2, g); val("%.3f", "PG2_MACH", "R", 2, g)
	lbl("TAS", "L", 3, g); val("%.0fKT", "PG2_TAS", "L", 3, g)
	lbl("GS", "R", 3, g); val("%.0fKT", "PG2_GS", "R", 3, g)
	lbl("WIND T", "L", 4, g)
	local w = group(g, "PG2_WIND_OK", 0.5, 1.5)
	text("%03.0f/", XL, data_y(4), BIG, "LeftCenter", w, {param = "PG2_WIND_DIR"})
	text("%.0fKT", XL + 4 * adv(CAPS), data_y(4), BIG, "LeftCenter", w, {param = "PG2_WIND_KT"})
	dashes("---/--KT", "L", 4, g, {"PG2_WIND_OK", -0.5, 0.5})
	lbl("TOTAL FF", "L", 5, g); val("%.0fPPH", "PG2_FF", "L", 5, g)
	lbl("FUEL", "R", 5, g); val("%.1fK", "PG2_FOB", "R", 5, g)
	item("RETURN>", "R", data_y(6), g)
end
-- 75 STD / NON-STD CONFIG, 77 PERF FACTORS (Systems/mcd_told.lua)
do
	local g = new_page(75, nil)
	text("STD CONFIG", 0, row_y(1.2), BIG, "CenterCenter", group(g, "TOLD_NONSTD", -0.5, 0.5))
	text("NON-STD CONFIG", 0, row_y(1.2), BIG, "CenterCenter", group(g, "TOLD_NONSTD", 0.5, 1.5))
	lbl("ENGINE INOP", "L", 1, g); val("%.0f", "TOLD_IN_ENG_INOP", "L", 1, g)
	lbl("SPOILERS", "L", 2, g); options({"YES", "NO"}, XL, data_y(2), "TOLD_IN_SPOILERS_INOP", {0, 1}, g)
	lbl("ANTI-SKID", "L", 3, g); options({"OPER", "IN-OP"}, XL, data_y(3), "TOLD_IN_ANTISKID_OFF", {0, 1}, g)
	lbl("BRAKES CAPPED", "L", 4, g); val("%.0f", "TOLD_IN_BRAKES_CAPPED", "L", 4, g)
	lbl("LDG CONFIG", "R", 1, g); right_options({"3/4", "FULL"}, data_y(1), "TOLD_LDG_FULL", {0, 1}, g)
	lbl("EOCS REQUIRED", "R", 2, g); right_options({"NO", "YES"}, data_y(2), "TOLD_EOCS", {0, 1}, g)
	item("<TOLD DATA 2", "L", data_y(6), g)
	item("RETURN>", "R", data_y(6), g)
end
do
	local g = new_page(77, "PERF FACTORS")
	lbl("DRAG INDEX", "L", 1, g); val("%.0f", "TOLD_IN_DRAG_INDEX", "L", 1, g)
	lbl("FUEL FLOW FACTOR", "L", 2, g); val("%+.1f%%", "TOLD_FF_FACTOR", "L", 2, g)
	lbl("TOGW PENALTY", "L", 3, g)
	text("%.0fLB", XL, data_y(3), BIG, "LeftCenter", g, {param = "TOLD_PEN_LB"})
	item("<TOLD DATA 2", "L", data_y(6), g)
	item("RETURN>", "R", data_y(6), g)
end

-- placeholders
local function strip(s) s = type(s) == "table" and s[1] or s; return (s:gsub("[<>]", "")) end
local BUILT = {[25] = true, [28] = true,
               [26] = true, [30] = true}
for i = 1, 6 do
	if i > 2 and i ~= 4 and not BUILT[20 + i] then placeholder(20 + i, strip(MSN1_L[i])) end
	if not BUILT[26 + i] then placeholder(26 + i, strip(MSN1_R[i])) end
end

-- brightness
for k = 1, 20 do
	local e = CreateElement "ceMeshPoly"
	e.name            = name()
	e.primitivetype   = "triangles"
	e.vertices        = {{-1.05, A + 0.05}, {1.05, A + 0.05}, {1.05, -A - 0.05}, {-1.05, -A - 0.05}}
	e.indices         = {0, 1, 2, 0, 2, 3}
	e.material        = "mfd_dim"
	e.additive_alpha  = false
	e.element_params  = {PFX .. "DIM"}
	e.controllers     = {{"parameter_in_range", 0, k - 0.5, 99}}
	e.parent_element  = root.name
	Add(e)
end
