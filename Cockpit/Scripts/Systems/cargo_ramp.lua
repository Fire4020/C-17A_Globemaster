-- C-17A cargo ramp and door (device CARGO_RAMP)
dofile(LockOn_Options.script_path .. "command_defs.lua")

local DT = 0.02
make_default_activity(DT)
local dev = GetSelf()

local T_UPPER, T_LOWER = 8.0, 20.0
local UPPER_LEAD = 0.50   -- lower ramp starts when the door is this far open
local LOWER_LEVEL = 0.475

local ARG_UPPER, ARG_LOWER, ARG_TOES = 24, 86, 27
local ARG_DOOR = 38
local ARG_TOES_SHOW = 28
local LOWER_TAIL = 0.20

local CMD_CANOPY = 71   -- iCommandPlaneFonar
local CMD_TOGGLE = device_commands.Button_1
local CMD_OPEN   = device_commands.Button_2
local CMD_CLOSE  = device_commands.Button_3

dev:listen_command(CMD_CANOPY)

local p_upper, p_lower, p_toes = get_param_handle("RAMP_UPPER"), get_param_handle("RAMP_LOWER"), get_param_handle("RAMP_TOES")
local p_state = get_param_handle("RAMP_STATE")
local p_target = get_param_handle("RAMP_TARGET")
local p_wow   = get_param_handle("WOW")   -- from the EFM: 1 = weight on wheels

local up, lo = 0.0, 0.0   -- door / ramp position, 0 closed .. 1 open
local up_tgt, lo_tgt = 0.0, 0.0   -- where each is heading
local seq = false   -- moving in sequence (the one waits for the other)
local fall = false
local FALL_S = 2.0
local door0 = false
local p_lm_req, p_lm_n = get_param_handle("LM_RAMP_REQ"), get_param_handle("LM_RAMP_REQ_N")
local p_door0, p_want = get_param_handle("RAMP_DOOR0"), get_param_handle("RAMP_WANT")
local lm_n = p_lm_n:get()

local function open_lo()   -- full open on the ground, level in the air
	return (p_wow:get() > 0.5) and 1.0 or LOWER_LEVEL
end
local function want_open() return lo_tgt > 0.001 end

local toes_installed = true

local function read_bool_option(id)   -- mission editor property; nil when not set
	local ok, v = pcall(get_aircraft_property, id)
	if (not ok or v == nil) and get_aircraft_property_or_nil then ok, v = pcall(get_aircraft_property_or_nil, id) end
	if ok and v ~= nil then return not (v == false or v == 0 or v == "false") end
	return nil
end

local function read_toes_option()   -- mission editor property RAMP_TOES (default on)
	local v = read_bool_option("RAMP_TOES")
	if v ~= nil then toes_installed = v end
end

local function ground_start()
	local birth = LockOn_Options.init_conditions and LockOn_Options.init_conditions.birth_place
	return birth == "GROUND_COLD" or birth == "GROUND_HOT"
end

local function clamp01(x) return x < 0 and 0 or (x > 1 and 1 or x) end

local set_arg = set_aircraft_draw_argument_value
local function apply()
	local toes = toes_installed and lo >= 1 and lo_tgt >= 1
	if set_arg then
		set_arg(ARG_UPPER, up); set_arg(ARG_LOWER, lo); set_arg(ARG_TOES, 1)
		set_arg(ARG_TOES_SHOW, toes and 1 or 0)
		set_arg(ARG_DOOR, clamp01(lo / LOWER_LEVEL))
	end
	p_upper:set(up); p_lower:set(lo); p_toes:set(toes and 1 or 0)
	p_target:set(want_open() and 1 or 0)
	p_door0:set(door0 and 1 or 0); p_want:set(want_open() and 1 or 0)
	local st = 0.5
	if up <= 0 and lo <= 0 then st = 0
	elseif up >= 1 and lo >= 1 then st = 1
	elseif up >= 1 and lo == LOWER_LEVEL and lo_tgt == LOWER_LEVEL then st = 0.75 end
	p_state:set(st)
end

local function sequence(open)
	seq, fall = true, false
	if open then up_tgt, lo_tgt = 1.0, open_lo() else up_tgt, lo_tgt = 0.0, 0.0 end
end

function post_initialize()
	up, lo, up_tgt, lo_tgt = 0.0, 0.0, 0.0, 0.0
	read_toes_option()
	if read_bool_option("RAMP_DOWN_START") and ground_start() then
		up, lo, up_tgt, lo_tgt = 1.0, 1.0, 1.0, 1.0   -- door open, ramp down, toes on
	end
	door0 = want_open()
	apply()
end

function SetCommand(command, value)
	if command == CMD_CANOPY then
		door0 = not door0
		if door0 ~= want_open() then sequence(door0) end
	elseif command == CMD_TOGGLE then
		sequence(not want_open())
	elseif command == CMD_OPEN then
		sequence(true)
	elseif command == CMD_CLOSE then
		sequence(false)
	else
		return
	end
	apply()
end

local p_hyd2, p_ac = get_param_handle("HYD_PRESS_2"), get_param_handle("AC_POWER")
local function hyd_ok() return p_hyd2:get() >= 1500 or p_ac:get() > 0.5 end

local function step(x, tgt, rate)
	if x < tgt then return math.min(tgt, x + rate) elseif x > tgt then return math.max(tgt, x - rate) end
	return x
end

function update()
	local n = p_lm_n:get()
	if n ~= lm_n then
		lm_n = n
		local r = math.floor(p_lm_req:get() + 0.5)
		if r == 1 then lo_tgt, seq = lo, false
		elseif r == 2 then fall, up_tgt, seq = true, 0.0, false
		elseif r == 3 then sequence(true)
		elseif r == 4 then sequence(false)
		elseif r == 5 then up_tgt, fall, seq = 1.0, false, false
		elseif r == 6 then up_tgt, fall, seq = 0.0, false, false
		elseif r == 7 then lo_tgt, seq = open_lo(), false
		elseif r == 8 then lo_tgt, seq = 0.0, false
		elseif r == 10 then lo_tgt, seq = lo, false; fall, up_tgt = true, 0.0 end
		apply()
	end
	local airborne = p_wow:get() < 0.5
	if airborne and lo_tgt > LOWER_LEVEL then lo_tgt = LOWER_LEVEL end
	local up0, lo0 = up, lo
	local hyd = hyd_ok()
	-- the ramp
	if hyd and lo ~= lo_tgt and not (seq and lo_tgt > lo and up < UPPER_LEAD) then
		lo = step(lo, lo_tgt, DT / T_LOWER)
	end
	local auto_open = airborne and lo > 0.001
	if auto_open then fall = false end
	local tgt = auto_open and 1.0 or up_tgt
	if fall then
		up = math.max(0, up - DT / FALL_S)
		if up <= 0 then fall = false end
	elseif hyd and up ~= tgt and not (seq and tgt < up and lo > LOWER_TAIL) then
		up = step(up, tgt, DT / T_UPPER)
	end
	if up ~= up0 or lo ~= lo0 then apply() end
end

need_to_be_closed = false
