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
local LOGGING = false
local function say(text)
	if not (LOG and LOGGING) then return end
	local f = io.open(LOG, "a")
	if f then f:write(os.date("%H:%M:%S") .. "  " .. text .. "\n"); f:close() end
end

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

local gui = { state = "new", told = nil }
local function gui_say(text) if gui.told ~= text then gui.told = text; say("crate DLL: " .. text) end end
local function gui_load()
	gui.state = "failed"
	local copy = (dir .. "/bin/C17A_EFM.dll"):gsub("/", "\\")
	if type(package) ~= "table" or type(package.loadlib) ~= "function" then gui_say("package.loadlib is not available"); return end
	local open, why = package.loadlib(copy, "luaopen_C17A_gui")
	if not open then gui_say("the DLL could not be loaded: " .. tostring(why)); return end
	local ok, err = pcall(open)
	if not ok then gui_say("the DLL's start failed: " .. tostring(err)); return end
	if type(rawget(_G, "c17_gui_tick")) ~= "function" then gui_say("the DLL loaded but gave no c17_gui_tick (an older build?)"); return end
	gui.state = "ready"
	gui_say("loaded " .. copy)
end
local function gui_tick(unit)
	if unit ~= "C-17A_GM" then return end
	if gui.state == "new" then gui_load() end
	if gui.state ~= "ready" then return end
	local H = package.loaded["C17A_cargo_hook"]
	if type(H) == "table" and type(H.gui_t) == "number" and DCS.getRealTime() - H.gui_t < 1 then return end
	local ok, err = pcall(c17_gui_tick)
	if not ok then gui_say("the tick failed: " .. tostring(err)); gui.state = "failed" end
end

local wprof = { on = false, stack = nil }
local WALK_PROFILE = "c-17-loadmaster"
local function wprof_say(text)
	if not (LOG and LOGGING) then return end
	local f = io.open((LOG:gsub("C17A_hook_loader%.log$", "walk_profile.log")), "a")
	if f then f:write(os.date("%H:%M:%S") .. "  " .. text .. "\n"); f:close() end
end
local function walk_profile_tick(unit)
	wprof.unit = unit or wprof.unit
	if unit ~= "C-17A_GM" then rawset(_G, "C17_WALK_ACTIVE", false) end
	local want = rawget(_G, "C17_WALK_ACTIVE") == true
	if want == wprof.on then return end
	wprof.on = want
	local ok, err = pcall(function()
		local Input = rawget(_G, "Input") or require("Input")
		if want then
			wprof.stack = Input.getLayerStack()
			local layer = require("Input.Data").getUnitMarker() .. WALK_PROFILE
			local have = false
			for _i, n in ipairs(Input.getLoadedLayers() or {}) do if n == layer then have = true end end
			if not have then require("Input.Loader").createUnitLayer(WALK_PROFILE, dir .. "/Input/C-17A_Loadmaster") end
			Input.setTopLayer(layer)
			wprof_say("walking: layer " .. layer .. (have and " (was loaded)" or " (made)") .. " on top; before: "
				.. (type(wprof.stack) == "table" and table.concat(wprof.stack, ", ") or tostring(wprof.stack)))
		elseif wprof.stack then
			Input.setLayerStack(wprof.stack)
			wprof_say("sat down: the layers put back (" .. tostring(rawget(_G, "C17_WALK_LAG_MS")) .. " ms after the camera was let go)")
			wprof.stack = nil
		end
	end)
	if not ok then wprof_say("failed: " .. tostring(err)) end
end

rawset(_G, "c17_walk_profile_now", function() if wprof.unit == "C-17A_GM" then pcall(walk_profile_tick, wprof.unit) end end)

local watch = { state = "new", t = -10, ids = {}, told = nil }
local function watch_say(text)
	if watch.told == text or not LOG then return end
	watch.told = text
	local f = io.open((LOG:gsub("C17A_hook_loader%.log$", "C17A_watch.log")), "a")
	if f then f:write(os.date("%H:%M:%S") .. "  " .. text .. "\n"); f:close() end
end
local function watch_load()
	watch.state = "failed"
	local src = io.open(dir .. "/bin/C17A_EFM.dll", "rb")
	if not src then watch_say("the mod's DLL was not found at " .. dir .. "/bin/C17A_EFM.dll"); return end
	local bytes = src:read("*a"); src:close()
	local copy = LOG:gsub("C17A_hook_loader%.log$", "C17A_watch.dll")
	local dst = io.open(copy, "wb")
	local fresh = false
	if dst then dst:write(bytes); dst:close(); fresh = true end
	if type(package) ~= "table" or type(package.loadlib) ~= "function" then watch_say("package.loadlib is not available"); return end
	local open, why = package.loadlib(copy, "luaopen_C17A_watch")
	if not open then watch_say("the DLL could not be loaded (an older build?): " .. tostring(why)); return end
	local ok, err = pcall(open)
	if not ok then watch_say("the DLL's start failed: " .. tostring(err)); return end
	if type(rawget(_G, "c17_watch")) ~= "function" then watch_say("the DLL loaded but gave no c17_watch"); return end
	if type(rawget(_G, "c17_watch_dir")) == "function" then pcall(c17_watch_dir, (dir:gsub("/", "\\"))) end
	watch.state = "ready"
	watch_say("watching: loaded " .. copy .. (fresh and "" or " (an EARLIER copy: it could not be replaced)"))
end
local function watch_tick()
	if not LOG or watch.state == "failed" then return end
	local E = rawget(_G, "Export")
	if type(E) ~= "table" or type(E.LoGetWorldObjects) ~= "function" then watch_say("no Export.LoGetWorldObjects in this Lua state: other players' drops are not drawn"); return end
	local now = os.clock()
	if now - watch.t > 1 then                             -- which C-17s are about: once a second
		watch.t = now
		local ids, own = {}, nil
		pcall(function() own = E.LoGetPlayerPlaneId() end)
		local ok, objs = pcall(E.LoGetWorldObjects)
		if ok and type(objs) == "table" then
			for id, o in pairs(objs) do
				if type(o) == "table" and o.Name == "C-17A_GM" and id ~= own and #ids < 12 then ids[#ids + 1] = id end
			end
		end
		watch.ids = ids
	end
	if #watch.ids == 0 and watch.state ~= "ready" then return end
	if watch.state == "new" then watch_load() end
	if watch.state ~= "ready" then return end
	local t = 0
	pcall(function() t = DCS.getModelTime() end)
	local ok, err = pcall(c17_watch, t, unpack(watch.ids))
	if not ok then watch_say("the watch failed: " .. tostring(err)); watch.state = "failed"; return end
	if #watch.ids > 0 then watch_say("watching " .. #watch.ids .. " C-17(s)") end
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
		pcall(gui_tick, unit)
		pcall(walk_profile_tick, unit)
		pcall(watch_tick)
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
