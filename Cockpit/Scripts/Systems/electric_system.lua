-- Battery / APU switches
dofile(LockOn_Options.script_path .. "command_defs.lua")
dofile(LockOn_Options.script_path .. "Systems/param_registry.lua")

local dev = GetSelf()

local update_time_step = 0.05
make_default_activity(update_time_step)

-- switches (written here, read by the DLL)
local sw_battery    = get_param_handle("SW_BATTERY")
local sw_apu_master = get_param_handle("SW_APU_MASTER")
local sw_apu_start  = get_param_handle("SW_APU_START")
local sw_apu_reset  = get_param_handle("SW_APU_RESET")
local sw_apu_gen    = get_param_handle("SW_APU_GEN")
local p_ac_power    = get_param_handle("AC_POWER")
-- outputs (written by the DLL, or by the fallback below)
local efm_active  = get_param_handle("EFM_ACTIVE")
local p_apu_rpm   = get_param_handle("APU_RPM")
local p_apu_light = get_param_handle("APU_RUN_LIGHT")
local p_battery   = get_param_handle("BATTERY_ON")
local p_apu_avail  = get_param_handle("APU_AVAIL_LT")
local apu_avail_t  = 0
local p_apu_in_use = get_param_handle("APU_IN_USE")
local p_emer_inuse = get_param_handle("EMER_PWR_IN_USE")   -- EMER PWR IN USE light (arg 920)
local p_xfer_pwr   = get_param_handle("XFER_BUS_POWER")
local p_sw_xfer    = get_param_handle("SW_XFER_BUSES")
local p_xfer_off   = get_param_handle("DC_XFER_BUS_OFF")   -- DC XFER BUS OFF light (arg 921)
local p_batt_off   = get_param_handle("BATT_BUS_OFF")      -- BATT BUS OFF light (arg 922)
local p_start_pos  = get_param_handle("APU_START_CTRL_POS")
local p_pwr_pos    = get_param_handle("APU_PWR_SW_POS")

local bus_tie_in = {true, true, true, true}     -- IN (normal) on every start
local p_tie_pos, p_tie_flow, p_tie_dis = {}, {}, {}
for n = 1, 4 do
	p_tie_pos[n]  = get_param_handle("BUS_TIE_" .. n .. "_POS")
	p_tie_flow[n] = get_param_handle("BUS_TIE_" .. n .. "_FLOW")
	p_tie_dis[n]  = get_param_handle("BUS_TIE_" .. n .. "_DISAG")
end
local CMD_EXT        = device_commands.Button_30
local ext_sw         = false
local ext_snap       = false
local p_ext_conn     = get_param_handle("EXT_PWR_CONNECTED")
local p_ext_avail    = get_param_handle("EXT_PWR_AVAIL")
local p_ext_in_use   = get_param_handle("EXT_PWR_IN_USE")
local p_ext_sw       = get_param_handle("SW_EXT_PWR")
local function ext_available() return p_ext_conn:get() > 0.5 end
local p_gen_bus  = {get_param_handle("GEN_BUS_1_PWR"),   get_param_handle("GEN_BUS_2_PWR"),
                    get_param_handle("GEN_BUS_3_PWR"),   get_param_handle("GEN_BUS_4_PWR")}
local p_left_ac  = get_param_handle("LEFT_AC_BUS")

local gen_sw   = {false, false, false, false}
local dc_tie_in = {true, true}                 -- L, R
local p_sw_gen = {}
for n = 1, 4 do p_sw_gen[n] = get_param_handle("SW_GEN_" .. n) end
local p_gen_online = {}
for n = 1, 4 do p_gen_online[n] = get_param_handle("ENG_GEN_ONLINE_" .. n) end
local p_apu_gen_on  = get_param_handle("APU_GEN_ONLINE")
local p_gen_active  = get_param_handle("ELEC_GEN_ACTIVE")
local p_right_ac    = get_param_handle("RIGHT_AC_BUS")
local p_left_dc     = get_param_handle("LEFT_DC_BUS")
local p_right_dc    = get_param_handle("RIGHT_DC_BUS")
local p_ac_xtie     = get_param_handle("AC_XTIE_TIED")      -- arg 962
local p_dc_xtie     = get_param_handle("DC_XTIE_TIED")      -- arg 963
local p_dc_tie_pos  = {get_param_handle("DC_TIE_L_POS"), get_param_handle("DC_TIE_R_POS")}
local p_dc_tie_flow = {get_param_handle("DC_TIE_L_FLOW"), get_param_handle("DC_TIE_R_FLOW")}   -- args 951 / 960
local p_gen_flow, p_gen_off = {}, {}
for n = 1, 4 do p_gen_flow[n] = get_param_handle("GEN_FLOW_" .. n); p_gen_off[n] = get_param_handle("GEN_OFF_" .. n) end
local CMD_GEN = {}                                         -- Button_14..17 -> generator 1-4
for n = 1, 4 do CMD_GEN[device_commands["Button_" .. (13 + n)]] = n end
local CMD_DC_TIE = {[device_commands.Button_18] = 1, [device_commands.Button_19] = 2}
local xfer_norm = false
local emerg_mode     = 0
local dc_xtie_mode   = 0
local emer_latched   = false      -- emergency relay closed by AUTO
local emer_energized = false
local EMERG_SWITCH_IN_COCKPIT = false

local battery_on, apu_master = false, false
local start_ctrl = -1
local pwr_reset  = false                        -- APU power switch held in RESET
local sync_switches = false

local RUN_DELAY  = 2.0
local START_HOLD = 3.0
local clock      = 0
local run_since  = 0
local start_ok   = false
local start_at   = 0          -- when START was pressed

local p_dc_power    = get_param_handle("DC_POWER")
local p_ro_power    = get_param_handle("APU_READOUT_POWER")
local p_ro_rpm      = get_param_handle("APU_RPM_READOUT")
local p_ro_egt      = get_param_handle("APU_EGT_READOUT")
local AMBIENT_C     = 15
local EGT_RUN       = 470       -- EGT at 100 % with no load
local EGT_START_PK  = 280
local egt, last_rpm = AMBIENT_C, 0

local PUMP_BUS = {{1, 2}, {2, 3}, {3, 4}, {4, 1}}
local pump        = {{false, false}, {false, false}, {false, false}, {false, false}}
local pump_run    = {{false, false}, {false, false}, {false, false}, {false, false}}
local p_pump_flow, p_pump_low = {}, {}
for t = 1, 4 do
	p_pump_flow[t], p_pump_low[t] = {}, {}
	for s, side in ipairs({"FWD", "AFT"}) do
		p_pump_flow[t][s] = get_param_handle("TANK_" .. t .. "_" .. side .. "_FLOW")
		p_pump_low[t][s]  = get_param_handle("TANK_" .. t .. "_" .. side .. "_LOW")
	end
end
local p_pump_sel, p_pump_run = {}, {}
for t = 1, 4 do
	p_pump_sel[t], p_pump_run[t] = {}, {}
	for s, side in ipairs({"FWD", "AFT"}) do
		p_pump_sel[t][s] = get_param_handle("PUMP_" .. t .. "_" .. side .. "_SEL")
		p_pump_run[t][s] = get_param_handle("PUMP_" .. t .. "_" .. side .. "_RUN")
	end
end
local p_pump_bus, p_pump_tank = {}, {}
for n = 1, 4 do p_pump_bus[n] = get_param_handle("BUS_GEN_" .. n); p_pump_tank[n] = get_param_handle("FUEL_TANK_" .. n .. "_KG") end
local p_fuel_alive = get_param_handle("FUEL_SYS_ALIVE")
local function update_pumps()
	local lamp = p_battery:get() > 0.5 or p_dc_power:get() > 0.5
	for t = 1, 4 do
		local empty = p_fuel_alive:get() > 0.5 and p_pump_tank[t]:get() < 5      -- nothing to pump
		for s = 1, 2 do
			local powered = p_pump_bus[PUMP_BUS[t][s]]:get() > 0.5
			local run = pump[t][s] and powered and not empty
			pump_run[t][s] = run
			p_pump_flow[t][s]:set((lamp and pump[t][s]) and 1 or 0)
			p_pump_low[t][s]:set((lamp and pump[t][s] and not run) and 1 or 0)
			p_pump_sel[t][s]:set(pump[t][s] and 1 or 0)
			p_pump_run[t][s]:set(run and 1 or 0)
		end
	end
end

local p_apu_fuelp = get_param_handle("APU_FUEL_PRESS_LOW")
local p_apu_fuel_cue = get_param_handle("APU_FUEL_LOW_CUE")
local apu_fuel_low_t = 0
local APU_FUEL_CUE_S = 120
local function update_apu_fuel()
	local lamp = p_battery:get() > 0.5 or p_dc_power:get() > 0.5
	local pressure = pump_run[3][1] or pump_run[3][2]
	local low = lamp and start_ctrl >= 0 and not pressure
	p_apu_fuelp:set(low and 1 or 0)
	apu_fuel_low_t = low and (apu_fuel_low_t + update_time_step) or 0
	p_apu_fuel_cue:set((apu_fuel_low_t >= APU_FUEL_CUE_S) and 1 or 0)
end

local FLASH_ON, FLASH_OFF, FLASH_COUNT = 0.6, 0.6, 2
local p_apu_high = get_param_handle("APU_HIGH_LIGHT")
local p_apu_hot  = get_param_handle("APU_HOT_LIGHT")
local flash_t    = nil
local function update_apu_fault_lamps(dt)
	local on = false
	if flash_t then
		flash_t = flash_t + dt
		local period = FLASH_ON + FLASH_OFF
		if flash_t >= period * FLASH_COUNT then
			flash_t = nil
		else
			on = (flash_t % period) < FLASH_ON
		end
	end
	local lamp = p_battery:get() > 0.5 or p_dc_power:get() > 0.5
	p_apu_high:set((lamp and on) and 1 or 0)
	p_apu_hot:set((lamp and on) and 1 or 0)
end

local function update_apu_readout(dt)
	local rpm = p_apu_rpm:get()
	local running = p_apu_light:get() > 0.5
	local target = AMBIENT_C
	if rpm > 3 then
		target = AMBIENT_C + EGT_RUN * rpm / 100
		if not running and rpm > last_rpm then          -- starting: hot light-off hump
			target = target + EGT_START_PK * math.sin(math.pi * math.min(rpm, 95) / 95)
		end
	end
	local tau = (target > egt) and 2.5 or 20            -- heats fast, cools slowly
	egt = egt + (target - egt) * math.min(1, dt / tau)
	last_rpm = rpm
	local powered = p_battery:get() > 0.5 or p_dc_power:get() > 0.5
	p_ro_power:set(powered and 1 or 0)
	p_ro_rpm:set(math.floor(rpm + 0.5))
	p_ro_egt:set(math.floor(egt + 0.5))
end
-- fallback state
local apu_rpm, apu_starting = 0.0, false

dev:listen_command(device_commands.Button_1)
dev:listen_command(device_commands.Button_2)
dev:listen_command(device_commands.Button_3)
dev:listen_command(device_commands.Button_4)
dev:listen_command(device_commands.Button_5)
dev:listen_command(device_commands.Button_6)
dev:listen_command(device_commands.Button_11)   -- XFER BUSES switch
dev:listen_command(device_commands.Button_28)   -- EMERG PWR switch (OFF / AUTO / ON)
dev:listen_command(device_commands.Button_29)   -- DC X TIE switch (OFF / AUTO / TIE)
dev:listen_command(device_commands.Button_12)   -- BUS TIE 1 (push on / push off)
dev:listen_command(device_commands.Button_13)   -- BUS TIE 2
dev:listen_command(device_commands.Button_30)
dev:listen_command(device_commands.Button_31)
dev:listen_command(device_commands.Button_32)   -- BUS TIE 4
for i = 20, 27 do dev:listen_command(device_commands["Button_" .. i]) end   -- tank boost pumps
for i = 14, 19 do dev:listen_command(device_commands["Button_" .. i]) end   -- GEN 1-4, DC TIE L / R

local DEBUG = false
local function note(s) if DEBUG then pcall(print_message_to_user, s) end end

local function apu_enabled()
	return start_ctrl >= 0
end

local function push_switches()
	sw_battery:set(battery_on and 1 or 0)
	sw_apu_master:set(apu_enabled() and 1 or 0)
	sw_apu_gen:set(apu_master and 1 or 0)
	p_start_pos:set(start_ctrl)
	p_pwr_pos:set(pwr_reset and -1 or (apu_master and 1 or 0))
	sw_apu_reset:set(pwr_reset and 1 or 0)
	for n = 1, 4 do p_sw_gen[n]:set(gen_sw[n] and 1 or 0) end
	p_sw_xfer:set(xfer_norm and 1 or 0)
	p_gen_active:set(1)
	for k = 1, 2 do p_dc_tie_pos[k]:set(dc_tie_in[k] and 1 or 0) end
end

function post_initialize()
	local birth = LockOn_Options.init_conditions.birth_place
	if birth == "GROUND_HOT" or birth == "AIR_HOT" then
		battery_on = true
	end
	local hot = (birth == "GROUND_HOT" or birth == "AIR_HOT")
	apu_master = hot
	start_ctrl = hot and 0 or -1
	xfer_norm  = hot
	emerg_mode, dc_xtie_mode = 0, 0            -- EMERG PWR AUTO, DC X TIE AUTO
	emer_latched   = false
	emer_energized = hot
	for t = 1, 4 do pump[t] = {hot, hot} end
	gen_sw    = {hot, hot, hot, hot}           -- generators: OFF (out) cold, ON (in) hot
	dc_tie_in = {true, true}                   -- DC TIE L / R: IN (normal)
	bus_tie_in = {true, true, true, true}      -- BUS TIE 1 - 4: IN (normal)
	ext_sw = false                             -- EXT PWR: OFF
	pwr_reset = false
	sync_switches = true
	push_switches()
end

function SetCommand(command, value)
	if command == device_commands.Button_1 then        -- battery switch
		battery_on = value > 0.5
	elseif command == device_commands.Button_2 then
		apu_master = value > 0.5
		pwr_reset = false
	elseif command == device_commands.Button_4 then
		if value < -0.5 then
			apu_master = false
			pwr_reset = true
		else
			pwr_reset = false                          -- springs back to OFF
		end
	elseif command == device_commands.Button_12 or command == device_commands.Button_13 then
		if value > 0.5 then                            -- each press toggles IN / OUT
			local n = (command == device_commands.Button_12) and 1 or 2
			bus_tie_in[n] = not bus_tie_in[n]
		end
	elseif command >= device_commands.Button_20 and command <= device_commands.Button_27 then
		local i = command - device_commands.Button_20
		local t, s = math.floor(i / 2) + 1, i % 2 + 1
		pump[t][s] = value > 0.5
	elseif command == device_commands.Button_31 or command == device_commands.Button_32 then
		bus_tie_in[(command == device_commands.Button_31) and 3 or 4] = value > 0.5
	elseif command == CMD_EXT then
		ext_sw = value > 0.5
		if ext_sw and not ext_available() then ext_sw = false; ext_snap = true end
	elseif CMD_GEN[command] then
		gen_sw[CMD_GEN[command]] = value > 0.5
	elseif CMD_DC_TIE[command] then
		dc_tie_in[CMD_DC_TIE[command]] = value > 0.5
	elseif command == device_commands.Button_11 then
		xfer_norm = value > 0.5
	elseif command == device_commands.Button_28 then
		emerg_mode = (value < -0.5) and -1 or ((value > 0.5) and 1 or 0)
		if emerg_mode < 0 then emer_latched = false end
	elseif command == device_commands.Button_29 then   -- DC X TIE switch: -1 OFF, 0 AUTO, 1 TIE
		dc_xtie_mode = (value < -0.5) and -1 or ((value > 0.5) and 1 or 0)
	elseif command == device_commands.Button_3 then    -- APU start button (press)
		if value > 0.5 then
			sw_apu_start:set(1)                        -- DLL clears it when taken
			if battery_on and apu_enabled() then apu_starting = true end
		end
	elseif command == device_commands.Button_6 then
		local was = start_ctrl
		start_ctrl = (value < -0.5) and -1 or 0
		if was < 0 and start_ctrl == 0 then run_since = clock end   -- OFF -> RUN: start the RUN timer
	elseif command == device_commands.Button_5 then
		if value > 0.5 then                            -- START pressed
			start_ok = (start_ctrl == 0) and (clock - run_since >= RUN_DELAY)
			start_at = clock
			start_ctrl = 1
		else
			if start_ctrl > 0 and start_ok and (clock - start_at >= START_HOLD) then
				start_ctrl = 0
				push_switches()                        -- master must be 1 before the start pulse
				sw_apu_start:set(1)                    -- DLL clears it when taken
				if battery_on then apu_starting = true end
				flash_t = 0                            -- HIGH / HOT lamps: start self-test flash
			end
			start_ctrl = 0
			start_ok = false
		end
	end
	push_switches()
	note(string.format("APU cmd %d = %.2f -> start ctrl %d, power sw %s", command, value, start_ctrl,
		pwr_reset and "RESET" or (apu_master and "ON" or "OFF")))
end

-- bus model
local p_batt_charge  = get_param_handle("BATTERY_CHARGE")
local BUS = {}                    -- BUS_* cockpit params, written below
local function bus_param(name) BUS[name] = BUS[name] or get_param_handle(name); return BUS[name] end
local p_emerg_mode   = get_param_handle("EMERG_PWR_MODE")
local p_dcx_mode     = get_param_handle("DC_XTIE_MODE")

local function compute_buses()
	local efm = efm_active:get() > 0.5
	local batt_ok = (not efm) or p_batt_charge:get() > 0.001
	local batt_sw = battery_on and batt_ok                 -- battery switch ON, battery not flat
	local g, n_eng, only = {}, 0, 0
	for n = 1, 4 do
		g[n] = efm and p_gen_online[n]:get() > 0.5
		if g[n] then n_eng = n_eng + 1; only = n end
	end
	local apu_gen = efm and p_apu_gen_on:get() > 0.5 or (not efm and p_ac_power:get() > 0.5)
	local ext = ext_sw and ext_available()
	local bt = {bus_tie_in[1], bus_tie_in[2], bus_tie_in[3], bus_tie_in[4]}

	-- AC generator buses
	local left_src  = apu_gen or (g[1] and bt[1]) or (g[2] and bt[2])
	local right_src = ext or (g[3] and bt[3]) or (g[4] and bt[4])
	local ac_tied   = (left_src or right_src) and (left_src ~= right_src)
	local tie = {left_src or (ac_tied and right_src), right_src or (ac_tied and left_src)}
	local gb = {}
	for n = 1, 4 do gb[n] = g[n] or (bt[n] and tie[n <= 2 and 1 or 2]) end
	if n_eng == 1 and not apu_gen and not ext then         -- Fig 1-67, first preference
		local pref = ({{1, 2}, {2, 3}, {2, 3}, {2, 4}})[only]
		gb = {false, false, false, false}
		for _, b in ipairs(pref) do gb[b] = true end
		ac_tied = (pref[1] <= 2) ~= (pref[2] <= 2)
	end
	local av_ac = {false, gb[2], gb[3], false}

	local tr, n_tr = {}, 0
	for n = 1, 4 do tr[n] = gb[n]; if tr[n] then n_tr = n_tr + 1 end end
	local xtie = (dc_xtie_mode == 1 and n_tr >= 2) or (dc_xtie_mode == 0 and n_tr == 2)
	local parent = {1, 2, 3, 4}
	local function find(a) while parent[a] ~= a do a = parent[a] end return a end
	local function join(a, b) parent[find(a)] = find(b) end
	if dc_tie_in[1] then join(1, 2) end
	if dc_tie_in[2] then join(3, 4) end
	if xtie then join(2, 3); join(1, 4) end
	local live = {}
	for n = 1, 4 do if tr[n] then live[find(n)] = true end end
	local dc = {}
	for n = 1, 4 do dc[n] = live[find(n)] == true end
	local any_dc = dc[1] or dc[2] or dc[3] or dc[4]
	local av_dc = {false, dc[2], dc[3], false}
	local batt_bus = any_dc or batt_sw

	-- emergency buses and the emergency relay
	local dc_emer_norm = dc[1] or dc[2] or dc[3] or dc[4]
	local ac_emer_norm = gb[2] or gb[3]
	if emerg_mode < 0 then emer_latched = false
	elseif emerg_mode == 0 and emer_energized and batt_sw and not (dc_emer_norm and ac_emer_norm) then
		emer_latched = true
	end
	local relay = batt_sw and (emerg_mode == 1 or (emerg_mode == 0 and emer_latched))
	if not EMERG_SWITCH_IN_COCKPIT and emerg_mode == 0 then        -- see EMERG_SWITCH_IN_COCKPIT
		relay = batt_sw and not (dc_emer_norm and ac_emer_norm)
	end
	local dc_emer = relay or (not relay and dc_emer_norm)
	local ac_emer = relay or (not relay and ac_emer_norm)
	if dc_emer or ac_emer then emer_energized = true end
	local ac_xfer = xfer_norm and (av_ac[3] or ac_emer)
	local dc_xfer = xfer_norm and (av_dc[3] or dc_emer)

	local function put(name, v) bus_param(name):set(v and 1 or 0) end
	for n = 1, 4 do
		put("BUS_GEN_" .. n, gb[n]); put("BUS_AC_" .. n, gb[n]); put("BUS_DC_" .. n, dc[n]); put("BUS_TR_" .. n, tr[n])
	end
	put("BUS_AV_AC_2", av_ac[2]); put("BUS_AV_AC_3", av_ac[3])
	put("BUS_AV_DC_2", av_dc[2]); put("BUS_AV_DC_3", av_dc[3])
	put("BUS_AC_EMER", ac_emer);  put("BUS_DC_EMER", dc_emer)
	put("BUS_AC_XFER", ac_xfer);  put("BUS_DC_XFER", dc_xfer)
	put("BUS_BATT", batt_bus);    put("BUS_BATT_DIR", batt_ok)
	p_emerg_mode:set(emerg_mode); p_dcx_mode:set(dc_xtie_mode)
	get_param_handle("ELEC_BATT_LOAD"):set(((batt_sw and not any_dc) or relay) and 1 or 0)
	get_param_handle("ELEC_BATT_CHG"):set((gb[1] or gb[4]) and 1 or 0)
	get_param_handle("ELEC_BATT_VALID"):set(1)
	return {gb = gb, dc = dc, ac_tied = ac_tied, xtie = xtie, relay = relay, dc_xfer = dc_xfer, ext = ext, apu = apu_gen,
	        ac_emer = ac_emer, batt_bus = batt_bus, g = g, batt_sw = batt_sw}
end

local function update_apu_lights()
	local avail = p_apu_light:get() > 0.5 and apu_master
	apu_avail_t = avail and (apu_avail_t + update_time_step) or 0
	p_apu_avail:set(avail and 1 or 0)
	p_apu_in_use:set((avail and apu_avail_t > 1.0) and 1 or 0)
	local B = compute_buses()
	local lamp = B.batt_bus
	p_emer_inuse:set((lamp and B.relay) and 1 or 0)
	p_xfer_pwr:set(B.dc_xfer and 1 or 0)
	p_xfer_off:set((lamp and not B.dc_xfer) and 1 or 0)
	for n = 1, 4 do
		p_gen_flow[n]:set((lamp and gen_sw[n]) and 1 or 0)
		p_gen_off[n]:set((lamp and gen_sw[n] and not B.g[n]) and 1 or 0)   -- ON but not on line
	end
	for n = 1, 4 do
		local closed = bus_tie_in[n]
		p_tie_pos[n]:set(closed and 1 or 0)
		p_tie_flow[n]:set((lamp and closed) and 1 or 0)
		local ground_src
		if n <= 2 then ground_src = B.apu else ground_src = B.ext end
		p_tie_dis[n]:set((lamp and closed and B.g[n] and ground_src) and 1 or 0)
		p_gen_bus[n]:set(B.gb[n] and 1 or 0)
	end
	p_ext_avail:set(ext_available() and 1 or 0)
	p_ext_in_use:set(B.ext and 1 or 0)
	-- side summaries other scripts use
	p_left_ac:set((B.gb[1] or B.gb[2]) and 1 or 0)
	p_right_ac:set((B.gb[3] or B.gb[4]) and 1 or 0)
	p_left_dc:set((B.dc[1] or B.dc[2]) and 1 or 0)
	p_right_dc:set((B.dc[3] or B.dc[4]) and 1 or 0)
	p_dc_tie_flow[1]:set((lamp and dc_tie_in[1]) and 1 or 0)
	p_dc_tie_flow[2]:set((lamp and dc_tie_in[2]) and 1 or 0)
	p_ac_xtie:set((lamp and B.ac_tied) and 1 or 0)
	p_dc_xtie:set((lamp and B.xtie) and 1 or 0)
	p_batt_off:set((battery_on and not B.batt_bus) and 1 or 0)
end

function update()
	clock = clock + update_time_step
	update_apu_readout(update_time_step)
	update_pumps()
	update_apu_fuel()
	update_apu_fault_lamps(update_time_step)
	if sync_switches then
		sync_switches = false
		dev:performClickableAction(device_commands.Button_2, apu_master and 1 or 0, false)
		dev:performClickableAction(device_commands.Button_6, start_ctrl < 0 and -1 or 0, false)
		dev:performClickableAction(device_commands.Button_11, xfer_norm and 1 or 0, false)
		for n = 1, 4 do dev:performClickableAction(device_commands["Button_" .. (13 + n)], gen_sw[n] and 1 or 0, false) end
		dev:performClickableAction(device_commands.Button_18, dc_tie_in[1] and 1 or 0, false)
		dev:performClickableAction(device_commands.Button_19, dc_tie_in[2] and 1 or 0, false)
		dev:performClickableAction(device_commands.Button_31, bus_tie_in[3] and 1 or 0, false)
		dev:performClickableAction(device_commands.Button_32, bus_tie_in[4] and 1 or 0, false)
		ext_snap = true
		for i = 0, 7 do
			local t, s = math.floor(i / 2) + 1, i % 2 + 1
			dev:performClickableAction(device_commands["Button_" .. (20 + i)], pump[t][s] and 1 or 0, false)
		end
	end
	if ext_sw and not ext_available() then ext_sw = false; ext_snap = true end
	p_ext_sw:set(ext_sw and 1 or 0)
	if ext_snap then
		ext_snap = false
		dev:performClickableAction(CMD_EXT, ext_sw and 1 or 0, false)
	end
	if efm_active:get() > 0.5 then                     -- the DLL does the systems work
		update_apu_lights()
		return
	end

	-- fallback (stock flight model): simple battery + APU
	sw_apu_start:set(0)                                -- start pulse already taken above
	if not apu_enabled() then apu_starting = false end
	if apu_starting and apu_enabled() and battery_on then
		apu_rpm = math.min(100.0, apu_rpm + 4.0 * update_time_step * 10)
	else
		apu_rpm = math.max(0.0, apu_rpm - 3.0 * update_time_step * 10)
		if apu_rpm <= 0 then apu_starting = false end
	end
	p_apu_rpm:set(apu_rpm)
	p_apu_light:set((apu_rpm > 95 and battery_on) and 1 or 0)
	p_battery:set(battery_on and 1 or 0)
	p_ac_power:set((apu_rpm > 95 and apu_master) and 1 or 0)
	update_apu_lights()
end

need_to_be_closed = false
