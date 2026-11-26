-- Fire / smoke detection panel (checklist switches - no fire simulation yet)
dofile(LockOn_Options.script_path .. "command_defs.lua")

local dev = GetSelf()
local DT  = 0.1
make_default_activity(DT)

local DET_COUNT     = 10
local CMD_DET_FIRST = 80
local CMD_SMOKE_ARM = device_commands.Button_90
local CMD_SMOKE_TST = device_commands.Button_91

-- state
local det_on    = {}
local smoke_arm = false
local smoke_tst = false

-- parameters
local p_det = {}
for i = 1, DET_COUNT do p_det[i] = get_param_handle("SW_FIRE_DET_" .. i) end
local p_smoke_arm   = get_param_handle("SW_SMOKE_DET_ARM")
local p_smoke_tst   = get_param_handle("SW_SMOKE_DET_TEST")
local p_smoke_light = get_param_handle("SMOKE_DET_TEST_LIGHT")
local p_det_off = {}
for i = 1, DET_COUNT do p_det_off[i] = get_param_handle("FIRE_DET_OFF_" .. i) end
local p_dc          = get_param_handle("DC_POWER")      -- from the DLL (or BATTERY_ON without it)
local p_battery     = get_param_handle("BATTERY_ON")

local cmd_to_det = {}                       -- command id -> detector number
for i = 1, DET_COUNT do
	local cmd = device_commands["Button_" .. (CMD_DET_FIRST + i - 1)]
	cmd_to_det[cmd] = i
	dev:listen_command(cmd)
end
dev:listen_command(CMD_SMOKE_ARM)
dev:listen_command(CMD_SMOKE_TST)

local function push()
	for i = 1, DET_COUNT do p_det[i]:set(det_on[i] and 1 or 0) end
	p_smoke_arm:set(smoke_arm and 1 or 0)
	p_smoke_tst:set(smoke_tst and 1 or 0)
end

-- DCS callbacks
function post_initialize()
	local birth = LockOn_Options.init_conditions.birth_place
	local hot   = (birth == "GROUND_HOT" or birth == "AIR_HOT")
	for i = 1, DET_COUNT do
		det_on[i] = hot
	end
	smoke_arm = hot
	smoke_tst = false
	push()
end

function SetCommand(command, value)
	local i = cmd_to_det[command]
	if i then
		if value > 0.5 then det_on[i] = not det_on[i] end   -- toggle on press, ignore the release
	elseif command == CMD_SMOKE_ARM then
		smoke_arm = value > 0.5
	elseif command == CMD_SMOKE_TST then
		smoke_tst = value > 0.5                 -- held while the mouse button is down
	end
	push()
end

function update()
	local dc = p_dc:get() > 0.5 or p_battery:get() > 0.5
	p_smoke_light:set((smoke_tst and dc) and 1 or 0)
	for i = 1, DET_COUNT do
		p_det_off[i]:set((dc and not det_on[i]) and 1 or 0)
	end
end

need_to_be_closed = false
