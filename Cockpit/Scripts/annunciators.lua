LAMP_TEST_TIMEOUT = 60
LAMP_TEST_TIMED   = {ENV = true, HYD = true, FUEL = true, AFCS = true}

ANNUNCIATORS = {}
local function add(panel, list) for _, n in ipairs(list) do ANNUNCIATORS[n] = panel end end
local function each(fmt, items) local t = {} for _, i in ipairs(items) do t[#t + 1] = string.format(fmt, i) end return t end
local function join(...) local t = {} for _, l in ipairs({...}) do for _, n in ipairs(l) do t[#t + 1] = n end end return t end

-- electrical / APU (overhead)
add("ELEC", join({"APU_AVAIL_LT", "APU_IN_USE", "APU_FUEL_PRESS_LOW", "APU_HIGH_LIGHT", "APU_HOT_LIGHT",
                  "EMER_PWR_IN_USE", "DC_XFER_BUS_OFF", "BATT_BUS_OFF", "AC_XTIE_TIED", "DC_XTIE_TIED",
                  "DC_TIE_L_FLOW", "DC_TIE_R_FLOW", "DC_TIE_L_DISAG", "DC_TIE_R_DISAG"},
                 each("BUS_TIE_%d_FLOW", {1, 2, 3, 4}), each("BUS_TIE_%d_DISAG", {1, 2, 3, 4}),
                 {"EXT_PWR_AVAIL", "EXT_PWR_IN_USE"},
                 each("GEN_FLOW_%d", {1, 2, 3, 4}), each("GEN_OFF_%d", {1, 2, 3, 4})))
-- environmental panel (bleed air)
add("ENV", join({"APU_BLEED_FLOW", "APU_BLEED_DISAG", "BLEED_ISOL_FLOW", "BLEED_ISOL_DISAG", "AIR_MANF_FAIL_L", "AIR_MANF_FAIL_R",
                "AIR_PACK_FLOW_L", "AIR_PACK_DISAG_L", "AIR_PACK_FLOW_R", "AIR_PACK_DISAG_R", "AIR_TRIM_OFF", "AIR_TRIM_DISAG",
                "AIR_REMOTE_TEMP_OFF", "AIR_COMPT_FLOW_OFF", "AIR_HI_FLOW_ON", "AIR_AV_COOL_OPEN"},
                each("ENG_BLEED_FLOW_%d", {1, 2, 3, 4}), each("ENG_BLEED_DISAG_%d", {1, 2, 3, 4})))
-- fuel panel
local fuel = {"FUEL_SEP_DISAG", "FUEL_SEP_FLOW", "FUEL_AR_READY", "FUEL_MASTER_L_FLOW", "FUEL_MASTER_L_DISAG",
              "FUEL_MASTER_R_FLOW", "FUEL_MASTER_R_DISAG", "FUEL_SCAV_FLOW", "FUEL_SCAV_OPEN",
              "FUEL_AR_DOOR_UNLOCKED", "FUEL_TANK_2_SCHD", "FUEL_TANK_3_SCHD", "FUEL_MGT_SCHD", "FUEL_MGT_MAN",
              "FUEL_DUMP_OPEN"}
for t = 1, 4 do
	for _, s in ipairs({"FWD", "AFT"}) do fuel[#fuel + 1] = "TANK_" .. t .. "_" .. s .. "_FLOW"; fuel[#fuel + 1] = "TANK_" .. t .. "_" .. s .. "_LOW" end
	for _, k in ipairs({"XFEED_%d_DISAG", "XFEED_%d_FLOW", "FILL_%d_FLOW", "FILL_%d_OPEN", "XFER_%d_FLOW", "XFER_%d_LOW"}) do
		fuel[#fuel + 1] = "FUEL_" .. string.format(k, t)
	end
end
for _, n in ipairs({"2_FWD", "2_AFT", "3_FWD", "3_AFT"}) do fuel[#fuel + 1] = "ER_PUMP_" .. n .. "_ON"; fuel[#fuel + 1] = "ER_PUMP_" .. n .. "_LOW" end
add("FUEL", fuel)
-- hydraulic system panel
local hyd = {"HYD_XFER_AUTO", "HYD_XFER_BKUP", "HYD_RAT_EXT", "HYD_PREFLT_TEST", "HYD_PREFLT_FAIL"}
for n = 1, 4 do
	for _, k in ipairs({"PRI_FLOW", "PRI_LOW", "SEC_AUTO", "SEC_LOW", "AUX_AUTO", "AUX_LOW", "PRI_HOT", "SEC_HOT"}) do hyd[#hyd + 1] = "HYD_" .. k .. "_" .. n end
end
add("HYD", hyd)
-- Fuel Inert panel (with the fuel panel's 60 s group)
add("FUEL", {"OBIGGS_TANK_PRESS", "OBIGGS_L_OFF", "OBIGGS_L_FAIL", "OBIGGS_R_OFF", "OBIGGS_R_FAIL", "OBIGGS_VENTS_OPEN", "OBIGGS_VENTS_DISAG"})
-- AFCS (AP / ATS disengage, AUTO DROP, SPLIT AXIS)
add("AFCS", {"AFCS_AP_WARN", "AFCS_ATS_WARN", "AFCS_AUTODROP", "AFCS_SPLIT"})
-- fire / smoke
add("FIRE", join(each("FIRE_DET_OFF_%d", {1, 2, 3, 4, 5, 6, 7, 8, 9, 10}), {"FIRE_LOOP_A_LT", "FIRE_LOOP_B_LT", "SMOKE_DET_TEST_LIGHT"}, each("FIRE_PULL_LT_%d", {1, 2, 3, 4}), each("FIRE_AGENT_LOW_LT_%d", {1, 2, 3, 4})))
-- FCS actuator panel FAIL lights
add("FCS", each("FCS_%s_FAIL", {"PITCH_TRIM", "PITCH", "FLAPS", "ROLL", "YAW"}))
-- ... and its PREFLT switchlight legends (model args 1107 - 1110)
add("FCS", {"FCS_SCEFC_TEST", "FCS_SCEFC_FAIL", "FCS_FCC_TEST", "FCS_FCC_FAIL"})
add("MAIN", join(each("LG_%s_DOWN", {"NOSE", "FWD_L", "FWD_R", "AFT_L", "AFT_R"}), each("LG_%s_RED", {"NOSE", "FWD_L", "FWD_R", "AFT_L", "AFT_R"}),
                 {"LG_HANDLE_LT", "SLAT_EXTEND_LT", "SLAT_DISAG_LT", "AAR_DISC_LT", "AAR_LATCHED_LT", "AAR_READY_LT",
                  "AAR_AMPL_OVRD_LT", "THRUST_LOSS_LT", "WACS_FAIL", "GPWS_ALERT"}))

-- pilots' ADS panel (Systems/ads_panel.lua)
add("ADS", {"ADS_RED_LT", "ADS_ARM_LT", "ADS_READY_LT", "ADS_DRG_LT", "ADS_JUMP_LT", "ADS_REL_LT",
            "ADS_AIRDROP_POS_LT", "ADS_JUMP_POS_L_LT", "ADS_JUMP_POS_R_LT"})

function lamp_param(name) return ANNUNCIATORS[name] and ("LT_" .. name) or name end
