-- WACS / WAP message list - the ONE place to add messages

local function any_of(fmt, list, test, value)
	local t = {}
	for _, v in ipairs(list) do t[#t + 1] = {string.format(fmt, v), test, value} end
	return t
end

WACS_MESSAGES = {
	-- warnings (red)

	-- left cautions
	{zone = "L", text = "AC EMERG BUS",      all = {{"BUS_AC_EMER", "==", 0}}, delay = 2},
	{zone = "L", text = "DC EMERG BUS",      all = {{"BUS_DC_EMER", "==", 0}}, delay = 5},
	{zone = "L", text = "BATT DIR BUS",      all = {{"BUS_BATT_DIR", "==", 0}}, delay = 2},
	{zone = "L", text = "AC BUS",            items = {1, 2}, all = {{"BUS_AC_%d", "==", 0}}, delay = 2},
	{zone = "L", text = "AVIONICS AC BUS 2", all = {{"BUS_AV_AC_2", "==", 0}}, delay = 2},
	{zone = "L", text = "DC BUS",            items = {1, 2}, all = {{"BUS_DC_%d", "==", 0}}, delay = 2},
	{zone = "L", text = "AVIONICS DC BUS 2", all = {{"BUS_AV_DC_2", "==", 0}}, delay = 2},
	{zone = "L", text = "BATT SW OFF",       all = {{"SW_BATTERY", "==", 0}}},
	{zone = "L", text = "ENG OIL PRESS",     items = {1, 2}, all = {{"ENG_OIL_PRESS_%d", "<", 70}}},
	{zone = "L", text = "FUEL PRESS",        items = {1, 2}, all = {{"ENG_FEED_%d", "<", 1.5}}},
	{zone = "L", text = "FUEL QTY",          items = {1, 2}, all = {{"FUEL_TANK_%d_LB", "<", 4000}}},
	{zone = "L", text = "IRU INOP",          items = {1, 2}, all = {{"IRS_INOP_%d", "==", 1}}, delay = 2},
	{zone = "L", text = "IRU 1 ON BATT",     all = {{"IRS_BATT_1", "==", 1}}},
	{zone = "L", text = "IRU 2 ON BATT",     all = {{"IRS_BATT_2", "==", 1}}},

	-- right cautions
	{zone = "R", text = "AC XFER BUS",       all = {{"BUS_AC_XFER", "==", 0}}, delay = 2},
	{zone = "R", text = "AC BUS",            items = {3, 4}, all = {{"BUS_AC_%d", "==", 0}}, delay = 2},
	{zone = "R", text = "AVIONICS AC BUS 3", all = {{"BUS_AV_AC_3", "==", 0}}, delay = 2},
	{zone = "R", text = "DC BUS",            items = {3, 4}, all = {{"BUS_DC_%d", "==", 0}}, delay = 2},
	{zone = "R", text = "AVIONICS DC BUS 3", all = {{"BUS_AV_DC_3", "==", 0}}, delay = 2},
	{zone = "R", text = "SLAT DISAGREE",     all = {{"SLAT_DISAG_LT", "==", 1}}, delay = 2},
	{zone = "R", text = "LOW FUEL",          all = {{"FUEL_LOW", "==", 1}}},       -- total < 16,000 lb
	{zone = "R", text = "ENG OIL PRESS",     items = {3, 4}, all = {{"ENG_OIL_PRESS_%d", "<", 70}}},
	{zone = "R", text = "FUEL PRESS",        items = {3, 4}, all = {{"ENG_FEED_%d", "<", 1.5}}},
	{zone = "R", text = "FUEL QTY",          items = {3, 4}, all = {{"FUEL_TANK_%d_LB", "<", 4000}}},
	{zone = "R", text = "IRU INOP",          items = {3, 4}, all = {{"IRS_INOP_%d", "==", 1}}, delay = 2},
	{zone = "R", text = "IRU 3 ON BATT",     all = {{"IRS_BATT_3", "==", 1}}},
	{zone = "R", text = "IRU 4 ON BATT",     all = {{"IRS_BATT_4", "==", 1}}},

	-- advisories (green)
	{zone = "ADV", text = "PARK BRAKE ON L, R", all = {{"PARK_BRAKE", "==", 1}}},   -- one handle param: both sides
	{zone = "ADV", text = "SPEED BRAKES",    all = {{"SPOILER_MODE", "==", 2}}},   -- in-flight speedbrake (mfd_device.lua)

	{zone = "ADV", text = "TCAS TA ONLY",    all = {{"TCAS_MODE", "==", 2}}},

	-- cues
	{zone = "CUE", text = "ELECT", any = (function()
		local t = any_of("GEN_OFF_%d", {1, 2, 3, 4}, "==", 1)
		for n = 1, 4 do t[#t + 1] = {"BUS_TIE_" .. n .. "_DISAG", "==", 1} end      -- Fig 3-9: bus tie / DC tie DISAG
		for _, p in ipairs({"AC_XTIE_TIED", "DC_XTIE_TIED", "EMER_PWR_IN_USE", "BATT_BUS_OFF", "DC_TIE_L_DISAG", "DC_TIE_R_DISAG"}) do
			t[#t + 1] = {p, "==", 1}
		end
		return t
	end)()},
	{zone = "CUE", text = "APU",  any = {{"APU_FUEL_LOW_CUE", "==", 1}, {"APU_HIGH_LIGHT", "==", 1}, {"APU_HOT_LIGHT", "==", 1}}},
	{zone = "CUE", text = "ENV",  delay = 3, any = (function()
		local t = any_of("ENG_BLEED_DISAG_%d", {1, 2, 3, 4}, "==", 1)
		t[#t + 1] = {"APU_BLEED_DISAG", "==", 1}
		t[#t + 1] = {"AIR_PACK_DISAG_CUE_L", "==", 1}
		t[#t + 1] = {"AIR_PACK_DISAG_CUE_R", "==", 1}
		t[#t + 1] = {"AIR_TRIM_DISAG", "==", 1}
		return t
	end)()},
	{zone = "CUE", text = "FCS",  any = any_of("FCS_%s_FAIL", {"PITCH_TRIM", "PITCH", "FLAPS", "ROLL", "YAW", "SCEFC", "FCC"}, "==", 1)},
	{zone = "CUE", text = "FUEL", any = (function()
		local t = {}
		for n = 1, 4 do
			t[#t + 1] = {"TANK_" .. n .. "_FWD_LOW", "==", 1}
			t[#t + 1] = {"TANK_" .. n .. "_AFT_LOW", "==", 1}
		end
		for _, n in ipairs({"2_FWD", "2_AFT", "3_FWD", "3_AFT"}) do   -- E/R transfer pump LOW lights
			t[#t + 1] = {"ER_PUMP_" .. n .. "_LOW", "==", 1}
		end
		for n = 1, 4 do                                               -- manifold: XFER LOW, X-FEED DISAG
			t[#t + 1] = {"FUEL_XFER_" .. n .. "_LOW", "==", 1}
			t[#t + 1] = {"FUEL_XFEED_" .. n .. "_DISAG", "==", 1}
		end
		t[#t + 1] = {"FUEL_SEP_DISAG", "==", 1}
		for n = 1, 4 do t[#t + 1] = {"FIRE_ENG_LT_" .. n, "==", 1} end
		for _, n in ipairs({"FUEL_MASTER_L_DISAG", "FUEL_MASTER_R_DISAG", "FUEL_TANK_2_SCHD", "FUEL_TANK_3_SCHD", "FUEL_MGT_SCHD"}) do
			t[#t + 1] = {n, "==", 1}                                   -- MASTER valve DISAG, off schedule
		end
		return t
	end)(), warning_any = any_of("FIRE_ENG_LT_%d", {1, 2, 3, 4}, "==", 1)},
	{zone = "CUE", text = "HYD",  any = (function()
		local t = any_of("HYD_PRESS_%d", {1, 2, 3, 4}, "<", 1500)
		for _, k in ipairs({"HYD_PRI_LOW_%d", "HYD_SEC_LOW_%d", "HYD_AUX_LOW_%d"}) do
			for _, c in ipairs(any_of(k, {1, 2, 3, 4}, "==", 1)) do t[#t + 1] = c end
		end
		t[#t + 1] = {"HYD_PREFLT_FAIL", "==", 1}
		return t
	end)()},
	-- LOOP: a fire detector loop switched OFF
	{zone = "CUE", text = "LOOP", any = any_of("FIRE_DET_OFF_%d", {1, 2, 3, 4, 5, 6, 7, 8, 9, 10}, "==", 1)},

	-- NOT HOOKED UP YET
	{zone = "WARN", text = "TRIM AIR MANIFOLD"},
	{zone = "WARN", text = "OBIGG MANIFOLD",   items = {"L", "R"}},
	{zone = "WARN", text = "WING A/I MANF",    items = {"L", "R"}},
	{zone = "WARN", text = "CABIN PRESS LOW",  all = {{"PRESS_CABIN_LOW", "==", 1}}},
	{zone = "WARN", text = "A/I MANF ENG",     items = {1, 2, 3, 4}},
	-- anti-ice
	{zone = "L", text = "AOA HEATER"},
	{zone = "L", text = "ENG A/I TEMP LOW",  items = {1, 2}},
	{zone = "R", text = "ENG A/I TEMP LOW",  items = {3, 4}},
	{zone = "L", text = "L WING A/I TEMP LOW"},
	{zone = "R", text = "R WING A/I TEMP LOW"},
	{zone = "L", text = "L A/I MANF DET"},
	{zone = "R", text = "R A/I MANF DET"},
	{zone = "L", text = "L WINDSHIELD A/I"},
	{zone = "R", text = "R WINDSHIELD A/I"},
	{zone = "L", text = "L WING A/I DISAG"},
	{zone = "R", text = "R WING A/I DISAG"},
	{zone = "L", text = "P/S 1A HEAD HTR"},
	{zone = "L", text = "P/S 1A MAST HTR"},
	{zone = "L", text = "P/S 2A HEAD HTR"},
	{zone = "L", text = "P/S 2A MAST HTR"},
	{zone = "R", text = "P/S 1B HEAD HTR"},
	{zone = "R", text = "P/S 1B MAST HTR"},
	{zone = "R", text = "P/S 2B HEAD HTR"},
	{zone = "R", text = "P/S 2B MAST HTR"},
	{zone = "L", text = "TAT HEATER L"},
	{zone = "R", text = "TAT HEATER R"},
	{zone = "R", text = "TAT HEATER DISAGREE"},
	-- APU
	{zone = "R", text = "APU DOOR DISAGREE"},
	{zone = "R", text = "APU OIL"},
	-- autoflight / comm / nav
	{zone = "L", text = "ADC",               items = {"1A", "1B"}},
	{zone = "R", text = "ADC",               items = {"2A", "2B"}},
	{zone = "L", text = "BOTH ON SAME ADC"},
	{zone = "L", text = "BOTH ON SAME IRU"},
	{zone = "L", text = "ALPHA LIMIT INOP"},
	{zone = "L", text = "APDMC 1"},
	{zone = "R", text = "APDMC 2"},
	{zone = "L", text = "CCU FAULT 1"},
	{zone = "R", text = "CCU FAULT 2"},
	{zone = "L", text = "MC 1"},
	{zone = "R", text = "MC 2"},
	{zone = "L", text = "NAV1 FAIL"},
	{zone = "R", text = "NAV2 FAIL"},
	{zone = "L", text = "RADAR ALT 1"},
	{zone = "R", text = "RADAR ALT 2"},
	{zone = "L", text = "IRU 1 BATT FLT"}, {zone = "L", text = "IRU 2 BATT FLT"},
	{zone = "R", text = "IRU 3 BATT FLT"}, {zone = "R", text = "IRU 4 BATT FLT"},
	{zone = "L", text = "IRU 1 OVERHEAT"}, {zone = "L", text = "IRU 2 OVERHEAT"},
	{zone = "R", text = "IRU 3 OVERHEAT"}, {zone = "R", text = "IRU 4 OVERHEAT"},
	{zone = "R", text = "AERO-I INOP"},
	{zone = "R", text = "AERO-I VOICE"},
	{zone = "R", text = "FLIGHT RECORDER"},
	{zone = "R", text = "IFF MODE 4"},
	{zone = "R", text = "MAG VAR LIMIT"},
	{zone = "R", text = "MAG VAR TRANSITION"},
	-- electrical
	{zone = "L", text = "GEN OIL",           items = {1, 2}},
	{zone = "R", text = "GEN OIL",           items = {3, 4}},
	-- engines
	{zone = "L", text = "EEC FAULT",         items = {1, 2}},
	{zone = "R", text = "EEC FAULT",         items = {3, 4}},
	{zone = "L", text = "EEC 1 B/U PWR"}, {zone = "L", text = "EEC 2 B/U PWR"},
	{zone = "R", text = "EEC 3 B/U PWR"}, {zone = "R", text = "EEC 4 B/U PWR"},
	{zone = "L", text = "ENG EGT",           items = {1, 2}, all = {{"ENG_EGT_ST_%d", ">", 1.5}}},
	{zone = "R", text = "ENG EGT",           items = {3, 4}, all = {{"ENG_EGT_ST_%d", ">", 1.5}}},
	{zone = "L", text = "ENG OIL ABNORMAL",  items = {1, 2}, all = {{"ENG_OIL_ABN_%d", "==", 1}}},
	{zone = "R", text = "ENG OIL ABNORMAL",  items = {3, 4}, all = {{"ENG_OIL_ABN_%d", "==", 1}}},
	{zone = "L", text = "ENG RPM ABNORMAL",  items = {1, 2}, all = {{"ENG_RPM_ABN_%d", "==", 1}}},
	{zone = "R", text = "ENG RPM ABNORMAL",  items = {3, 4}, all = {{"ENG_RPM_ABN_%d", "==", 1}}},
	{zone = "L", text = "ENG STABILITY",     items = {1, 2}, all = {{"ENG_STAB_%d", "==", 1}}},
	{zone = "R", text = "ENG STABILITY",     items = {3, 4}, all = {{"ENG_STAB_%d", "==", 1}}},
	{zone = "L", text = "N2 MODE",           items = {1, 2}},
	{zone = "R", text = "N2 MODE",           items = {3, 4}},
	{zone = "L", text = "OIL FILTER",        items = {1, 2}},
	{zone = "R", text = "OIL FILTER",        items = {3, 4}},
	{zone = "L", text = "FUEL FILTER",       items = {1, 2}},
	{zone = "R", text = "FUEL FILTER",       items = {3, 4}},
	{zone = "L", text = "THRST REV DISAG",   items = {1, 2}, all = {{"REV_DISAG_%d", "==", 1}}},
	{zone = "R", text = "THRST REV DISAG",   items = {3, 4}, all = {{"REV_DISAG_%d", "==", 1}}},
	{zone = "L", text = "THRST REV 1 UNLK"},  {zone = "L", text = "THRST REV 2 UNLK"},
	{zone = "R", text = "THRST REV 3 UNLK"},  {zone = "R", text = "THRST REV 4 UNLK"},
	-- environmental
	{zone = "L", text = "AVIONICS OVERHEAT"},
	{zone = "L", text = "BLEED TEMP"},
	{zone = "L", text = "ENV PANEL INOP"},
	{zone = "L", text = "MANF FAIL DET"},
	{zone = "L", text = "TRIM MANF DET"},
	-- fire / smoke
	{zone = "R", text = "AGENT LOW",         all = {{"FIRE_AGENT_LOW", "==", 1}}},
	{zone = "R", text = "LOOPS A AND B OFF"},
	{zone = "R", text = "SMOKE DET OFF"},
	-- flight controls
	{zone = "L", text = "FCC",               items = {1, 2}},
	{zone = "R", text = "FCC",               items = {3, 4}},
	{zone = "L", text = "SC/EFC 1"},
	{zone = "R", text = "SC/EFC 2"},
	{zone = "L", text = "A/R MODE INOP"},
	{zone = "L", text = "EFCS RESET"},
	{zone = "L", text = "ELEV DISAGREE"},
	{zone = "L", text = "EOCS FAIL"},
	{zone = "L", text = "FLAPS IN BACKUP"},
	{zone = "R", text = "PITCH RATIO DISAG"},
	{zone = "R", text = "ROLL RATIO DISAG"},
	{zone = "R", text = "SLAT OVERRIDE"},
	{zone = "R", text = "SPOILER DISAGREE"},
	{zone = "R", text = "SPOILERS NOT ARMED"},
	{zone = "R", text = "WINDSHEAR INOP"},
	-- fuel / inert
	{zone = "L", text = "FUEL OVERFILL"},
	{zone = "L", text = "FUEL PANEL INOP"},
	{zone = "L", text = "FUEL PANEL SINGLE"},
	{zone = "L", text = "FUEL QTY SYSTEM"},
	{zone = "L", text = "L FUEL HEAVY",      all = {{"FUEL_HEAVY_L", "==", 1}}, delay = 5},
	{zone = "R", text = "R FUEL HEAVY",      all = {{"FUEL_HEAVY_R", "==", 1}}, delay = 5},
	{zone = "L", text = "L OBIGGS MANF DET"},
	{zone = "R", text = "R OBIGGS MANF DET"},
	{zone = "R", text = "TANK NOT INERT",    all = {{"OBIGGS_TANK_NOT_INERT", "==", 1}}},
	-- hydraulics
	{zone = "L", text = "HYD QTY LOW",       items = {1, 2}, all = {{"HYD_QTY_LOW_%d", "==", 1}}, delay = 2},
	{zone = "R", text = "HYD QTY LOW",       items = {3, 4}, all = {{"HYD_QTY_LOW_%d", "==", 1}}, delay = 2},
	{zone = "L", text = "HYD RES TEMP",      items = {1, 2}, all = {{"HYD_TEMP_%d", ">", 121}}},
	{zone = "R", text = "HYD RES TEMP",      items = {3, 4}, all = {{"HYD_TEMP_%d", ">", 121}}},
	-- RAT doors open (Fig 1-150 item 7)
	{zone = "R", text = "RAT DOOR",          all = {{"HYD_RAT_DOOR", "==", 1}}},
	{zone = "R", text = "HSC INOP"},
	{zone = "R", text = "HSC SINGLE"},
	{zone = "R", text = "HYD PANEL INOP"},
	{zone = "R", text = "HYD PANEL SINGLE"},
	{zone = "R", text = "RUD TEMP LOW"},
	-- landing gear / brakes
	{zone = "L", text = "ALT BRAKE IN USE"},
	{zone = "L", text = "ANTISKID/BTM OFF"},
	{zone = "L", text = "L ANTISKID DEGRADE"},
	{zone = "R", text = "R ANTISKID DEGRADE"},
	{zone = "L", text = "ANTISKID INOP"},
	{zone = "R", text = "BRAKE TEMP HIGH",   all = {{"BRAKE_TEMP_MAX", ">", 650.5}}, delay = 2},
	{zone = "R", text = "BRAKE TEMP SYSTEM"},
	{zone = "R", text = "PARK BRAKE INOP"},
	-- oxygen / pressurization
	{zone = "L", text = "AUTO PRESS INOP",   all = {{"PRESS_AUTO_INOP", "==", 1}}},
	{zone = "L", text = "AUTO PRESS SINGLE", all = {{"PRESS_AUTO_SINGLE", "==", 1}}},
	{zone = "L", text = "CREW OXY LOW"},
	{zone = "R", text = "AUX OXY LOW"},
	{zone = "R", text = "PASS OXY LOW"},
	{zone = "R", text = "EMERG OXY ON"},
	{zone = "R", text = "FUS PRESS RELIEF",  all = {{"PRESS_RELIEF", "==", 1}}},
	-- warning systems
	{zone = "L", text = "WAC COMPUTER 1"},
	{zone = "R", text = "WAC COMPUTER 2"},
	{zone = "L", text = "AURAL WARNING INOP"},
	{zone = "L", text = "GPWS FAIL"},
	{zone = "L", text = "OVERSPEED SYS INOP"},
	{zone = "L", text = "STALL WARN INOP"},
	{zone = "R", text = "TCAS INOP"},
	-- doors (paras 1-1630 .. 1-1640, Section III)
	{zone = "L", text = "ENTRY DOOR"},
	{zone = "R", text = "TROOP DOOR"},
	{zone = "R", text = "STAB STRUT DOOR"},
	-- advisories (para 1-1106)
	{zone = "ADV", text = "EM CON ACTIVE",      all = {{"EMCON_ACTIVE", "==", 1}}},
	{zone = "ADV", text = "LM HYD CONTROL"},
	{zone = "ADV", text = "GPWS OFF",           all = {{"GPWS_OFF", "==", 1}}},
	{zone = "ADV", text = "GPWS/TAWS WARN OFF", all = {{"GPWS_WARN_OFF", "==", 1}}},
	{zone = "ADV", text = "GPWS FLAP OVERRIDE", all = {{"GPWS_FLAP_OVRD", "==", 1}}},
	{zone = "ADV", text = "FLOOR HEAT"},
	{zone = "ADV", text = "RAM AIR SELECTED",   all = {{"AIR_RAM_SELECTED", "==", 1}}},
	{zone = "ADV", text = "LANDING/TAXI LIGHTS"},
	{zone = "ADV", text = "AERO-I ACTIVE",      all = {{"EMCON_AERO", "==", 0}}},
	{zone = "ADV", text = "MANUAL MAG VAR",     all = {{"MAGVAR_MAN", "==", 1}}},
	{zone = "ADV", text = "GRID MODE",          all = {{"MFCP_1_HDGREF", "==", 2}}},
	-- cues (para 1-1119)
	{zone = "CUE", text = "ANTI-ICE"},
	{zone = "CUE", text = "EFCS MCD"},
	{zone = "CUE", text = "EMERG LT"},
	{zone = "CUE", text = "FED"},
	{zone = "CUE", text = "INERT", any = {{"OBIGGS_L_FAIL", "==", 1}, {"OBIGGS_R_FAIL", "==", 1},
	                                      {"OBIGGS_VENTS_DISAG", "==", 1}, {"OBIGGS_TANK_PRESS", "==", 1}},
	                                warning_any = {{"OBIGGS_TANK_PRESS", "==", 1}}},
	{zone = "CUE", text = "SMOKE"},
}

-- true for a placeholder entry (no condition yet)
function wacs_pending(m) return not m.all and not m.any end

function wacs_text(m, mask)
	if not m.items then return m.text end
	local on = {}
	for k, it in ipairs(m.items) do
		if math.floor((mask or 0) / 2 ^ (k - 1)) % 2 == 1 then on[#on + 1] = tostring(it) end
	end
	return m.text .. " " .. table.concat(on, ", ")
end
-- number of text variants of a message (1, or 2^items - 1)
function wacs_variants(m)
	return m.items and math.floor(2 ^ #m.items - 1) or 1
end

-- WAP layout (rows per zone)
WACS_CAUTION_ROWS = 14   -- each caution zone (para 1-1102)
WACS_ADV_ROWS     = 9
WACS_WARN_FIRST   = 10
WACS_WARN_ROWS    = 5
WACS_CUE_ROW      = 0
WACS_MID_ROWS     = 15   -- line slots in the middle window
WACS_SWEEP_STEPS  = 12
