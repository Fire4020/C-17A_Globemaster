-- Main panel: cockpit model, lighting, and gauges (parameter -> argument)
dofile(LockOn_Options.common_script_path .. "tools.lua")
dofile(LockOn_Options.script_path .. "devices.lua")
dofile(LockOn_Options.script_path .. "annunciators.lua")

shape_name       = "Cockpit_C-17A"   -- resolved through Cockpit_C-17A.lods
is_EDM           = true
new_model_format = true
use_external_views = false
draw_pilot       = false
livery           = "default"

ambient_light               = {255, 255, 255}
ambient_color_day_texture   = {72, 100, 160}
ambient_color_night_texture = {40, 60, 150}
ambient_color_from_devices  = {50, 50, 40}
ambient_color_from_panels   = {35, 25, 25}
dusk_border = 0.4

local controllers = LoRegisterPanelControls()

APU_AVAIL_LIGHT                = CreateGauge("parameter")
APU_AVAIL_LIGHT.parameter_name = lamp_param("APU_AVAIL_LT")
APU_AVAIL_LIGHT.arg_number     = 900
APU_AVAIL_LIGHT.input          = {0.0, 1.0}
APU_AVAIL_LIGHT.output         = {0.0, 1.0}

APU_IN_USE_LIGHT                = CreateGauge("parameter")
APU_IN_USE_LIGHT.parameter_name = lamp_param("APU_IN_USE")
APU_IN_USE_LIGHT.arg_number     = 901
APU_IN_USE_LIGHT.input          = {0.0, 1.0}
APU_IN_USE_LIGHT.output         = {0.0, 1.0}

EMER_PWR_LIGHT                = CreateGauge("parameter")
EMER_PWR_LIGHT.parameter_name = lamp_param("EMER_PWR_IN_USE")
EMER_PWR_LIGHT.arg_number     = 920
EMER_PWR_LIGHT.input          = {0.0, 1.0}
EMER_PWR_LIGHT.output         = {0.0, 1.0}

-- DC XFER BUS OFF light -> arg 921
DC_XFER_OFF_LIGHT                = CreateGauge("parameter")
DC_XFER_OFF_LIGHT.parameter_name = lamp_param("DC_XFER_BUS_OFF")
DC_XFER_OFF_LIGHT.arg_number     = 921
DC_XFER_OFF_LIGHT.input          = {0.0, 1.0}
DC_XFER_OFF_LIGHT.output         = {0.0, 1.0}

-- BATT BUS OFF light -> arg 922
BATT_BUS_OFF_LIGHT                = CreateGauge("parameter")
BATT_BUS_OFF_LIGHT.parameter_name = lamp_param("BATT_BUS_OFF")
BATT_BUS_OFF_LIGHT.arg_number     = 922
BATT_BUS_OFF_LIGHT.input          = {0.0, 1.0}
BATT_BUS_OFF_LIGHT.output         = {0.0, 1.0}

do
	local function gauge(param, arg)
		local g          = CreateGauge("parameter")
		g.parameter_name = lamp_param(param)
		g.arg_number     = arg
		g.input          = {0.0, 1.0}
		g.output         = {0.0, 1.0}
	end
	gauge("BUS_TIE_1_POS",   160)
	gauge("BUS_TIE_2_POS",   161)
	gauge("BUS_TIE_1_FLOW",  923)
	gauge("BUS_TIE_2_FLOW",  924)
	gauge("BUS_TIE_1_DISAG", 925)
	gauge("BUS_TIE_2_DISAG", 926)
	gauge("BUS_TIE_3_DISAG", 1045)
	gauge("BUS_TIE_3_FLOW",  1046)
	gauge("BUS_TIE_4_DISAG", 1047)
	gauge("BUS_TIE_4_FLOW",  1048)
	gauge("EXT_PWR_AVAIL",   1049)
	gauge("EXT_PWR_IN_USE",  1050)
	gauge("AIR_MANF_FAIL_R", 1051)
	gauge("AIR_MANF_FAIL_L", 1052)
	-- air conditioning controls
	gauge("AIR_PACK_FLOW_L",     1053)
	gauge("AIR_PACK_DISAG_L",    1054)
	gauge("AIR_PACK_FLOW_R",     1055)
	gauge("AIR_PACK_DISAG_R",    1056)
	gauge("AIR_TRIM_OFF",        1057)
	gauge("AIR_TRIM_DISAG",      1058)
	gauge("AIR_REMOTE_TEMP_OFF", 1059)
	gauge("AIR_COMPT_FLOW_OFF",  1060)
	gauge("AIR_HI_FLOW_ON",      1061)
	gauge("AIR_AV_COOL_OPEN",    1106)   -- AVIONICS COOL ORIDE switchlight (Korry.202)
	-- Fuel Inert panel
	gauge("OBIGGS_TANK_PRESS",   1099)
	gauge("OBIGGS_L_OFF",        1100)
	gauge("OBIGGS_L_FAIL",       1101)
	gauge("OBIGGS_R_OFF",        1102)
	gauge("OBIGGS_R_FAIL",       1103)
	gauge("OBIGGS_VENTS_OPEN",   1104)
	gauge("OBIGGS_VENTS_DISAG",  1105)
	for n = 1, 4 do
		local b = 1062 + 6 * (n - 1)
		gauge("HYD_PRI_FLOW_" .. n, b);     gauge("HYD_PRI_LOW_" .. n, b + 1)
		gauge("HYD_SEC_AUTO_" .. n, b + 2); gauge("HYD_SEC_LOW_" .. n, b + 3)
		gauge("HYD_AUX_AUTO_" .. n, b + 4); gauge("HYD_AUX_LOW_" .. n, b + 5)
		gauge("HYD_PRI_HOT_" .. n, 1091 + 2 * (n - 1)); gauge("HYD_SEC_HOT_" .. n, 1092 + 2 * (n - 1))
	end
	gauge("HYD_XFER_AUTO",   1086)
	gauge("HYD_XFER_BKUP",   1087)
	gauge("HYD_RAT_EXT",     1088)
	gauge("HYD_PREFLT_TEST", 1089)
	gauge("HYD_PREFLT_FAIL", 1090)
end

-- APU FUEL PRESS LOW light -> arg 927
APU_FUEL_PRESS_LIGHT                = CreateGauge("parameter")
APU_FUEL_PRESS_LIGHT.parameter_name = lamp_param("APU_FUEL_PRESS_LOW")
APU_FUEL_PRESS_LIGHT.arg_number     = 927
APU_FUEL_PRESS_LIGHT.input          = {0.0, 1.0}
APU_FUEL_PRESS_LIGHT.output         = {0.0, 1.0}

-- APU HIGH / HOT lamps -> args 928 / 929
APU_HIGH_LIGHT                = CreateGauge("parameter")
APU_HIGH_LIGHT.parameter_name = lamp_param("APU_HIGH_LIGHT")
APU_HIGH_LIGHT.arg_number     = 928
APU_HIGH_LIGHT.input          = {0.0, 1.0}
APU_HIGH_LIGHT.output         = {0.0, 1.0}
APU_HOT_LIGHT                 = CreateGauge("parameter")
APU_HOT_LIGHT.parameter_name  = lamp_param("APU_HOT_LIGHT")
APU_HOT_LIGHT.arg_number      = 929
APU_HOT_LIGHT.input           = {0.0, 1.0}
APU_HOT_LIGHT.output          = {0.0, 1.0}

do
	local function gauge(param, arg)
		local g          = CreateGauge("parameter")
		g.parameter_name = lamp_param(param)
		g.arg_number     = arg
		g.input          = {0.0, 1.0}
		g.output         = {0.0, 1.0}
	end
	for t = 1, 4 do
		for s, side in ipairs({"FWD", "AFT"}) do
			local i = (t - 1) * 2 + (s - 1)
			gauge("TANK_" .. t .. "_" .. side .. "_FLOW", 930 + 2 * i)
			gauge("TANK_" .. t .. "_" .. side .. "_LOW",  931 + 2 * i)
		end
	end
	for i, name in ipairs({"2_FWD", "2_AFT", "3_FWD", "3_AFT"}) do
		gauge("ER_PUMP_" .. name .. "_ON",  997 + 2 * i)
		gauge("ER_PUMP_" .. name .. "_LOW", 998 + 2 * i)
	end
	-- fuel manifold switchlights , args 1007-1032
	for n = 1, 4 do
		gauge("FUEL_XFEED_" .. n .. "_DISAG", 1005 + 2 * n)   -- 1007, 1009, 1011, 1013
		gauge("FUEL_XFEED_" .. n .. "_FLOW",  1006 + 2 * n)   -- 1008 ..
		gauge("FUEL_FILL_" .. n .. "_FLOW",   1013 + 2 * n)   -- 1015 ..
		gauge("FUEL_FILL_" .. n .. "_OPEN",   1014 + 2 * n)   -- 1016 ..
		gauge("FUEL_XFER_" .. n .. "_FLOW",   1021 + 2 * n)   -- 1023 ..
		gauge("FUEL_XFER_" .. n .. "_LOW",    1022 + 2 * n)   -- 1024 ..
	end
	gauge("FUEL_SEP_DISAG", 1031)
	gauge("FUEL_SEP_FLOW",  1032)
	gauge("FUEL_AR_READY",         1033)
	gauge("FUEL_MASTER_L_FLOW",    1034)
	gauge("FUEL_MASTER_L_DISAG",   1035)
	gauge("FUEL_MASTER_R_FLOW",    1036)
	gauge("FUEL_MASTER_R_DISAG",   1037)
	gauge("FUEL_SCAV_FLOW",        1038)
	gauge("FUEL_SCAV_OPEN",        1039)
	gauge("FUEL_AR_DOOR_UNLOCKED", 1040)
	gauge("FUEL_TANK_2_SCHD",      1041)
	gauge("FUEL_TANK_3_SCHD",      1042)
	gauge("FUEL_MGT_SCHD",         1043)
	gauge("FUEL_MGT_MAN",          1044)
	gauge("FUEL_DUMP_OPEN",        1145)
end

for i = 1, 10 do
	local g          = CreateGauge("parameter")
	g.parameter_name = lamp_param("SW_FIRE_DET_" .. i)
	g.arg_number     = 149 + i
	g.input          = {0.0, 1.0}
	g.output         = {0.0, 1.0}
end

for i = 1, 10 do
	local g          = CreateGauge("parameter")
	g.parameter_name = lamp_param("FIRE_DET_OFF_" .. i)
	g.arg_number     = 909 + i
	g.input          = {0.0, 1.0}
	g.output         = {0.0, 1.0}
end

for i = 1, 4 do
	local g          = CreateGauge("parameter")
	g.parameter_name = lamp_param("FIRE_PULL_LT_" .. i)
	g.arg_number     = 1619 + i
	g.input          = {0.0, 1.0}
	g.output         = {0.0, 1.0}
end

for i = 1, 4 do
	local g          = CreateGauge("parameter")
	g.parameter_name = lamp_param("FIRE_AGENT_LOW_LT_" .. i)
	g.arg_number     = 1623 + i
	g.input          = {0.0, 1.0}
	g.output         = {0.0, 1.0}
end

SMOKE_TEST_LIGHTS                = CreateGauge("parameter")
SMOKE_TEST_LIGHTS.parameter_name = lamp_param("SMOKE_DET_TEST_LIGHT")
SMOKE_TEST_LIGHTS.arg_number     = 909
SMOKE_TEST_LIGHTS.input          = {0.0, 1.0}
SMOKE_TEST_LIGHTS.output         = {0.0, 1.0}

for n = 1, 4 do
	local g          = CreateGauge("parameter")
	g.parameter_name = lamp_param("ENG_START_SW_" .. n)
	g.arg_number     = 109 + n
	g.input          = {0.0, 1.0}
	g.output         = {0.0, 1.0}
end

-- APU BLEED AIR switchlight: FLOW 946, DISAG 947
for _, l in ipairs({{"APU_BLEED_FLOW", 946}, {"APU_BLEED_DISAG", 947}}) do
	local g          = CreateGauge("parameter")
	g.parameter_name = lamp_param(l[1])
	g.arg_number     = l[2]
	g.input          = {0.0, 1.0}
	g.output         = {0.0, 1.0}
end

do
	local lamps = {{"BLEED_ISOL_DISAG", 948}, {"BLEED_ISOL_FLOW", 949},
	               {"AC_XTIE_TIED", 962}, {"DC_XTIE_TIED", 963},
	               {"DC_TIE_L_FLOW", 951}, {"DC_TIE_R_FLOW", 960},   -- DC TIE L / R flow bars
	               {"APU_BLEED_FLOW", 974}}   -- APU BLEED FLOW (model has it on 974)
	for n = 1, 4 do   -- generator switchlights: FLOW 952.., OFF 953..
		lamps[#lamps + 1] = {"GEN_FLOW_" .. n, 950 + 2 * n}
		lamps[#lamps + 1] = {"GEN_OFF_" .. n,  951 + 2 * n}
	end
	for n = 1, 4 do
		lamps[#lamps + 1] = {"ENG_BLEED_FLOW_" .. n,  964 + 2 * n}
		lamps[#lamps + 1] = {"ENG_BLEED_DISAG_" .. n, 965 + 2 * n}
	end
	for _, l in ipairs(lamps) do
		local g          = CreateGauge("parameter")
		g.parameter_name = lamp_param(l[1])
		g.arg_number     = l[2]
		g.input          = {0.0, 1.0}
		g.output         = {0.0, 1.0}
	end
end

MASTER_CAUTION_LIGHT                = CreateGauge("parameter")
MASTER_CAUTION_LIGHT.parameter_name = lamp_param("MASTER_CAUTION")
MASTER_CAUTION_LIGHT.arg_number     = 104
MASTER_CAUTION_LIGHT.input          = {0.0, 1.0}
MASTER_CAUTION_LIGHT.output         = {0.0, 1.0}

MASTER_WARNING_LIGHT                = CreateGauge("parameter")
MASTER_WARNING_LIGHT.parameter_name = lamp_param("MASTER_WARNING")
MASTER_WARNING_LIGHT.arg_number     = 105
MASTER_WARNING_LIGHT.input          = {0.0, 1.0}
MASTER_WARNING_LIGHT.output         = {0.0, 1.0}

STICK_PITCH_G                = CreateGauge("parameter")
STICK_PITCH_G.parameter_name = lamp_param("STICK_PITCH")
STICK_PITCH_G.arg_number     = 97
STICK_PITCH_G.input          = {-1.0, 1.0}
STICK_PITCH_G.output         = {0.0, 1.0}
STICK_ROLL_G                 = CreateGauge("parameter")
STICK_ROLL_G.parameter_name  = lamp_param("STICK_ROLL")
STICK_ROLL_G.arg_number      = 98
STICK_ROLL_G.input           = {-1.0, 1.0}
STICK_ROLL_G.output          = {0.0, 1.0}

FLAP_LEVER_G                = CreateGauge("parameter")
FLAP_LEVER_G.parameter_name = lamp_param("FLAP_LEVER_ARG")
FLAP_LEVER_G.arg_number     = 91
FLAP_LEVER_G.input          = {-1.0, 1.0}
FLAP_LEVER_G.output         = {-1.0, 1.0}
PARK_BRAKE_G                = CreateGauge("parameter")
PARK_BRAKE_G.parameter_name = lamp_param("PARK_BRAKE")
PARK_BRAKE_G.arg_number     = 92
PARK_BRAKE_G.input          = {0.0, 1.0}
PARK_BRAKE_G.output         = {0.0, 1.0}
for n, arg in ipairs({96, 95, 94, 93}) do
	local g = CreateGauge("parameter")
	g.parameter_name = lamp_param("THR_LEVER_" .. n)
	g.arg_number     = arg
	g.input          = {0.0, 1.0}
	g.output         = {0.0, 1.0}
	_G["THR_LEVER_G" .. n] = g
end

for i, name in ipairs({"PITCH_TRIM", "PITCH", "FLAPS", "ROLL", "YAW"}) do
	local g          = CreateGauge("parameter")
	g.parameter_name = lamp_param("FCS_" .. name .. "_FAIL")
	g.arg_number     = 1145 + i
	g.input          = {0.0, 1.0}
	g.output         = {0.0, 1.0}
end
for i, name in ipairs({"SCEFC_TEST", "SCEFC_FAIL", "FCC_TEST", "FCC_FAIL"}) do
	local g          = CreateGauge("parameter")
	g.parameter_name = lamp_param("FCS_" .. name)
	g.arg_number     = 1106 + i
	g.input          = {0.0, 1.0}
	g.output         = {0.0, 1.0}
end
local function needle_gauge(param, arg, keys, dial)
	local function arg_at(deg)   -- angle -> argument, through the action's keys
		for i = 2, #keys do
			local a, b = keys[i - 1], keys[i]
			if deg <= b[1] or i == #keys then
				return a[2] + (b[2] - a[2]) * (deg - a[1]) / (b[1] - a[1])
			end
		end
	end
	local g          = CreateGauge("parameter")
	g.parameter_name = param
	g.arg_number     = arg
	local inp, outp = {}, {}
	for i, d in ipairs(dial) do inp[i] = d[1]; outp[i] = arg_at(d[2]) end
	g.input, g.output = inp, outp
end
-- cabin differential pressure, psi
needle_gauge("PRESS_DP", 501, {{0, 0}, {125, 0.3}, {240, 0.6}, {340, 1}},
	{{0, 30}, {0.5, 57}, {1, 85}, {10, 340}})
-- cabin altitude, ft
needle_gauge("PRESS_CABIN_ALT", 502, {{0, 0}, {115, 0.3}, {225, 0.6}, {320, 1}},
	{{-1000, 30}, {0, 50}, {1000, 70}, {2000, 95}, {4000, 135}, {6000, 170}, {8000, 210},
	 {10000, 245}, {20000, 280}, {30000, 302}, {40000, 320}})
-- cabin rate of climb, fpm
needle_gauge("PRESS_CABIN_RATE", 503, {{-135, -1}, {0, 0}, {135, 1}},
	{{-6000, -135}, {-2000, -90}, {-1000, -45}, {0, 0}, {1000, 45}, {2000, 90}, {6000, 135}})
-- outflow valve position indicator
needle_gauge("PRESS_OUTFLOW_IND", 500, {{0, -1}, {180, 1}}, {{0, 0}, {1, 180}})
needle_gauge("FLAPS_POS", 504, {{0, 0}, {175, 1}}, {{0, 0}, {1, 175}})
needle_gauge("FLAPS_POS", 505, {{0, 0}, {175, 1}}, {{0, 0}, {1, 175}})

do
	local lamps = {
		{"GEAR_HANDLE_ARG", 89},
		{"LG_NOSE_DOWN", 982}, {"LG_FWD_L_DOWN", 983}, {"LG_FWD_R_DOWN", 984}, {"LG_AFT_L_DOWN", 985}, {"LG_AFT_R_DOWN", 986},
		{"LG_NOSE_RED", 987},  {"LG_FWD_L_RED", 988},  {"LG_FWD_R_RED", 989},  {"LG_AFT_L_RED", 990},  {"LG_AFT_R_RED", 991},
		{"LG_HANDLE_LT", 998},
		{"THRUST_LOSS_LT", 979}, {"WACS_FAIL", 980}, {"GPWS_ALERT", 981},
		{"AFCS_AP_WARN", 992}, {"AFCS_ATS_WARN", 993}, {"AFCS_AUTODROP", 994}, {"AFCS_SPLIT", 995},
		{"SLAT_EXTEND_LT", 996}, {"SLAT_DISAG_LT", 997},
		{"AAR_DISC_LT", 975}, {"AAR_LATCHED_LT", 976}, {"AAR_READY_LT", 977}, {"AAR_AMPL_OVRD_LT", 978},
		{"DC_TIE_L_DISAG", 950}, {"DC_TIE_R_DISAG", 961}, {"FIRE_LOOP_B_LT", 907}, {"FIRE_LOOP_A_LT", 908},
	}
	for _, l in ipairs(lamps) do
		local g          = CreateGauge("parameter")
		g.parameter_name = lamp_param(l[1])
		g.arg_number     = l[2]
		g.input          = {0.0, 1.0}
		g.output         = {0.0, 1.0}
		_G["LAMP_G_" .. l[2]] = g
	end
end

do
	for _, l in ipairs({{"LIGHT_OVHD_PNL", 1200}, {"LIGHT_OVHD_FLOWLINE", 1201},
	                    {"LIGHT_OVHD_FLOOD_L", 1202}, {"LIGHT_OVHD_FLOOD_R", 1203}, {"LIGHT_OVHD_FLOOD_NVG", 1204},
	                    {"LIGHT_DOME", 1205},
	                    {"LIGHT_INST_PNL_L", 1206}, {"LIGHT_INST_FLOOD_L", 1207},
	                    {"LIGHT_INST_PNL_R", 1208}, {"LIGHT_INST_FLOOD_R", 1209},
	                    {"LIGHT_GLARE_PNL", 1210}, {"LIGHT_GLARE_FLOOD", 1211},
	                    {"LIGHT_PED_PNL", 1212}, {"LIGHT_AR_ANN", 1213}}) do
		local g          = CreateGauge("parameter")
		g.parameter_name = l[1]
		g.arg_number     = l[2]
		g.input          = {0.0, 1.0}
		g.output         = {0.0, 1.0}
	end
end

do
	for _, l in ipairs({{"ADS_RED_LT", 1151}, {"ADS_ARM_LT", 1152}, {"ADS_READY_LT", 1153}, {"ADS_DRG_LT", 1154},
	                    {"ADS_JUMP_LT", 1155}, {"ADS_REL_LT", 1156}, {"ADS_AIRDROP_POS_LT", 1157},
	                    {"ADS_JUMP_POS_L_LT", 1158}, {"ADS_JUMP_POS_R_LT", 1159}}) do
		local g          = CreateGauge("parameter")
		g.parameter_name = lamp_param(l[1])
		g.arg_number     = l[2]
		g.input          = {0.0, 1.0}
		g.output         = {0.0, 1.0}
	end
	for _, l in ipairs({{"ADS_BAY_RED", 1214}, {"ADS_BAY_AMBER", 1215}, {"ADS_BAY_GREEN", 1216}}) do
		local g          = CreateGauge("parameter")
		g.parameter_name = l[1]
		g.arg_number     = l[2]
		g.input          = {0.0, 1.0}
		g.output         = {0.0, 1.0}
	end
	local g          = CreateGauge("parameter")
	g.parameter_name = "ADS_RAMP_SW"
	g.arg_number     = 426
	g.input          = {-1.0, 1.0}
	g.output         = {-1.0, 1.0}
end

do
	local args = {}
	for a = 1300, 1304 do args[#args + 1] = a end
	for a = 1310, 1313 do args[#args + 1] = a end
	for a = 1341, 1367 do args[#args + 1] = a end
	for a = 1400, 1403 do args[#args + 1] = a end
	for a = 1412, 1443 do args[#args + 1] = a end
	for a = 1450, 1459 do args[#args + 1] = a end
	-- the guarded switches : the device moves them
	for _, a in ipairs({613, 615, 624, 633, 635, 637, 639, 641, 643, 645, 647, 649, 651, 653, 655}) do
		local gs          = CreateGauge("parameter")
		gs.parameter_name = "LM_GSW_" .. a
		gs.arg_number     = a
		gs.input          = {0.0, 1.0}
		gs.output         = {0.0, 1.0}
	end
	-- the smoke detector switch : the device moves it
	local sm          = CreateGauge("parameter")
	sm.parameter_name = "LM_SW_616"
	sm.arg_number     = 616
	sm.input          = {-1.0, 1.0}
	sm.output         = {-1.0, 1.0}
	for _, a in ipairs(args) do
		local g          = CreateGauge("parameter")
		g.parameter_name = "LM_L_" .. a
		g.arg_number     = a
		g.input          = {0.0, 1.0}
		g.output         = {0.0, 1.0}
	end
end

need_to_be_closed = true   -- close Lua state after init
