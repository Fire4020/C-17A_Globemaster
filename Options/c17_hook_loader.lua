local dir = ...
if type(dir) ~= "string" then return end
if rawget(_G, "C17A_HOOK_LOADER") then return end
rawset(_G, "C17A_HOOK_LOADER", true)

local ok_lfs, lfs = pcall(require, "lfs")
local LOG = nil
if ok_lfs and type(lfs) == "table" and lfs.writedir and io then
	local d = (lfs.writedir():gsub("[/\\]+$", ""):match("^(.*[/\\])[^/\\]+$") or lfs.writedir()) .. "DCS_C17/"
	pcall(lfs.mkdir, d)
	LOG = d .. "C17A_hook_loader.log"
end
local function say(text) end

local DCS = rawget(_G, "DCS")
if type(DCS) ~= "table" or type(DCS.setUserCallbacks) ~= "function" then say("no DCS.setUserCallbacks in this Lua state: the hook is not started here"); return end
local ok_um, UM = pcall(require, "UpdateManager")
if not ok_um or type(UM) ~= "table" or type(UM.add) ~= "function" then say("no UpdateManager here: the hook is not started"); return end

local function rigs_write()
	local db = rawget(_G, "db")
	local ds = type(db) == "table" and rawget(db, "drop_systems") or nil
	if type(ds) ~= "table" then say("rigs: no db.drop_systems in this Lua state"); return end
	local rows = {}
	for name, v in pairs(ds) do
		if type(v) == "table" and type(v.index) == "number" then
			rows[#rows + 1] = { v.index, type(v.elements) == "table" and #v.elements or 0, tostring(v.Name or name) }
		end
	end
	table.sort(rows, function(x, y) return x[1] < y[1] end)
	if not LOG then return end
	local f = io.open((LOG:gsub("C17A_hook_loader%.log$", "C17A_drop_systems.txt")), "w")
	if not f then say("rigs: the list could not be written"); return end
	for _, r in ipairs(rows) do f:write(string.format("%d|%d|%s\n", r[1], r[2], r[3])) end
	f:close()
	say("rigs: " .. #rows .. " written to C17A_drop_systems.txt")
end

local t0, started, driving, told = os.clock(), false, false, nil
local function start()
	started = true
	local okr, whyr = pcall(rigs_write)
	if not okr then say("rigs: failed: " .. tostring(whyr)) end
	if package.loaded["C17A_cargo_hook"] then say("the hook is already loaded (a copy in Saved Games?)"); return end
	local f, err = loadfile(dir .. "/Hooks/C17A_cargo_hook.lua")
	if not f then say("the hook could not be read: " .. tostring(err)); return end
	local ok, why = pcall(f)
	say(ok and "hook started from the mod folder" or ("the hook failed to start: " .. tostring(why)))
end
local function tick()
	local ok, err = pcall(function()
		if not started then
			if package.loaded["MultiplayerSelectRoleDialog"] or os.clock() - t0 > 90 then start() end
			return
		end
		local unit = nil
		pcall(function() unit = DCS.getPlayerUnitType() end)
		local H = package.loaded["C17A_cargo_hook"]
		if type(H) ~= "table" or type(H.callbacks) ~= "table" then return end
		local in_c17 = (unit == "C-17A_GM")
		local now = DCS.getRealTime()
		local called = (now - (H.frame_t or -100)) < 3
		if in_c17 and not called then
			if not driving then
				driving = true
				H.driven = true
				pcall(H.callbacks.onSimulationStart)
				H.driven = false
			end
			H.driven = true
			pcall(H.callbacks.onSimulationFrame)
			H.driven = false
		elseif driving and (called or not in_c17) then
			driving = false
			if not called then pcall(H.callbacks.onSimulationStop) end
		end
		local state = not in_c17 and "idle" or (driving and "run from the update loop (DCS does not call the hook)" or "called by DCS")
		if state ~= told then told = state; say("in the C-17: " .. tostring(in_c17) .. " - the hook is " .. state) end
	end)
	if not ok and told ~= err then told = err; say("error: " .. tostring(err)) end
end
local ok, err = pcall(UM.add, tick)
say(ok and "waiting for DCS's own hooks to load" or ("UpdateManager.add failed: " .. tostring(err)))
