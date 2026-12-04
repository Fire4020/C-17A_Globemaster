-- C-17A cargo ramp and door (device CARGO_RAMP)
dofile(LockOn_Options.script_path .. "command_defs.lua")

local DT = 0.02
make_default_activity(DT)
local dev = GetSelf()

-- timing (s) - ESTIMATES, tune here
local T_UPPER, T_LOWER = 8.0, 20.0
local UPPER_LEAD = 0.50
local LOWER_LEVEL = 0.475

local ARG_UPPER, ARG_LOWER, ARG_TOES = 24, 86, 27
local ARG_DOOR = 38
                                 -- check reads ("cargo bay not ready, check door"). Not in our
local ARG_TOES_SHOW = 28
local T_LOWER_START = UPPER_LEAD * T_UPPER
local T_TOTAL       = math.max(T_UPPER, T_LOWER_START + T_LOWER)
local T_LEVEL       = math.max(T_UPPER, T_LOWER_START + LOWER_LEVEL * T_LOWER)   -- door open, ramp level

local CMD_CANOPY = 71                       -- iCommandPlaneFonar
local CMD_TOGGLE = device_commands.Button_1
local CMD_OPEN   = device_commands.Button_2
local CMD_CLOSE  = device_commands.Button_3

dev:listen_command(CMD_CANOPY)

local p_upper, p_lower, p_toes = get_param_handle("RAMP_UPPER"), get_param_handle("RAMP_LOWER"), get_param_handle("RAMP_TOES")
local p_state = get_param_handle("RAMP_STATE")
local p_target = get_param_handle("RAMP_TARGET")
local p_wow   = get_param_handle("WOW")

local t, target = 0.0, 0.0

local function open_target()
	return (p_wow:get() > 0.5) and T_TOTAL or T_LEVEL
end

local toes_installed = true

local function read_bool_option(id)
	local ok, v = pcall(get_aircraft_property, id)
	if (not ok or v == nil) and get_aircraft_property_or_nil then ok, v = pcall(get_aircraft_property_or_nil, id) end
	if ok and v ~= nil then return not (v == false or v == 0 or v == "false") end
	return nil
end

local function read_toes_option()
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
	local up = clamp01(t / T_UPPER)
	local lo = clamp01((t - T_LOWER_START) / T_LOWER)
	-- toes: on only with the ramp fully down and not heading closed
	local toes = toes_installed and lo >= 1 and target >= t
	if set_arg then
		set_arg(ARG_UPPER, up); set_arg(ARG_LOWER, lo); set_arg(ARG_TOES, 1)
		set_arg(ARG_TOES_SHOW, toes and 1 or 0)
		set_arg(ARG_DOOR, clamp01(lo / LOWER_LEVEL))
	end
	p_upper:set(up); p_lower:set(lo); p_toes:set(toes and 1 or 0)
	p_target:set(target > 0 and 1 or 0)
	-- 0 closed, 1 fully open, 0.75 level (airborne stop), 0.5 moving
	p_state:set((t <= 0) and 0 or ((t >= T_TOTAL) and 1 or ((t == T_LEVEL) and 0.75 or 0.5)))
end

function post_initialize()
	t, target = 0.0, 0.0
	read_toes_option()
	if read_bool_option("RAMP_DOWN_START") and ground_start() then
		t, target = T_TOTAL, T_TOTAL
	end
	apply()
	if not set_arg then
	end
end

function SetCommand(command, value)
	if command == CMD_CANOPY or command == CMD_TOGGLE then
		target = (target > 0) and 0 or open_target()
	elseif command == CMD_OPEN then
		target = open_target()
	elseif command == CMD_CLOSE then
		target = 0
	end
	apply()
end

local p_hyd2, p_ac = get_param_handle("HYD_PRESS_2"), get_param_handle("AC_POWER")
local function hyd_ok() return p_hyd2:get() >= 1500 or p_ac:get() > 0.5 end

function update()
	if target > T_LEVEL and p_wow:get() < 0.5 then target = T_LEVEL end
	if t ~= target and hyd_ok() then
		if t < target then t = math.min(target, t + DT) else t = math.max(target, t - DT) end
		apply()
	end
end

need_to_be_closed = false
