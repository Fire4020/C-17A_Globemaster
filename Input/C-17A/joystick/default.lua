local res = external_profile("Config/Input/Aircrafts/common_joystick_binding.lua")
local cscripts = folder .. "../../../Cockpit/Scripts/"
dofile(cscripts .. "devices.lua")
dofile(cscripts .. "command_defs.lua")
local keys = dofile(folder .. "../c17_keys.lua")({_ = _, devices = devices, dc = device_commands,
	gc = global_commands, seat = iCommandViewCockpitChangeSeat,
	nvg = iCommandViewNightVisionGogglesOn, nvg_up = iCommandPlane_Helmet_Brightess_Up,
	nvg_down = iCommandPlane_Helmet_Brightess_Down})

local axes = {
	{combos = defaultDeviceAssignmentFor("pitch"),  action = iCommandPlanePitch,        name = _('Pitch')},
	{combos = defaultDeviceAssignmentFor("roll"),   action = iCommandPlaneRoll,         name = _('Roll')},
	{combos = defaultDeviceAssignmentFor("rudder"), action = iCommandPlaneRudder,       name = _('Rudder')},
	{combos = defaultDeviceAssignmentFor("thrust"), action = iCommandPlaneThrustCommon, name = _('Throttle (all engines)')},
	{action = iCommandPlaneThrustLeft,  name = _('Throttle engines 1+2')},
	{action = iCommandPlaneThrustRight, name = _('Throttle engines 3+4')},
	{combos = defaultDeviceAssignmentFor("left_wheel_brake"),  action = iCommandLeftWheelBrake or 2112,  name = _('Wheel brake left (toe brake)')},
	{combos = defaultDeviceAssignmentFor("right_wheel_brake"), action = iCommandRightWheelBrake or 2113, name = _('Wheel brake right (toe brake)')},
	{action = iCommandWheelBrake or 2101, name = _('Wheel brakes (both)')},
}
res.axisCommands = res.axisCommands or {}
res.keyCommands  = res.keyCommands or {}
for i = #res.keyCommands, 1, -1 do
	if res.keyCommands[i].down == 71 then table.remove(res.keyCommands, i) end
end
for i, a in ipairs(axes) do table.insert(res.axisCommands, a) end
local function has(k)
	for _i, c in ipairs(res.keyCommands) do
		if (k.down and c.down == k.down) or (k.pressed and c.pressed == k.pressed) then return true end
	end
	return false
end
for i, k in ipairs(keys) do
	k.kb = nil
	local once = k.once; k.once = nil
	if not (once and has(k)) then table.insert(res.keyCommands, k) end
end
return res
