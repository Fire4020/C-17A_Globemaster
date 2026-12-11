-- helpers (brain only)

-- helpers
local function status()
	local p = phase()
	if p == "COLD AND DARK" then return "status_dark"
	elseif p == "PREFLIGHT" then return ((get("APU_RPM") or 0) > 90) and "status_apu_up" or "status_no_apu"
	elseif p == "ENGINE START" then return "status_starting"
	elseif p == "PARKED" then return "status_ready_taxi"
	elseif p == "TAXI" then return "status_taxi"
	elseif p == "TAKEOFF" then return "status_takeoff"
	elseif p == "CLIMB" then return "status_climb"
	elseif p == "CRUISE" then return "status_cruise"
	elseif p == "DESCENT" then return "status_descent"
	elseif p == "APPROACH" then return ((get("GEAR") or 0) > 0.9) and "status_approach" or "status_no_gear"
	elseif p == "ROLLOUT" then return "status_rollout" end
	return "online"
end

-- the wheel
page "MAIN MENU" {
	item "STATUS"     { icon = "info",      select = status },
	item "CHECKLISTS" { icon = "checklist", page = "CHECKLISTS" },
	item "LIGHTS"     { icon = "bulb",      page = "LIGHTS" },
	item "RADIOS"     { icon = "radio" },
	item "NAV"        { icon = "compass",   page = "NAV" },
	item "CARGO"      { icon = "cargo",   page = "CARGO" },
	item "ENGINES"    { icon = "engine",    select = "engines_report",
	                    show = function() return on("BATTERY") and on("DC_POWER") end },   -- only with the battery and DC power on
	item "GROUND CREW"       { icon = "chat",   page = "GROUND" },
}

page "GROUND" {
    header = "GROUND CREW",
    title  = "Requests",
	one_of {
		item "Place Chocks"   { icon = "chat", select = "chocks_in",  show = function() return on_ground() and not on("CHOCKS") end },
		item "Remove Chocks"  { icon = "chat", select = "chocks_out", show = function() return on("CHOCKS") end },
	},
	one_of {
		item "Place Covers"   { icon = "engine", select = "covers_on",  show = function() return on_ground() and not on("COVERS") end },
		item "Remove Covers"  { icon = "engine", select = "covers_off", show = function() return on("COVERS") end },
	},
	one_of {
		item "Connect Power"    { icon = "chat", select = "extpwr_on",  show = function() return on_ground() and not on("EXT_PWR") end },
		item "Disconnect Power" { icon = "chat", select = "extpwr_off", show = function() return on("EXT_PWR") end },
	},
	back(),
}

page "CHECKLISTS" {
    title  = "Checklists",
	item "BEFORE START"   { icon = "checklist", select = "before_start" },
	item "BEFORE TAXI"    { icon = "checklist", select = "before_taxi" },
	item "BEFORE TAKEOFF" { icon = "checklist", select = "before_takeoff" },
	item "AFTER TAKEOFF"  { icon = "checklist", select = "after_takeoff" },
	item "DESCENT"        { icon = "checklist", select = "descent" },
	item "BEFORE LANDING" { icon = "checklist", select = "before_landing" },
	item "AFTER LANDING"  { icon = "checklist", select = "after_landing" },
	back(),
}

page "LIGHTS" {
    title  = "LIGHTS",
	one_of {
		item "LANDING ON"  { icon = "bulb", select = "landing_lights_on",  show = function() return lights_landing_off() end },
		item "LANDING OFF" { icon = "bulb", select = "landing_lights_off" },
	},
	one_of {
		item "TAXI ON"     { icon = "bulb", select = "taxi_lights_on",  show = function() return not lights_taxi_on() end },
		item "TAXI OFF"    { icon = "bulb", select = "taxi_lights_off" },
	},
	one_of {
		item "ANTI-COLL ON"  { icon = "bulb", select = "acol_lights_on",  show = function() return not lights_acol_on() end },
		item "ANTI-COLL OFF" { icon = "bulb", select = "acol_lights_off" },
	},
	one_of {
		item "NAV LTS ON"  { icon = "bulb", select = "nav_lights_on",  show = function() return not lights_nav_on() end },
		item "NAV LTS OFF" { icon = "bulb", select = "nav_lights_off" },
	},
	back(),
}

-- his NAV SELECT knob on the AFCS panel
page "NAV" {
    title  = "MY NAV SELECT",
	item "MSN"       { icon = "compass", select = "nav_to_msn" },
	item "VOR/ILS 1" { icon = "compass", select = "nav_to_vor" },
	item "TACAN"     { icon = "compass", select = "nav_to_tac" },
	back(),
}

page "CARGO" {
    header = "LOADMASTER",
    title  = "CARGO",
	one_of {
		item "Lower Ramp"     { icon = "cargo", select = "loadmaster_ramp_down",     show = function() return not on("RAMP") end},
		item "Raise Ramp"    { icon = "cargo",  select = "loadmaster_ramp_up",  show = function() return on("RAMP") end},
	},
	item "Rig Drop"      { icon = "cargo", select = "loadmaster_rig_drop",  show = function() return not on("LM_RIGGED") end},
	item "Secure Cargo"  { icon = "cargo", select = "loadmaster_secure" },
	back(),
}
