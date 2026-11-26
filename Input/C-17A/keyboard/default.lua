local res = external_profile("Config/Input/Aircrafts/common_keyboard_binding.lua")
local cscripts = folder .. "../../../Cockpit/Scripts/"
dofile(cscripts .. "devices.lua")
dofile(cscripts .. "command_defs.lua")
local keys = dofile(folder .. "../c17_keys.lua")({_ = _, devices = devices, dc = device_commands,
	gc = global_commands, seat = iCommandViewCockpitChangeSeat})

res.keyCommands = res.keyCommands or {}
for i = #res.keyCommands, 1, -1 do
	if res.keyCommands[i].down == 71 then table.remove(res.keyCommands, i) end
end
for i, k in ipairs(keys) do
	k.combos, k.kb = k.kb, nil
	table.insert(res.keyCommands, k)
end
return res
