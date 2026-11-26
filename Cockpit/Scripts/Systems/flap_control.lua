-- FLAP INDEX switch (device FLAP_CONTROL), pedestal Flap Control module
dofile(LockOn_Options.script_path .. "command_defs.lua")

local dev = GetSelf()
local DT  = 0.05
make_default_activity(DT)

local CMD = device_commands.Button_1
dev:listen_command(CMD)
local CMD_PARK = device_commands.Button_2
dev:listen_command(CMD_PARK)
local CMD_GEAR_UP, CMD_GEAR_DN = device_commands.Button_3, device_commands.Button_4
dev:listen_command(CMD_GEAR_UP); dev:listen_command(CMD_GEAR_DN)
local gear_seq = 0

-- pedestal levers (see the top)
local FLAP_ARG = {[0] = -1, [1] = 0, [2] = 0.48, [3] = 0.87, [4] = 1}
local THR_FWD_IDLE, THR_REV_IDLE = 0.44, 0.40
local LEVER_RATE = 2.0
local p_detent, p_rev = get_param_handle("FLAP_DETENT"), get_param_handle("REV_CMD")
local p_flap_arg, p_park = get_param_handle("FLAP_LEVER_ARG"), get_param_handle("PARK_BRAKE")
local p_thr, p_thr_arg, thr_arg = {}, {}, {}
for n = 1, 4 do
	p_thr[n] = get_param_handle("THROTTLE_" .. n); p_thr_arg[n] = get_param_handle("THR_LEVER_" .. n)
	thr_arg[n] = THR_FWD_IDLE
end
local flap_arg, park = -1, 0
local function slew(v, tgt, r) if tgt > v then return math.min(tgt, v + r) end return math.max(tgt, v - r) end
-- gear handle and lights
local p_gear_cmd, p_gear_pos = get_param_handle("GEAR_CMD"), get_param_handle("GEAR_POS")
local p_handle = get_param_handle("GEAR_HANDLE_ARG")
local p_slats, p_dc = get_param_handle("SLATS_POS"), get_param_handle("DC_POWER")
local LEGS = {"NOSE", "FWD_L", "FWD_R", "AFT_L", "AFT_R"}
local LEG_LOCK = {0.990, 0.994, 0.996, 0.998, 1.0}
local p_lg_dn, p_lg_red = {}, {}
for i, l in ipairs(LEGS) do p_lg_dn[i] = get_param_handle("LG_" .. l .. "_DOWN"); p_lg_red[i] = get_param_handle("LG_" .. l .. "_RED") end
local p_lg_handle_lt = get_param_handle("LG_HANDLE_LT")
local p_slat_ext_lt, p_slat_dis_lt = get_param_handle("SLAT_EXTEND_LT"), get_param_handle("SLAT_DISAG_LT")
local p_tl_lt, p_wow = get_param_handle("THRUST_LOSS_LT"), get_param_handle("WOW")
local p_epr, p_n2, p_revst = {}, {}, {}
for n = 1, 4 do
	p_epr[n] = get_param_handle("EPR_" .. n); p_n2[n] = get_param_handle("ENG_N2_" .. n)
	p_revst[n] = get_param_handle("REV_STATE_" .. n)
end
local p_shut = {}
for n = 1, 4 do p_shut[n] = get_param_handle("SW_ENG_SHUTOFF_" .. n) end
local p_ar_door, p_aar_ready = get_param_handle("AR_DOOR_POS"), get_param_handle("AAR_READY_LT")
local p_aar_contact, p_ats_disc = get_param_handle("AAR_CONTACT"), get_param_handle("ATS_DISC_PRESS")
local p_aar_latched, p_aar_disc = get_param_handle("AAR_LATCHED_LT"), get_param_handle("AAR_DISC_LT")
local aar_latched_prev, aar_disc, aar_reset_seen = false, false, 0
local IDLE_EPR = 1.02                         -- ESTIMATE (flight idle EPR)
local handle_arg = 1
local function num(p) return tonumber(p:get()) or 0 end
local function lights()
	local dc = num(p_dc) > 0.5
	-- landing gear handle and position lights
	local cmd = num(p_gear_cmd) > 0.5
	handle_arg = slew(handle_arg, cmd and 1 or 0, 4.0 * DT)
	p_handle:set(handle_arg)
	local pos = num(p_gear_pos)
	local mismatch = false
	for i = 1, 5 do
		local down = pos >= LEG_LOCK[i]
		local up = pos <= 1 - LEG_LOCK[i]
		p_lg_dn[i]:set((dc and down) and 1 or 0)
		p_lg_red[i]:set((dc and not down and not up) and 1 or 0)
		if (cmd and not down) or (not cmd and not up) then mismatch = true end
	end
	p_lg_handle_lt:set((dc and mismatch) and 1 or 0)
	-- slats
	local slat_cmd = num(p_detent) >= 0.5
	local sp = num(p_slats)
	p_slat_ext_lt:set((dc and slat_cmd and sp >= 0.99) and 1 or 0)
	p_slat_dis_lt:set((dc and math.abs(sp - (slat_cmd and 1 or 0)) > 0.01) and 1 or 0)
	-- thrust loss
	local tl = false
	if dc and num(p_wow) < 0.5 then
		local ok, e, nn = true, {}, {}
		for n = 1, 4 do
			e[n], nn[n] = num(p_epr[n]), num(p_n2[n])
			if num(p_shut[n]) < 0.5 or num(p_revst[n]) > 0.5 then ok = false end
		end
		if ok then
			local s = {e[1], e[2], e[3], e[4]}
			table.sort(s)
			local avg = (s[2] + s[3]) / 2
			for n = 1, 4 do
				if avg > IDLE_EPR + 0.2 then
					if e[n] < avg - 0.15 then tl = true end
				elseif nn[n] < 67 then tl = true end
			end
		end
	end
	p_tl_lt:set(tl and 1 or 0)
	local open = num(p_ar_door) >= 0.99
	local latched = open and num(p_aar_contact) > 0.5
	if aar_latched_prev and not latched then aar_disc = true end
	aar_latched_prev = latched
	local rs = num(p_ats_disc)
	if rs ~= aar_reset_seen then aar_reset_seen = rs; aar_disc = false end
	if not open then aar_disc = false end
	p_aar_latched:set((dc and latched) and 1 or 0)
	p_aar_disc:set((dc and aar_disc) and 1 or 0)
	p_aar_ready:set((dc and open and not latched and not aar_disc) and 1 or 0)
end

local p_set    = get_param_handle("FLAP_INDEX_SET")
local p_active = get_param_handle("FLAP_CONTROL_ACTIVE")
local p_power  = get_param_handle("BUS_DC_EMER")

local index = 100
local dir, held, acc = 0, 0, 0

local function powered() return p_power:get() > 0.5 end
local function set(v)
	index = math.max(0, math.min(100, v))
	p_set:set(index)
end

function SetCommand(command, value)
	if (command == CMD_GEAR_UP or command == CMD_GEAR_DN) and value > 0.5 then
		local down = (command == CMD_GEAR_DN)
		if down or (tonumber(get_param_handle("WOW"):get()) or 0) < 0.5 then
			gear_seq = gear_seq + 1
			get_param_handle("GEAR_LEVER_REQ"):set(down and 1 or 0)
			get_param_handle("GEAR_LEVER_SEQ"):set(gear_seq)
		end
		return
	end
	if command == CMD_PARK then                                -- parking brake: toggle / set
		if value > 1.5 or value < -0.5 then park = 1 - park else park = (value > 0.5) and 1 or 0 end
		p_park:set(park)
		return
	end
	if command ~= CMD then return end
	if value > 0.5 then dir = 1 elseif value < -0.5 then dir = -1 else dir = 0 end
	held, acc = 0, 0
	if dir ~= 0 and powered() then set(index + dir) end      -- one step on the press
end

function post_initialize()
	set(100)
	p_active:set(1)
	p_park:set(park)
end

local function levers()
	-- flap/slat handle: to its detent (between two: in between)
	local d = math.max(0, math.min(4, tonumber(p_detent:get()) or 0))
	local i = math.floor(d)
	local tgt = FLAP_ARG[i] + ((i < 4) and (FLAP_ARG[i + 1] - FLAP_ARG[i]) * (d - i) or 0)
	flap_arg = slew(flap_arg, tgt, LEVER_RATE * DT)
	p_flap_arg:set(flap_arg)
	-- throttles
	local rev = (tonumber(p_rev:get()) or 0) > 0.5
	for n = 1, 4 do
		local t = math.max(0, math.min(1, tonumber(p_thr[n]:get()) or 0))
		local a = rev and (THR_REV_IDLE * (1 - t)) or (THR_FWD_IDLE + (1 - THR_FWD_IDLE) * t)
		thr_arg[n] = slew(thr_arg[n], a, LEVER_RATE * DT)
		p_thr_arg[n]:set(thr_arg[n])
	end
end

local park_init = false
function update()
	if not park_init then
		park_init = true
		local birth = LockOn_Options.init_conditions and LockOn_Options.init_conditions.birth_place
		if birth then park = (birth == "GROUND_COLD" or birth == "GROUND_HOT") and 1 or 0
		else park = ((tonumber(get_param_handle("WOW"):get()) or 0) > 0.5) and 1 or 0 end
	end
	p_park:set(park)
	levers()
	lights()
	if dir == 0 or not powered() then return end
	held = held + DT
	local rate = 0
	if held >= 3.0 then rate = 25 elseif held >= 1.5 then rate = 10 elseif held >= 0.5 then rate = 4 end
	acc = acc + rate * DT
	if acc >= 1 then
		local n = math.floor(acc)
		acc = acc - n
		set(index + dir * n)
	end
end

need_to_be_closed = false
