-- C-17A fuel system (simulated, cockpit side)
dofile(LockOn_Options.script_path .. "devices.lua")
dofile(LockOn_Options.script_path .. "command_defs.lua")

local dev = GetSelf()
local DT  = 0.2
make_default_activity(DT)

local KG_TO_LB       = 2.204623
local LB = 1 / 2.204623
local CAPACITY_MAIN_KG = {37915 * LB, 52481 * LB, 52481 * LB, 37915 * LB}
local CAPACITY_ER_KG   = {[2] = 64433 * LB / 2, [3] = 64433 * LB / 2}
local LOW_FUEL_LB      = 16000
local ER_XFER_BELOW  = 0.95
local ER_XFER_RATE   = 1.5

-- E/R transfer (TO 1C-17A-1 paras 1-208 .. 1-214, Fig 1-53 item 19)
local ER_AUTO_MIN_LB  = 13000
local ER_PUMP_DRY_LB  = 5000
local ER_TRAPPED_LB   = 2000
local ER_GRAVITY_RATE = 0.4       -- kg/s per side (estimate)
local ER_PUMPS = {
	{2, 1, "2_FWD"}, {3, 1, "3_FWD"}, {2, 2, "2_AFT"}, {3, 2, "3_AFT"},
}

local XFER_BUS      = {3, 4, 1, 2}
local ER_BUS        = {[2] = {1, 2}, [3] = {3, 4}}
local XFER_RATE     = 8.0
local XFER_MIN_LB   = {12000, 28000, 28000, 12000}   -- transfer pump uncovered below this
local AUTO_MIN_LB   = 38000
local AUTO_RATE     = 3.0
local VALVE_S       = 1.0
local DRAIN_OPEN_LB = 4000
local DRAIN_RATE    = 1.0         -- kg/s into the tank
local WING          = {1, 1, 2, 2}                   -- tank -> wing (1 left, 2 right)
local INBOARD, OUTBOARD = {2, 3}, {1, 4}             -- per wing

local cap_main, cap_er = {}, {}
for n = 1, 4 do cap_main[n] = CAPACITY_MAIN_KG[n] end
for n, c in pairs(CAPACITY_ER_KG) do cap_er[n] = c end

local main = {0, 0, 0, 0}         -- kg
local er   = {[2] = 0, [3] = 0}   -- kg

local P = get_param_handle
local p_efm, p_fuel_kg, p_batt, p_dc = P("EFM_ACTIVE"), P("FUEL_KG"), P("BATTERY_ON"), P("DC_POWER")
local p_ff = {P("ENG_FF_1"), P("ENG_FF_2"), P("ENG_FF_3"), P("ENG_FF_4")}
local p_apu_rpm = P("APU_RPM")
local p_tank_lb, p_tank_kg = {}, {}
for n = 1, 4 do
	p_tank_lb[n] = P("FUEL_TANK_" .. n .. "_LB")
	p_tank_kg[n] = P("FUEL_TANK_" .. n .. "_KG")
end
local p_er_lb   = {[2] = P("FUEL_ER_2_LB"), [3] = P("FUEL_ER_3_LB")}
local p_ro_pwr  = P("FUEL_READOUT_POWER")
local p_alive   = P("FUEL_SYS_ALIVE")
local p_total_lb, p_low = P("FUEL_TOTAL_LB"), P("FUEL_LOW")
local p_tank_cap, p_tank_rate = {}, {}
for n = 1, 4 do
	p_tank_cap[n]  = P("FUEL_TANK_" .. n .. "_CAP_KG")
	p_tank_rate[n] = P("FUEL_TANK_" .. n .. "_RATE")
end
local p_er_kg, p_er_cap, p_er_xfer = {}, {}, {}
for _, n in ipairs({2, 3}) do
	p_er_kg[n]   = P("FUEL_ER_" .. n .. "_KG")
	p_er_cap[n]  = P("FUEL_ER_" .. n .. "_CAP_KG")
	p_er_xfer[n] = P("FUEL_ER_" .. n .. "_XFER")
end
local er_pump = {[2] = {false, false}, [3] = {false, false}}
local CMD_ER, p_er_on, p_er_low, p_er_run = {}, {}, {}, {}
for i, e in ipairs(ER_PUMPS) do
	CMD_ER[device_commands["Button_" .. (39 + i)]] = e
	p_er_on[i]  = P("ER_PUMP_" .. e[3] .. "_ON")
	p_er_low[i] = P("ER_PUMP_" .. e[3] .. "_LOW")
	p_er_run[i] = P("ER_PUMP_" .. e[3] .. "_RUN")
end
local p_left_ac, p_right_ac, p_ac_any = P("LEFT_AC_BUS"), P("RIGHT_AC_BUS"), P("AC_POWER")
-- buses (Systems/electric_system.lua)
local p_gbus = {P("BUS_GEN_1"), P("BUS_GEN_2"), P("BUS_GEN_3"), P("BUS_GEN_4")}
local p_dcbus = {P("BUS_DC_1"), P("BUS_DC_2"), P("BUS_DC_3"), P("BUS_DC_4")}
local p_ac4, p_batt_bus = P("BUS_AC_4"), P("BUS_BATT")
local function gbus(n) return p_gbus[n]:get() > 0.5 end
local function dcbus(n) return p_dcbus[n]:get() > 0.5 end
local INVALID, FQC_BOOT_S = -9999, 6
local fqc = {chan = 0, t = 0}
local p_ro_tank = {P("FUEL_RO_TANK_1"), P("FUEL_RO_TANK_2"), P("FUEL_RO_TANK_3"), P("FUEL_RO_TANK_4")}
local p_ro_valid = P("FUEL_RO_VALID")
local function quantity_outputs()
	local a, b = p_batt_bus:get() > 0.5, dcbus(3)
	local chan = fqc.chan
	if chan == 1 and not a then chan = b and 2 or 0
	elseif chan == 2 and not b then chan = a and 1 or 0
	elseif chan == 0 then chan = a and 1 or (b and 2 or 0) end
	if chan ~= fqc.chan then fqc.chan = chan; fqc.t = 0 end
	fqc.t = math.min(100, fqc.t + DT)
	local valid = chan > 0 and fqc.t >= FQC_BOOT_S
	for n = 1, 4 do p_ro_tank[n]:set(valid and p_tank_lb[n]:get() or INVALID) end
	p_ro_valid:set(valid and 1 or 0)
end
-- L / R FUEL HEAVY (WAP, para 1-206): 8,000 lb between the wings
local p_heavy = {P("FUEL_HEAVY_L"), P("FUEL_HEAVY_R")}
local HEAVY_LB = 8000
-- fuel manifold switchlights and lights
local xfeed, fill, xfer_sw = {false, false, false, false}, {false, false, false, false}, {false, false, false, false}
local sep = false
local xfeed_pos, sep_pos = {0, 0, 0, 0}, 0           -- valve positions 0 closed .. 1 open
local CMD_MAN = {}                                    -- command -> {kind, tank}
local p_xfeed_flow, p_xfeed_disag, p_fill_flow, p_fill_open, p_xfer_flow, p_xfer_low = {}, {}, {}, {}, {}, {}
local p_boost = {}
for n = 1, 4 do
	CMD_MAN[device_commands["Button_" .. (43 + n)]] = {"xfeed", n}
	CMD_MAN[device_commands["Button_" .. (47 + n)]] = {"fill", n}
	CMD_MAN[device_commands["Button_" .. (51 + n)]] = {"xfer", n}
	p_xfeed_flow[n], p_xfeed_disag[n] = P("FUEL_XFEED_" .. n .. "_FLOW"), P("FUEL_XFEED_" .. n .. "_DISAG")
	p_fill_flow[n],  p_fill_open[n]   = P("FUEL_FILL_" .. n .. "_FLOW"),  P("FUEL_FILL_" .. n .. "_OPEN")
	p_xfer_flow[n],  p_xfer_low[n]    = P("FUEL_XFER_" .. n .. "_FLOW"),  P("FUEL_XFER_" .. n .. "_LOW")
	p_boost[n] = {P("PUMP_" .. n .. "_FWD_RUN"), P("PUMP_" .. n .. "_AFT_RUN")}
end
CMD_MAN[device_commands.Button_56] = {"sep", 0}
local p_sep_flow, p_sep_disag = P("FUEL_SEP_FLOW"), P("FUEL_SEP_DISAG")
local p_auto = {P("FUEL_AUTO_MGT_L"), P("FUEL_AUTO_MGT_R")}
local prev_main = nil
local rate = {0, 0, 0, 0}

local base_sensor = get_base_data and get_base_data() or nil
local function total_fuel()
	if p_efm:get() > 0.5 then return p_fuel_kg:get() end
	if base_sensor and base_sensor.getTotalFuelWeight then
		local ok, v = pcall(base_sensor.getTotalFuelWeight)
		if ok and v then return v end
	end
	return p_fuel_kg:get()
end

local function sum()
	return main[1] + main[2] + main[3] + main[4] + er[2] + er[3]
end

local function distribute(total)
	local main_cap = cap_main[1] + cap_main[2] + cap_main[3] + cap_main[4]
	local f = math.min(1, total / main_cap)
	for n = 1, 4 do main[n] = cap_main[n] * f end
	local rest = math.max(0, total - main_cap * f)
	local er_cap = cap_er[2] + cap_er[3]
	local g = math.min(1, rest / er_cap)
	er[2], er[3] = cap_er[2] * g, cap_er[3] * g
end

local DRAW_ORDER = {{1, 2, 3, 4}, {2, 1, 3, 4}, {3, 4, 2, 1}, {4, 3, 2, 1}}
local function burn_from(n, kg)
	for _, t in ipairs(DRAW_ORDER[n]) do
		if kg <= 0 then return 0 end
		local take = math.min(kg, main[t])
		main[t] = main[t] - take
		kg = kg - take
	end
	for _, t in ipairs({2, 3}) do                 -- last: straight from the ER tanks
		local take = math.min(kg, er[t])
		er[t] = er[t] - take
		kg = kg - take
	end
	return kg
end

-- do tanks a and b share a joined part of the manifold?
local function joined(a, b)
	return WING[a] == WING[b] or sep_pos > 0.99
end
local function boost_on(n)
	return p_boost[n][1]:get() > 0.5 or p_boost[n][2]:get() > 0.5
end
-- Engine feed
local man_pumping = {false, false, false, false}
local p_feed = {P("ENG_FEED_1"), P("ENG_FEED_2"), P("ENG_FEED_3"), P("ENG_FEED_4")}
local p_feed_active = P("ENG_FEED_ACTIVE")
local EMPTY_KG = 1
local function feed_state(n)
	local from = {}
	if xfeed_pos[n] > 0.99 then
		for t = 1, 4 do
			if joined(n, t) and main[t] > EMPTY_KG
			   and ((xfeed_pos[t] > 0.99 and boost_on(t)) or man_pumping[t]) then from[#from + 1] = t end
		end
	end
	if #from > 0 then return 2, from end
	if main[n] > EMPTY_KG then return boost_on(n) and 2 or 1, {n} end
	return 0, from
end
local function engine_burn(n, kg)
	if kg <= 0 then return 0 end
	local _, from = feed_state(n)
	if #from == 0 then return kg end
	local left = 0
	for _, t in ipairs(from) do
		local take = math.min(kg / #from, main[t])
		main[t] = main[t] - take
		left = left + (kg / #from - take)
	end
	return left
end
local function feed_outputs()
	for n = 1, 4 do p_feed[n]:set((feed_state(n))) end
	p_feed_active:set(1)
end

local CMD_SHUTOFF = {}
for n = 1, 4 do
	CMD_SHUTOFF[device_commands["Button_" .. (29 + n)]] = n   -- Button_30..33
	dev:listen_command(device_commands["Button_" .. (29 + n)])
end
local shutoff = {false, false, false, false}
local p_shutoff = {}
for n = 1, 4 do p_shutoff[n] = P("SW_ENG_SHUTOFF_" .. n) end
local p_shutoff_active = P("SW_ENG_SHUTOFF_ACTIVE")
local knobs_synced = false
for cmd in pairs(CMD_ER) do dev:listen_command(cmd) end
for cmd in pairs(CMD_MAN) do dev:listen_command(cmd) end

local CMD_AR, ar_command
function SetCommand(command, value)
	local n = CMD_SHUTOFF[command]
	if n then
		shutoff[n] = value > 0.5
		p_shutoff[n]:set(shutoff[n] and 1 or 0)
	end
	local e = CMD_ER[command]
	if e then er_pump[e[1]][e[2]] = value > 0.5 end
	local m = CMD_MAN[command]
	if m then
		local on = value > 0.5
		if m[1] == "xfeed" then xfeed[m[2]] = on
		elseif m[1] == "fill" then fill[m[2]] = on
		elseif m[1] == "xfer" then xfer_sw[m[2]] = on
		else sep = on end
	end
	if CMD_AR[command] then ar_command(CMD_AR[command], value) end
end

local DUMP_XFER, DUMP_BOOST = 8.0, 2.33
local DUMP_FLOAT_LB = 5000
local SCAV_S        = 60
local SCAV_PURGE_S  = 5
local ar = {
	master = {false, false}, pos = {0, 0},
	latched = false, disc = false, rise_t = 100, break_t = 0, residual = false,
	scav = false, scav_t = 0,
	cover = false, dump = false, dumped = 0, pending = {0, 0, 0, 0},
	man = false,                                 -- FUEL MGT switchlight pressed: manual
}
local auto_off = false
local dump_cut_tank, dump_cut_wing = {false, false, false, false}, {false, false}
CMD_AR = {
	[device_commands.Button_57] = "master_l", [device_commands.Button_58] = "master_r",
	[device_commands.Button_59] = "ready",    [device_commands.Button_60] = "scav",
	[device_commands.Button_61] = "cover",    [device_commands.Button_62] = "dump",
	[device_commands.Button_63] = "mgt",
}
for cmd in pairs(CMD_AR) do dev:listen_command(cmd) end
local pa = {
	wow = P("WOW"), door = P("AR_DOOR_POS"), door_sw = P("AR_DOOR_SW"), inhibit = P("AR_INHIBIT"),
	active = P("AR_PANEL_ACTIVE"), dumped = P("FUEL_DUMPED_KG"),
	ready = P("FUEL_AR_READY"), ann_ready = P("AAR_READY_LT"), ann_latched = P("AAR_LATCHED_LT"), ann_disc = P("AAR_DISC_LT"),
	m_flow = {P("FUEL_MASTER_L_FLOW"), P("FUEL_MASTER_R_FLOW")}, m_disag = {P("FUEL_MASTER_L_DISAG"), P("FUEL_MASTER_R_DISAG")},
	scav_flow = P("FUEL_SCAV_FLOW"), scav_open = P("FUEL_SCAV_OPEN"), unlocked = P("FUEL_AR_DOOR_UNLOCKED"),
	schd = {[2] = P("FUEL_TANK_2_SCHD"), [3] = P("FUEL_TANK_3_SCHD")}, mgt_schd = P("FUEL_MGT_SCHD"), mgt_man = P("FUEL_MGT_MAN"),
	dump_open = P("FUEL_DUMP_OPEN"),
}

ar_command = function(what, value)
	local on = value > 0.5
	if what == "master_l" then ar.master[1] = on
	elseif what == "master_r" then ar.master[2] = on
	elseif what == "ready" then
		if on then
			if ar.latched then ar.disc = true; ar.break_t = 3      -- disconnect
			else ar.disc = false end                               -- reset
		end
	elseif what == "scav" then
		ar.scav = on
		ar.scav_t = on and (SCAV_S + SCAV_PURGE_S + (ar.residual and 25 or 0)) or 0
	elseif what == "mgt" then ar.man = on
	elseif what == "cover" then ar.cover = on
	elseif what == "dump" then
		if on and not ar.cover then                -- guarded: put the button back out
			dev:performClickableAction(device_commands.Button_62, 0, false)
		else
			ar.dump = on
		end
	end
end

local function ar_tanks()
	local to = {}
	for n = 1, 4 do
		local side = WING[n]
		local reach = ar.pos[side] > 0.99 or (sep_pos > 0.99 and ar.pos[3 - side] > 0.99)
		if reach and fill[n] and main[n] < cap_main[n] * 0.999 then to[#to + 1] = n end
	end
	return to
end

local function ar_receive(kg)
	ar.rise_t = 0
	for _ = 1, 4 do
		local to = ar_tanks()
		if #to == 0 or kg <= 0.001 then break end
		local share = kg / #to
		for _, n in ipairs(to) do
			local part = math.min(share, cap_main[n] - main[n])
			main[n] = main[n] + part
			kg = kg - part
		end
	end
	return kg
end

local function dump_step(powered)
	local open = ar.dump and (dcbus(2) or dcbus(3))
	if not ar.dump then
		for n = 1, 4 do dump_cut_tank[n] = false; ar.pending[n] = 0 end
		dump_cut_wing[1], dump_cut_wing[2] = false, false
	end
	if open then
		for n = 1, 4 do
			if main[n] * KG_TO_LB <= DUMP_FLOAT_LB and not dump_cut_tank[n] then
				dump_cut_tank[n] = true
				dump_cut_wing[WING[n]] = true
			end
			local r = 0
			if not dump_cut_tank[n] then
				if man_pumping[n] then r = r + DUMP_XFER end
				if xfeed_pos[n] > 0.99 then
					for s = 1, 2 do if p_boost[n][s]:get() > 0.5 then r = r + DUMP_BOOST end end
				end
			end
			local kg = math.min(r * DT, math.max(0, main[n] - DUMP_FLOAT_LB * LB - ar.pending[n]))
			ar.pending[n] = ar.pending[n] + kg
			ar.dumped = ar.dumped + kg
		end
	end
	pa.dumped:set(ar.dumped)
	pa.dump_open:set((open and powered) and 1 or 0)
end

local function dump_take(kg)
	for n = 1, 4 do
		local part = math.min(ar.pending[n], main[n], kg)
		if part > 0 then
			main[n] = main[n] - part
			ar.pending[n] = ar.pending[n] - part
			kg = kg - part
		end
	end
	return kg
end

local function ar_step(powered)
	local step = DT / VALVE_S
	local any = false
	for s = 1, 2 do
		if dcbus(s == 1 and 1 or 4) then                    -- isolation valves: L DC bus 1, R DC bus 4
			ar.pos[s] = math.max(0, math.min(1, ar.pos[s] + (ar.master[s] and step or -step)))
		end
		any = any or ar.master[s]
		local moving = (ar.master[s] and ar.pos[s] < 0.99) or (not ar.master[s] and ar.pos[s] > 0.01)
		pa.m_flow[s]:set((powered and ar.master[s]) and 1 or 0)
		pa.m_disag[s]:set((powered and moving) and 1 or 0)
	end
	auto_off = any or ar.dump or ar.man
	local door = pa.door:get()
	ar.rise_t = math.min(100, ar.rise_t + DT)
	local latched = ar.rise_t < 1.5
	if ar.latched and not latched then ar.disc = true; ar.residual = true end
	ar.latched = latched
	ar.break_t = math.max(0, ar.break_t - DT)
	local can_take = powered and any and #ar_tanks() > 0
	local accept = can_take and not (ar.disc and not latched) and ar.break_t <= 0
	local ready = powered and any and door > 0.99 and not latched and not ar.disc
	pa.door_sw:set(any and 1 or 0)
	pa.inhibit:set(accept and 0 or 1)
	pa.active:set(1)
	pa.ready:set(ready and 1 or 0)
	pa.ann_ready:set(ready and 1 or 0)
	pa.ann_latched:set((powered and any and latched) and 1 or 0)
	pa.ann_disc:set((powered and any and ar.disc and not latched) and 1 or 0)
	pa.unlocked:set((powered and door > 0.02) and 1 or 0)
	-- scavenge pump
	if ar.scav then
		local runs = not any and p_ac4:get() > 0.5 and dcbus(4)
		if runs then ar.scav_t = ar.scav_t - DT end
		if ar.scav_t <= 0 then
			ar.scav = false; ar.residual = false
			dev:performClickableAction(device_commands.Button_60, 0, false)
		end
		pa.scav_flow:set(powered and 1 or 0)                           -- flow line: switch position
		pa.scav_open:set((powered and runs and ar.scav_t <= SCAV_S) and 1 or 0)   -- LOW: manifold purged
	else
		pa.scav_flow:set(0); pa.scav_open:set(0)
	end
	-- schedule lights
	local mgt = false
	for w = 1, 2 do
		local inb, outb = main[INBOARD[w]] * KG_TO_LB, main[OUTBOARD[w]] * KG_TO_LB
		local full = main[OUTBOARD[w]] >= cap_main[OUTBOARD[w]] * 0.995
		if (outb < 37700 and inb > 40400) or (full and inb < 36900) then mgt = true end
	end
	pa.mgt_schd:set((powered and mgt) and 1 or 0)
	pa.mgt_man:set((powered and ar.man) and 1 or 0)
	for _, n in ipairs({2, 3}) do
		local off = er[n] > ER_TRAPPED_LB * LB + 50 and main[n] * KG_TO_LB < ER_AUTO_MIN_LB - 1500
		pa.schd[n]:set((powered and off) and 1 or 0)
	end
end

local function manifold_step()
	local step = (p_batt_bus:get() > 0.5) and DT / VALVE_S or 0     -- valves: battery bus
	for n = 1, 4 do
		local open = xfeed[n] and not dump_cut_wing[WING[n]]
		xfeed_pos[n] = math.max(0, math.min(1, xfeed_pos[n] + (open and step or -step)))
	end
	sep_pos = math.max(0, math.min(1, sep_pos + (sep and step or -step)))
	local tank_ac = {gbus(XFER_BUS[1]), gbus(XFER_BUS[2]), gbus(XFER_BUS[3]), gbus(XFER_BUS[4])}
	local auto_pwr = gbus(1) and gbus(4)
	local pumping, pressure, fill_open = {}, {}, {}
	for n = 1, 4 do
		pumping[n] = xfer_sw[n] and tank_ac[n] and main[n] * KG_TO_LB > XFER_MIN_LB[n] and not dump_cut_tank[n]
		man_pumping[n] = pumping[n]
	end
	for n = 1, 4 do                               -- is the manifold at tank n pressurized?
		pressure[n] = false
		for t = 1, 4 do
			if joined(n, t) and (pumping[t] or (xfeed_pos[t] > 0.99 and boost_on(t))) then pressure[n] = true end
		end
		fill_open[n] = fill[n] and pressure[n] and main[n] < cap_main[n] * 0.999
	end
	for t = 1, 4 do
		if pumping[t] then
			local to = {}
			for n = 1, 4 do
				if n ~= t and fill_open[n] and joined(n, t) then to[#to + 1] = n end
			end
			local x = math.min(XFER_RATE * DT, math.max(0, main[t] - XFER_MIN_LB[t] * LB))
			for _, n in ipairs(to) do
				local part = math.min(x / #to, cap_main[n] - main[n])
				main[n] = main[n] + part
				main[t] = main[t] - part
			end
		end
	end
	for _, n in ipairs(OUTBOARD) do
		if main[n] * KG_TO_LB < DRAIN_OPEN_LB then
			local from = {}
			for t = 1, 4 do
				if t ~= n and joined(n, t) and main[t] > 50
				   and (pumping[t] or (xfeed_pos[t] > 0.99 and boost_on(t))) then from[#from + 1] = t end
			end
			for _, t in ipairs(from) do
				local part = math.min(DRAIN_RATE * DT / #from, main[t], cap_main[n] - main[n])
				main[t] = main[t] - part
				main[n] = main[n] + part
			end
		end
	end
	for w = 1, 2 do
		local inb, outb = INBOARD[w], OUTBOARD[w]
		local auto = auto_pwr and shutoff[inb] and shutoff[outb] and not sep and not auto_off
			and not (xfeed[inb] or xfeed[outb] or fill[inb] or fill[outb])
			and main[inb] * KG_TO_LB > AUTO_MIN_LB
		if auto then
			local x = math.min(AUTO_RATE * DT, cap_main[outb] - main[outb], main[inb] - AUTO_MIN_LB * LB)
			if x > 0 then main[inb] = main[inb] - x; main[outb] = main[outb] + x end
		end
		p_auto[w]:set(auto and 1 or 0)
	end
	return pumping, fill_open
end

local function manifold_lamps(powered, pumping, fill_open)
	for n = 1, 4 do                                -- manifold switchlight lamps (need DC)
		local moving = (xfeed[n] and xfeed_pos[n] < 0.99) or (not xfeed[n] and xfeed_pos[n] > 0.01)
		p_xfeed_flow[n]:set((powered and xfeed[n]) and 1 or 0)
		p_xfeed_disag[n]:set((powered and moving) and 1 or 0)
		p_fill_flow[n]:set((powered and fill[n]) and 1 or 0)
		p_fill_open[n]:set((powered and fill_open[n]) and 1 or 0)
		p_xfer_flow[n]:set((powered and xfer_sw[n]) and 1 or 0)
		p_xfer_low[n]:set((powered and xfer_sw[n] and not pumping[n]) and 1 or 0)
	end
	local sep_moving = (sep and sep_pos < 0.99) or (not sep and sep_pos > 0.01)
	p_sep_flow:set((powered and sep) and 1 or 0)
	p_sep_disag:set((powered and sep_moving) and 1 or 0)
end

local function er_step()
	local xfer = {[2] = false, [3] = false}
	local er_dry = {}
	local er_pwr = {[2] = {gbus(ER_BUS[2][1]), gbus(ER_BUS[2][2])}, [3] = {gbus(ER_BUS[3][1]), gbus(ER_BUS[3][2])}}
	for _, n in ipairs({2, 3}) do
		local main_lb = main[n] * KG_TO_LB
		er_dry[n] = main_lb <= ER_PUMP_DRY_LB
		local auto_on = shutoff[n] and main_lb > ER_AUTO_MIN_LB and not fill[n]
		local manual, running = 0, 0
		for s = 1, 2 do
			local can = er_pwr[n][s] and not er_dry[n]
			if er_pump[n][s] and can then manual = manual + 1 end
			if can and (er_pump[n][s] or auto_on) then running = running + 1 end
		end
		local auto = auto_on and running > 0
		local x = 0
		if er[n] > 0 then
			if manual > 0 and main[n] < cap_main[n] * 0.995 then
				x = ER_XFER_RATE * (running / 2) * DT
			elseif main[n] < cap_main[n] * ER_XFER_BELOW then
				if auto then
					x = ER_XFER_RATE * (running / 2) * DT
				else                                   -- gravity, down to the trapped fuel
					x = math.min(ER_GRAVITY_RATE * DT, math.max(0, er[n] - ER_TRAPPED_LB * LB))
				end
			end
			x = math.max(0, math.min(x, er[n], cap_main[n] - main[n]))
			er[n] = er[n] - x
			main[n] = main[n] + x
		end
		xfer[n] = x > 0
	end

	return xfer, er_pwr, er_dry
end

-- lamps of the E/R switchlights, the wing imbalance flags
local function er_outputs(powered, xfer, er_pwr, er_dry)
	er_outputs(powered, xfer, er_pwr, er_dry)
	local wing_l, wing_r = (main[1] + main[2] + er[2]) * KG_TO_LB, (main[3] + main[4] + er[3]) * KG_TO_LB
	p_heavy[1]:set((powered and wing_l - wing_r >= HEAVY_LB) and 1 or 0)
	p_heavy[2]:set((powered and wing_r - wing_l >= HEAVY_LB) and 1 or 0)
	p_er_lb[2]:set(math.floor(er[2] * KG_TO_LB + 0.5))
	p_er_lb[3]:set(math.floor(er[3] * KG_TO_LB + 0.5))
end

local started = false
function post_initialize()
	local birth = LockOn_Options.init_conditions and LockOn_Options.init_conditions.birth_place
	local hot = (birth == "GROUND_HOT" or birth == "AIR_HOT")
	for n = 1, 4 do
		shutoff[n] = hot
		p_shutoff[n]:set(hot and 1 or 0)
	end
	p_shutoff_active:set(1)
	distribute(total_fuel())
	started = true
end

function update()
	if not knobs_synced then
		knobs_synced = true
		for n = 1, 4 do
			dev:performClickableAction(device_commands["Button_" .. (29 + n)], shutoff[n] and 1 or 0, false)
		end
		for i, e in ipairs(ER_PUMPS) do
			dev:performClickableAction(device_commands["Button_" .. (39 + i)], er_pump[e[1]][e[2]] and 1 or 0, false)
		end
	end
	local total = total_fuel()
	if not started then distribute(total); started = true end
	local have = sum()

	local cap_all = cap_main[1] + cap_main[2] + cap_main[3] + cap_main[4] + cap_er[2] + cap_er[3]
	if total > have + 5 and have < cap_all - 1 then
		local airborne_ar = pa.wow:get() < 0.5 and (ar.pos[1] > 0.99 or ar.pos[2] > 0.99) and total - have < 400
		if airborne_ar then
			if ar_receive(total - have) > 5 then distribute(total) end
		else
			distribute(total)
		end
	elseif have > total then
		local burn = dump_take(have - total)
		local ff, ff_sum = {}, 0
		for n = 1, 4 do ff[n] = math.max(0, p_ff[n]:get()) ff_sum = ff_sum + ff[n] end
		local eng_burn = math.min(burn, ff_sum / 3600 * DT)
		if p_efm:get() < 0.5 then
			eng_burn = (p_apu_rpm:get() > 5) and 0 or burn
			ff, ff_sum = {1, 1, 1, 1}, 4
		end
		local apu_burn = burn - eng_burn
		local left = 0
		if ff_sum > 0 then
			for n = 1, 4 do left = left + engine_burn(n, eng_burn * ff[n] / ff_sum) end
		else
			apu_burn = burn
		end
		left = left + burn_from(3, apu_burn)
		if left > 0 then left = burn_from(1, left) end
		if left > 0 then distribute(sum()) end
	end

	local xfer, er_pwr, er_dry = er_step()

	local pumping, fill_open = manifold_step()
	local dc = p_batt_bus:get() > 0.5 or dcbus(3)
	dump_step(dc)
	ar_step(dc)

	if prev_main then
		for n = 1, 4 do
			local r = (prev_main[n] - main[n]) / DT * 3600
			r = math.max(-50000, math.min(50000, r))
			rate[n] = rate[n] + (r - rate[n]) * 0.3
		end
	end
	prev_main = {main[1], main[2], main[3], main[4]}

	-- outputs
	local powered = dc
	p_ro_pwr:set(powered and 1 or 0)
	for n = 1, 4 do
		p_tank_kg[n]:set(main[n])
		p_tank_lb[n]:set(math.floor(main[n] * KG_TO_LB / 100 + 0.5) * 100)
	end
	p_alive:set(1)
	local total_lb = sum() * KG_TO_LB
	p_total_lb:set(math.floor(total_lb / 100 + 0.5) * 100)
	p_low:set((powered and total_lb < LOW_FUEL_LB) and 1 or 0)
	for n = 1, 4 do
		p_tank_cap[n]:set(cap_main[n])
		p_tank_rate[n]:set(rate[n])
	end
	for _, n in ipairs({2, 3}) do
		p_er_kg[n]:set(er[n])
		p_er_cap[n]:set(cap_er[n])
		p_er_xfer[n]:set(xfer[n] and 1 or 0)
	end
	for i, e in ipairs(ER_PUMPS) do                -- switchlight lamps (need DC)
		local sel = er_pump[e[1]][e[2]]
		local run = sel and er_pwr[e[1]][e[2]] and not er_dry[e[1]]
		p_er_on[i]:set((powered and sel) and 1 or 0)
		p_er_low[i]:set((powered and sel and not run) and 1 or 0)
		p_er_run[i]:set(run and 1 or 0)
	end
	manifold_lamps(powered, pumping, fill_open)
	quantity_outputs()
	feed_outputs()
end

need_to_be_closed = false
