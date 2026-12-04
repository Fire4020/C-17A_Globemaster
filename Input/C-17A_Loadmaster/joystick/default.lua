-- C-17A loadmaster, walking (Systems/walk.lua): joystick / button profile - DCS's common
local res = external_profile("Config/Input/Aircrafts/common_joystick_binding.lua")
local cscripts = folder .. "../../../Cockpit/Scripts/"
dofile(cscripts .. "command_defs.lua")
local keys = dofile(folder .. "../walk_keys.lua")({_ = _, gc = global_commands})
res.keyCommands = res.keyCommands or {}
for _i, k in ipairs(keys) do
	k.kb = nil
	table.insert(res.keyCommands, k)
end
return res
