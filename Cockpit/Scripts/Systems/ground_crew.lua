-- C-17A ground crew items (device GROUND_CREW)
dofile(LockOn_Options.script_path .. "command_defs.lua")

local dev = GetSelf()
make_default_activity(0.2)
local p_event  = get_param_handle("C17_CHOCKS_EVENT")
local p_covers = get_param_handle("C17_COVERS_STATE")
local p_wow    = get_param_handle("WOW")

dev:listen_event("WheelChocksOn")
dev:listen_event("WheelChocksOff")
dev:listen_command(global_commands.CHOCKS_PLACE)
dev:listen_command(global_commands.CHOCKS_REMOVE)
dev:listen_command(global_commands.COVERS_PLACE)
dev:listen_command(global_commands.COVERS_REMOVE)
dev:listen_command(global_commands.EXTPWR_CONNECT)
dev:listen_command(global_commands.EXTPWR_DISCONNECT)
dev:listen_event("GroundPowerOn")
dev:listen_event("GroundPowerOff")
local p_extpwr = get_param_handle("EXT_PWR_CONNECTED")
local extpwr = false

local gnd_air = {connected = false, flowing = false}
local p_gnd_air_conn, p_gnd_air_flow = get_param_handle("GND_AIR_CONNECTED"), get_param_handle("GND_AIR_FLOWING")
local GND_AIR_CMD = {[global_commands.GNDAIR_CONNECT] = 1, [global_commands.GNDAIR_DISCONNECT] = 0,
                     [global_commands.GNDAIR_APPLY] = 2}
for c in pairs(GND_AIR_CMD) do dev:listen_command(c) end
local function ground_air_cmd(command)
	local k = GND_AIR_CMD[command]
	if k == nil then return false end
	if p_wow:get() < 0.5 then return true end
	if k == 1 then gnd_air.connected = true
	elseif k == 0 then gnd_air.connected = false; gnd_air.flowing = false
	else gnd_air.connected = true; gnd_air.flowing = true end
	return true
end

local ARG_COVERS, ARG_CHOCKS = 40, 499
local covers, drawn, chocks_drawn = false, nil, nil
local p_chocks = get_param_handle("C17_CHOCKS_STATE")

local function draw()
	p_covers:set(covers and 1 or 0)
	if not set_aircraft_draw_argument_value then return end
	local v = covers and 1 or 0
	if drawn ~= v then set_aircraft_draw_argument_value(ARG_COVERS, v); drawn = v end
	local c = (p_chocks:get() > 0.5) and 1 or 0
	if chocks_drawn ~= c then set_aircraft_draw_argument_value(ARG_CHOCKS, c); chocks_drawn = c end
end

function post_initialize()
	local birth = LockOn_Options.init_conditions and LockOn_Options.init_conditions.birth_place
	covers = (birth == "GROUND_COLD")
	extpwr = (birth == "GROUND_COLD")
	p_extpwr:set(extpwr and 1 or 0)
	p_covers:set(covers and 1 or 0)
end

function CockpitEvent(event, val)
	if event == "WheelChocksOn" then p_event:set(1)
	elseif event == "WheelChocksOff" then p_event:set(-1)
	elseif event == "GroundPowerOn" then if p_wow:get() > 0.5 then extpwr = true end
	elseif event == "GroundPowerOff" then extpwr = false end
end

function SetCommand(command, value)
	if ground_air_cmd(command) then return end
	if command == global_commands.CHOCKS_PLACE then p_event:set(1)
	elseif command == global_commands.CHOCKS_REMOVE then p_event:set(-1)
	elseif command == global_commands.COVERS_PLACE then
		if p_wow:get() > 0.5 then covers = true end
		draw()
	elseif command == global_commands.COVERS_REMOVE then
		covers = false
		draw()
	elseif command == global_commands.EXTPWR_CONNECT then
		if p_wow:get() > 0.5 then extpwr = true end
	elseif command == global_commands.EXTPWR_DISCONNECT then
		extpwr = false
	end
end

function update()
	if extpwr and p_wow:get() < 0.5 then extpwr = false end   -- airborne: the cord is gone
	p_extpwr:set(extpwr and 1 or 0)
	if p_wow:get() < 0.5 then gnd_air.connected = false; gnd_air.flowing = false end
	p_gnd_air_conn:set(gnd_air.connected and 1 or 0)
	p_gnd_air_flow:set(gnd_air.flowing and 1 or 0)
	draw()
end

need_to_be_closed = false
