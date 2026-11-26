-- Bleed air + environmental panel (device AIR_SYSTEM)
dofile(LockOn_Options.script_path .. "command_defs.lua")

local dev = GetSelf()
local DT  = 0.1
make_default_activity(DT)

local P = get_param_handle
local VALVE_TIME = 1.5                     -- s for a bleed / ISOL valve to travel

local CMD_ENG = {}                          -- Button_1..4: ENG 1-4 BLEED AIR
for n = 1, 4 do
	CMD_ENG[device_commands["Button_" .. n]] = n
	dev:listen_command(device_commands["Button_" .. n])
end
local CMD_ISOL = device_commands.Button_5
dev:listen_command(CMD_ISOL)

local eng_on, eng_t = {true, true, true, true}, {0, 0, 0, 0}
local isol_open, isol_t = true, 0
local eng_valve, isol_valve = {true, true, true, true}, true

local p_sw_eng, p_flow, p_disag, p_psi = {}, {}, {}, {}
for n = 1, 4 do
	p_sw_eng[n] = P("SW_ENG_BLEED_" .. n)
	p_flow[n]   = P("ENG_BLEED_FLOW_" .. n)
	p_disag[n]  = P("ENG_BLEED_DISAG_" .. n)
	p_psi[n]    = P("ENG_BLEED_PSI_" .. n)
end
local p_sw_isol, p_isol_flow, p_isol_dis = P("SW_BLEED_ISOL_OPEN"), P("BLEED_ISOL_FLOW"), P("BLEED_ISOL_DISAG")
local p_active = P("AIR_SYSTEM_ACTIVE")
local p_batt, p_dc = P("BATTERY_ON"), P("DC_POWER")
local p_man = {P("BLEED_PRESS_L"), P("BLEED_PRESS_R")}
local p_alt = P("ALTITUDE_FT")

-- air conditioning controls (see the header)
local CMD_PACK  = {[device_commands.Button_6] = 1, [device_commands.Button_7] = 2}
local CMD_HIFLOW, CMD_REMOTE, CMD_TRIM = device_commands.Button_8, device_commands.Button_9, device_commands.Button_10
local CMD_AVCOOL, CMD_COMPT_GUARD, CMD_COMPT, CMD_RAM = device_commands.Button_11, device_commands.Button_12, device_commands.Button_13, device_commands.Button_14
for i = 6, 14 do dev:listen_command(device_commands["Button_" .. i]) end
local ac = {
	pack = {false, false},            -- switchlights pressed (selected on)
	valve = {false, false},           -- flow control valves open
	door_t = {0, 0},                  -- s left for the ram air doors (ground)
	disag_t = {0, 0},                 -- s a pack's DISAG has been lit
	hiflow = false, remote = false, avcool = false,
	trim_off = false, trim_pos = 1,
	guard = false, compt_off = false,
	ram_cmd = 0, ram_pos = 0, ram_out = false,
}
local PACK_MIN_PSI_AC = 10
local RAM_DOOR_S, RAM_VALVE_S, PACK_CUE_S = 20, 25, 25
local p_wow = P("WOW")
local p_trim_bus = {P("BUS_DC_1"), P("BUS_DC_4")}
local pa = {
	pack_flow = {P("AIR_PACK_FLOW_L"), P("AIR_PACK_FLOW_R")}, pack_dis = {P("AIR_PACK_DISAG_L"), P("AIR_PACK_DISAG_R")},
	pack_cue = {P("AIR_PACK_DISAG_CUE_L"), P("AIR_PACK_DISAG_CUE_R")}, sched = {P("AIR_PACK_SCHED_L"), P("AIR_PACK_SCHED_R")},
	hiflow = P("AIR_HI_FLOW_ON"), remote = P("AIR_REMOTE_TEMP_OFF"), avcool = P("AIR_AV_COOL_OPEN"),
	trim_off = P("AIR_TRIM_OFF"), trim_dis = P("AIR_TRIM_DISAG"), compt_off = P("AIR_COMPT_FLOW_OFF"),
	ram_sel = P("AIR_RAM_SELECTED"), ram_closed = P("AIR_RAM_CLOSED_LED"), ram_opened = P("AIR_RAM_OPENED_LED"),
	ram_vent = P("AIR_RAM_VENT_POS"),
	depress = P("PRESS_EMER_DEPRESS"), cabin_26k = P("PRESS_CABIN_26K"),
}

local function ac_step(lamp)
	local ground = p_wow:get() > 0.5
	local open, sched = {}, {0, 0}
	for s = 1, 2 do
		local psi = math.max(0, p_man[s]:get())
		local want = ac.pack[s] and not (s == 2 and ac.compt_off) and pa.depress:get() < 0.5
		if want and ac.door_t[s] > 0 then ac.door_t[s] = math.max(0, ac.door_t[s] - DT) end
		ac.valve[s] = want and psi >= PACK_MIN_PSI_AC and ac.door_t[s] == 0
		open[s] = ac.valve[s]
		local disag = ac.pack[s] ~= ac.valve[s] and not (s == 2 and ac.compt_off)
		ac.disag_t[s] = disag and (ac.disag_t[s] + DT) or 0
		pa.pack_flow[s]:set((lamp and ac.pack[s]) and 1 or 0)
		pa.pack_dis[s]:set((lamp and disag) and 1 or 0)
		pa.pack_cue[s]:set((lamp and ac.disag_t[s] >= PACK_CUE_S) and 1 or 0)
	end
	for s = 1, 2 do
		if open[s] then
			local high = ground or ac.hiflow or ac.avcool or not (open[1] and open[2])
			if s == 1 and ac.compt_off then high = false end
			if s == 2 and pa.cabin_26k:get() > 0.5 then high = false end
			sched[s] = high and 2 or 1
		end
		pa.sched[s]:set(sched[s])
	end
	local trim_closed_cmd = ac.trim_off or ac.compt_off
	if p_trim_bus[1]:get() > 0.5 or p_trim_bus[2]:get() > 0.5 then
		ac.trim_pos = math.max(0, math.min(1, ac.trim_pos + (trim_closed_cmd and -1 or 1) * DT / VALVE_TIME))
	end
	pa.trim_off:set((lamp and ac.trim_off) and 1 or 0)
	pa.trim_dis:set((lamp and ac.trim_off and ac.trim_pos > 0) and 1 or 0)
	pa.compt_off:set((lamp and ac.compt_off) and 1 or 0)
	pa.hiflow:set((lamp and ac.hiflow) and 1 or 0)
	pa.remote:set((lamp and ac.remote) and 1 or 0)
	pa.avcool:set((lamp and ac.avcool) and 1 or 0)
	-- ram air vent valve
	if ac.ram_cmd ~= 0 then
		ac.ram_out = true
		ac.ram_pos = math.max(0, math.min(1, ac.ram_pos + ac.ram_cmd * DT / RAM_VALVE_S))
	end
	if ac.ram_pos <= 0 and ac.ram_cmd <= 0 and ac.ram_cmd == 0 then ac.ram_out = false end
	pa.ram_sel:set(ac.ram_out and 1 or 0)
	pa.ram_vent:set(ac.ram_pos)
	pa.ram_closed:set((lamp and ac.ram_pos <= 0) and 1 or 0)
	pa.ram_opened:set((lamp and ac.ram_pos >= 1) and 1 or 0)
	return open, sched, ac.trim_pos > 0.5, not ac.compt_off
end

local snapping = false
local function snap(cmd, v) snapping = true; dev:performClickableAction(cmd, v, false); snapping = false end
local function ac_command(command, value)
	if snapping then return true end
	local s = CMD_PACK[command]
	if s then
		if value > 0 then
			ac.pack[s] = not ac.pack[s]
			ac.door_t[s] = (ac.pack[s] and p_wow:get() > 0.5) and RAM_DOOR_S or 0
		end
	elseif command == CMD_HIFLOW then if value > 0 then ac.hiflow = not ac.hiflow end
	elseif command == CMD_REMOTE then if value > 0 then ac.remote = not ac.remote end
	elseif command == CMD_AVCOOL then if value > 0 then ac.avcool = not ac.avcool end
	elseif command == CMD_TRIM then ac.trim_off = value > 0.5
	elseif command == CMD_COMPT_GUARD then ac.guard = value > 0.5
	elseif command == CMD_COMPT then
		if ac.guard then ac.compt_off = value > 0.5
		else snap(CMD_COMPT, ac.compt_off and 1 or 0) end   -- guard closed: the switch can't move
	elseif command == CMD_RAM then ac.ram_cmd = (value < -0.5) and -1 or ((value > 0.5) and 1 or 0)
	else return false end
	return true
end

local INVALID    = -9999
local ESC_BOOT_S = 10
local esc_t      = 0
local p_esc_bus  = {P("BUS_AC_2"), P("BUS_AC_3"), P("BUS_DC_2"), P("BUS_DC_3"), P("BUS_DC_EMER")}
local p_ro_pwr = P("AIR_RO_POWER")
local p_ro_sup_p = {P("AIR_SUP_PRESS_L"), P("AIR_SUP_PRESS_R")}
local p_ro_disch = {P("AIR_DISCH_T_L"), P("AIR_DISCH_T_R")}
local p_ro_sup_t, p_ro_compt = {}, {}
for z = 1, 3 do p_ro_sup_t[z] = P("AIR_SUP_T_" .. z); p_ro_compt[z] = P("AIR_COMPT_T_" .. z) end
local d_sup_p, d_disch, d_sup_t, d_compt = {}, {}, {}, {}           -- the displayed (AIR_RO_*) ones
for s, n in ipairs({"L", "R"}) do d_sup_p[s] = P("AIR_RO_SUP_PRESS_" .. n); d_disch[s] = P("AIR_RO_DISCH_T_" .. n) end
for z = 1, 3 do d_sup_t[z] = P("AIR_RO_SUP_T_" .. z); d_compt[z] = P("AIR_RO_COMPT_T_" .. z) end

local ZONE_SET  = {72, 70, 65}
local PACK_MIN_PSI   = 15                   -- a pack needs this much on its side
local PACK_DISCH_F   = 40
local press_disp = {0, 0}
local disch, sup_t, compt = {59, 59}, {59, 59, 59}, {59, 59, 59}

local function lag(x, target, tau) return x + (target - x) * math.min(1, DT / tau) end
local function oat_f()
	local alt = math.max(0, p_alt:get())
	return math.max(-69.7, 59 - 3.566 * alt / 1000)
end

local function push()
	for n = 1, 4 do p_sw_eng[n]:set(eng_valve[n] and 1 or 0) end
	p_sw_isol:set(isol_valve and 1 or 0)
	p_active:set(1)
end

function SetCommand(command, value)
	if ac_command(command, value) then return end
	local n = CMD_ENG[command]
	if n and value > 0 then
		eng_on[n] = not eng_on[n]
		eng_t[n] = VALVE_TIME
	elseif command == CMD_ISOL and value > 0 then
		isol_open = not isol_open
		isol_t = VALVE_TIME
	end
	push()
end

function post_initialize()
	eng_on, isol_open = {true, true, true, true}, true
	eng_valve, isol_valve = {true, true, true, true}, true
	local birth = LockOn_Options.init_conditions and LockOn_Options.init_conditions.birth_place
	local hot = (birth == "GROUND_HOT" or birth == "AIR_HOT")
	local oat = oat_f()
	for z = 1, 3 do compt[z] = hot and ZONE_SET[z] or oat; sup_t[z] = compt[z] end
	disch = {hot and PACK_DISCH_F or oat, hot and PACK_DISCH_F or oat}
	esc_t = hot and ESC_BOOT_S or 0
	ac.pack = {hot, hot}; ac.valve = {hot, hot}; ac.door_t = {0, 0}
	ac.hiflow, ac.remote, ac.avcool, ac.trim_off, ac.compt_off, ac.guard = false, false, false, false, false, false
	ac.trim_pos, ac.ram_pos, ac.ram_cmd, ac.ram_out = 1, 0, 0, false
	snap(CMD_TRIM, 0); snap(CMD_COMPT_GUARD, 0); snap(CMD_COMPT, 0)
	push()
end

function update()
	local lamp = p_batt:get() > 0.5 or p_dc:get() > 0.5
	-- bleed valves + lamps
	for n = 1, 4 do
		if eng_t[n] > 0 then
			eng_t[n] = math.max(0, eng_t[n] - DT)
			if eng_t[n] == 0 then eng_valve[n] = eng_on[n] end
		end
		local moving = eng_t[n] > 0
		p_flow[n]:set((lamp and eng_on[n] and not moving and p_psi[n]:get() > 5) and 1 or 0)
		p_disag[n]:set((lamp and moving) and 1 or 0)
	end
	if isol_t > 0 then
		isol_t = math.max(0, isol_t - DT)
		if isol_t == 0 then isol_valve = isol_open end
	end
	push()
	p_isol_flow:set((lamp and isol_open and isol_t == 0) and 1 or 0)
	p_isol_dis:set((lamp and isol_t > 0) and 1 or 0)

	-- environmental readouts
	local oat = oat_f()
	for s = 1, 2 do press_disp[s] = lag(press_disp[s], math.max(0, p_man[s]:get()), 1.0) end
	local pack, sched, trim, compt_air = ac_step(lamp)
	local cabin = (compt[1] + compt[2] + compt[3]) / 3
	for s = 1, 2 do
		local target = PACK_DISCH_F
		if s == 1 and ac.avcool then target = 40 end
		disch[s] = lag(disch[s], pack[s] and target or cabin, 30)
	end
	local any_pack = (pack[1] or pack[2]) and compt_air
	local flow = (sched[1] + sched[2]) / 2
	local pack_t = pack[1] and disch[1] or disch[2]
	for z = 1, 3 do
		local st
		if not any_pack then st = compt[z]
		elseif trim then st = math.max(40, math.min(140, ZONE_SET[z] + 3 * (ZONE_SET[z] - compt[z])))
		else st = pack_t end                                    -- trim air off: pack air only
		sup_t[z] = lag(sup_t[z], st, 20)
		compt[z] = lag(compt[z], any_pack and sup_t[z] or oat, any_pack and 400 / math.max(0.5, flow) or 1800)
	end
	p_ro_pwr:set(lamp and 1 or 0)
	local esc = false
	for _, b in ipairs(p_esc_bus) do if b:get() > 0.5 then esc = true end end
	esc_t = esc and math.min(ESC_BOOT_S, esc_t + DT) or 0
	local data = esc_t >= ESC_BOOT_S
	local function press_ro(v) return data and v or INVALID end          -- 0 with no air, not dashes
	local function temp_ro(v)  return (data and v >= 0) and v or INVALID end
	for s = 1, 2 do
		local p, t = math.floor(press_disp[s] + 0.5), math.floor(disch[s] + 0.5)
		p_ro_sup_p[s]:set(p); p_ro_disch[s]:set(t)
		d_sup_p[s]:set(press_ro(p)); d_disch[s]:set(temp_ro(t))
	end
	for z = 1, 3 do
		local st, ct = math.floor(sup_t[z] + 0.5), math.floor(compt[z] + 0.5)
		p_ro_sup_t[z]:set(st); p_ro_compt[z]:set(ct)
		d_sup_t[z]:set(temp_ro(st)); d_compt[z]:set(temp_ro(ct))
	end
end

need_to_be_closed = false
