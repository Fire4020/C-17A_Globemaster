-- Cockpit lighting: the pilot's overhead light controls (device LIGHTS)
dofile(LockOn_Options.script_path .. "command_defs.lua")

local dev = GetSelf()
make_default_activity(0.05)
local crew = dofile(LockOn_Options.script_path .. "Systems/crew_share.lua")
local P = get_param_handle
local C = device_commands

local LIGHT_START, DIGIT_START = 0, 1
local FLOW_START = 1
local CMD = {PNL = C.Button_1, FLOW = C.Button_2, DIGIT = C.Button_3, FLOOD = C.Button_4, MODE = C.Button_5, FLOW_PWR = C.Button_6,
             DOME = C.Button_7, EPC = C.Button_8,
             WING_L = C.Button_9, WING_R = C.Button_10, NOSE_L = C.Button_11, NOSE_R = C.Button_12,
             PNL_L = C.Button_13, FLOOD_L = C.Button_14, PNL_R = C.Button_15, FLOOD_R = C.Button_16,
             G_PNL = C.Button_17, G_DIGIT = C.Button_18, G_FLOOD = C.Button_19,
             NAV = C.Button_20, ACOL = C.Button_21, TRAIL = C.Button_22, SIDE = C.Button_23,
             SLIPWAY = C.Button_24, AR_ANN = C.Button_25, LEADIN = C.Button_26, AR_FLOOD = C.Button_27,
             PED_PNL = C.Button_28, PED_DIGIT = C.Button_29}
for _, c in pairs(CMD) do dev:listen_command(c) end

local s = {pnl = LIGHT_START, flow = FLOW_START, digit = DIGIT_START, flood = LIGHT_START, mode = 0, altn = false, dome = 0, epc = false,
           wing_l = false, wing_r = false, nose_l = -1, nose_r = -1,
           pnl_l = LIGHT_START, flood_l = 0, pnl_r = LIGHT_START, flood_r = 0,
           g_pnl = LIGHT_START, g_digit = DIGIT_START, g_flood = 0,
           nav = 0, acol = 0, trail = 0, side = 0, slipway = 0, ar_ann = 0, leadin = 0, ar_flood = 0,
           ped_pnl = LIGHT_START, ped_digit = DIGIT_START}
local EXT_KNOBS = {nav = "NAV", trail = "TRAIL", side = "SIDE", slipway = "SLIPWAY", ar_ann = "AR_ANN",
                   leadin = "LEADIN", ar_flood = "AR_FLOOD"}

local p_ac4, p_batt, p_test = P("BUS_AC_4"), P("BUS_BATT"), P("WACS_TEST")
local p_ac1, p_dc4 = P("BUS_AC_1"), P("BUS_DC_4")
local p_ac_emer = P("BUS_AC_EMER")
local p_wow = P("WOW")
local p_sw = {wing_l = P("SW_LDG_WING_L"), wing_r = P("SW_LDG_WING_R"), nose_l = P("SW_LDG_NOSE_L"),
              nose_r = P("SW_LDG_NOSE_R"), acol = P("SW_ACOL"), nav = P("SW_NAV_LT")}
local o = {
	pnl = P("LIGHT_OVHD_PNL"), flow = P("LIGHT_OVHD_FLOWLINE"),
	digit = P("LIGHT_OVHD_DIGIT"), digit_step = P("LIGHT_OVHD_DIGIT_STEP"), flood_l = P("LIGHT_OVHD_FLOOD_L"), flood_r = P("LIGHT_OVHD_FLOOD_R"), flood_g = P("LIGHT_OVHD_FLOOD_NVG"),
	dome = P("LIGHT_DOME"), epc = P("LIGHT_EPC_FLOOD"),
	inst_pnl_l = P("LIGHT_INST_PNL_L"), inst_flood_l = P("LIGHT_INST_FLOOD_L"),
	inst_pnl_r = P("LIGHT_INST_PNL_R"), inst_flood_r = P("LIGHT_INST_FLOOD_R"),
	glare_pnl = P("LIGHT_GLARE_PNL"), glare_flood = P("LIGHT_GLARE_FLOOD"), glare_digit_step = P("LIGHT_GLARE_DIGIT_STEP"),
	glare_digit = P("LIGHT_GLARE_DIGIT"),
	ldg_wing_l = P("LIGHT_LDG_WING_L"), ldg_wing_r = P("LIGHT_LDG_WING_R"),
	ldg_nose_l = P("LIGHT_LDG_NOSE_L"), ldg_nose_r = P("LIGHT_LDG_NOSE_R"),
	turnoff_l = P("LIGHT_TURNOFF_L"), turnoff_r = P("LIGHT_TURNOFF_R"),
	ar_ann = P("LIGHT_AR_ANN"),
	ped_pnl = P("LIGHT_PED_PNL"), ped_digit = P("LIGHT_PED_DIGIT"), ped_digit_step = P("LIGHT_PED_DIGIT_STEP"),
	nvg = P("LIGHT_NVG_MODE"),
}

local function clamp(x) return math.max(0, math.min(1, x)) end

local EXT_ARGS = {ldg_wing_l = 1010, ldg_wing_r = 1011, ldg_nose_l = 1012, ldg_nose_r = 1013,
                  turnoff_l = 1014, turnoff_r = 1015,
                  cockpit_white = 1016, cockpit_nvg = 1017,
                  nav = 1021, beacon_upper = 1022, beacon_lower = 1023, strobe_fwd = 1024, strobe_aft = 1025,
                  form_side = 1026, form_trail = 1027, slipway = 1029, leadin = 1030, ar_flood = 1031}
local BEACON_T, BEACON_ON = 20, 5
local STROBE_T, FLASH = 24, 2
local tick = 0
local FLOOD_SPILL = 0.5      -- ESTIMATE
local NOSE_TAXI = 0.4
local ext_drawn = {}
local function ext(name, v)
	local a = EXT_ARGS[name]
	if a and set_aircraft_draw_argument_value and ext_drawn[name] ~= v then
		set_aircraft_draw_argument_value(a, v); ext_drawn[name] = v
	end
end

function SetCommand(command, value)
	crew.touch()
	if command == CMD.PNL then s.pnl = clamp(value)
	elseif command == CMD.FLOW then s.flow = clamp(value)
	elseif command == CMD.DIGIT then s.digit = clamp(value)
	elseif command == CMD.FLOOD then s.flood = clamp(value)
	elseif command == CMD.DOME then s.dome = clamp(value)
	elseif command == CMD.MODE then s.mode = (value > 0.5) and 1 or ((value < -0.5) and -1 or 0)
	elseif command == CMD.FLOW_PWR then s.altn = value > 0.5
	elseif command == CMD.EPC then s.epc = value > 0.5
	elseif command == CMD.PNL_L then s.pnl_l = clamp(value)
	elseif command == CMD.FLOOD_L then s.flood_l = clamp(value)
	elseif command == CMD.PNL_R then s.pnl_r = clamp(value)
	elseif command == CMD.FLOOD_R then s.flood_r = clamp(value)
	elseif command == CMD.G_PNL then s.g_pnl = clamp(value)
	elseif command == CMD.G_DIGIT then s.g_digit = clamp(value)
	elseif command == CMD.G_FLOOD then s.g_flood = clamp(value)
	elseif command == CMD.WING_L then s.wing_l = value > 0.5
	elseif command == CMD.WING_R then s.wing_r = value > 0.5
	elseif command == CMD.NOSE_L then s.nose_l = (value > 0.5) and 1 or ((value < -0.5) and -1 or 0)
	elseif command == CMD.NOSE_R then s.nose_r = (value > 0.5) and 1 or ((value < -0.5) and -1 or 0)
	elseif command == CMD.ACOL then s.acol = math.floor(clamp(value) * 3 + 0.5)
	elseif command == CMD.PED_PNL then s.ped_pnl = clamp(value)
	elseif command == CMD.PED_DIGIT then s.ped_digit = clamp(value)
	else
		for k, c in pairs(EXT_KNOBS) do if command == CMD[c] then s[k] = clamp(value) end end
	end
end

local SHARE = {pnl = "PNL", flow = "FLOW", digit = "DIGIT", flood = "FLOOD", dome = "DOME", mode = "MODE", altn = "FLOW_PWR",
               epc = "EPC", pnl_l = "PNL_L", flood_l = "FLOOD_L", pnl_r = "PNL_R", flood_r = "FLOOD_R",
               g_pnl = "G_PNL", g_digit = "G_DIGIT", g_flood = "G_FLOOD", wing_l = "WING_L", wing_r = "WING_R",
               nose_l = "NOSE_L", nose_r = "NOSE_R", acol = "ACOL", ped_pnl = "PED_PNL", ped_digit = "PED_DIGIT",
               nav = "NAV", trail = "TRAIL", side = "SIDE", slipway = "SLIPWAY", ar_ann = "AR_ANN",
               leadin = "LEADIN", ar_flood = "AR_FLOOD"}
crew.channel(7,
	function() return s end,
	function(t, fresh)
		if not fresh then return end
		for k, name in pairs(SHARE) do
			local v = t[k]
			if v ~= nil and type(v) == type(s[k]) and v ~= s[k] then
				s[k] = v
				local pos = v
				if type(v) == "boolean" then pos = v and 1 or 0 elseif k == "acol" then pos = v / 3 end
				crew.move(dev, CMD[name], pos)
			end
		end
	end)

function post_initialize()
	s.pnl, s.flow, s.digit, s.flood, s.mode, s.altn, s.dome = LIGHT_START, FLOW_START, DIGIT_START, LIGHT_START, 0, false, 0
	-- put the model's knobs where the lights are
	s.pnl_l, s.flood_l, s.pnl_r, s.flood_r = LIGHT_START, 0, LIGHT_START, 0
	s.g_pnl, s.g_digit, s.g_flood = LIGHT_START, DIGIT_START, 0
	for k, c in pairs({pnl = CMD.PNL, flow = CMD.FLOW, digit = CMD.DIGIT, flood = CMD.FLOOD, dome = CMD.DOME,
	                   pnl_l = CMD.PNL_L, flood_l = CMD.FLOOD_L, pnl_r = CMD.PNL_R, flood_r = CMD.FLOOD_R,
	                   g_pnl = CMD.G_PNL, g_digit = CMD.G_DIGIT, g_flood = CMD.G_FLOOD}) do
		dev:performClickableAction(c, s[k], false)
	end
	dev:performClickableAction(CMD.MODE, 0, false)
	s.epc = false
	dev:performClickableAction(CMD.FLOW_PWR, 0, false)
	dev:performClickableAction(CMD.EPC, 0, false)
	s.wing_l, s.wing_r, s.nose_l, s.nose_r = false, false, -1, -1
	dev:performClickableAction(CMD.WING_L, 0, false); dev:performClickableAction(CMD.WING_R, 0, false)
	dev:performClickableAction(CMD.NOSE_L, -1, false); dev:performClickableAction(CMD.NOSE_R, -1, false)
	-- exterior lights: all OFF at start
	for k, c in pairs(EXT_KNOBS) do s[k] = 0; dev:performClickableAction(CMD[c], 0, false) end
	s.acol = 0; dev:performClickableAction(CMD.ACOL, 0, false)
	s.ped_pnl, s.ped_digit = LIGHT_START, DIGIT_START
	dev:performClickableAction(CMD.PED_PNL, LIGHT_START, false); dev:performClickableAction(CMD.PED_DIGIT, DIGIT_START, false)
	for k in pairs(ext_drawn) do ext_drawn[k] = nil end
end

function update()
	crew.update()
	local tstorm = (s.mode == 1)
	local pnl = 0
	if p_ac4:get() > 0.5 then pnl = tstorm and 1 or s.pnl end
	local flow = 0
	if p_batt:get() > 0.5 then
		flow = (tstorm or s.altn or p_test:get() > 0.5) and 1 or s.flow
	end
	o.pnl:set(pnl); o.flow:set(flow)
	local digit = (tstorm or p_test:get() > 0.5) and 1 or s.digit
	o.digit:set(digit)
	local step = 5
	if digit > 0.02 then step = math.max(0, math.min(4, math.floor(math.log(digit) / math.log(0.6) + 0.5))) end
	o.digit_step:set(step)
	o.nvg:set(s.mode)

	-- overhead floods
	local ac1, bl, br = p_ac1:get() > 0.5, p_batt:get() > 0.5, p_dc4:get() > 0.5
	local fl, fr, fg = 0, 0, 0
	if tstorm then
		if s.flood > 0.02 then fl = bl and 1 or 0; fr = (br and ac1) and 1 or 0 end
	elseif ac1 then
		if s.mode == -1 then fg = s.flood
		else fl = bl and s.flood or 0; fr = br and s.flood or 0 end
	end
	o.flood_l:set(fl); o.flood_r:set(fr); o.flood_g:set(fg)

	local dome = 0
	if p_ac4:get() > 0.5 then
		if tstorm then dome = 1 elseif s.mode ~= -1 then dome = s.dome end
	end
	o.dome:set(dome)

	o.epc:set((s.epc and p_ac1:get() > 0.5 and s.mode ~= -1) and 1 or 0)

	local emer, batt = p_ac_emer:get() > 0.5, p_batt:get() > 0.5
	o.inst_pnl_l:set(emer and s.pnl_l or 0)
	o.inst_pnl_r:set(emer and s.pnl_r or 0)
	o.inst_flood_l:set(batt and (tstorm and 1 or s.flood_l) or 0)
	o.inst_flood_r:set(batt and (tstorm and 1 or s.flood_r) or 0)

	local ac4_on, dc4_on = p_ac4:get() > 0.5, p_dc4:get() > 0.5
	o.glare_pnl:set(ac4_on and s.g_pnl or 0)
	local gf = 0
	if dc4_on then gf = (tstorm and s.g_flood > 0.02) and 1 or s.g_flood end
	o.glare_flood:set(gf)
	local gstep = 5
	if ac4_on and s.g_digit > 0.02 then gstep = math.max(0, math.min(4, math.floor(math.log(s.g_digit) / math.log(0.6) + 0.5))) end
	o.glare_digit_step:set(gstep)
	o.glare_digit:set((ac4_on and s.g_digit > 0.02) and (tstorm and 1 or s.g_digit) or 0)

	local ac4 = p_ac4:get() > 0.5
	local v = {
		ldg_wing_l = (s.wing_l and ac1) and 1 or 0,
		ldg_wing_r = (s.wing_r and ac4) and 1 or 0,
		ldg_nose_l = ac1 and ((s.nose_l == 1) and 1 or ((s.nose_l == 0) and NOSE_TAXI or 0)) or 0,
		ldg_nose_r = ac1 and ((s.nose_r == 1) and 1 or ((s.nose_r == 0) and NOSE_TAXI or 0)) or 0,
		turnoff_l  = (ac1 and s.nose_l == 0) and 1 or 0,
		turnoff_r  = (ac1 and s.nose_r == 0) and 1 or 0,
	}
	for k, x in pairs(v) do o[k]:set(x); ext(k, x) end
	p_sw.wing_l:set(s.wing_l and 1 or 0); p_sw.wing_r:set(s.wing_r and 1 or 0)
	p_sw.nose_l:set(s.nose_l); p_sw.nose_r:set(s.nose_r)
	p_sw.acol:set(s.acol); p_sw.nav:set(s.nav)

	local function q(x) return math.floor(clamp(x) * 20 + 0.5) / 20 end
	local floods = math.max(fl, fr, o.inst_flood_l:get(), o.inst_flood_r:get(), gf)
	ext("cockpit_white", q(math.max(dome, FLOOD_SPILL * floods, ((s.epc and ac1 and s.mode ~= -1) and 0.3 or 0))))
	ext("cockpit_nvg", q(fg))

	-- exterior lights panel
	tick = (tick + 1) % 120
	local ac4n = p_ac4:get() > 0.5
	local function on(t, start, len) return (t >= start and t < start + len) and 1 or 0 end
	local tb, ts = tick % BEACON_T, tick % STROBE_T
	local air = p_wow:get() < 0.5
	ext("nav",          ac4n and q(s.nav) or 0)
	ext("beacon_lower", (ac1 and s.acol >= 1) and on(tb, 0, BEACON_ON) or 0)
	ext("beacon_upper", (ac1 and s.acol >= 2) and on(tb, BEACON_T / 2, BEACON_ON) or 0)
	local strobes = ac1 and s.acol == 3 and air
	ext("strobe_fwd",   strobes and math.max(on(ts, 0, FLASH), on(ts, 4, FLASH)) or 0)
	ext("strobe_aft",   strobes and on(ts, STROBE_T / 2, FLASH) or 0)
	ext("form_side",    ac4n and q(s.side) or 0)
	ext("form_trail",   ac1 and q(s.trail) or 0)
	local ar = ac1 or ac4n
	o.ar_ann:set(ar and s.ar_ann or 0)
	ext("slipway",      ar and q(s.slipway) or 0)
	ext("leadin",       ar and q(s.leadin) or 0)
	ext("ar_flood",     ar and q(s.ar_flood) or 0)

	-- instrument and pedestal light panel
	o.ped_pnl:set(ac1 and s.ped_pnl or 0)
	local pd, pstep = 0, 5
	if emer and s.ped_digit > 0.02 then
		pd = tstorm and 1 or s.ped_digit
		pstep = math.max(0, math.min(4, math.floor(math.log(pd) / math.log(0.6) + 0.5)))
	end
	o.ped_digit:set(pd); o.ped_digit_step:set(pstep)
end

need_to_be_closed = false
