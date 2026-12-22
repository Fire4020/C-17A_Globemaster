-- Engine start switches + APU bleed air (device ENGINE_CONTROLS)
dofile(LockOn_Options.script_path .. "devices.lua")
dofile(LockOn_Options.script_path .. "command_defs.lua")

local dev = GetSelf()
local DT  = 0.1
make_default_activity(DT)
local crew = dofile(LockOn_Options.script_path .. "Systems/crew_share.lua")

local VALVE_TIME = 1.5     -- s for the bleed valve to travel

local P = get_param_handle
local CMD_START = {}
for n = 1, 4 do
	CMD_START[device_commands["Button_" .. (33 + n)]] = n          -- Button_34..37
	dev:listen_command(device_commands["Button_" .. (33 + n)])
end
local CMD_BLEED = device_commands.Button_38
dev:listen_command(CMD_BLEED)

local CMD_REV_TOGGLE = device_commands.Button_118
local CMD_REV_DEPLOY = device_commands.Button_119
local CMD_REV_STOW   = device_commands.Button_120
dev:listen_command(CMD_REV_TOGGLE); dev:listen_command(CMD_REV_DEPLOY); dev:listen_command(CMD_REV_STOW)
local p_rev_cmd = get_param_handle("REV_CMD")
local rev_cmd = false

local POP_OUT_N2 = 51
local p_start, p_starter, p_sw_out, p_n2_start = {}, {}, {}, {}
local engaged = {false, false, false, false}
for n = 1, 4 do
	p_start[n]   = P("SW_ENG_START_" .. n)
	p_starter[n] = P("ENG_STARTER_" .. n)
	p_sw_out[n]  = P("ENG_START_SW_" .. n)
	p_n2_start[n] = P("ENG_N2_" .. n)
end
local p_bleed_sw, p_flow, p_disag = P("SW_APU_BLEED"), P("APU_BLEED_FLOW"), P("APU_BLEED_DISAG")
local p_active = P("ENGINE_CONTROLS_ACTIVE")
local p_batt, p_dc, p_apu_rpm = P("BATTERY_ON"), P("DC_POWER"), P("APU_RPM")
local function solenoid_power() return p_batt:get() > 0.5 or p_dc:get() > 0.5 end

-- engine oil + fuel used
local KG_TO_LB = 2.204623
local OIL_AMBIENT_C = 15
local OIL_QTY_FULL  = 20
local p_n2, p_ff = {}, {}
local p_oil_p, p_oil_t, p_oil_q, p_oil_ps, p_oil_ts, p_oil_qs, p_fused = {}, {}, {}, {}, {}, {}, {}
for n = 1, 4 do
	p_n2[n] = P("ENG_N2_" .. n);            p_ff[n] = P("ENG_FF_" .. n)
	p_oil_p[n] = P("ENG_OIL_PRESS_" .. n);  p_oil_ps[n] = P("ENG_OIL_PRESS_ST_" .. n)
	p_oil_t[n] = P("ENG_OIL_TEMP_" .. n);   p_oil_ts[n] = P("ENG_OIL_TEMP_ST_" .. n)
	p_oil_q[n] = P("ENG_OIL_QTY_" .. n);    p_oil_qs[n] = P("ENG_OIL_QTY_ST_" .. n)
	p_fused[n] = P("ENG_FUEL_USED_" .. n)
end
local p_left_ac, p_ac = P("LEFT_AC_BUS"), P("AC_POWER")
local oil_t = {OIL_AMBIENT_C, OIL_AMBIENT_C, OIL_AMBIENT_C, OIL_AMBIENT_C}
local p_dmg, p_seized, p_oil_abn, p_rpm_abn, p_stab = {}, {}, {}, {}, {}
for n = 1, 4 do
	p_dmg[n] = P("DMG_ENG_" .. n);          p_seized[n] = P("ENG_SEIZED_" .. n)
	p_oil_abn[n] = P("ENG_OIL_ABN_" .. n);  p_rpm_abn[n] = P("ENG_RPM_ABN_" .. n);  p_stab[n] = P("ENG_STAB_" .. n)
end
local oil_lost, dry_t = {0, 0, 0, 0}, {0, 0, 0, 0}
local p_leak = {P("ENG_OIL_LEAK_1"), P("ENG_OIL_LEAK_2"), P("ENG_OIL_LEAK_3"), P("ENG_OIL_LEAK_4")}
local p_fire = {P("ENG_FIRE_1"), P("ENG_FIRE_2"), P("ENG_FIRE_3"), P("ENG_FIRE_4")}
local p_n1 = {}
local p_n1d, p_n1s, p_n2d, p_n2s, p_egt, p_egts, p_ffpph = {}, {}, {}, {}, {}, {}, {}
local p_ffk, p_ffr = {}, {}
for n = 1, 4 do
	p_n1[n]  = P("ENG_N1_" .. n)
	p_n1s[n] = P("ENG_N1_ST_" .. n);  p_n2s[n] = P("ENG_N2_ST_" .. n)
	p_egt[n] = P("ENG_EGT_" .. n);    p_egts[n] = P("ENG_EGT_ST_" .. n)
	p_ffpph[n] = P("ENG_FF_PPH_" .. n)
	p_ffk[n] = P("ENG_FF_K_" .. n);   p_ffr[n] = P("ENG_FF_R_" .. n)
end
local p_epr_limit, p_epr_rating = P("EPR_LIMIT"), P("EPR_RATING")
local p_esd_pwr, p_esd_sel, p_esd_mode = P("ESD_POWER"), P("ESD_SEL"), P("ESD_MODE")
local CMD_ESD_KNOB = device_commands.Button_112
dev:listen_command(CMD_ESD_KNOB)
local CMD_MODE = {}
for i = 1, 5 do
	CMD_MODE[device_commands["Button_" .. (112 + i)]] = i
	dev:listen_command(device_commands["Button_" .. (112 + i)])
end
local RATING = {1.62, 1.55, 1.47, 1.35, 1.47}
local CMD_EPR_KNOB = device_commands.Button_121
dev:listen_command(CMD_EPR_KNOB)
local MAN_MIN, MAN_MAX, MAN_STEP = 0.90, 1.80, 0.01   -- EPR tape range 0.9-1.8
local p_rtg_show = P("EPR_RTG_LINE_SHOW")
local p_rev_state = {P("REV_STATE_1"), P("REV_STATE_2"), P("REV_STATE_3"), P("REV_STATE_4")}
local p_rev_dis = {P("REV_DISAG_1"), P("REV_DISAG_2"), P("REV_DISAG_3"), P("REV_DISAG_4")}
local rev_dis_t = {0, 0, 0, 0}
local REV_DISAG_DEPLOY_S, REV_DISAG_STOW_S = 10, 15
local p_rating_frac = P("ENG_RATING_FRAC")
local function frac_of_epr(epr) return math.min(1, math.max(0, (epr - 1.02) / 0.60)) ^ (1 / 1.4) end
local MAX_ENV_FT, MAX_ENV_MACH = 17000, 0.45
local LIMIT_PER_MACH, LIMIT_PER_DEGC = 0.08, 0.004
local p_oat, p_oat_man = P("TOLD_OAT"), P("TOLD_IN_OAT_MAN")       -- the EFM's outside air temperature (degC)
local function air()
	local mach, alt_ft = 0, 0
	pcall(function()
		local s = get_base_data()
		mach = s.getMachNumber() or 0
		alt_ft = (s.getBarometricAltitude() or 0) * 3.28084
	end)
	return mach, alt_ft
end
local function limit_of(mode)
	local mach, alt_ft = air()
	if mode == 1 and (alt_ft > MAX_ENV_FT or mach > MAX_ENV_MACH) then mode = 2 end
	local lim = RATING[mode] - LIMIT_PER_MACH * math.max(0, mach)
	if p_oat_man:get() < 0.5 then
		local flat_c = 31 - 1.98 * math.max(0, alt_ft) / 1000
		local oat = p_oat:get()
		if oat ~= 0 and oat > flat_c then lim = lim - LIMIT_PER_DEGC * (oat - flat_c) end
	end
	return math.max(1.10, lim), mode
end
local MAX_TIME_S = 300
local MAX_OVER_S = 900      -- then counts up (OVER) to 15 minutes
local max_left = MAX_TIME_S
local p_max_act, p_max_out, p_max_min, p_max_sec = P("MAX_TIME_ACT"), P("MAX_TIME_OUT"), P("MAX_TIME_MIN"), P("MAX_TIME_SEC")
local p_max_show = P("MAX_TIME_SHOW")
local p_epr_now = {P("EPR_1"), P("EPR_2"), P("EPR_3"), P("EPR_4")}
local esd_knob, esd_mode, esd_synced = -1, 3, false
local egt = {OIL_AMBIENT_C, OIL_AMBIENT_C, OIL_AMBIENT_C, OIL_AMBIENT_C}
local EGT_IDLE, EGT_MAX = 420, 615
local fused = {0, 0, 0, 0}

local EGT_REM_S = 299
local EX = {over = {0, 0, 0, 0},
	start = {}, st = {}, min = {}, sec = {},
	max = P("EGT_MAX"), max_st = P("EGT_MAX_ST"),
	t_st = P("EGT_TIME_ST"), t_min = P("EGT_TIME_MIN"), t_sec = P("EGT_TIME_SEC"),
	n1_show = P("ENG_N1_SHOW"), eec = {P("EEC_MODE_1"), P("EEC_MODE_2"), P("EEC_MODE_3"), P("EEC_MODE_4")}}
for n = 1, 4 do
	EX.start[n] = P("ENG_START_" .. n)
	EX.st[n], EX.min[n], EX.sec[n] = P("EGT_TIME_ST_" .. n), P("EGT_TIME_MIN_" .. n), P("EGT_TIME_SEC_" .. n)
end
function EX.timer(t)
	if t <= 0 then return 0, 0, 0 end
	local shown = (t <= EGT_REM_S) and (EGT_REM_S - t) or (t - EGT_REM_S)
	local st = (t <= EGT_REM_S) and 1 or ((t - EGT_REM_S < 300) and 2 or 3)
	return st, math.floor(shown / 60), math.floor(shown % 60)
end

local function update_oil()
	local hot, hot_st, hot_t = 0, 0, 0
	for n = 1, 4 do
		local n2 = math.max(0, p_n2[n]:get())
		local press = math.min(250, n2 * 1.6)
		local t_target = (n2 > 50) and (20 + n2 * 0.9) or OIL_AMBIENT_C
		local dmg = p_dmg[n]:get()
		local hurt = math.min(1, math.max(0, (dmg - 0.2) / 0.6))
		local leak = math.max((dmg > 0.3) and math.min(1, (dmg - 0.3) / 0.5) * 6 or 0, p_leak[n]:get())
		if dmg <= 0 and leak <= 0 then
			oil_lost[n], dry_t[n] = 0, 0
			p_seized[n]:set(0)
		elseif leak > 0 and n2 > 20 then
			oil_lost[n] = math.min(OIL_QTY_FULL, oil_lost[n] + leak / 60 * DT)
		end
		local oil_left = math.max(0, OIL_QTY_FULL - ((n2 > 50) and 1.5 or 0) - oil_lost[n])
		local starved = 1 - math.min(1, oil_left / 4)
		press = press * (1 - starved)
		if n2 > 50 then t_target = t_target + 60 * starved + 40 * hurt end
		if oil_left <= 0.05 and n2 > 50 then
			dry_t[n] = dry_t[n] + DT
			if dry_t[n] > 30 then p_seized[n]:set(1) end
		end
		local tau = (t_target > oil_t[n]) and 120 or 600
		oil_t[n] = oil_t[n] + (t_target - oil_t[n]) * math.min(1, DT / tau)
		local qty = oil_left
		p_oil_p[n]:set(press)
		p_oil_ps[n]:set((n2 > 50 and press < 70) and 2 or 0)
		p_oil_t[n]:set(oil_t[n])
		p_oil_ts[n]:set(oil_t[n] > 177 and 2 or ((oil_t[n] > 163 or (n2 > 50 and oil_t[n] < 39)) and 1 or 0))
		p_oil_q[n]:set(qty)
		p_oil_qs[n]:set(qty < 4 and 1 or 0)
		p_oil_abn[n]:set((qty < 4 or oil_t[n] > 177) and 1 or 0)
		p_rpm_abn[n]:set((dmg >= 0.2 and n2 > 50) and 1 or 0)
		p_stab[n]:set((dmg >= 0.4 and n2 > 50) and 1 or 0)
		-- engine page
		local n1 = math.max(0, p_n1[n]:get())
		local running = n2 > 50
		local starting = n2 > 1 and not running
		p_n1s[n]:set(n1 > 100.5 and 2 or ((starting and n1 <= 15) and 1 or 0))
		p_n2s[n]:set(n2 > 100 and 2 or ((starting and n2 < 54) and 1 or 0))
		local e_target = running and (EGT_IDLE + (EGT_MAX - EGT_IDLE) * math.max(0, (n2 - 60) / 40) + 90 * hurt)
		                 or OIL_AMBIENT_C
		if p_fire[n]:get() > 0.5 then e_target = math.max(e_target, 300) + 200 end
		local e_tau = (e_target > egt[n]) and 3 or 40
		egt[n] = egt[n] + (e_target - egt[n]) * math.min(1, DT / e_tau)
		p_egt[n]:set(egt[n])
		local egt_max = starting and 495 or 655
		local e_st = egt[n] >= egt_max and 2 or (egt[n] > 625 and 1 or 0)
		p_egts[n]:set(e_st)
		EX.start[n]:set(starting and 1 or 0)
		EX.over[n] = (e_st > 0) and (EX.over[n] + DT) or 0
		do
			local st, m, sec = EX.timer(EX.over[n])
			EX.st[n]:set(st); EX.min[n]:set(m); EX.sec[n]:set(sec)
		end
		if e_st > 0 then
			hot = math.max(hot, egt[n]); hot_st = math.max(hot_st, e_st); hot_t = math.max(hot_t, EX.over[n])
		end
		local pph = math.floor(math.max(0, p_ff[n]:get()) * KG_TO_LB / 10 + 0.5) * 10
		p_ffpph[n]:set(pph)
		p_ffk[n]:set(math.floor(pph / 1000))      -- MFD: thousands (big digits)
		p_ffr[n]:set(pph % 1000)                  --      last three digits (small)
		fused[n] = fused[n] + math.max(0, p_ff[n]:get()) / 3600 * DT * KG_TO_LB   -- ENG_FF in kg/h
		p_fused[n]:set(math.floor(fused[n] + 0.5))
	end
	do                                               -- the NORMAL format's MAX EGT and timer
		EX.max:set(hot); EX.max_st:set(hot_st)
		local st, m, sec = EX.timer(hot_t)
		EX.t_st:set(st); EX.t_min:set(m); EX.t_sec:set(sec)
	end
	p_esd_pwr:set((esd_knob >= 0 and (p_batt:get() > 0.5 or p_dc:get() > 0.5)) and 1 or 0)
	p_esd_sel:set(esd_knob == 1 and 2 or 1)
	p_esd_mode:set(esd_mode)
	local limit, eff_mode = limit_of((esd_mode == 5) and 1 or esd_mode)
	local rating = (esd_mode == 5) and RATING[5] or limit
	p_epr_rating:set(rating)
	p_epr_limit:set(limit)
	p_rating_frac:set(frac_of_epr(limit))
	local rev = false
	for k = 1, 4 do if p_rev_state[k]:get() > 0.5 then rev = true end end
	p_rtg_show:set((rating < limit - 0.005 and not rev) and 1 or 0)
	do
		local n1 = false
		for k = 1, 4 do
			if p_rev_state[k]:get() > 1.5 or math.floor(EX.eec[k]:get() + 0.5) == 1 then n1 = true end
		end
		EX.n1_show:set(n1 and 1 or 0)
	end
	-- MAX thrust time
	local above_int = false
	local int_now = limit_of(2)
	for k = 1, 4 do if p_epr_now[k]:get() > int_now + 0.005 then above_int = true end end
	if esd_mode ~= 1 then max_left = MAX_TIME_S
	elseif above_int and max_left > -MAX_OVER_S then max_left = math.max(-MAX_OVER_S, max_left - DT) end
	local act = esd_mode == 1 and above_int and max_left > 0
	local over = esd_mode == 1 and max_left <= 0
	local shown = math.abs(max_left)
	p_max_act:set(act and 1 or 0)
	p_max_out:set(over and 1 or 0)
	p_max_show:set((act or over) and 1 or 0)
	p_max_min:set(math.floor(shown / 60))
	p_max_sec:set(math.floor(shown % 60))
end

local bleed_on = false
local valve_t  = 0         -- time left in valve travel
local valve_open = false
                           -- position at the end of its travel (SW_APU_BLEED follows this)

-- ENGINE IGNITION selector (TO 1C-17A-1 para 1-115): A / OFF / B / A & B
local IGN_ARG = {0, 0.35, 0.65, 1}
local IGN_OFF = 2
local ign     = IGN_OFF
local CMD_IGN = device_commands.Button_122
dev:listen_command(CMD_IGN)
local p_ign = P("ENG_IGN_SEL")
local ign_snap = true

function SetCommand(command, value)
	crew.touch()
	if command == CMD_IGN then
		local best, d = ign, 10
		for i, a in ipairs(IGN_ARG) do
			if math.abs(value - a) < d then best, d = i, math.abs(value - a) end
		end
		ign = best
		if d > 0.001 then ign_snap = true end
		return
	end
	local n = CMD_START[command]
	if n then
		if value > 0 then                                  -- press (release ignored)
			if engaged[n] then
				engaged[n] = false
				p_start[n]:set(-1)
			elseif solenoid_power() and ign ~= IGN_OFF and p_n2_start[n]:get() < POP_OUT_N2 then
				engaged[n] = true                          -- push in: held by the solenoid
				p_start[n]:set(1)
			end
			p_sw_out[n]:set(engaged[n] and 1 or 0)
		end
	elseif command == CMD_ESD_KNOB then                  -- the click animates the arg; follow it
		esd_knob = math.max(-1, math.min(1, math.floor(value + 0.5)))
	elseif command == CMD_EPR_KNOB then                  -- EPR RTG knob: only in MAN
		if esd_mode == 5 and value ~= 0 then
			local v = RATING[5] + (value > 0 and MAN_STEP or -MAN_STEP)
			RATING[5] = math.max(MAN_MIN, math.min(MAN_MAX, math.floor(v * 100 + 0.5) / 100))
		end
	elseif CMD_MODE[command] and value > 0 then
		if CMD_MODE[command] ~= esd_mode then max_left = MAX_TIME_S end
		esd_mode = CMD_MODE[command]
	elseif command == CMD_BLEED and value > 0 then
		bleed_on = not bleed_on
		valve_t = VALVE_TIME
	elseif command == CMD_REV_TOGGLE and value > 0 then
		rev_cmd = not rev_cmd; p_rev_cmd:set(rev_cmd and 1 or 0)
	elseif command == CMD_REV_DEPLOY and value > 0 then
		rev_cmd = true;  p_rev_cmd:set(1)
	elseif command == CMD_REV_STOW and value > 0 then
		rev_cmd = false; p_rev_cmd:set(0)
	end
end

crew.channel(3,
	function()
		return {eng = engaged, bleed = bleed_on, valve = valve_open, ign = ign,
		        knob = esd_knob, mode = esd_mode, man = RATING[5], rev = rev_cmd}
	end,
	function(t)
		if type(t.eng) == "table" then
			for n = 1, 4 do
				local e = t.eng[n] and true or false
				if e ~= engaged[n] then engaged[n] = e; p_sw_out[n]:set(e and 1 or 0) end
			end
		end
		if type(t.bleed) == "boolean" and type(t.valve) == "boolean" then
			bleed_on, valve_open = t.bleed, t.valve
			if valve_open == bleed_on then valve_t = 0 elseif valve_t == 0 then valve_t = VALVE_TIME end
		end
		if type(t.ign) == "number" and IGN_ARG[t.ign] and t.ign ~= ign then
			ign = t.ign
			crew.move(dev, CMD_IGN, IGN_ARG[ign])
		end
		if type(t.knob) == "number" and t.knob ~= esd_knob then
			esd_knob = math.max(-1, math.min(1, math.floor(t.knob + 0.5)))
			crew.move(dev, CMD_ESD_KNOB, esd_knob)
		end
		if type(t.mode) == "number" and CMD_MODE and t.mode >= 1 and t.mode <= 5 then esd_mode = t.mode end
		if type(t.man) == "number" then RATING[5] = math.max(MAN_MIN, math.min(MAN_MAX, t.man)) end
		if type(t.rev) == "boolean" and t.rev ~= rev_cmd then rev_cmd = t.rev; p_rev_cmd:set(rev_cmd and 1 or 0) end
	end)

function post_initialize()
	bleed_on = false
	valve_open = false
	p_bleed_sw:set(0)
	for n = 1, 4 do p_start[n]:set(0); engaged[n] = false; p_sw_out[n]:set(0) end
	p_active:set(1)
	rev_cmd = false; p_rev_cmd:set(0)
	local birth = LockOn_Options.init_conditions and LockOn_Options.init_conditions.birth_place
	esd_knob = (birth == "GROUND_HOT" or birth == "AIR_HOT") and 0 or -1
	ign = (birth == "GROUND_HOT" or birth == "AIR_HOT") and 4 or IGN_OFF
	ign_snap = true
	esd_mode = 3
end

function update()
	crew.update()
	if not esd_synced then
		esd_synced = true
		dev:performClickableAction(CMD_ESD_KNOB, esd_knob, false)
	end
	local lamp = p_batt:get() > 0.5 or p_dc:get() > 0.5
	if valve_t > 0 then
		valve_t = math.max(0, valve_t - DT)
		if valve_t == 0 then valve_open = bleed_on end   -- valve has arrived
	end
	p_bleed_sw:set(valve_open and 1 or 0)               -- the EFM gets air only once it's open
	local flowing = bleed_on and valve_t == 0   -- valve open: follows the switch only
	local disag   = valve_t > 0                 -- only while the valve is travelling
	p_flow:set((lamp and flowing) and 1 or 0)
	p_disag:set((lamp and disag) and 1 or 0)
	-- THRST REV DISAG
	for n = 1, 4 do
		local st = p_rev_state[n]:get()
		local off = (rev_cmd and st < 1.5) or ((not rev_cmd) and st > 0.5)
		if p_n2[n]:get() < 50 then off = false end
		rev_dis_t[n] = off and (rev_dis_t[n] + DT) or 0
		p_rev_dis[n]:set((rev_dis_t[n] >= (rev_cmd and REV_DISAG_DEPLOY_S or REV_DISAG_STOW_S)) and 1 or 0)
	end
	for n = 1, 4 do
		if engaged[n] and (p_n2_start[n]:get() >= POP_OUT_N2 or not solenoid_power()) then
			engaged[n] = false
			p_sw_out[n]:set(0)
			if not solenoid_power() then p_start[n]:set(-1) end   -- start valve loses power too
		elseif engaged[n] and ign == IGN_OFF then              -- ignition OFF: solenoids disarmed
			engaged[n] = false
			p_sw_out[n]:set(0)
			p_start[n]:set(-1)
		end
	end
	p_ign:set(ign)
	if ign_snap then
		ign_snap = false
		dev:performClickableAction(CMD_IGN, IGN_ARG[ign], false)
	end
	update_oil()
end

need_to_be_closed = false
