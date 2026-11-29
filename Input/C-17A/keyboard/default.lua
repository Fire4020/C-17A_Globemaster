local res = external_profile("Config/Input/Aircrafts/common_keyboard_binding.lua")
local cscripts = folder .. "../../../Cockpit/Scripts/"
dofile(cscripts .. "devices.lua")
dofile(cscripts .. "command_defs.lua")
local keys = dofile(folder .. "../c17_keys.lua")({_ = _, devices = devices, dc = device_commands,
	gc = global_commands, seat = iCommandViewCockpitChangeSeat,
	nvg = iCommandViewNightVisionGogglesOn, nvg_up = iCommandPlane_Helmet_Brightess_Up,
	nvg_down = iCommandPlane_Helmet_Brightess_Down})

res.keyCommands = res.keyCommands or {}
for i = #res.keyCommands, 1, -1 do
	if res.keyCommands[i].down == 71 then table.remove(res.keyCommands, i) end
end
local function has(k)
	for _i, c in ipairs(res.keyCommands) do
		if (k.down and c.down == k.down) or (k.pressed and c.pressed == k.pressed) then return true end
	end
	return false
end
for i, k in ipairs(keys) do
	k.combos, k.kb = k.kb, nil
	local once = k.once; k.once = nil
	if not (once and has(k)) then table.insert(res.keyCommands, k) end
end
return res
