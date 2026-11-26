-- FCS Actuator panel (overhead): TO 1C-17A-1 para 1-823, Fig 1-170
dofile(LockOn_Options.script_path .. "devices.lua")
dofile(LockOn_Options.script_path .. "command_defs.lua")

local dev = GetSelf()
local DT  = 0.1
make_default_activity(DT)

local EFCS_AT = 0

local P = get_param_handle
local KNOBS = {
	{name = "PITCH_TRIM", cmd = device_commands.Button_1, three = false},
	{name = "PITCH",      cmd = device_commands.Button_2, three = true},
	{name = "FLAPS",      cmd = device_commands.Button_3, three = false},
	{name = "ROLL",       cmd = device_commands.Button_4, three = true},
	{name = "YAW",        cmd = device_commands.Button_5, three = false},
}
local CMD_RESET = device_commands.Button_6
local by_cmd = {}
for _, k in ipairs(KNOBS) do
	k.mode = 0                         -- 0 EFCS, 1 MECH (PART) / OFF, 2 MECH FULL
	k.p_fail = P("FCS_" .. k.name .. "_FAIL")
	by_cmd[k.cmd] = k
	dev:listen_command(k.cmd)
end
dev:listen_command(CMD_RESET)

local p_trim, p_pitch, p_roll = P("FCS_PITCH_TRIM_MECH"), P("FCS_PITCH_MODE"), P("FCS_ROLL_MODE")
local p_yaw, p_flaps, p_resets = P("FCS_YAW_MECH"), P("FCS_FLAPS_OFF"), P("FCS_EFCS_RESETS")
local p_active = P("FCS_ACTR_ACTIVE")
local resets, synced = 0, false

-- argument value <-> mode
local function mode_of(k, v)
	local from_efcs = math.abs(v - EFCS_AT)              -- 0 at EFCS .. 1 at the far end
	if k.three then return math.floor(from_efcs * 2 + 0.5) end
	return from_efcs > 0.5 and 1 or 0
end
local function arg_of(k)
	local from_efcs = k.three and k.mode / 2 or k.mode
	return EFCS_AT == 1 and 1 - from_efcs or from_efcs
end

function SetCommand(command, value)
	local k = by_cmd[command]
	if k then k.mode = mode_of(k, value)
	elseif command == CMD_RESET and value > 0.5 then resets = resets + 1 end
end

function post_initialize()
	p_active:set(1)
end

function update()
	if not synced then
		synced = true
		for _, k in ipairs(KNOBS) do dev:performClickableAction(k.cmd, arg_of(k), false) end
	end
	local m = {}
	for _, k in ipairs(KNOBS) do m[k.name] = k.mode; k.p_fail:set(0) end
	local roll = m.ROLL
	if m.YAW == 1 and roll == 0 then roll = 1 end        -- yaw MECH: roll reverts to MECH PART
	p_trim:set(m.PITCH_TRIM)
	p_pitch:set(m.PITCH)
	p_roll:set(roll)
	p_yaw:set(m.YAW)
	p_flaps:set(m.FLAPS)
	p_resets:set(resets)
end

need_to_be_closed = false
