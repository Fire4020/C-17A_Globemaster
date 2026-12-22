-- DUMMY ARGUMENTS
dofile(LockOn_Options.script_path .. "clickable_defs.lua")
dofile(LockOn_Options.script_path .. "command_defs.lua")
dofile(LockOn_Options.script_path .. "devices.lua")

local _ = function(p) return p end

elements = {}

-- Overhead: APU / electrical
elements["IP_Switch_Batt"] = default_2_position_tumb(_("Battery Switch"),   devices.ELEC_SYSTEM, device_commands.Button_1, 100)

elements["IP_Switch_APU_Starter"] = latched_momentary_3pos(_("APU Power Switch - ON/OFF/RESET"), devices.ELEC_SYSTEM,
	device_commands.Button_2, 1, device_commands.Button_4, -1, 101, true)

elements["IP_Switch_Start_Control"] = latched_momentary_3pos(_("APU Start Control - OFF/RUN/START"), devices.ELEC_SYSTEM,
	device_commands.Button_6, -1, device_commands.Button_5, 1, 102, false)

elements["IP_Switch_Emerg_XFER"] = default_2_position_tumb(_("XFER BUSES Switch - OFF/NORM"), devices.ELEC_SYSTEM, device_commands.Button_11, 103)

elements["IP_GEN_LEFT_TIE_BUS_1"] = default_button(_("BUS TIE 1 - IN (normal) / OUT"), devices.ELEC_SYSTEM, device_commands.Button_12, 1180)
elements["IP_GEN_LEFT_TIE_BUS_2"] = default_button(_("BUS TIE 2 - IN (normal) / OUT"), devices.ELEC_SYSTEM, device_commands.Button_13, 1181)
elements["IP_GEN_RIGHT_TIE_BUS_2"] = push_toggle(_("BUS TIE 3 - IN (normal) / OUT"), devices.ELEC_SYSTEM, device_commands.Button_31, 169)
elements["IP_GEN_RIGHT_TIE_BUS_3"] = push_toggle(_("BUS TIE 4 - IN (normal) / OUT"), devices.ELEC_SYSTEM, device_commands.Button_32, 162)
-- EXT PWR toggle
elements["IP_Switch_EXT_POWER"] = default_2_position_tumb(_("EXT PWR Switch - ON / OFF"), devices.ELEC_SYSTEM, device_commands.Button_30, 220)

do
	local gens = {{"IP_GEN_LEFT_ENGINE_1", "GEN L1 (ENG 1)", 164}, {"IP_GEN_LEFT_ENGINE_2", "GEN L2 (ENG 2)", 165},
	              {"IP_GEN_RIGHT_ENGINE_1", "GEN R1 (ENG 3)", 166}, {"IP_GEN_RIGHT_ENGINE_2", "GEN R2 (ENG 4)", 167}}
	for n, g in ipairs(gens) do
		elements[g[1]] = push_toggle(_(g[2] .. " - ON / OFF"), devices.ELEC_SYSTEM, device_commands["Button_" .. (13 + n)], g[3])
	end
end
elements["IP_GEN_LEFT_DC_TIE"]  = push_toggle(_("DC TIE L - IN (normal) / OUT"), devices.ELEC_SYSTEM, device_commands.Button_18, 163)
elements["IP_GEN_RIGHT_DC_TIE"] = push_toggle(_("DC TIE R - IN (normal) / OUT"), devices.ELEC_SYSTEM, device_commands.Button_19, 168)

for tank = 1, 4 do
	for k, side in ipairs({"FWD", "AFT"}) do
		local i = (tank - 1) * 2 + (k - 1)
		elements["IP_Button_Tank_" .. tank .. "_" .. side] = push_toggle(
			_("Tank " .. tank .. " " .. side .. " Boost Pump - ON / OFF"), devices.ELEC_SYSTEM,
			device_commands["Button_" .. (20 + i)], 170 + i)
	end
end

for i, e in ipairs({{"2_FWD", "2 FWD"}, {"3_FWD", "3 FWD"}, {"2_AFT", "2 AFT"}, {"3_AFT", "3 AFT"}}) do
	elements["IP_Button_ER_Pump_" .. e[1]] = push_toggle(
		_("E/R Transfer Pump " .. e[2] .. " - ON / OFF"), devices.FUEL_SYSTEM,
		device_commands["Button_" .. (39 + i)], 181 + i)
end

for n = 1, 4 do
	elements["IP_Button_Fuel_Tank_" .. n .. "_XFEED"] = push_toggle(
		_("Tank " .. n .. " Crossfeed Valve - OPEN / CLOSE"), devices.FUEL_SYSTEM,
		device_commands["Button_" .. (43 + n)], 185 + n)
	elements["IP_Button_Fuel_Tank_" .. n .. "_Fill"] = push_toggle(
		_("Tank " .. n .. " Fill Valve - OPEN / CLOSE"), devices.FUEL_SYSTEM,
		device_commands["Button_" .. (47 + n)], 188 + 2 * n)
	elements["IP_Button_Fuel_Tank_" .. n .. "_XFER"] = push_toggle(
		_("Tank " .. n .. " Transfer Pump - ON / OFF"), devices.FUEL_SYSTEM,
		device_commands["Button_" .. (51 + n)], 189 + 2 * n)
end
elements["IP_Button_Fuel_Seperation"] = push_toggle(
	_("Fuel Separation Valve - OPEN / CLOSE"), devices.FUEL_SYSTEM, device_commands.Button_56, 198)
elements["IP_Button_Fuel_L_MASTER"] = push_toggle(
	_("A/R L Master Valve - OPEN / CLOSE"), devices.FUEL_SYSTEM, device_commands.Button_57, 208)
elements["IP_Button_Fuel_R_MASTER"] = push_toggle(
	_("A/R R Master Valve - OPEN / CLOSE"), devices.FUEL_SYSTEM, device_commands.Button_58, 209)
elements["IP_Button_Fuel_ARR_Ready"] = default_button(
	_("A/R READY - Press to reset (disconnects if latched)"), devices.FUEL_SYSTEM, device_commands.Button_59, 199)
elements["IP_Button_Fuel_SCAV"] = push_toggle(
	_("A/R Scavenge Pump - ON / OFF"), devices.FUEL_SYSTEM, device_commands.Button_60, 210)
elements["IP_Fuel_Dump_Button_Cover"] = push_toggle(
	_("Fuel Dump Guard - OPEN / CLOSE"), devices.FUEL_SYSTEM, device_commands.Button_61, 211)
elements["IP_Button_Fuel_Dump"] = push_toggle(
	_("L / R Fuel Dump Valves - OPEN / CLOSE"), devices.FUEL_SYSTEM, device_commands.Button_62, 212)
elements["IP_Button_Fuel_MGT"] = push_toggle(
	_("FUEL MGT - AUTO / MAN"), devices.FUEL_SYSTEM, device_commands.Button_63, 213)

elements["IP_Knob_Engine_Ignition_Selector"] = {
	class = {class_type.TUMB, class_type.TUMB}, hint = _("ENGINE IGNITION - A / OFF / B / A & B (right: clockwise, left: back)"),
	device = devices.ENGINE_CONTROLS, action = {device_commands.Button_122, device_commands.Button_122}, arg = {214, 214},
	arg_value = {-1 / 3, 1 / 3}, arg_lim = {{0, 1}, {0, 1}}, cycle = false, updatable = true, use_OBB = true,
	animated = {true, true}, animation_speed = {anim_speed_default, anim_speed_default},
}

local fire = devices.FIRE_DETECTION
for i = 1, 10 do
	elements["IP_Button_Fire_Det_" .. i] = default_button(_("Fire Detector " .. i .. " - ON/OFF"), fire,
		device_commands["Button_" .. (79 + i)], 1169 + i)
end
elements["SMOKE_DET_ARM"]  = default_2_position_tumb(_("Smoke Detector - ARM/OFF"), fire, device_commands.Button_90, 1157)
elements["SMOKE_DET_TEST"] = default_button(_("Smoke Detector - TEST"), fire, device_commands.Button_91, 1158)
for n = 1, 4 do
	local e = default_3_position_tumb(_("FIRE " .. n .. " PULL Handle - AGENT A / OFF / AGENT B"), fire,
		device_commands["Button_" .. (103 + n)], 429 + n)
	e.arg_value = {-1, 1}
	elements["IP_Knob_Fire_Disch_" .. n] = e
end

for n = 1, 4 do
	local e = default_2_position_tumb(_("ENG " .. n .. " SHUTOFF - ON / OFF"), devices.FUEL_SYSTEM,
		device_commands["Button_" .. (29 + n)], 177 + n)
	elements["IP_Knob_Engine_" .. n .. "_Shutoff"] = e
	elements["Knob_Engine_" .. n .. "_Shutoff"]    = e
end

for n = 1, 4 do
	local e = default_button(_("ENGINE " .. n .. " START - push in (click again to pull out / stop)"), devices.ENGINE_CONTROLS,
		device_commands["Button_" .. (33 + n)], 1129 + n)
	elements["IP_Switch_Engine_Start_" .. n]   = e
	elements["IP_Switch_Engine_Starter_" .. n] = e
end

elements["IP_BUTTON_APU_BLEED_AIR"] = default_button(_("APU BLEED AIR - ON / OFF"), devices.ENGINE_CONTROLS,
	device_commands.Button_38, 1134)

for n = 1, 4 do
	elements["IP_BUTTON_ENGINE_" .. n .. "_BLEED_AIR"] = default_button(_("ENG " .. n .. " BLEED AIR - ON / OFF"),
		devices.AIR_SYSTEM, device_commands["Button_" .. n], 1134 + n)
end
elements["IP_BUTTON_BLEED_AIR._ISOL"] = default_button(_("BLEED AIR ISOL - ISOLATE / OPEN"),
	devices.AIR_SYSTEM, device_commands.Button_5, 1139)
elements["IP_Button_AIR_LPACK"]  = default_button(_("L PACK - ON / OFF"), devices.AIR_SYSTEM, device_commands.Button_6, 1109)
elements["IP_Button_AIR_RPACK"]  = default_button(_("R PACK - ON / OFF"), devices.AIR_SYSTEM, device_commands.Button_7, 1109)
elements["IP_AIR_HI_FLOW"] = default_button(_("HI FLOW - ON / OFF"), devices.AIR_SYSTEM, device_commands.Button_8, 1109)
elements["IP_Button_AIR_REMOTE_TEMP_CONTR"] = default_button(_("REMOTE TEMP CONTR - ON / OFF"), devices.AIR_SYSTEM, device_commands.Button_9, 1109)
elements["IP_Button_AIR_AV_COL_ORIDE"] = default_button(_("AV COOL ORIDE - OPEN / AUTO"), devices.AIR_SYSTEM, device_commands.Button_11, 1109)
elements["IP_Button_AIR_TRIM_AIR"] = push_toggle(_("TRIM AIR - OFF / ON"), devices.AIR_SYSTEM, device_commands.Button_10, 226)
elements["IP_AIR_COVER_COMPT_AIR_FLOW"] = push_toggle(_("COMPT AIR FLOW Guard - OPEN / CLOSE"), devices.AIR_SYSTEM, device_commands.Button_12, 227)
elements["IP_Button_AIR_COMPT_AIR_FLOW"] = push_toggle(_("COMPT AIR FLOW - OFF / ON"), devices.AIR_SYSTEM, device_commands.Button_13, 228)
elements["IP_Knob_AIR_RAM_AIR"] = {
	class = {class_type.BTN, class_type.BTN},
	hint = _("RAM AIR - CLOSED (left, hold) / OPENED (right, hold)"),
	device = devices.AIR_SYSTEM,
	action = {device_commands.Button_14, device_commands.Button_14},
	stop_action = {device_commands.Button_14, device_commands.Button_14},
	arg = {225, 225},
	arg_value = {-1, 1},
	arg_lim = {{-1, 0}, {0, 1}},
	use_release_message = {true, true},
	use_OBB = true,
	updatable = true,
}

for n = 1, 4 do
	elements["IP_Button_HYD_Sys_" .. n .. "_PRI"] = push_toggle(_("HYD " .. n .. " PRI pump - ON / OFF"), devices.HYD_SYSTEM, device_commands["Button_" .. n], 257 + 3 * n)
	elements["IP_Button_HYD_Sys_" .. n .. "_SEC"] = push_toggle(_("HYD " .. n .. " SEC pump - AUTO / OFF"), devices.HYD_SYSTEM, device_commands["Button_" .. (4 + n)], 258 + 3 * n)
	if n == 1 or n == 4 then
		elements["IP_Button_HYD_Sys_" .. n .. "_AUX"] = push_toggle(_("HYD " .. n .. " AUX pump - AUTO / OFF"), devices.HYD_SYSTEM, device_commands["Button_" .. (8 + n)], 259 + 3 * n)
	else
		elements["IP_Button_HYD_Sys_" .. n .. "_AUX"] = default_button(_("HYD " .. n .. " AUX pump - AUTO / OFF"), devices.HYD_SYSTEM, device_commands["Button_" .. (8 + n)], 259 + 3 * n)
	end
end
elements["IP_Button_HYD_XFER"]   = push_toggle(_("HYD XFER PUMP - AUTO / OFF"), devices.HYD_SYSTEM, device_commands.Button_13, 272)
elements["IP_Button_HYD_PREFLT"] = default_button(_("HYD PREFLT test"), devices.HYD_SYSTEM, device_commands.Button_14, 273)
elements["IP_Cover_HYD_RAT"]     = push_toggle(_("RAT Guard - OPEN / CLOSE"), devices.HYD_SYSTEM, device_commands.Button_16, 275)
elements["IP_Button_HYD_RAT"]    = push_toggle(_("RAT - EXTEND"), devices.HYD_SYSTEM, device_commands.Button_15, 274)

-- FUEL INERT PANEL , all alternate action
elements["IP_Button_OBIGGS_LEFT"]       = push_toggle(_("OBIGGS LEFT - OFF / AUTO"), devices.OBIGGS, device_commands.Button_1, 277)
elements["IP_Button_OBIGGS_RIGHT"]      = push_toggle(_("OBIGGS RIGHT - OFF / AUTO"), devices.OBIGGS, device_commands.Button_2, 276)
elements["IP_Button_OBIGGS_WING_VENTS"] = push_toggle(_("WING VENTS - OPEN / CLOSE"), devices.OBIGGS, device_commands.Button_3, 278)

do
	local names = {"PFD", "ND", "PPI", "ENG", "CFG"}
	for i, nm in ipairs(names) do
		elements["IP_MFD_1_Button_" .. nm] = default_button(_("MFD 1 " .. nm), devices.MFD_1,
			device_commands["Button_" .. (99 + i)], 1139 + i)
	end
end
elements["IP_Knob_MFD_1_Power"] = default_3_position_tumb(_("MFD 1 POWER - OFF / NIGHT / DAY"),
	devices.MFD_1, device_commands.Button_105, 120)

do
	local names = {"PFD", "ND", "PPI", "ENG", "CFG"}
	for i, nm in ipairs(names) do
		elements["IP_MFD_2_Button_" .. nm] = default_button(_("MFD 2 " .. nm), devices.MFD_2,
			device_commands["Button_" .. (105 + i)], 1144 + i)
	end
end
elements["IP_Knob_MFD_2_Power"] = default_3_position_tumb(_("MFD 2 POWER - OFF / NIGHT / DAY"),
	devices.MFD_2, device_commands.Button_111, 121)

for n = 3, 4 do
	local dev = devices["MFD_" .. n]
	local base = 100 + 6 * (n - 1)
	for i, nm in ipairs({"PFD", "ND", "PPI", "ENG", "CFG"}) do
		elements["IP_MFD_" .. n .. "_Button_" .. nm] = default_button(_("MFD " .. n .. " " .. nm), dev,
			device_commands["Button_" .. (base + i - 1)], ((n == 3) and 1144 or 1139) + i)
	end
	elements["IP_Knob_MFD_" .. n .. "_Power"] = default_3_position_tumb(_("MFD " .. n .. " POWER - OFF / NIGHT / DAY"),
		dev, device_commands["Button_" .. (base + 5)], 119 + n)
end

local function rocker2(conn, hint, dev, up, down, arg)
	elements[conn] = {
		class = {class_type.BTN, class_type.BTN}, hint = _(hint), device = dev,
		action = {device_commands["Button_" .. up], device_commands["Button_" .. down]},
		stop_action = {device_commands["Button_" .. up], device_commands["Button_" .. down]},
		arg = {arg, arg}, arg_value = {1, 1}, arg_lim = {{0, 1}, {0, 1}},
		use_release_message = {true, true}, use_OBB = true,
	}
end
for n = 1, 4 do
	local dev, b = devices["MFD_" .. n], 200 + 4 * (n - 1)
	rocker2("IP_MFD_" .. n .. "_Rocker_BRT", "MFD " .. n .. " BRT (left: brighter, right: dimmer)", dev, b, b + 1, 1100)
	rocker2("IP_MFD_" .. n .. "_Rocker_BKGND", "MFD " .. n .. " BKGND - radar / TAWS picture (left: brighter, right: dimmer)", dev, b + 2, b + 3, 1101)
end

elements["IP_Knob_ESD_Power"] = default_3_position_tumb(_("STBY ENG SEL - OFF / N2 / EPR"),
	devices.ENGINE_CONTROLS, device_commands.Button_112, 124)
do
	local names = {"Max", "Int", "Mct", "Drt", "Man"}
	for i, nm in ipairs(names) do
		elements["IP_Button_ESD_" .. nm] = default_button(_("STBY ENG MODE " .. nm:upper()),
			devices.ENGINE_CONTROLS, device_commands["Button_" .. (112 + i)], 1149 + i)
	end
end

elements["IP_Knob_ESD_EPR_Rating"] = default_endless_knob(_("STBY ENG EPR RTG (MAN SET)"),
	devices.ENGINE_CONTROLS, device_commands.Button_121, 125)

for n = 1, 4 do
	elements["IP_Knob_IRU_" .. n] = default_2_position_tumb(_("IRU " .. n .. " OFF / ON"),
		devices.IRS, device_commands["Button_" .. n], 125 + n)
end

do
	local keys = {"DIRECT", "PROG", "FLTPLN", "PRFM", "SKEXMIT", "EXEC", "SECPLN", "TOLD", "POSFIX", "MENU",
	              "HFCC", "EMCON", "SCZERO", "MINUS", "PLUS"}
	for c in ("ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"):gmatch(".") do keys[#keys + 1] = c end
	for _i, k in ipairs({"DOT", "PLUS_MINUS", "SP", "DEL", "SLASH", "CLR"}) do keys[#keys + 1] = k end
	local C17 = {DIRECT = "D->", FLTPLN = "FLT PLN", SKEXMIT = "SKE XMIT", SECPLN = "SEC PLN", POSFIX = "POS FIX",
	             HFCC = "HF CC", EMCON = "EM CON", SCZERO = "SC ZERO", MINUS = "-", PLUS = "+"}
	for n, k in ipairs(keys) do
		local conn = (k == "PLUS_MINUS") and "PLUSMINUS" or k
		local tip = C17[k] or (k:gsub("_", " "))
		elements["IP_MCK_L_" .. conn] = default_button(_("MCK " .. tip), devices.MCD_1,
			device_commands["Button_" .. (29 + n)], 1109)
		elements["IP_MCK_R_" .. conn] = default_button(_("MCK 2 " .. tip), devices.MCD_1,
			device_commands["Button_" .. (299 + n)], 1109)
	end
end
elements["IP_MCK_L_FWDAFT"] = default_button(_("MCK FWD/AFT (keyboard to the top / bottom MCD)"), devices.MCD_1, device_commands.Button_90, 1109)
elements["IP_MCK_R_FWDAFT"] = default_button(_("MCK 2 FWD/AFT (keyboard to the top / bottom MCD)"), devices.MCD_1, device_commands.Button_91, 1109)

do
	local keys = {}
	for i = 1, 6 do keys[#keys + 1] = {"MCD_1_L" .. i, "MCD 1 LSK L" .. i} end
	for i = 1, 6 do keys[#keys + 1] = {"MCD_1_R" .. i, "MCD 1 LSK R" .. i} end
	for _i, k in ipairs({"COMM", "MSN", "SKE", "UP", "DOWN", "IDX"}) do
		keys[#keys + 1] = {"MCD_1_" .. k, "MCD 1 " .. k}
	end
	for i, k in ipairs(keys) do
		elements[k[1]] = default_button(_(k[2]), devices.MCD_1, device_commands["Button_" .. i], 1109 + i)
	end
end
for n = 2, 4 do
	local base = ({[2] = 100, [3] = 120, [4] = 140})[n]
	local keys = {}
	for i = 1, 6 do keys[#keys + 1] = {"MCD_" .. n .. "_L" .. i, "MCD " .. n .. " LSK L" .. i} end
	for i = 1, 6 do keys[#keys + 1] = {"MCD_" .. n .. "_R" .. i, "MCD " .. n .. " LSK R" .. i} end
	for _i, k in ipairs({"COMM", "MSN", "SKE", "UP", "DOWN", "IDX"}) do
		keys[#keys + 1] = {"MCD_" .. n .. "_" .. k, "MCD " .. n .. " " .. k}
	end
	for i, k in ipairs(keys) do
		elements[k[1]] = default_button(_(k[2]), devices.MCD_1, device_commands["Button_" .. (base + i)], 1109)
	end
end
for n = 1, 4 do
	local e = default_axis(_("MCD " .. n .. " OFF / BRT"), devices.MCD_1,
		device_commands["Button_" .. (91 + n)], 115 + n, 0.05)
	e.updatable = false
	elements["IP_MCD_" .. n .. "_BRT"] = e
end

elements["IP_Button_WACS_Test"] = default_button(_("WACS Test (hold)"), devices.WACS, device_commands.Button_92, 149)

elements["IP_Button_Master_Caution"] = default_button(_("MASTER CAUTION - reset"), devices.WACS, device_commands.Button_93, 1155)
elements["IP_Button_Master_Warning"] = default_button(_("MASTER WARNING - reset"), devices.WACS, device_commands.Button_94, 1156)
elements["IP_Button_Master_Caution_CP"] = default_button(_("MASTER CAUTION (copilot) - reset"), devices.WACS, device_commands.Button_93, 1112)
elements["IP_Button_Master_Warning_CP"] = default_button(_("MASTER WARNING (copilot) - reset"), devices.WACS, device_commands.Button_94, 1113)
local function hud_master(hint, cmd, arg)
	return {
		class = {class_type.TUMB, class_type.TUMB}, hint = hint, device = devices.HUD,
		action = {cmd, cmd}, arg = {arg, arg}, arg_value = {1 / 3, -1 / 3}, arg_lim = {{0, 1}, {0, 1}},   -- left click up (toward DAY), right click down
		cycle = false, updatable = true, use_OBB = true,
		animated = {true, true}, animation_speed = {anim_speed_default, anim_speed_default},
	}
end
elements["IP_HUD_Power"]    = hud_master(_("HUD MASTER - OFF / NIGHT / AUTO / DAY"), device_commands.Button_1, 106)
elements["IP_HUD_CP_Power"] = hud_master(_("HUD MASTER (copilot) - OFF / NIGHT / AUTO / DAY"), device_commands.Button_2, 107)
do
	local function brt(hint, cmd, arg)
		local e = default_axis(hint, devices.HUD, cmd, arg, -0.05)
		e.updatable = false
		return e
	end
	elements["IP_HUD_BRT"]    = brt(_("HUD BRT - dim / bright"), device_commands.Button_5, 108)
	elements["IP_HUD_CP_BRT"] = brt(_("HUD BRT (copilot) - dim / bright"), device_commands.Button_6, 109)
end
elements["IP_LG_HANDLE"] = {
	class = {class_type.BTN, class_type.BTN}, hint = _("Landing gear handle - UP (left) / DOWN (right)"),
	device = devices.FLAP_CONTROL, action = {device_commands.Button_3, device_commands.Button_4},
	stop_action = {device_commands.Button_3, device_commands.Button_4},
	arg = {1107, 1107}, arg_value = {1, 1}, arg_lim = {{0, 1}, {0, 1}},
	updatable = true, use_OBB = true,
}
elements["IP_Button_WAP_Queue"]     = default_button(_("WAP CUE RESET bar"), devices.WACS, device_commands.Button_97, 1161)
elements["IP_Button_AURAL_SILENCE"] = default_button(_("AURAL SILENCE"), devices.WACS, device_commands.Button_98, 1162)

local cnc = devices.CNC_LEFT
local CNC_KEYS = {
	{"CNC_L_L1", "CNC LSK COM (COM1 / COM2)", 41, 1108},
	{"CNC_L_L2", "CNC LSK UHF", 42, 1108},
	{"CNC_L_L3", "CNC LSK VHF", 43, 1108},
	{"CNC_L_L4", "CNC LSK HF (HF1 / HF2)", 44, 1108},
	{"CNC_L_L5", "CNC LSK left 5", 45, 1108},
	{"CNC_L_R1", "CNC LSK NAV (NAV1 / NAV2)", 46, 1108},
	{"CNC_L_R2", "CNC LSK TAC", 47, 1108},
	{"CNC_L_R3", "CNC LSK ADF", 48, 1108},
	{"CNC_L_R4", "CNC LSK IFF", 49, 1108},
	{"CNC_L_R5", "CNC LSK right 5", 50, 1108},
	{"CNC_L_XFER", "CNC XFER", 51, 1108},
	{"CNC_L_IDENT", "CNC IDENT", 52, 1108},
}
for i = 1, 6 do   -- Mode Select Keys 1-6 (Button_55..60)
	CNC_KEYS[#CNC_KEYS + 1] = {"CNC_L_B_" .. i, "CNC Mode Select Key " .. i, 54 + i, 1108}
end
for i = 1, 7 do   -- SKE flight command keys 1-7 (Button_64..70)
	CNC_KEYS[#CNC_KEYS + 1] = {"CNC_L_SKE_" .. i, "CNC SKE key " .. i, 63 + i, 1170 + i}
end
for _i, k in ipairs(CNC_KEYS) do
	elements[k[1]] = default_button(_(k[2]), cnc, device_commands["Button_" .. k[3]], k[4])
end
elements["CNC_L_FREQ_Knob_Bottom"]   = default_endless_knob(_("CNC FREQ outer (MHz / channel / code)"), cnc, device_commands.Button_53, 1159)
elements["CNC_L_FREQ_Knob_Top.001"]  = default_endless_knob(_("CNC FREQ inner (kHz / X-Y / code)"),    cnc, device_commands.Button_54, 1160)
elements["CNC_L_CRS_Knob_Bottom"]    = default_endless_knob(_("CNC CRS outer (10 deg)"), cnc, device_commands.Button_62, 1163)
elements["CNC_L_CRS_Knob_Top"]       = default_endless_knob(_("CNC CRS inner (1 deg)"),  cnc, device_commands.Button_63, 1164)
elements["CNC_L_BRT"] = {
	class = {class_type.BTN, class_type.BTN}, hint = _("CNC OFF/BRT (left: up / on, right: down, hold = off)"),
	device = cnc, action = {device_commands.Button_71, device_commands.Button_72},
	stop_action = {device_commands.Button_71, device_commands.Button_72},
	arg = {1165, 1165}, arg_value = {1, 1}, arg_lim = {{0, 1}, {0, 1}},
	use_release_message = {true, true}, use_OBB = true,
}

do
	local mfcp = devices.MFCP_1
	local keys = {
		{"CRS_1", "CRS 1 (VOR 1 course)", 1}, {"CRS_2", "CRS 2 (VOR 2 course)", 2},
		{"PFP", "PFP (predicted flight path)", 3}, {"GRP", "GRP (ground reference points / obstructions)", 4},
		{"PFP_TAC_CRS", "TAC CRS (TACAN course)", 5}, {"FLTPLN", "FLT PLN (primary / provisional)", 6},
		{"PPIPLN", "PPI + PLN (flight plan on PPI)", 7}, {"FLSECPLN", "SEC PLN (secondary flight plan)", 8},
		{"DCLT", "DCLT (declutter)", 9}, {"TACT", "TACT (tactical avoidance zones)", 10},
		{"RZTAC", "RZ TAC (rendezvous TACAN)", 11}, {"BCN", "BCN (TCAS / beacon)", 12},
		{"TEST", "TEST (hold: display test)", 13}, {"RDR", "RDR (weather radar / TAWS)", 14},
		{"ARPT", "ARPT (airports)", 15}, {"NVAD", "NVAD (navaids)", 16},
		{"DATA", "DATA", 17}, {"CDI", "CDI", 18},
	}
	for _i, k in ipairs(keys) do
		elements["IP_MFCP_L_" .. k[1]] = default_button(_("MFC " .. k[2]), mfcp, device_commands["Button_" .. k[3]], 1166)
	end
	local function rocker(conn, hint, up, down, arg)
		elements[conn] = {
			class = {class_type.BTN, class_type.BTN}, hint = _(hint), device = mfcp,
			action = {device_commands["Button_" .. up], device_commands["Button_" .. down]},
			stop_action = {device_commands["Button_" .. up], device_commands["Button_" .. down]},
			arg = {arg, arg}, arg_value = {1, 1}, arg_lim = {{0, 1}, {0, 1}},
			use_release_message = {true, true}, use_OBB = true,
		}
	end
	rocker("IP_MFCP_L_UP_DOWN_AIRCRAFT_REF_SYM_POS", "MFC MAP aircraft symbol position (left: up, right: down)", 19, 20, 1167)
	rocker("IP_MFCP_L_UP_DOWN_SKE_SYM_REF", "MFC SKE / TCAS aircraft symbol position (left: up, right: down)", 21, 22, 1168)
	-- copilot MFC 2 : the same, IP_MFCP_R_*
	mfcp = devices.MFCP_2
	for _i, k in ipairs(keys) do
		elements["IP_MFCP_R_" .. k[1]] = default_button(_("MFC 2 " .. k[2]), mfcp, device_commands["Button_" .. k[3]], 1166)
	end
	rocker("IP_MFCP_R_UP_DOWN_AIRCRAFT_REF_SYM_POS", "MFC 2 MAP aircraft symbol position (left: up, right: down)", 19, 20, 1167)
	rocker("IP_MFCP_R_UP_DOWN_SKE_SYM_REF", "MFC 2 SKE / TCAS aircraft symbol position (left: up, right: down)", 21, 22, 1168)
end

do
	local function rcmd(n) return device_commands["Button_" .. (n + 120)] end
	for _i, k in ipairs(CNC_KEYS) do
		local conn = k[1]:gsub("^CNC_L_", "CNC_R_")
		elements[conn] = default_button(_((k[2]:gsub("^CNC ", "CNC 2 "))), cnc, rcmd(k[3]), k[4])
	end
	elements["CNC_R_FREQ_Knob_Bottom"] = default_endless_knob(_("CNC 2 FREQ outer (MHz / channel / code)"), cnc, rcmd(53), 1159)
	elements["CNC_R_FREQ_Knob_Top"]    = default_endless_knob(_("CNC 2 FREQ inner (kHz / X-Y / code)"),    cnc, rcmd(54), 1160)
	elements["CNC_R_CRS_Knob_Bottom"]  = default_endless_knob(_("CNC 2 CRS outer (10 deg)"), cnc, rcmd(62), 1163)
	elements["CNC_R_CRS_Knob_Top"]     = default_endless_knob(_("CNC 2 CRS inner (1 deg)"),  cnc, rcmd(63), 1164)
	elements["CNC_R_BRT"] = {
		class = {class_type.BTN, class_type.BTN}, hint = _("CNC 2 OFF/BRT (left: up / on, right: down, hold = off)"),
		device = cnc, action = {rcmd(71), rcmd(72)}, stop_action = {rcmd(71), rcmd(72)},
		arg = {1165, 1165}, arg_value = {1, 1}, arg_lim = {{0, 1}, {0, 1}},
		use_release_message = {true, true}, use_OBB = true,
	}
end
elements["CNC_L_FREQ_Knob_Top"] = elements["CNC_L_FREQ_Knob_Top.001"]

local function detent_knob(hint, dev, cmd, arg, n, flip)
	local st = 1 / (n - 1)
	if flip then st = -st end
	return {
		class = {class_type.TUMB, class_type.TUMB}, hint = hint, device = dev,
		action = {cmd, cmd}, arg = {arg, arg}, arg_value = {st, -st}, arg_lim = {{0, 1}, {0, 1}},
		cycle = false, updatable = true, use_OBB = true,
		animated = {true, true}, animation_speed = {anim_speed_default, anim_speed_default},
	}
end

local function step_knob(hint, dev, left, right, arg)
	return {
		class = {class_type.BTN, class_type.BTN}, hint = hint, device = dev,
		action = {left, right}, stop_action = {left, right},
		arg = {arg, arg}, arg_value = {1, 1}, arg_lim = {{0, 1}, {0, 1}},
		use_release_message = {true, true}, use_OBB = true,
	}
end

for n, side in ipairs({"L", "R"}) do
	local mfcp = devices["MFCP_" .. n]
	local who = (n == 1) and "MFC" or "MFC 2"
	elements["IP_Knob_" .. side .. "_RDR_RING"] = detent_knob(_(who .. " MAP/RDR RNG (5 - 320 NM)"), mfcp,
		device_commands.Button_27, (n == 1) and 201 or 203, 7, true)   -- left: shorter range, right: longer
	elements["IP_Knob_" .. side .. "_SKE_RING_INTVL"] = detent_knob(_(who .. " SKE/TCAS RING INTVL (1,000 - 16,000 ft)"), mfcp,
		device_commands.Button_28, (n == 1) and 200 or 202, 5)
end
elements["IP_Knob_L_RDR_SKE_HDG_REF_SEL"] = step_knob(_("MFC HDG REF SEL - M / T / G (right: next, left: back)"),
	devices.MFCP_1, device_commands.Button_30, device_commands.Button_29, 1102)

elements["IP_Knob_RDR_MODE"] = {
	class = {class_type.TUMB, class_type.TUMB}, hint = _("RDR MODE - OFF / TEST / WX / MAP 1 / MAP 2 / SKIN L / C / R (right: clockwise, left: back)"),
	device = devices.WXR, action = {device_commands.Button_14, device_commands.Button_14}, arg = {206, 206},
	arg_value = {-1 / 7, 1 / 7}, arg_lim = {{0, 1}, {0, 1}}, cycle = false, updatable = true, use_OBB = true,
	animated = {true, true}, animation_speed = {anim_speed_default, anim_speed_default},
}
elements["IP_Knob_RDR_Tilt"] = {
	class = {class_type.LEV}, hint = _("RDR TILT (-15 .. +15 deg)"), device = devices.WXR,
	action = {device_commands.Button_15}, arg = {207}, arg_value = {1}, arg_lim = {{-1, 1}},
	updatable = true, use_OBB = true, gain = {0.5 / 15}, relative = {false}, cycle = false,
}

local afcs = devices.AFCSCP
local function acmd(n) return device_commands["Button_" .. n] end
local AFCS_BTNS = {
	{"IP_Button_AP_FD",         "F/D - flight director on / off",                 1, 280},
	{"IP_Button_AP_CAGE",       "CAGE - ghost flight path vector",                2, 281},
	{"IP_Button_AP_APPR",       "APPR - approach display (both pilots)",          3, 282},
	{"IP_Button_AP_RABA",       "RA/BA - radar / baro altitude",                  4, 283},
	{"IP_Button_AP_DCLT",       "DCLT - HUD declutter",                           5, 284},
	{"IP_Button_AP_AD",         "A/D - airdrop display (both pilots)",            6, 285},
	{"IP_Button_AP_CP_FD",      "F/D (copilot) - flight director on / off",       7, 286},
	{"IP_Button_AP_CP_CAGE",    "CAGE (copilot)",                                 8, 287},
	{"IP_Button_AP_CP_RABA",    "RA/BA (copilot)",                                9, 288},
	{"IP_Button_AP_CP_DCLT",    "DCLT (copilot)",                                10, 289},
	{"IP_Button_AP_EPR",        "EPR",                                           11, 290},
	{"IP_Button_AP_SPDHOLD",    "SPD HOLD",                                      12, 291},
	{"IP_Button_AP_SPDNAV",     "SPD NAV",                                       13, 292},
	{"IP_Button_AP_HDGHOLD",    "HDG HOLD",                                      14, 293},
	{"IP_Button_AP_LNAV",       "LNAV",                                          15, 294},
	{"IP_Button_AP_ALTHOLD",    "ALT HOLD",                                      16, 295},
	{"IP_Button_AP_VNAV",       "VNAV",                                          17, 296},
	{"IP_Button_AP_TURB",       "TURB",                                          18, 297},
	{"IP_Button_AP_SPLITAXIS",  "SPLIT AXIS",                                    19, 298},
	{"IP_Button_AP_ALERTRESET", "ALERT RESET",                                   20, 1104},
	{"IP_Button_AP_MACHIAS",    "MACH/IAS - speed window in Mach / knots",       21, 1105},
	{"IP_Button_AP_THRPITCH",   "THR/PITCH - speed on throttles / pitch",        22, 1106},
}
for _i, b in ipairs(AFCS_BTNS) do
	elements[b[1]] = default_button(_(b[2]), afcs, acmd(b[3]), b[4])
end
local function nav_knob(hint, cmd, arg)
	return {
		class = {class_type.TUMB, class_type.TUMB}, hint = hint, device = afcs,
		action = {cmd, cmd}, arg = {arg, arg}, arg_value = {-0.2, 0.2}, arg_lim = {{0, 1}, {0, 1}},
		cycle = false, updatable = true, use_OBB = true,
		animated = {true, true}, animation_speed = {anim_speed_default, anim_speed_default},
	}
end
elements["IP_Knob_AP_L_NAV_SELECT"] = nav_knob(_("NAV SELECT - TAC / ETAC / SKE / MSN / 1 / 2 (left: left, right: right)"), acmd(23), 299)
elements["IP_Knob_AP_R_NAV_SELECT"] = nav_knob(_("NAV SELECT (copilot) - TAC / ETAC / SKE / MSN / 1 / 2 (left: left, right: right)"), acmd(24), 300)
local function afcs_endless(hint, cmd, arg)
	return default_endless_knob(hint, afcs, cmd, arg, 0.05)
end
elements["IP_Knob_AP_IAS_SEL"]      = afcs_endless(_("MACH/IAS SEL (1 kt / 0.01 M)"), acmd(25), 301)
elements["IP_Knob_AP_ALT_SEL"]      = afcs_endless(_("ALT SEL (100 ft)"),            acmd(26), 302)
elements["IP_Knob_AP_HDG_SEL"]      = afcs_endless(_("HDG SEL (1 deg)"),             acmd(27), 303)
elements["IP_Knob_AP_APPRPATH_SEL"] = afcs_endless(_("APPR PATH SEL (0.1 deg)"),     acmd(28), 304)
elements["IP_Knob_AP_VERTSPD_SEL"]  = afcs_endless(_("VERT SPD wheel (100 ft/min)"), acmd(30), 306)
elements["IP_Switch_AP_Power"]      = default_2_position_tumb(_("AP - ON / OFF"), afcs, acmd(29), 305)
elements["IP_Switch_AP_ATS"]        = default_2_position_tumb(_("ATS - ON / OFF"), afcs, acmd(37), 307)

elements["IP_Knob_RWR_Power"] = {
	class = {class_type.BTN, class_type.TUMB}, hint = _("MWS PWR - OFF / ON / TEST (left: on, then hold for TEST; right: off)"),
	device = devices.MWS, action = {device_commands.Button_2, device_commands.Button_1},
	stop_action = {device_commands.Button_2, 0},
	arg = {1128, 320}, arg_value = {1, -0.5}, arg_lim = {{0, 1}, {0, 1}},
	use_release_message = {true, false}, cycle = false, updatable = true, use_OBB = true,
	animated = {false, true}, animation_speed = {0, anim_speed_default},
}

do
	local cmds, bc = devices.CMDS, device_commands
	elements["IP_Knob_CMDS_Mode"]     = detent_knob(_("CMDS MODE - OFF / STBY / MAN / SEMI / AUTO / BYP"), cmds, bc.Button_10, 400, 6)
	elements["IP_Knob_CMDS_PROG"]     = detent_knob(_("CMDS PRGM - BIT / 1 / 2 / 3 / 4"), cmds, bc.Button_11, 401, 5)
	elements["IP_Switch_CMDS_01"]     = default_2_position_tumb(_("CMDS O1 (OTHER 1) - ON / OFF"), cmds, bc.Button_12, 405)
	elements["IP_Switch_CMDS_02"]     = default_2_position_tumb(_("CMDS O2 (OTHER 2) - ON / OFF"), cmds, bc.Button_13, 404)
	elements["IP_Switch_CMDS_FL.001"] = default_2_position_tumb(_("CMDS CH (CHAFF) - ON / OFF"), cmds, bc.Button_14, 403)
	elements["IP_Switch_CMDS_FL"]     = default_2_position_tumb(_("CMDS FL (FLARE) - ON / OFF"), cmds, bc.Button_15, 402)
	elements["IP_Switch_CMDS_MWS"]    = default_2_position_tumb(_("CMDS MWS (automatic dispensing) - ON / OFF"), cmds, bc.Button_16, 408)
	elements["IP_Switch_CMDS_RWR"]    = default_2_position_tumb(_("CMDS RWR - ON / OFF (not used on the C-17)"), cmds, bc.Button_17, 406)
	elements["IP_Switch_CMDS_JMR"]    = default_2_position_tumb(_("CMDS JMR - ON / OFF (not used on the C-17)"), cmds, bc.Button_18, 407)
	elements["IP_Switch_CMDS_JETT"]   = default_2_position_tumb(_("CMDS JETT - JETTISON / OFF"), cmds, bc.Button_19, 409)
end

do
	local function fcs_knob(hint, n, arg, three)
		local step = three and 0.5 or 1
		return {
			class = {class_type.TUMB, class_type.TUMB}, hint = hint, device = devices.FCS_ACTR,
			action = {device_commands["Button_" .. n], device_commands["Button_" .. n]},
			arg = {arg, arg}, arg_value = {step, -step}, arg_lim = {{0, 1}, {0, 1}},
			cycle = false, updatable = true, use_OBB = true,
			animated = {true, true}, animation_speed = {4, 4},
		}
	end
	elements["IP_Knob_FCS_Pitch_Trim"] = fcs_knob(_("FCS PITCH TRIM - EFCS / MECH"), 1, 250, false)
	elements["IP_Knob_FCS_Pitch"]      = fcs_knob(_("FCS PITCH - EFCS / MECH PART / MECH FULL"), 2, 251, true)
	elements["IP_Knob_FCS_Flaps"]      = fcs_knob(_("FCS FLAPS - EFCS / OFF"), 3, 252, false)
	elements["IP_Knob_FCS_Roll"]       = fcs_knob(_("FCS ROLL - EFCS / MECH PART / MECH FULL"), 4, 253, true)
	elements["IP_Knob_FCS_YAW"]        = fcs_knob(_("FCS YAW - EFCS / MECH"), 5, 254, false)
	elements["IP_Button_EFCS_Reset"]   = default_button(_("EFCS RESET"), devices.FCS_ACTR, device_commands.Button_6, 1129)
	elements["IP_Button_FCS_PREFLT_SCEFC"] = default_button(_("SCEFC PREFLT - electric preflight test"), devices.FCS_ACTR, device_commands.Button_7, 1114)
	elements["IP_Button_FCS_PREFLT_FCC"]   = default_button(_("FCC PREFLT - electric preflight test"), devices.FCS_ACTR, device_commands.Button_8, 1115)
end

do
	local function knob(hint, cmd, arg)
		local e = default_axis(_(hint), devices.LIGHTS, cmd, arg, 0.05)
		e.updatable = false
		return e
	end
	elements["IP_Knob_Overhead_PNL"]      = knob("OVERHEAD PANEL LIGHTS (PNL) - OFF / BRT", device_commands.Button_1, 352)
	elements["IP_Knob_Overhead_FLOWLINE"] = knob("OVERHEAD FLOW LINE LIGHTS - OFF / BRT", device_commands.Button_2, 351)
	elements["IP_Knob_Overhead_DIGIT"]    = knob("OVERHEAD DIGIT LIGHTS - OFF / BRT", device_commands.Button_3, 354)
	elements["IP_Knob_Overhead_Flood"]    = knob("OVERHEAD FLOOD LIGHTS - OFF / BRT", device_commands.Button_4, 353)
	elements["IP_Knob_Overhead_Dome"]         = knob("DOME LIGHT - OFF / BRT", device_commands.Button_7, 355)
	elements["IP_Switch_Overhead_FlowLine_Power"] = default_2_position_tumb(_("FLOW LINE PWR - NORM / ALTN"), devices.LIGHTS,
		device_commands.Button_6, 356)
	elements["IP_Switch_Overhead_EPC_Flood"] = default_2_position_tumb(_("EPC FLOOD - OFF / ON"), devices.LIGHTS,
		device_commands.Button_8, 357)
	elements["IP_Switch_Landing_Light_LWING"] = default_2_position_tumb(_("L WING LANDING LIGHT - OFF / LAND"), devices.LIGHTS,
		device_commands.Button_9, 358)
	elements["IP_Switch_Landing_Light_RWING"] = default_2_position_tumb(_("R WING LANDING LIGHT - OFF / LAND"), devices.LIGHTS,
		device_commands.Button_10, 359)
	elements["IP_Switch_Landing_Light_NOSE_LEFT"] = default_3_position_tumb(_("L NOSE LANDING LIGHT - OFF / TAXI / LAND"), devices.LIGHTS,
		device_commands.Button_11, 360)
	elements["IP_Switch_Landing_Light_NOSE_RIGHT"] = default_3_position_tumb(_("R NOSE LANDING LIGHT - OFF / TAXI / LAND"), devices.LIGHTS,
		device_commands.Button_12, 361)
	-- pilot's glareshield end panel
	elements["IP_Knob_Glareshield_Pilot_Panel"] = knob("PILOT PANEL LIGHTS - OFF / BRT", device_commands.Button_13, 376)
	elements["IP_Knob_Glareshield_Pilot_Flood"] = knob("PILOT INSTRUMENT FLOOD LIGHTS - OFF / BRT", device_commands.Button_14, 375)
	-- copilot's glareshield end panel
	elements["IP_Knob_Glareshield_CoPilot_Panel.001"] = knob("COPILOT PANEL LIGHTS - OFF / BRT", device_commands.Button_15, 378)
	elements["IP_Knob_Glareshield_CoPilot_Flood"]     = knob("COPILOT INSTRUMENT FLOOD LIGHTS - OFF / BRT", device_commands.Button_16, 377)
	-- centre glareshield light control panel
	elements["IP_Knob_Center_Glareshield_Panel"] = knob("GLARESHIELD PANEL LIGHTS (AFCS / CNC) - OFF / BRT", device_commands.Button_17, 379)
	elements["IP_Knob_Center_Glareshield_Digit"] = knob("GLARESHIELD DIGIT LIGHTS (AFCS LCD) - OFF / BRT", device_commands.Button_18, 380)
	elements["IP_Knob_Center_Glareshield_Flood"] = knob("GLARESHIELD FLOOD LIGHTS - OFF / BRT", device_commands.Button_19, 381)
	elements["IP_Switch_Overhead_NVG_TSTORM"] = default_3_position_tumb(_("NVG / NORM / T STORM"), devices.LIGHTS,
		device_commands.Button_5, 350)
	elements["IP_Knob_Overhead_NAV"]     = knob("NAV LIGHTS - OFF / BRT", device_commands.Button_20, 382)
	elements["IP_Knob_Overhead_ANTI_COLL"] = detent_knob(_("ANTI-COLLISION - OFF / FSLG LOWER / FSLG / FSLG WING"), devices.LIGHTS,
		device_commands.Button_21, 383, 4)
	elements["IP_Knob_Overhead_TRAIL"]   = knob("FORMATION TRAIL LIGHTS - OFF / BRT", device_commands.Button_22, 384)
	elements["IP_Knob_Overhead_SIDE"]    = knob("FORMATION SIDE LIGHTS - OFF / BRT", device_commands.Button_23, 385)
	elements["IP_Knob_Overhead_SPILWAY"] = knob("AIR REFUELING SLIPWAY LIGHTS - OFF / BRT", device_commands.Button_24, 386)
	elements["IP_Knob_Overhead_ANN"]     = knob("AIR REFUELING ANNUNCIATORS - OFF / BRT", device_commands.Button_25, 387)
	elements["IP_Knob_Overhead_LDIN"]    = knob("LEAD IN LIGHTS - OFF / BRT", device_commands.Button_26, 388)
	elements["IP_Knob_Console_PNL"]   = knob("PEDESTAL PANEL LIGHTS (PNL) - OFF / BRT", device_commands.Button_28, 390)
	elements["IP_Knob_Console_DIGIT"] = knob("PEDESTAL / INSTRUMENT LCD DIGIT LIGHTS - OFF / BRT", device_commands.Button_29, 391)
	elements["IP_Knob_Overhead_AAR_FLOOD"] = knob("UPPER FUSELAGE FLOOD LIGHT - OFF / BRT", device_commands.Button_27, 389)
end

do
	local ads = devices.ADS
	elements["IP_Button_ADS_RED_LT"]       = default_button(_("RED LT - start / reset / stop the airdrop sequence"), ads, device_commands.Button_1, 420)
	elements["IP_Cover_ADS_Ready_Drogue"]  = default_2_position_tumb(_("READY / DRG guard - OPEN / CLOSED"), ads, device_commands.Button_2, 421)
	elements["IP_Button_ADS_Ready_Drogue"] = default_button(_("READY / DRG - amber light (heavy equipment: drogue)"), ads, device_commands.Button_3, 423)
	elements["IP_Cover_ADS_Jump_Release"]  = default_2_position_tumb(_("JUMP / REL guard - OPEN / CLOSED"), ads, device_commands.Button_4, 422)
	elements["IP_Button_ADS_Jump_Release"] = default_button(_("JUMP / REL - green light, release (MAN mode)"), ads, device_commands.Button_5, 424)
	elements["IP_Switch_ADS_Mode"]         = default_2_position_tumb(_("ADS MODE - MAN / AUTO"), ads, device_commands.Button_6, 425)
	elements["IP_Switch_Ramp_Pos"]         = click_sensor_lr(_("DOOR & RAMP - OPEN (left) / CLOSE (right); OFF by itself"), ads, device_commands.Button_7, 1103)
end

do
	local lm = devices.LOADMASTER
	local function cmd(arg) return device_commands["Button_" .. (arg - 599)] end
	local function sw(conn, hint, arg) elements[conn] = default_2_position_tumb(_(hint), lm, cmd(arg), arg) end
	local function btn(conn, hint, arg) elements[conn] = default_button(_(hint), lm, cmd(arg), arg) end
	local function knob(conn, hint, arg) elements[conn] = default_axis(_(hint), lm, cmd(arg), arg, 0.05) end
	local function guard(conn, hint, arg) elements[conn] = default_2_position_tumb(_(hint .. " guard - OPEN / CLOSED"), lm, cmd(arg), arg) end
	local sensor_arg = 792
	local function gsw(conn, hint, arg) sensor_arg = sensor_arg + 1; elements[conn] = click_sensor_lr(_(hint), lm, cmd(arg), sensor_arg) end
	-- panel No. 1 : maintenance monitor, OBIGG SYSTEM
	btn("IP_Button_LM_BIT_TESTPANEL_ON",   "MAINTENANCE MONITOR - ON / OFF", 601)
	btn("IP_Button_LM_BIT_TESTPANEL_FWD",  "MAINTENANCE MONITOR - FWD", 602)
	btn("IP_Button_LM_BIT_TESTPANEL_BACK", "MAINTENANCE MONITOR - BACK", 603)
	btn("IP_Button_LM_BIT_TESTPANEL_VRFY", "MAINTENANCE MONITOR - VRFY", 604)
	btn("IP_Button_LM_OBIGG_APU_SUPPLY",   "OBIGG APU SUPPLY - SEL (ground only)", 605)
	btn("IP_Button_LM_OBIGG_SUPPLY_XFEED", "OBIGG SUPPLY XFEED - SEL (ground only)", 606)
	btn("IP_Button_LM_OBIGG_COMP_FANS",    "OBIGG COMP FANS - SEL (ground only)", 607)
	btn("IP_Button_LM_OBIGG_GROUND_SERVICE", "OBIGG GROUND SERVICE - SEL (ground only)", 609)
	-- panel No. 3
	sw("IP_Switch_LM_Stairway_Lights",    "STAIRWAY LIGHTS - ON / OFF", 600)
	sw("IP_Switch_LM_ALT_WARN_HORN",      "ALT WARN HORN - ARM / OFF", 610)
	sw("IP_Switch_LM_CARGO_COMPT_RED_FAN", "CARGO COMPT REDISTR FAN - ON / OFF", 611)
	guard("IP_Cover_LM_RAMP_BLOWDN_ARM",  "RAMP BLOWDN ARM", 612)
	gsw("IP_Switch_LM_RAMP_BLOWDN_ARM",    "RAMP BLOWDN - ARM (hold) / DISARM", 613)
	guard("IP_Cover_LM_RAMP_BLOWDN_Ramp", "RAMP BLOWDN RAMP", 614)
	gsw("IP_Switch_LM_RAMP_BLOWDN_Ramp",  "RAMP BLOWDN RAMP - DEPLOY / OFF (with ARM held)", 615)
	elements["IP_Switch_LM_Cargo_Smoke_Detector"] = click_sensor_lr(
		_("CARGO SMOKE DET - left click up (TEST, hold) / right click down (OFF); ARM in the middle"), lm, cmd(616), 792)
	sw("IP_Switch_LM_Cargo_FLR_HTR",      "CARGO FLR HTR - AUTO / OFF", 617)
	sw("IP_Switch_LM_Exhaust_Fan_1",      "EXHAUST FAN 1 - ON / OFF", 618)
	sw("IP_Switch_LM_Exhaust_Fan_2",      "EXHAUST FAN 2 - ON / OFF", 619)
	-- panel No. 2: CARGO COMPT LTS
	sw("IP_Switch_LM_FWD_AISLE",          "FWD AISLE LIGHTS - ON / OFF", 620)
	sw("IP_Switch_LM_LIGHT_SELECT",       "LIGHT SELECT - WHITE / RED", 621)
	sw("IP_Switch_LM_JUMP_AFT_PANEL",     "JUMP LIGHTS - AFT PANEL / FULL BRT", 622)
	guard("IP_Cover_LM_COMP_LIGHTS_EMERG", "EMERG LIGHTS", 623)
	gsw("IP_Switch_LM_COMP_LIGHTS_EMERG",  "EMERG LIGHTS - ON / NORM", 624)
	knob("IP_Knob_LM_FLUORESCENT",        "FLUORESCENT LIGHTS - OFF / BRT", 625)
	knob("IP_Knob_LM_INCANDESCENT",       "INCANDESCENT WHITE LIGHTS - OFF / BRT", 626)
	knob("IP_Knob_LM_PANEL",              "LM PANEL LIGHTS - OFF / BRT", 627)
	knob("IP_Knob_LM_Digit",              "LM DIGIT (ENVIR temperatures) - OFF / BRT", 628)
	knob("IP_Knob_LM_LCD",                "LM LCD BACKLIGHT - OFF / BRT", 629)
	knob("IP_Knob_LM_FLOOD_PANEL",        "LM FLOOD PANEL - OFF / BRT", 630)
	knob("IP_Knob_LM_FLOOD_TABLE",        "LM FLOOD TABLE - OFF / BRT", 631)
	elements["IP_Button_LM_ANN_BRTDIM"]  = default_button(_("ANN BRT / DIM"), lm, device_commands.Button_90, 790)
	elements["IP_Button_LM_ANNDIGIT_TEST"] = default_button(_("ANN / DIGIT TEST (hold)"), lm, device_commands.Button_91, 791)
	-- GANG LOCK BACKUP
	guard("IP_Cover_LM_ADS_LOCK",   "ADS LOCK", 632);       gsw("IP_Switch_LM_ADS_LOCK",   "ADS LOCKS - LOCK (hold) / OFF", 633)
	guard("IP_Cover_LM_ADS_REL",    "ADS REL", 634);        gsw("IP_Switch_LM_ADS_REL",    "ADS LOCKS - REL (hold) / OFF", 635)
	guard("IP_Cover_LM_LRAILS_Lock", "L RAILS LOCK", 636);  gsw("IP_Switch_LM_LRAILS_Lock", "L RAILS - LOCK (hold) / OFF", 637)
	guard("IP_Cover_LM_LRAILS_REL", "L RAILS REL", 638);    gsw("IP_Switch_LM_LRAILS_REL",  "L RAILS - REL (hold) / OFF", 639)
	guard("IP_Cover_LM_RRAILS_Lock", "R RAILS LOCK", 640);  gsw("IP_Switch_LM_RRAILS_Lock", "R RAILS - LOCK (hold) / OFF", 641)
	guard("IP_Cover_LM_RRAILS_REL", "R RAILS REL", 642);    gsw("IP_Switch_LM_RRAILS_REL",  "R RAILS - REL (hold) / OFF", 643)
	-- ADS BACKUP
	guard("IP_Cover_LM_Drogue_LEFT", "DROGUE CHUTE LEFT", 644);  gsw("IP_Switch_LM_Drogue_LEFT", "DROGUE CHUTE LEFT - DEPLOY / OFF", 645)
	guard("IP_Cover_LM_Drogue_RIGHT", "DROGUE CHUTE RIGHT", 646); gsw("IP_Switch_LM_Drogue_RIGHT", "DROGUE CHUTE RIGHT - DEPLOY / OFF", 647)
	guard("IP_Cover_LM_Tow_Plate", "TOW PLATE", 648);            gsw("IP_Switch_LM_Tow_Plate", "TOW PLATE - REL / OFF", 649)
	guard("IP_Cover_LM_CDS", "CDS", 650);                        gsw("IP_Switch_LM_CDS", "CDS - REL (hold) / OFF", 651)
	guard("IP_Cover_LM_Drogue_jett", "DROGUE JETTISON", 652);    gsw("IP_Switch_LM_Drogue_jett", "DROGUE JETTISON - JETT / OFF", 653)
	guard("IP_Cover_LM_EMERG_Drogue", "EMERG DROGUE", 654);      gsw("IP_Switch_LM_EMERG_Drogue", "EMERG DROGUE - JETT (hold) / OFF", 655)
	-- LM FWD CONTR
	btn("IP_Button_LM_FWD_CONTR_2AUXPUMP", "2 AUX PUMP - ON / OFF", 656)
	btn("IP_Button_LM_FWD_CONTR_XFERPUMP", "XFER PUMP - ON / OFF", 657)
	btn("IP_Button_LM_FWD_CONTR_3AUXPUMP", "3 AUX PUMP - ON / OFF", 658)
	btn("IP_Button_LM_FWD_CONTR_ELEC_PWR", "LM FWD CONTR ELEC PWR - ON / OFF", 659)
	btn("IP_Button_LM_DOOR_RAMP_OPEN",  "DOOR / RAMP - OPEN", 660)
	btn("IP_Button_LM_DOOR_RAMP_CLOSE", "DOOR / RAMP - CLOSE", 661)
	btn("IP_Button_LM_DOOR_OPEN",       "DOOR - OPEN", 662)
	btn("IP_Button_LM_DOOR_CLOSE",      "DOOR - CLOSE", 663)
	btn("IP_Button_LM_RAMP_OPEN",       "RAMP - OPEN", 664)
	btn("IP_Button_LM_RAMP_CLOSE",      "RAMP - CLOSE", 665)
	btn("IP_Button_LM_LCHUTE_ARM",      "L CHUTE - ARM", 666)
	btn("IP_Button_LM_TOWREL_ARM",      "TOW REL - ARM", 667)
	btn("IP_Button_LM_RCHUTE_ARM",      "R CHUTE - ARM", 668)
	btn("IP_Button_LM_LLOCKS_LOCK",     "ADS L LOCKS - LOCK", 669)
	btn("IP_Button_LM_LLOCKS_REL",      "ADS L LOCKS - REL", 670)
	btn("IP_Button_LM_RLOCKS_LOCK",     "ADS R LOCKS - LOCK", 671)
	btn("IP_Button_LM_RLOCKS_REL",      "ADS R LOCKS - REL", 672)
	btn("IP_Button_LM_LLOCKS_RAMP_LOCK",  "LOG L LOCKS RAMP - LOCK", 673)
	btn("IP_Button_LM_LLOCKS_RAMP_REL",   "LOG L LOCKS RAMP - REL", 674)
	btn("IP_Button_LM_LLOCKS_FLOOR_LOCK", "LOG L LOCKS FLOOR - LOCK", 675)
	btn("IP_Button_LM_LLOCKS_FLOOR_REL",  "LOG L LOCKS FLOOR - REL", 676)
	btn("IP_Button_LM_RLOCKS_RAMP_LOCK",  "LOG R LOCKS RAMP - LOCK", 677)
	btn("IP_Button_LM_RLOCKS_RAMP_REL",   "LOG R LOCKS RAMP - REL", 678)
	btn("IP_Button_LM_RLOCKS_FLOOR_LOCK", "LOG R LOCKS FLOOR - LOCK", 679)
	btn("IP_Button_LM_RLOCKS_FLOOR_REL",  "LOG R LOCKS FLOOR - REL", 680)
	btn("IP_Button_LM_CDS_ARM",         "CDS - ARM", 681)
	btn("IP_Button_LM_SIDEWALL_PANEL",  "SIDEWALL PANEL - ON / OFF", 682)
	elements["IP_Knob_LM_ADS_DROP_GP"]  = detent_knob(_("DROP GP SELECT - SAFE / 20-19 .. 2-1"), lm, cmd(683), 683, 11)
	elements["IP_Knob_LM_LLOCK_SELECT"] = detent_knob(_("L LOCK SELECT - SAFE / 24-23 .. 2-1"), lm, cmd(684), 684, 13)
	elements["IP_Knob_LM_RLOCK_SELECT"] = detent_knob(_("R LOCK SELECT - SAFE / 24-23 .. 2-1"), lm, cmd(685), 685, 13)
	elements["IP_Knob_LM_CDS_SELECT"]   = detent_knob(_("CDS GATE SELECT - SAFE / 5 .. 1 (that gate and those aft of it release)"), lm, cmd(686), 686, 6)
end

-- DUMMY ARGUMENTS: 1100 .. 1181 -> 700 .. 781
do
	local td = devices.TROOP_DOORS
	for _i, d in ipairs({{"L", "Left", 0}, {"R", "Right", 3}}) do
		local side, name, n = d[1], d[2], d[3]
		for _j, at in ipairs({""}) do
			elements["IP_TROOP_DOOR_" .. side .. "_LOCK" .. at] = default_button(_(name .. " troop door locking handle - LOCKED / UNLOCKED"),
				td, device_commands["Button_" .. (1 + n)], 1116 + n)
			elements["IP_TROOP_DOOR_" .. side .. "_HANDLE" .. at] = click_sensor_lr(_(name .. " troop door operating handle - HOLD left: turn it (it hitches before the door cracks open) / HOLD right: turn it back"),
				td, device_commands["Button_" .. (2 + n)], 1117 + n)
		end
		elements["IP_TROOP_DOOR_" .. side .. "_GRABHANDLE"] = default_2_position_tumb(_(name .. " troop door - left click: push it up / right click: pull it down (handle turned first)"),
			td, device_commands["Button_" .. (3 + n)], side == "L" and 1610 or 1613, 0.4)
	end
end

local DUMMY_SHIFT = -400
for _name, e in pairs(elements) do
	if type(e.arg) == "table" then
		for i, a in ipairs(e.arg) do
			if a >= 1100 and a <= 1181 then e.arg[i] = a + DUMMY_SHIFT end
		end
	end
end
