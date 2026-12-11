-- What Paperweight watches
PAPER_STATE = {
	-- electrics
	{"BATTERY",   param = "SW_BATTERY"},   -- 0 off, 1 on
	{"APU_PWR",   param = "APU_PWR_SW_POS"},   -- 1 ON, 0 OFF, -1 RESET
	{"APU_START", param = "APU_START_CTRL_POS"},   -- -1 OFF, 0 RUN, 1 START
	{"XFER_BUS",  param = "SW_XFER_BUSES"},   -- 0 OFF, 1 NORM
	{"GEN_1", param = "SW_GEN_1"}, {"GEN_2", param = "SW_GEN_2"},   -- 1 = ON
	{"GEN_3", param = "SW_GEN_3"}, {"GEN_4", param = "SW_GEN_4"},
	{"APU_RPM",   param = "APU_RPM_READOUT"},
	{"PUMP_1F", param = "PUMP_1_FWD_RUN"}, {"PUMP_1A", param = "PUMP_1_AFT_RUN"},
	{"PUMP_2F", param = "PUMP_2_FWD_RUN"}, {"PUMP_2A", param = "PUMP_2_AFT_RUN"},
	{"PUMP_3F", param = "PUMP_3_FWD_RUN"}, {"PUMP_3A", param = "PUMP_3_AFT_RUN"},
	{"PUMP_4F", param = "PUMP_4_FWD_RUN"}, {"PUMP_4A", param = "PUMP_4_AFT_RUN"},
	{"SHUTOFF_1", param = "SW_ENG_SHUTOFF_1"}, {"SHUTOFF_2", param = "SW_ENG_SHUTOFF_2"},
	{"SHUTOFF_3", param = "SW_ENG_SHUTOFF_3"}, {"SHUTOFF_4", param = "SW_ENG_SHUTOFF_4"},
	{"FUEL_1", param = "FUEL_TANK_1_LB"}, {"FUEL_2", param = "FUEL_TANK_2_LB"},
	{"FUEL_3", param = "FUEL_TANK_3_LB"}, {"FUEL_4", param = "FUEL_TANK_4_LB"},
	-- engines: start buttons , N2 %, EPR
	{"START_1", param = "ENG_START_SW_1"}, {"START_2", param = "ENG_START_SW_2"},
	{"START_3", param = "ENG_START_SW_3"}, {"START_4", param = "ENG_START_SW_4"},
	{"N2_1", param = "ENG_N2_1"}, {"N2_2", param = "ENG_N2_2"}, {"N2_3", param = "ENG_N2_3"}, {"N2_4", param = "ENG_N2_4"},
	{"EPR_1", param = "EPR_1"}, {"EPR_2", param = "EPR_2"}, {"EPR_3", param = "EPR_3"}, {"EPR_4", param = "EPR_4"},
	{"DC_POWER",  param = "DC_POWER"},
	-- buses, 1 = powered
	{"BUS_BATT",     param = "BUS_BATT"},     {"BUS_BATT_DIR", param = "BUS_BATT_DIR"},
	{"BUS_DC_1",     param = "BUS_DC_1"},     {"BUS_DC_2",     param = "BUS_DC_2"},
	{"BUS_DC_3",     param = "BUS_DC_3"},     {"BUS_DC_4",     param = "BUS_DC_4"},
	{"BUS_AV_DC_2",  param = "BUS_AV_DC_2"},  {"BUS_AV_DC_3",  param = "BUS_AV_DC_3"},
	{"BUS_DC_EMER",  param = "BUS_DC_EMER"},  {"BUS_DC_XFER",  param = "BUS_DC_XFER"},
	{"BUS_AV_AC_2",  param = "BUS_AV_AC_2"},  {"BUS_AV_AC_3",  param = "BUS_AV_AC_3"},
	-- copilot MFD POWER knobs: -1 OFF, 0 NIGHT, 1 DAY
	{"MFD_3_POWER", param = "MFD_3_KNOB"}, {"MFD_4_POWER", param = "MFD_4_KNOB"},
	-- IRUs - as the IRS device has them
	{"IRU_1", param = "IRS_SW_1"}, {"IRU_2", param = "IRS_SW_2"},
	{"IRU_3", param = "IRS_SW_3"}, {"IRU_4", param = "IRS_SW_4"},
	{"NAV_SEL_L", param = "AFCS_NAV_L_POS"}, {"NAV_SEL_R", param = "AFCS_NAV_R_POS"},
	-- configuration
	{"WOW",      param = "WOW"},
	{"CREW",     param = "C17_CREW_PEERS"},
	{"GEAR",     param = "GEAR_POS"},   -- 0 up .. 1 down
	{"FLAPS",    param = "FLAPS_POS"},
	{"SLATS",    param = "SLATS_EXT"},
	{"SPOILERS", param = "SPOILERS_POS"},
	{"TCAS",     param = "TCAS_MODE"},   -- Systems/tcas.lua TCAS_MODE
	{"SMOKE_DET", param = "SW_SMOKE_DET_ARM"},   -- 1 = ARMED (Systems/fire_detection.lua)
	{"PARK_BRAKE", param = "PARK_BRAKE"},   -- 1 = set (Systems/flap_control.lua)
	{"THROTTLE",   param = "THROTTLE_2"},
	{"LDG_WING_L", param = "SW_LDG_WING_L"}, {"LDG_WING_R", param = "SW_LDG_WING_R"},
	{"LDG_NOSE_L", param = "SW_LDG_NOSE_L"}, {"LDG_NOSE_R", param = "SW_LDG_NOSE_R"},
	{"ACOL",       param = "SW_ACOL"},       {"NAV_LT",     param = "SW_NAV_LT"},
	-- wheel chocks: 1 in, 0 out
	{"CHOCKS",     param = "C17_CHOCKS_STATE"},
	-- engine covers: 1 on, 0 off
	{"COVERS",     param = "C17_COVERS_STATE"},
	-- external power cart: 1 connected
	{"EXT_PWR",    param = "EXT_PWR_CONNECTED"},
	-- cargo ramp and door
	{"RAMP",       param = "RAMP_STATE"},
	{"RAMP_DOOR",  param = "RAMP_UPPER"},   -- upper door, 0 closed .. 1 open
	{"RAMP_LOWER", param = "RAMP_LOWER"},   -- lower ramp, 0 closed .. 1 fully down
	{"LM_RIGGED",  param = "LM_RIGGED"},
	{"AD_TYPE",    param = "AD_TYPE"},
	{"LM_DROP_TYPE", param = "LM_DROP_TYPE"},
	{"LM_TYPE_MC",   param = "LM_DROP_TYPE_MC"},
	{"LM_CREW",      param = "C17_LM_CREWED"},
	{"LM_RIG_N",     param = "LM_RIG_N"},
	{"LM_RIG_ERR",   param = "LM_RIG_ERR"},
	{"AD_GROUP",     param = "AD_CARGO_GROUP"},
	{"CABIN_DP",   param = "PRESS_DP"},
	-- flight
	{"IAS", base = "ias"}, {"ALT", base = "alt"}, {"AGL", base = "agl"}, {"VS", base = "vs"},
	{"GS",  base = "gs"},  {"PITCH", base = "pitch"}, {"BANK", base = "bank"}, {"HDG", base = "hdg"},
}
