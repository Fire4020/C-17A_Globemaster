-- C-17A loadmaster, walking (Systems/walk.lua): the keys while he is up
local res = external_profile("Config/Input/Aircrafts/common_keyboard_binding.lua")
local cscripts = folder .. "../../../Cockpit/Scripts/"
dofile(cscripts .. "command_defs.lua")
local keys = dofile(folder .. "../walk_keys.lua")({_ = _, gc = global_commands})

res.keyCommands = res.keyCommands or {}
local taken = {}                                     -- plain keys the walking commands use
for _i, k in ipairs(keys) do
	for _j, c in ipairs(k.kb or {}) do
		if not c.reformers or #c.reformers == 0 then taken[c.key] = true end
	end
end
for i = #res.keyCommands, 1, -1 do
	local drop = false
	for _j, c in ipairs(res.keyCommands[i].combos or {}) do
		local fkey = type(c.key) == "string" and c.key:match("^F(%d+)$")
		if fkey and tonumber(fkey) >= 2 then drop = true end                       -- outside views
		if taken[c.key] and (not c.reformers or #c.reformers == 0) then drop = true end
	end
	if drop then table.remove(res.keyCommands, i) end
end
for _i, k in ipairs(keys) do
	k.combos, k.kb = k.kb, nil
	table.insert(res.keyCommands, k)
end
for n = 2, 12 do
	table.insert(res.keyCommands, {combos = {{key = 'F' .. n}}, down = global_commands.WALK_NOP,
		name = _('(outside views are off while walking: F' .. n .. ')'), category = _('Loadmaster')})
end
return res
