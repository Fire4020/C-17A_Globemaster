-- C-17A ground crew items (device GROUND_CREW)
dofile(LockOn_Options.script_path .. "command_defs.lua")

local dev = GetSelf()
make_default_activity(0.2)
local p_event  = get_param_handle("C17_CHOCKS_EVENT")
local p_covers = get_param_handle("C17_COVERS_STATE")
local p_wow    = get_param_handle("WOW")
local p_chief_off, p_alert = get_param_handle("C17_CHIEF_OFF"), get_param_handle("C17_ALERT")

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

local ARG_COVERS, ARG_CHOCKS, ARG_CHOCKS_R = 40, 499, 498
local covers, drawn, chocks_drawn, chocks_r_drawn = false, nil, nil, nil
local p_chocks_l, p_chocks_r = get_param_handle("C17_CHOCKS_L"), get_param_handle("C17_CHOCKS_R")   -- from the EFM: each side's chock

local function draw()
	p_covers:set(covers and 1 or 0)
	if not set_aircraft_draw_argument_value then return end
	local v = covers and 1 or 0
	if drawn ~= v then set_aircraft_draw_argument_value(ARG_COVERS, v); drawn = v end
	local c = (p_chocks_l:get() > 0.5) and 1 or 0
	if chocks_drawn ~= c then set_aircraft_draw_argument_value(ARG_CHOCKS, c); chocks_drawn = c end
	local r = (p_chocks_r:get() > 0.5) and 1 or 0
	if chocks_r_drawn ~= r then set_aircraft_draw_argument_value(ARG_CHOCKS_R, r); chocks_r_drawn = r end
end

function post_initialize()
	local birth = LockOn_Options.init_conditions and LockOn_Options.init_conditions.birth_place
	covers = (birth == "GROUND_COLD")
	extpwr = (birth == "GROUND_COLD")
	p_extpwr:set(extpwr and 1 or 0)
	p_covers:set(covers and 1 or 0)
	-- the crew chief's two settings
	local off = false
	if get_plugin_option_value then
		local ok, v = pcall(get_plugin_option_value, "C17A", "CrewChief", "local")
		if ok and (v == 0 or v == false) then off = true end
	end
	p_chief_off:set(off and 1 or 0)
	local ok, a = false, nil
	if get_aircraft_property then ok, a = pcall(get_aircraft_property, "ALERT") end
	if (not ok or a == nil) and get_aircraft_property_or_nil then ok, a = pcall(get_aircraft_property_or_nil, "ALERT") end
	p_alert:set((ok and (a == true or a == 1)) and 1 or 0)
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

local p_expired = get_param_handle("C17_EXPIRED")
local expired_t = 0

function update()
	if p_expired:get() > 0.5 then
		expired_t = expired_t - 0.2
		if expired_t <= 0 then
			expired_t = 20
			pcall(print_message_to_user, "C-17A test build has expired (Dec 25 2026). Please get the current version.", 15)
		end
	end
	if extpwr and p_wow:get() < 0.5 then extpwr = false end   -- airborne: the cord is gone
	p_extpwr:set(extpwr and 1 or 0)
	if p_wow:get() < 0.5 then gnd_air.connected = false; gnd_air.flowing = false end
	p_gnd_air_conn:set(gnd_air.connected and 1 or 0)
	p_gnd_air_flow:set(gnd_air.flowing and 1 or 0)
	draw()
end

need_to_be_closed = false
