-- Cabin pressurization (device PRESSURIZATION)
dofile(LockOn_Options.script_path .. "command_defs.lua")

local dev = GetSelf()
local DT = 0.1
make_default_activity(DT)
local P = get_param_handle
local C = device_commands

-- ESTIMATES (see the header)
local INFLOW_PSI_MIN  = {0.9, 1.3}       -- one pack, low / high flow
local LEAK_PER_MIN    = 0.04             -- psi a minute for each psid
local VALVE_K         = 8.0
local RELIEF_K        = 0.3
local DOOR_K          = 60               -- cargo door / ramp open
local RAM_VENT_K      = 2.0              -- ram air vent valve full open
local THR_TAKEOFF     = 0.70
local CABIN_LOW_ON_FT, CABIN_LOW_OFF_FT = 10000, 8500
local FAULT_DELAY_S   = 5

local MAX_DP, RELIEF_DP = 7.8, 8.2
local VALVE_S_GROUND, VALVE_S_FLIGHT = 24, 38
local RATE_MIN, RATE_MAX = 50, 3000
local RATE_DETENT = math.log(500 / RATE_MIN) / math.log(RATE_MAX / RATE_MIN)
local DOWN_FRACTION = 300 / 500
local SEMI_MIN, SEMI_MAX = -300, 40000

local GROUND, TAKEOFF, CLIMB, CRUISE, DESCENT, LANDING = 0, 1, 2, 3, 4, 5

-- standard atmosphere, psi <-> ft
local function press(h)
	if h < 36089 then return 14.696 * (1 - 6.87559e-6 * h) ^ 5.25588 end
	return 3.2825 * math.exp(-(h - 36089) / 20806)
end
local function alt_of(p)
	if p > 3.2825 then return (1 - (p / 14.696) ^ (1 / 5.25588)) / 6.87559e-6 end
	return 36089 - 20806 * math.log(p / 3.2825)
end

local SCHED = {{-2000, -2000}, {0, -150}, {5000, 200}, {10000, 700}, {15000, 1600}, {20000, 2600}, {25000, 3500}, {30000, 5100}}
local function autoschedule(h)
	local c
	if h <= SCHED[1][1] then c = h
	else
		c = SCHED[#SCHED][2]
		for i = 2, #SCHED do
			local a, b = SCHED[i - 1], SCHED[i]
			if h <= b[1] then c = a[2] + (b[2] - a[2]) * (h - a[1]) / (b[1] - a[1]); break end
		end
	end
	return math.max(c, alt_of(press(h) + MAX_DP))
end

for i = 1, 7 do dev:listen_command(C["Button_" .. i]) end
local CMD_MODE, CMD_RATE, CMD_MAN, CMD_MAN_SW = C.Button_1, C.Button_2, C.Button_3, C.Button_4
local CMD_DEP_GUARD, CMD_DEP, CMD_LDG = C.Button_5, C.Button_6, C.Button_7

local s = {
	pc = 14.696, valve = 1, cab = 0, rate = 0,
	sel = 1, semi = false, knob = RATE_DETENT, manual = false, man_cmd = 0,
	guard = false, depress = false, ldg_cmd = 0, ldg_held = 0, semi_alt = nil,
	mode = GROUND, to_alt = 0, hold_alt = 0, stable_ref = 0, stable_t = 0, low_alt = 0,
	relief = false, relief_t = 0, cabin_low = false, single_t = 0, inop_t = 0,
}

local p_alt, p_wow = P("ALTITUDE_FT"), P("WOW")
local p_thr = {P("THROTTLE_1"), P("THROTTLE_2"), P("THROTTLE_3"), P("THROTTLE_4")}
local p_pack = {P("AIR_PACK_SCHED_L"), P("AIR_PACK_SCHED_R")}
local p_ram_vent, p_ramp = P("AIR_RAM_VENT_POS"), P("RAMP_STATE")
local p_troop_l, p_troop_r = P("TROOP_DOOR_L_POS"), P("TROOP_DOOR_R_POS")
local p_c1, p_c2, p_batt_bus, p_dc_emer = P("BUS_AC_EMER"), P("BUS_AC_3"), P("BUS_BATT"), P("BUS_DC_EMER")
local p_arr_on, p_arr_elev = P("MCD_DA_ARR_ON"), P("MCD_DA_ARR_ELEV")
local out = {}
for _, n in ipairs({"CABIN_ALT", "CABIN_RATE", "DP", "OUTFLOW", "OUTFLOW_IND", "LDG_ALT", "MODE", "CTRL", "SEMI",
	"MANUAL_ON", "EMER_DEPRESS", "CABIN_LOW", "RELIEF", "AUTO_SINGLE", "AUTO_INOP", "CABIN_26K", "VALID", "LDG_SHOW"}) do
	out[n] = P("PRESS_" .. n)
end

local function clamp(x, a, b) return math.max(a, math.min(b, x)) end
local function rate_up() return RATE_MIN * (RATE_MAX / RATE_MIN) ^ s.knob end

function SetCommand(command, value)
	if command == CMD_MODE then
		local pos = clamp(math.floor(value * 10 + 0.5), 0, 3)
		s.sel = (pos <= 1) and 1 or 2
		s.semi = (pos == 0 or pos == 3)
	elseif command == CMD_RATE then s.knob = clamp(value, 0, 1)
	elseif command == CMD_MAN then s.manual = value > 0.5
	elseif command == CMD_MAN_SW then s.man_cmd = (value > 0.5) and 1 or ((value < -0.5) and -1 or 0)
	elseif command == CMD_DEP_GUARD then s.guard = value > 0.5
	elseif command == CMD_DEP then if s.guard or value < 0.5 then s.depress = value > 0.5 end
	elseif command == CMD_LDG then s.ldg_cmd = (value > 0.5) and 1 or ((value < -0.5) and -1 or 0) end
end

function post_initialize()
	local birth = LockOn_Options.init_conditions and LockOn_Options.init_conditions.birth_place
	local alt = p_alt:get()
	s.sel, s.semi, s.knob, s.manual, s.man_cmd = 1, false, RATE_DETENT, false, 0
	s.guard, s.depress, s.ldg_cmd, s.ldg_held = false, false, 0, 0
	s.relief, s.relief_t, s.cabin_low, s.single_t, s.inop_t, s.rate = false, 0, false, 0, 0, 0
	if birth == "AIR_HOT" then
		s.cab = autoschedule(alt)
		s.pc = press(s.cab)
		s.valve = 0.25
		s.mode = (alt > 10000) and CRUISE or CLIMB
		s.to_alt = (alt > 10000) and 0 or s.cab
		s.hold_alt, s.stable_ref, s.stable_t, s.low_alt = alt, alt, 0, alt
	else
		s.cab, s.pc, s.valve, s.mode = alt, press(alt), 1, GROUND
		s.to_alt, s.hold_alt, s.stable_ref, s.stable_t, s.low_alt = alt, alt, alt, 0, alt
	end
	s.semi_alt = clamp(math.floor(s.cab / 100 + 0.5) * 100, SEMI_MIN, SEMI_MAX)
end

local function mc_landing()
	if p_arr_on:get() > 0.5 then return p_arr_elev:get() end
	return nil
end

local function auto_step(alt, ground)
	local thr = function(n) return p_thr[n]:get() > THR_TAKEOFF end
	local takeoff_thr = (thr(1) or thr(2)) and (thr(3) or thr(4))
	local ldg = mc_landing() or s.to_alt
	local ldg9 = math.min(ldg, 9000)
	local up, down = rate_up(), rate_up() * DOWN_FRACTION

	if ground then
		if s.mode == GROUND then
			if takeoff_thr then s.mode = TAKEOFF; s.to_alt = s.cab end
		elseif s.mode == TAKEOFF then
			if not takeoff_thr then s.mode = LANDING end              -- takeoff abandoned
		elseif s.mode ~= LANDING then
			s.mode = LANDING
		end
		if s.mode == LANDING and s.valve >= 0.999 then s.mode = GROUND end
	elseif s.mode == GROUND or s.mode == TAKEOFF or s.mode == LANDING then
		if s.mode ~= TAKEOFF then s.to_alt = s.cab end
		s.mode = CLIMB; s.stable_ref, s.stable_t = alt, 0
	end

	if s.mode == GROUND or s.mode == LANDING then return nil, up, down, alt end
	if s.mode == TAKEOFF then return s.to_alt - 300, 300, 300, alt end
	if s.mode == CLIMB then
		if math.abs(alt - s.stable_ref) > 250 then s.stable_ref, s.stable_t = alt, 0 else s.stable_t = s.stable_t + DT end
		if s.stable_t >= 300 and alt > s.to_alt + 10000 then s.mode = CRUISE; s.hold_alt = alt
		else return math.max(s.to_alt, ldg9, autoschedule(alt)), up, down, math.max(s.to_alt, ldg9) end
	end
	if s.mode == CRUISE then
		if alt > s.hold_alt + 250 then s.hold_alt = alt end            -- further climb: up the schedule
		if alt < s.hold_alt - 1000 then s.mode = DESCENT; s.low_alt = alt
		else return math.max(ldg9, autoschedule(s.hold_alt)), up, down, ldg9 end
	end
	-- DESCENT
	s.low_alt = math.min(s.low_alt, alt)
	if alt > s.low_alt + 1000 then                                     -- climbing away again (ASSUMPTION)
		s.mode = CLIMB; s.stable_ref, s.stable_t = alt, 0
		return math.max(s.to_alt, ldg9, autoschedule(alt)), up, down, math.max(s.to_alt, ldg9)
	end
	local ldg15 = math.min(ldg, 15000)
	local target = math.max(ldg15 - 100, autoschedule(alt))
	if s.cab < target then up = RATE_MAX end                           -- venting the cabin up to the field
	return target, up, down, ldg15
end

local function cabin_step(pa, inflow, k, dt)
	local n = 5
	local h = dt / n / 60
	for _ = 1, n do
		local dp = s.pc - pa
		local net = inflow - LEAK_PER_MIN * dp
		local flow = k * math.sqrt(math.abs(dp)) * (dp >= 0 and 1 or -1)
		local new = s.pc + (net - flow) * h
		if k > 0 then
			local eq = (net > 0) and (net / k) ^ 2 or 0
			if (dp - eq) * ((new - pa) - eq) < 0 then new = pa + eq end
		end
		s.pc = new
	end
end

function update()
	local alt, ground = p_alt:get(), p_wow:get() > 0.5
	local pa = press(alt)
	local c1, c2 = p_c1:get() > 0.5, p_c2:get() > 0.5
	local ctrl = 0
	if s.sel == 1 then ctrl = c1 and 1 or (c2 and 2 or 0) else ctrl = c2 and 2 or (c1 and 1 or 0) end
	local dc_act = p_batt_bus:get() > 0.5

	-- LDG ALT toggle (SEMI): 100 ft steps, faster held
	if s.ldg_cmd ~= 0 and s.semi then
		s.ldg_held = s.ldg_held + DT
		local fps = (s.ldg_held > 2) and 2000 or 300
		s.semi_alt = clamp(s.semi_alt + s.ldg_cmd * fps * DT, SEMI_MIN, SEMI_MAX)
	else
		s.ldg_held = 0
	end

	local inflow = 0
	for i = 1, 2 do
		local sch = math.floor(p_pack[i]:get() + 0.5)
		if INFLOW_PSI_MIN[sch] and not s.depress then inflow = inflow + INFLOW_PSI_MIN[sch] end
	end

	-- outflow valve
	local dp = s.pc - pa
	local travel = DT / (ground and VALVE_S_GROUND or VALVE_S_FLIGHT)
	local cmd, window, mode = nil, alt, -1
	if s.depress then
		if dc_act or ctrl > 0 then cmd = 1 end
	elseif s.manual then
		if dc_act and s.man_cmd ~= 0 then cmd = (s.man_cmd > 0) and 1 or 0 end
		s.mode = ground and GROUND or CLIMB
		s.stable_ref, s.stable_t = alt, 0
	elseif ctrl > 0 then
		local target, up, down
		target, up, down, window = auto_step(alt, ground)
		mode = s.mode
		if s.semi then
			window = s.semi_alt
			if not ground then target, up = s.semi_alt, rate_up(); down = up end
		end
		if target == nil or (s.semi and ground) then
			cmd = 1
		else
			-- the valve opening that gives the wanted cabin rate
			if dp > MAX_DP then up = RATE_MAX end                                -- 7.8 psid comes before the rate limit
			local want = clamp((target - s.cab) * 4, -down, up)                  -- fpm
			local slope = (press(s.cab + 50) - press(s.cab - 50)) / 100          -- psi per ft (negative)
			local need = inflow - LEAK_PER_MIN * dp - slope * want               -- psi/min to let out
			if need <= 0 then cmd = 0
			else cmd = math.sqrt(clamp(need / (VALVE_K * math.sqrt(math.max(dp, 0.02))), 0, 1)) end
		end
	end
	if cmd then
		if cmd > s.valve then s.valve = math.min(cmd, s.valve + travel) else s.valve = math.max(cmd, s.valve - travel) end
	end
	if s.semi and s.manual == false and ctrl > 0 then window = s.semi_alt end

	-- the cabin
	local k = VALVE_K * s.valve * s.valve
	if s.depress then k = k + 3 * RELIEF_K end
	local ramp = p_ramp:get()
	if ramp > 0.01 then k = k + DOOR_K end
	if p_troop_l:get() > 0.01 or p_troop_r:get() > 0.01 then k = k + DOOR_K end
	k = k + RAM_VENT_K * clamp(p_ram_vent:get(), 0, 1)
	local cab_before = s.cab
	cabin_step(pa, inflow, k, DT)
	if s.pc < pa then s.pc = pa end                                         -- negative relief valves
	local relief = s.pc > pa + RELIEF_DP
	if relief then s.pc = pa + RELIEF_DP; s.relief_t = 5 end                  -- positive relief valves
	s.relief_t = math.max(0, s.relief_t - DT)
	s.cab = alt_of(s.pc)
	s.rate = s.rate + ((s.cab - cab_before) / DT * 60 - s.rate) * math.min(1, DT / 1.5)
	dp = s.pc - pa

	-- warnings
	if s.cab >= CABIN_LOW_ON_FT then s.cabin_low = true elseif s.cab < CABIN_LOW_OFF_FT then s.cabin_low = false end
	local one = (c1 ~= c2)
	s.single_t = one and (s.single_t + DT) or 0
	s.inop_t = (not c1 and not c2) and (s.inop_t + DT) or 0

	out.CABIN_ALT:set(s.cab); out.CABIN_RATE:set(s.rate); out.DP:set(dp)
	out.VALID:set(1)
	out.LDG_SHOW:set((c1 or c2) and 1 or 0)
	out.OUTFLOW:set(s.valve)
	out.OUTFLOW_IND:set((s.valve < 0.2) and s.valve * 2.5 or 0.5 + (s.valve - 0.2) * 0.625)
	out.LDG_ALT:set(math.floor(window / 10 + 0.5) * 10)
	out.MODE:set((s.manual or s.depress) and -1 or mode)
	out.CTRL:set((s.manual or s.depress) and 0 or ctrl)
	out.SEMI:set(s.semi and 1 or 0)
	out.MANUAL_ON:set((s.manual and dc_act) and 1 or 0)
	out.EMER_DEPRESS:set(s.depress and 1 or 0)
	out.CABIN_LOW:set((s.cabin_low and p_dc_emer:get() > 0.5) and 1 or 0)
	out.RELIEF:set((s.relief_t > 0 or s.depress) and 1 or 0)
	out.AUTO_SINGLE:set(s.single_t >= FAULT_DELAY_S and 1 or 0)
	out.AUTO_INOP:set(s.inop_t >= FAULT_DELAY_S and 1 or 0)
	out.CABIN_26K:set(s.cab >= 26000 and 1 or 0)
end

need_to_be_closed = false
