-- Cockpit setup: which devices exist, which scripts run them, where displays go
dofile(LockOn_Options.script_path .. "devices.lua")
dofile(LockOn_Options.common_script_path .. "tools.lua")
dofile(LockOn_Options.script_path .. "materials.lua")

local MFD_CONNECTORS = {
	[1] = {"MFD_1_Center", "MFD_1_Bottom", "MFD_1_Right"},
	[2] = {"MFD_2_Center", "MFD_2_Bottom", "MFD_2_Right"},
	[3] = {"MFD_3_Center", "MFD_3_Bottom", "MFD_3_Right"},
	[4] = {"MFD_4_Center", "MFD_4_Bottom", "MFD_4_Right"},
}

-- false = run without your cockpit EDM
local CUSTOM_COCKPIT = true

local DISPLAY_ON = {
	MFD  = true,   -- MFDs 1-4 (MFD/indicator)
	CNC  = true,   -- pilot + copilot CNC's
	WACS = true,   -- WACS windows + cue display
	HUD  = true,   -- pilot HUD
	HUD_CP = true,
	MCD  = true,   -- MCDs 1-4
	READOUTS = true,   -- APU, ESD, air, hydraulic, fuel readouts
	TOTAL_FUEL = true,
	AFCS_PANEL = true,
	MWS = true,
	CMDS = true,   -- CMDS Control Display Unit (CMDS_* connectors)
	LDG_ALT = true,
	LM = true,
}

MainPanel = {"ccMainPanel", LockOn_Options.script_path .. "mainpanel_init.lua"}

creators = creators or {}
creators[devices.ELEC_SYSTEM] = {"avLuaDevice", LockOn_Options.script_path .. "Systems/electric_system.lua"}
creators[devices.CNC_LEFT]    = {"avLuaDevice", LockOn_Options.script_path .. "Systems/cnc_device.lua"}
creators[devices.FIRE_DETECTION] = {"avLuaDevice", LockOn_Options.script_path .. "Systems/fire_detection.lua"}
creators[devices.WACS]           = {"avLuaDevice", LockOn_Options.script_path .. "Systems/wacs.lua"}
creators[devices.HUD]            = {"avLuaDevice", LockOn_Options.script_path .. "Systems/hud.lua"}
creators[devices.SOUNDS]         = {"avLuaDevice", LockOn_Options.script_path .. "Systems/cockpit_sounds.lua"}
creators[devices.FUEL_SYSTEM]    = {"avLuaDevice", LockOn_Options.script_path .. "Systems/fuel_system.lua"}
creators[devices.ENGINE_CONTROLS] = {"avLuaDevice", LockOn_Options.script_path .. "Systems/engine_controls.lua"}
creators[devices.GROUND_CREW]    = {"avLuaDevice", LockOn_Options.script_path .. "Systems/ground_crew.lua"}
creators[devices.AIR_SYSTEM]     = {"avLuaDevice", LockOn_Options.script_path .. "Systems/air_system.lua"}
creators[devices.HYD_SYSTEM]     = {"avLuaDevice", LockOn_Options.script_path .. "Systems/hyd_system.lua"}
creators[devices.CARGO_RAMP]     = {"avLuaDevice", LockOn_Options.script_path .. "Systems/cargo_ramp.lua"}
creators[devices.FLAP_CONTROL]   = {"avLuaDevice", LockOn_Options.script_path .. "Systems/flap_control.lua"}
creators[devices.MCD_1]          = {"avLuaDevice", LockOn_Options.script_path .. "Systems/mcd_device.lua"}
creators[devices.IRS]            = {"avLuaDevice", LockOn_Options.script_path .. "Systems/irs.lua"}
creators[devices.MFCP_1]         = {"avLuaDevice", LockOn_Options.script_path .. "Systems/mfcp.lua"}
creators[devices.MFCP_2]         = {"avLuaDevice", LockOn_Options.script_path .. "Systems/mfcp2_device.lua"}
creators[devices.SKE]            = {"avLuaDevice", LockOn_Options.script_path .. "Systems/ske.lua"}
creators[devices.WXR]            = {"avLuaDevice", LockOn_Options.script_path .. "Systems/wxr.lua"}
creators[devices.TCAS]           = {"avLuaDevice", LockOn_Options.script_path .. "Systems/tcas.lua"}
creators[devices.PAPER]          = {"avLuaDevice", LockOn_Options.script_path .. "Systems/paper.lua"}
creators[devices.TACAN_AA]       = {"avLuaDevice", LockOn_Options.script_path .. "Systems/tacan_aa.lua"}
creators[devices.AFCSCP]         = {"avLuaDevice", LockOn_Options.script_path .. "Systems/afcscp.lua"}
creators[devices.MWS]            = {"avLuaDevice", LockOn_Options.script_path .. "Systems/mws.lua"}
creators[devices.CMDS]           = {"avSimpleWeaponSystem", LockOn_Options.script_path .. "Systems/cmds.lua"}
creators[devices.IRCM]           = {"avLuaDevice", LockOn_Options.script_path .. "Systems/ircm.lua"}
creators[devices.FCS_ACTR]       = {"avLuaDevice", LockOn_Options.script_path .. "Systems/fcs_actr.lua"}
creators[devices.OBIGGS]         = {"avLuaDevice", LockOn_Options.script_path .. "Systems/obiggs.lua"}
creators[devices.PRESSURIZATION] = {"avLuaDevice", LockOn_Options.script_path .. "Systems/pressurization.lua"}
creators[devices.LIGHTS]         = {"avLuaDevice", LockOn_Options.script_path .. "Systems/lights.lua"}
creators[devices.WALK]           = {"avLuaDevice", LockOn_Options.script_path .. "Systems/walk.lua"}
creators[devices.ADS]            = {"avLuaDevice", LockOn_Options.script_path .. "Systems/ads_panel.lua"}
creators[devices.LOADMASTER]     = {"avLuaDevice", LockOn_Options.script_path .. "Systems/loadmaster.lua"}
creators[devices.TROOP_DOORS]    = {"avLuaDevice", LockOn_Options.script_path .. "Systems/troop_doors.lua"}
creators[devices.NVG]            = {"avNightVisionGoggles"}
local USE_ED_MLWS = true
if USE_ED_MLWS then
	creators[devices.MLWS_ED]    = {"avMLWS", LockOn_Options.script_path .. "Systems/mlws_ed.lua"}
end
creators[devices.INTERCOM]   = {"avIntercom",    LockOn_Options.script_path .. "Systems/intercom.lua",   {devices.COMM_RADIO}}
creators[devices.ELEC_RADIO] = {"avSimpleElectricSystem", LockOn_Options.script_path .. "Systems/radio_power.lua"}
creators[devices.COMM_RADIO] = {"avUHF_ARC_164", LockOn_Options.script_path .. "Systems/comm_radio.lua", {devices.INTERCOM, devices.ELEC_RADIO}}
local EXTRA_RADIOS = true
if EXTRA_RADIOS then
	for _i, r in ipairs({{"RADIO_COM2", "com2"}, {"RADIO_UHF", "uhf"}, {"RADIO_VHF", "vhf"}, {"RADIO_HF1", "hf1"}, {"RADIO_HF2", "hf2"}}) do
		creators[devices[r[1]]] = {"avDefaultLuaRadio", LockOn_Options.script_path .. "Systems/comm_radio_" .. r[2] .. ".lua", {devices.INTERCOM}}
	end
end
creators[devices.MFD_1]       = {"avLuaDevice", LockOn_Options.script_path .. "Systems/mfd_device.lua"}
creators[devices.MFD_2]       = {"avLuaDevice", LockOn_Options.script_path .. "Systems/mfd2_device.lua"}
creators[devices.MFD_3]       = {"avLuaDevice", LockOn_Options.script_path .. "Systems/mfd3_device.lua"}
creators[devices.MFD_4]       = {"avLuaDevice", LockOn_Options.script_path .. "Systems/mfd4_device.lua"}

-- Kneeboard
dofile(LockOn_Options.common_script_path .. "KNEEBOARD/declare_kneeboard_device.lua")

local CREW_SYNC_ON = true
local CREW_SYNC_SKIP = {[devices.PAPER] = true, [devices.SOUNDS] = true, [devices.WALK] = true}
if CREW_SYNC_ON then
	for id, c in pairs(creators) do
		if c[1] == "avLuaDevice" and not CREW_SYNC_SKIP[id] then c[1] = "C17SyncLuaDevice" end
	end
end

indicators = {}
if CUSTOM_COCKPIT and DISPLAY_ON.MFD then
	local function mfd(n, dev)
		indicators[#indicators + 1] = {
			"ccIndicator",
			LockOn_Options.script_path .. "MFD/indicator/init_mfd" .. n .. ".lua",
			dev,
			{
				MFD_CONNECTORS[n],
				{sx_l = 0, sy_l = 0, sz_l = 0, sh = 0, sw = 0},
			},
		}
	end
	-- each MFD has its own device
	local devs = {devices.MFD_1, devices.MFD_2, devices.MFD_3, devices.MFD_4}
	for n = 1, 4 do
		if MFD_CONNECTORS[n] then mfd(n, devs[n]) end
	end
end

if CUSTOM_COCKPIT and DISPLAY_ON.CNC then
	for _i, side in ipairs({{"left", "Left"}, {"right", "Right"}}) do
		indicators[#indicators + 1] = {
			"ccIndicator",
			LockOn_Options.script_path .. "CNC/indicator/init_cnc_" .. side[1] .. ".lua",
			devices.CNC_LEFT,
			{
				{"CNC_" .. side[2] .. "_Center", "CNC_" .. side[2] .. "_Bottom", "CNC_" .. side[2] .. "_Right"},
				{sx_l = 0, sy_l = 0, sz_l = 0, sh = 0, sw = 0},
			},
		}
	end
end

if CUSTOM_COCKPIT and DISPLAY_ON.WACS then
	local WACS_WINDOWS = {
		{"WACS_LEFT_CENTER",   "WACS_LEFT_BOTTOM",   "WACS_LEFT_RIGHT"},
		{"WACS_MIDDLE_CENTER", "WACS_MIDDLE_BOTTOM", "WACS_MIDDLE_RIGHT"},
		{"WACS_RIGHT_CENTER",  "WACS_RIGHT_BOTTOM",  "WACS_RIGHT_RIGHT"},
		{"WAP_QUEUE_CENTER",   "WAP_QUEUE_BOTTOM",   "WAP_QUEUE_RIGHT"},   -- 4: cue display
	}
	for i, connectors in ipairs(WACS_WINDOWS) do
		indicators[#indicators + 1] = {
			"ccIndicator",
			LockOn_Options.script_path .. "WACS/indicator/init_wacs_" .. i .. ".lua",
			devices.WACS,
			{
				connectors,
				{sx_l = 0, sy_l = 0, sz_l = 0, sh = 0, sw = 0},
			},
		}
	end
end

local HUD_PILOT_CONNECTORS = {"HUD_LEFT_Center", "HUD_LEFT_Bottom", "HUD_LEFT_Right"}
if CUSTOM_COCKPIT and DISPLAY_ON.HUD then
	indicators[#indicators + 1] = {
		"ccIndicator",
		LockOn_Options.script_path .. "HUD/indicator/init_hud_pilot.lua",
		devices.HUD,
		{
			HUD_PILOT_CONNECTORS,
			{sx_l = 0, sy_l = 0, sz_l = 0, sh = 0, sw = 0},
		},
	}
end

local HUD_COPILOT_CONNECTORS = HUD_PILOT_CONNECTORS
if CUSTOM_COCKPIT and DISPLAY_ON.HUD and DISPLAY_ON.HUD_CP then
	indicators[#indicators + 1] = {
		"ccIndicator",
		LockOn_Options.script_path .. "HUD/indicator/init_hud_copilot.lua",
		devices.HUD,
		{
			HUD_COPILOT_CONNECTORS,
			{sx_l = 0, sy_l = 0, sz_l = 0, sh = 0, sw = 0},
		},
	}
end

if CUSTOM_COCKPIT and DISPLAY_ON.READOUTS then
	indicators[#indicators + 1] = {
		"ccIndicator",
		LockOn_Options.script_path .. "Readouts/indicator/init_apu_readout.lua",
		devices.ELEC_SYSTEM,
		{
			{"READOUT_APU_CENTER", "READOUT_APU_BOTTOM", "READOUT_APU_RIGHT"},
			{sx_l = 0, sy_l = 0, sz_l = 0, sh = 0, sw = 0},
		},
	}
end

if CUSTOM_COCKPIT and DISPLAY_ON.MCD then
	for n = 1, 4 do
		indicators[#indicators + 1] = {
			"ccIndicator",
			LockOn_Options.script_path .. "MCD/indicator/init_mcd_" .. n .. ".lua",
			devices.MCD_1,
			{
				{"MCD_SCREEN_" .. n .. "_CENTER", "MCD_SCREEN_" .. n .. "_BOTTOM", "MCD_SCREEN_" .. n .. "_RIGHT"},
				{sx_l = 0, sy_l = 0, sz_l = 0, sh = 0, sw = 0},
			},
		}
	end
end

if CUSTOM_COCKPIT and DISPLAY_ON.MWS then
	indicators[#indicators + 1] = {
		"ccIndicator",
		LockOn_Options.script_path .. "MWS/indicator/init_mws.lua",
		devices.MWS,
		{
			{"RWR_Center", "RWR_Bottom", "RWR_Right"},
			{sx_l = 0, sy_l = 0, sz_l = 0, sh = 0, sw = 0},
		},
	}
end

if CUSTOM_COCKPIT and DISPLAY_ON.CMDS then
	indicators[#indicators + 1] = {
		"ccIndicator",
		LockOn_Options.script_path .. "CMDS/indicator/init_cmds.lua",
		devices.CMDS,
		{
			{"CMDS_CENTER", "CMDS_BOTTOM", "CMDS_RIGHT"},
			{sx_l = 0, sy_l = 0, sz_l = 0, sh = 0, sw = 0},
		},
	}
end

if CUSTOM_COCKPIT and DISPLAY_ON.LDG_ALT then
	indicators[#indicators + 1] = {
		"ccIndicator",
		LockOn_Options.script_path .. "Readouts/indicator/init_ldg_alt_readout.lua",
		devices.PRESSURIZATION,
		{
			{"READOUT_LDG_ALTFT_CENTER", "READOUT_LDG_ALTFT_BOTTOM", "READOUT_LDG_ALTFT_RIGHT"},
			{sx_l = 0, sy_l = 0, sz_l = 0, sh = 0, sw = 0},
		},
	}
end

if CUSTOM_COCKPIT and DISPLAY_ON.READOUTS then
	indicators[#indicators + 1] = {
		"ccIndicator",
		LockOn_Options.script_path .. "ESD/indicator/init_esd.lua",
		devices.ENGINE_CONTROLS,
		{
			{"ESD_Center", "ESD_Bottom", "ESD_Right"},
			{sx_l = 0, sy_l = 0, sz_l = 0, sh = 0, sw = 0},
		},
	}
end

if CUSTOM_COCKPIT and DISPLAY_ON.READOUTS then
	indicators[#indicators + 1] = {
		"ccIndicator",
		LockOn_Options.script_path .. "Readouts/indicator/init_air_readout.lua",
		devices.AIR_SYSTEM,
		{
			{"READOUT_AIR_SYSTEM_CENTER", "READOUT_AIR_SYSTEM_BOTTOM", "READOUT_AIR_SYSTEM_RIGHT"},
			{sx_l = 0, sy_l = 0, sz_l = 0, sh = 0, sw = 0},
		},
	}
end

if CUSTOM_COCKPIT and DISPLAY_ON.READOUTS then
	indicators[#indicators + 1] = {
		"ccIndicator",
		LockOn_Options.script_path .. "Readouts/indicator/init_hyd_readout.lua",
		devices.HYD_SYSTEM,
		{
			{"READOUT_HYD_SYSTEM_CENTER", "READOUT_HYD_SYSTEM_BOTTOM", "READOUT_HYD_SYSTEM_RIGHT"},
			{sx_l = 0, sy_l = 0, sz_l = 0, sh = 0, sw = 0},
		},
	}
end

if CUSTOM_COCKPIT and DISPLAY_ON.READOUTS then
	indicators[#indicators + 1] = {
		"ccIndicator",
		LockOn_Options.script_path .. "Readouts/indicator/init_fuel_readout.lua",
		devices.ELEC_SYSTEM,
		{
			{"READOUT_FUEL_CENTER", "READOUT_FUEL_BOTTOM", "READOUT_FUEL_RIGHT"},
			{sx_l = 0, sy_l = 0, sz_l = 0, sh = 0, sw = 0},
		},
	}
end

if CUSTOM_COCKPIT and DISPLAY_ON.READOUTS and DISPLAY_ON.TOTAL_FUEL then
	indicators[#indicators + 1] = {
		"ccIndicator",
		LockOn_Options.script_path .. "Readouts/indicator/init_total_fuel_readout.lua",
		devices.ELEC_SYSTEM,
		{
			{"READOUT_FUEL_TOTAL_CENTER", "READOUT_FUEL_TOTAL_BOTTOM", "READOUT_FUEL_TOTAL_RIGHT"},
			{sx_l = 0, sy_l = 0, sz_l = 0, sh = 0, sw = 0},
		},
	}
end

if CUSTOM_COCKPIT and DISPLAY_ON.READOUTS and DISPLAY_ON.AFCS_PANEL then
	indicators[#indicators + 1] = {
		"ccIndicator",
		LockOn_Options.script_path .. "Readouts/indicator/init_afcs_readout.lua",
		devices.ELEC_SYSTEM,
		{
			{"READOUT_AUTOPILOT_PANEL_CENTER", "READOUT_AUTOPILOT_PANEL_BOTTOM", "READOUT_AUTOPILOT_PANEL_RIGHT"},
			{sx_l = 0, sy_l = 0, sz_l = 0, sh = 0, sw = 0},
		},
	}
end

indicators = indicators or {}
indicators[#indicators + 1] = {
	"ccIndicator",
	LockOn_Options.script_path .. "Paper/indicator/init_paper_overlay.lua",
}

if CUSTOM_COCKPIT and DISPLAY_ON.LM then
	for _, d in ipairs({
		{"LM/indicator/init_lm_annunciators.lua", "DISPLAY_LM_FWD_CONTR_Annunciators"},
		{"LM/indicator/init_lm_ads_locks.lua",    "DISPLAY_LM_FWD_CONTR_ADS_Lock_Status"},
		{"LM/indicator/init_lm_pallet_pos.lua",   "DISPLAY_LM_FWD_CONTR_Logistic_Pallet_Pos"},
		{"LM/indicator/init_lm_bit.lua",          "DISPLAY_LM_BITPANEL"},
	}) do
		indicators[#indicators + 1] = {
			"ccIndicator",
			LockOn_Options.script_path .. d[1],
			devices.LOADMASTER,
			{
				{d[2] .. "_CENTER", d[2] .. "_BOTTOM", d[2] .. "_RIGHT"},
				{sx_l = 0, sy_l = 0, sz_l = 0, sh = 0, sw = 0},
			},
		}
	end
end
