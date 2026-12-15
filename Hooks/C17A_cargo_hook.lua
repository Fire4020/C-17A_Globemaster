-- C-17A Globemaster III: cargo hook (GameGUI hook)
if package.loaded["C17A_cargo_hook"] then return end
local SHARED = {callbacks = nil, frame_t = -100, driven = false}
package.loaded["C17A_cargo_hook"] = SHARED

local lfs, io, os = require("lfs"), io, os
local net = require("net")
local DIR = (lfs.writedir():gsub("[/\\]+$", ""):match("^(.*[/\\])[^/\\]+$") or lfs.writedir()) .. "DCS_C17/"
lfs.mkdir(DIR)
local REQUEST, LIST = DIR .. "C17A_cargo_hookreq.txt", DIR .. "C17A_cargo_hooklist.txt"
local WAREHOUSE = DIR .. "C17A_cargo_warehouse.txt"
local EXTRAS = DIR .. "C17A_cargo_crates.txt"

local LOG = false
local function warn(msg)
	if not LOG then return end
	pcall(function() log.write("C17", log.WARNING, "C-17A cargo hook: " .. tostring(msg)) end)
end

-- the rearm window's cargo functions, in whichever Lua state has them
local STATES = {"gui", "config", "mission", "export", "server", "scripting"}
local REMOTE_FIND = [[
	local M = (package and package.loaded and package.loaded["MissionResourcesDialog"]) or MissionResourcesDialog
	if type(M) == "table" and type(M.get_nearby_cargo) == "function" and type(M.load_selected_cargo) == "function" then return "yes" end
	return "no"
]]
local REMOTE_LIST = [[
	local M = (package and package.loaded and package.loaded["MissionResourcesDialog"]) or MissionResourcesDialog
	if type(M) ~= "table" or type(M.get_nearby_cargo) ~= "function" then return "" end
	local out = {}
	local function add(tag, t)
		for _i, o in pairs(t or {}) do
			if type(o) == "table" and o.id ~= nil then
				out[#out + 1] = tag .. "|" .. tostring(o.id) .. "|" .. tostring(o.mass or 0) .. "|" .. tostring(o.name):gsub("[|\r\n]", " ")
			end
		end
	end
	add("near", M.get_nearby_cargo())
	if type(M.get_actual_cargo_data) == "function" then add("board", M.get_actual_cargo_data()) end
	return table.concat(out, "\n")
]]
local REMOTE_LOAD_ID = [[
	local M = (package and package.loaded and package.loaded["MissionResourcesDialog"]) or MissionResourcesDialog
	if type(M) ~= "table" or type(M.load_selected_cargo) ~= "function" then return "no functions" end
	M.load_selected_cargo(%d)
	return "asked"
]]
local REMOTE_LOAD = [[
	local M = (package and package.loaded and package.loaded["MissionResourcesDialog"]) or MissionResourcesDialog
	if type(M) ~= "table" or type(M.get_nearby_cargo) ~= "function" or type(M.load_selected_cargo) ~= "function" then return "no functions" end
	local index, want = %d, %q
	local rows = {}
	for _i, o in pairs(M.get_nearby_cargo() or {}) do if type(o) == "table" then rows[#rows + 1] = o end end
	local pick
	for _i, o in ipairs(rows) do
		local nm = tostring(o.name)
		if nm ~= "" and (want:find(nm, 1, true) or nm:find(want, 1, true)) then pick = o; break end
	end
	pick = pick or rows[index] or (#rows == 1 and rows[1]) or nil
	if not pick or pick.id == nil then return "nothing to load" end
	M.load_selected_cargo(pick.id)
	return "asked"
]]
local REMOTE_SUPPLY = [[
	local M = (package and package.loaded and package.loaded["MissionResourcesDialog"]) or MissionResourcesDialog
	local P = package and package.loaded and package.loaded["CargoResourcePayloadEdit"]
	local W = package and package.loaded and package.loaded["CargoWrapEdit"]
	local avail, has, jet, gas, meth, diesel, nw, na, uw, ua, wrap, wn, wait, left = -1, 0, 0, 0, 0, 0, 0, 0, 0, 0, -1, 0, -1, -1
	pcall(function() if type(M) == "table" and type(M.is_dynamic_cargo_available) == "function" then avail = M.is_dynamic_cargo_available() and 1 or 0 end end)
	pcall(function()
		if type(P) ~= "table" or type(P.requestWarehouseState) ~= "function" then return end
		local st = P.requestWarehouseState()
		if type(st) ~= "table" then return end
		has = 1
		jet, gas, meth, diesel = tonumber(st.jet_fuel) or 0, tonumber(st.gasoline) or 0, tonumber(st.methanol_mixture) or 0, tonumber(st.diesel) or 0
		for _k, o in pairs(st.weapons or {}) do if type(o) == "table" and (tonumber(o.amount) or 0) > 0 then nw = nw + 1 end end
		for _k, o in pairs(st.aircrafts or {}) do if type(o) == "table" and (tonumber(o.amount) or 0) > 0 then na = na + 1 end end
		uw = st.unlimitedMunitions and 1 or 0
		ua = st.unlimitedAircrafs and 1 or 0
	end)
	pcall(function()
		if type(P) ~= "table" or type(P.getAllowedAttemptsToCreate) ~= "function" then return end
		local t, count = P.getAllowedAttemptsToCreate()
		if t ~= nil then wait = math.max(0, t - P.getAbsoluteModelTime()); left = tonumber(count) or -1 end
	end)
	pcall(function()
		if type(W) ~= "table" then return end
		wrap = W.wrap_selected_unit_available and 1 or 0
		if type(W.get_nearby_units_available_for_transportation) == "function" then
			local u = W.get_nearby_units_available_for_transportation()
			if type(u) == "table" then for _i in pairs(u) do wn = wn + 1 end end
		end
	end)
	return string.format("supply|%d|%d|%.3f|%.3f|%.3f|%.3f|%d|%d|%d|%d|%d|%d|%.0f|%d", avail, has, jet, gas, meth, diesel, nw, na, uw, ua, wrap, wn, wait, left)
]]
local REMOTE_CRATE_UI = [[
	local P = package and package.loaded and package.loaded["CargoResourcePayloadEdit"]
	if type(P) ~= "table" or type(P.make_new) ~= "function" then return "no crate editor" end
	P.make_new()
	return "asked"
]]
local REMOTE_WRAP_UI = [[
	local W = package and package.loaded and package.loaded["CargoWrapEdit"]
	if type(W) ~= "table" or type(W.show) ~= "function" then return "no wrap window" end
	if not W.wrap_selected_unit_available then return "DCS does not offer wrapping here" end
	W.show(true)
	return "asked"
]]
local function remote(state, code)
	if state == "local" then
		local f, err = loadstring(code)
		if not f then return nil, "error: " .. tostring(err) end
		local ok, r = pcall(f)
		if not ok then return nil, "error: " .. tostring(r) end
		return tostring(r), "true"
	end
	local ok, a, b = pcall(net.dostring_in, state, code)
	if not ok then return nil, "error: " .. tostring(a) end
	return tostring(a), tostring(b)
end
local function find_state()
	if remote("local", REMOTE_FIND) == "yes" then return "local" end
	for _i, st in ipairs(STATES) do
		if remote(st, REMOTE_FIND) == "yes" then return st end
	end
	return nil
end

-- a vehicle and its cargo twin
local TWINS = {
	["Hummer"]               = {"C17_Cargo_HMMWV", 2400},
	["M1043 HMMWV Armament"] = {"C17_Cargo_HMMWV_M1043", 3000},
	["M1045 HMMWV TOW"]      = {"C17_Cargo_HMMWV_M1045", 3000},
	["M 818"]                = {"C17_Cargo_M818", 9500},
	["LAV-25"]               = {"C17_Cargo_LAV25", 12800},
	["M1134 Stryker ATGM"]   = {"C17_Cargo_M1134", 18700},
	["M-2 Bradley"]          = {"C17_Cargo_M2", 27600},
	["BRDM-2"]               = {"C17_Cargo_BRDM2", 7000},
	["M-1 Abrams"]           = {"C17_Cargo_M1A2", 63000},
	["M1A2C_SEP_V3"]         = {"C17_Cargo_M1A2C_SEP_V3", 66800},
}
local function twins_text()
	local rows = {}
	for vtype, c in pairs(TWINS) do rows[#rows + 1] = string.format("[%q] = {%q, %d}", vtype, c[1], c[2]) end
	return "local TWINS = {" .. table.concat(rows, ", ") .. "}\n"
end
local VCARGO = [==[
	local ok, err = pcall(function()
		local u = Unit.getByName(NAME)
		if not u or not u:isExist() then error("no unit of that name") end
		if WHO then                                         -- asked for by a player on the server: only a vehicle at his aircraft
			local a = Unit.getByName(WHO)
			if not a or not a:isExist() then error("the aircraft that asked is not there") end
			local p, q = u:getPoint(), a:getPoint()
			if math.sqrt((p.x - q.x) ^ 2 + (p.z - q.z) ^ 2) > 250 then error("too far from the aircraft") end
		end
		local vtype = u:getTypeName()
		local c = TWINS[vtype]
		if not c then error("a " .. tostring(vtype) .. " cannot be packed: it has no cargo model yet") end
		local pos, ctry = u:getPosition(), u:getCountry()
		-- its paint: what an earlier unpack gave it, else what the mission gave the unit of this name
		-- its paint: what an earlier unpack gave it, else what the mission gave the unit of this name
		local livery = C17A_LIVERY and C17A_LIVERY[NAME]
		if not livery then
			pcall(function()
				for _s, side in pairs(env.mission.coalition) do
					for _c, country in pairs(side.country or {}) do
						for _g, g in pairs((country.vehicle and country.vehicle.group) or {}) do
							for _u, un in pairs(g.units or {}) do if un.name == NAME and un.livery_id then livery = un.livery_id end end
						end
					end
				end
			end)
		end
		u:destroy()
		C17A_PACKED = C17A_PACKED or {}                     -- cargo name -> what it is (kept for unpacking)
		C17A_PACKED["[V] " .. NAME] = {vtype = vtype, ctype = c[1], ctry = ctry, livery = livery}
		timer.scheduleFunction(function()
			local ok2, err2 = pcall(function()
				local st = coalition.addStaticObject(ctry, {type = c[1], name = "[V] " .. NAME, category = "Cargos", canCargo = true, mass = c[2],
					x = pos.p.x, y = pos.p.z, heading = math.atan2(pos.x.z, pos.x.x), dead = false, livery_id = livery})
				if not st then error("the cargo object " .. c[1] .. " could not be made (is Database/db_C17_Cargos.lua loaded?)") end
			end)
			trigger.action.outText(ok2 and ("C-17: " .. NAME .. " is packed and ready to load") or ("C-17: " .. NAME .. ": " .. tostring(err2)), 10)
		end, nil, timer.getTime() + 1.0)
	end)
	if not ok then trigger.action.outText("C-17: " .. NAME .. ": " .. tostring(err), 10) end
]==]
local TO_VEHICLE = [==[
	-- the vehicle itself, a second from now (made in the same instant as what stood there is removed, DCS stacks them)
	-- the vehicle itself, a second from now (made in the same instant as what stood there is removed, DCS stacks them)
	local function make_vehicle(vtype, ctry, x, z, heading)
		local uname = NAME:gsub("^%[V%] ", "")
		local livery = C17A_PACKED and C17A_PACKED[NAME] and C17A_PACKED[NAME].livery      -- the paint it was packed in
		C17A_LIVERY = C17A_LIVERY or {}; C17A_LIVERY[uname] = livery                          -- (kept: the mission does not know this new unit)
		if C17A_PACKED then C17A_PACKED[NAME] = nil end
		timer.scheduleFunction(function()
			local ok2, err2 = pcall(function()
				coalition.addGroup(ctry, Group.Category.GROUND, {name = uname .. " #" .. SEQ, task = "Ground Nothing", units = {
					{name = uname, type = vtype, skill = "Average", heading = heading, x = x, y = z, livery_id = livery,
					 playerCanDrive = true, transportable = {randomTransportable = true}}}})
			end)
			if not ok2 then env.warning("C-17A cargo: " .. NAME .. ": the vehicle could not be made: " .. tostring(err2)) end
		end, nil, timer.getTime() + 1.0)
	end
	local function to_vehicle(obj)
		local ok, err = pcall(function()
			local st = obj or StaticObject.getByName(NAME)
			if not st or not st:isExist() then error("no cargo of that name") end
			if WHO and not obj then                             -- (as for packing: only at the asking player's aircraft)
				local a = Unit.getByName(WHO)
				if not a or not a:isExist() then error("the aircraft that asked is not there") end
				local p, q = st:getPoint(), a:getPoint()
				if math.sqrt((p.x - q.x) ^ 2 + (p.z - q.z) ^ 2) > 300 then error("too far from the aircraft") end
			end
			local info = C17A_PACKED and C17A_PACKED[NAME]
			local vtype, ctry = info and info.vtype, info and info.ctry
			if not vtype then
				local ctype = st:getTypeName()
				for t, c in pairs(TWINS) do if c[1] == ctype then vtype = t end end
				if not vtype then error(tostring(ctype) .. " is not a packed vehicle") end
			end
			if not ctry then ctry = st:getCountry() end
			local pos = st:getPosition()
			st:destroy()
			make_vehicle(vtype, ctry, pos.p.x, pos.p.z, math.atan2(pos.x.z, pos.x.x))
		end)
		if not ok then trigger.action.outText("C-17: " .. NAME .. ": " .. tostring(err), 10) end
	end
]==]
local VUNIT = TO_VEHICLE .. "\tto_vehicle()\n"
local HALO = [==[
	local ok, err = pcall(function()
		local mx, mz, gn, rest = NAME:match("^(%S+) (%S+) (%S+) (.+)$")
		local men = {}
		for id, x, z, hdg, vt in tostring(rest):gmatch("(%d+):(%-?[%d%.]+):(%-?[%d%.]+):(%-?[%d%.]+):?(%S*)") do
			men[#men + 1] = {id = tonumber(id), x = tonumber(x), z = tonumber(z), hdg = tonumber(hdg), vtype = (vt ~= "") and vt:gsub("~", " ") or nil}
		end
		if #men == 0 then error("the request was not understood: " .. tostring(NAME)) end
		local ctry, own = nil, nil
		local a = nil
		pcall(function() a = (WHO and Unit.getByName(WHO)) or world.getPlayer() end)
		if a then pcall(function() own = a:getCountry() end) end
		C17A_HALO_N = (C17A_HALO_N or 0) + 1
		local gname = ((gn and gn ~= "-") and (gn:gsub("~", " ")) or "HALO") .. " " .. C17A_HALO_N
		local units = {}
		for i, m in ipairs(men) do
			local vtype = m.vtype or "Soldier M4"
			if not m.vtype and m.id and m.id > 0 then
				local u = {id_ = m.id}
				pcall(function()
					local d = Unit.getDesc(u)
					if d and d.category == Unit.Category.GROUND_UNIT then
						local t, c = Unit.getTypeName(u), Unit.getCountry(u)
						if type(t) == "string" and t ~= "" then vtype = t end
						if c and not ctry then ctry = c end
					end
				end)
			end
			units[i] = {name = (#men == 1) and gname or (gname .. "-" .. i), type = vtype, skill = "Average", heading = math.rad(m.hdg or 0), x = m.x, y = m.z, playerCanDrive = false}
		end
		ctry = ctry or own
		if not ctry then error("no country to make them for (the aircraft was not found)") end
		local g = coalition.addGroup(ctry, Group.Category.GROUND, {name = gname, task = "Ground Nothing", units = units})
		if not g then error("DCS made no group (" .. #units .. " of " .. tostring(units[1].type) .. ")") end
		mx, mz = tonumber(mx), tonumber(mz)
		if mx and mz then
			timer.scheduleFunction(function()
				local ok2, err2 = pcall(function()
					local grp = Group.getByName(gname)
					if not grp then error("the group is gone") end
					local at = men[1]
					pcall(function() local p = grp:getUnit(1):getPoint(); at = {x = p.x, z = p.z} end)
					-- where the group is: its first man still there, and how far the others are from him
					local function where()
						local g2 = Group.getByName(gname)
						local us = g2 and g2:isExist() and g2:getUnits() or {}
						local lead, spread = nil, 0
						for _i, u in ipairs(us) do
							local okp, p = pcall(function() return u:getPoint() end)
							if okp and p then
								if not lead then lead = p else spread = math.max(spread, math.sqrt((p.x - lead.x) ^ 2 + (p.z - lead.z) ^ 2)) end
							end
						end
						return g2, lead, spread, #us
					end
					local function send(g2, from)
						g2:getController():setTask({id = "Mission", params = {route = {points = {
							{x = from.x, y = from.z, type = "Turning Point", action = "Off Road", speed = 2.5, speed_locked = true},
							{x = mx, y = mz, type = "Turning Point", action = "Off Road", speed = 2.5, speed_locked = true}}}}})
					end
					send(grp, at)
					env.info(string.format("C-17A HALO: %s sent on its way: %.0f m to go", gname, math.sqrt((mx - at.x) ^ 2 + (mz - at.z) ^ 2)))
					-- ON ITS WAY IT IS WATCHED (2026-12-14, "at some point they just freeze and stop moving, or at least stop
					-- moving fast"; nothing in dcs.log said why). Every 10 s: where its first man is. Short of the point and
					-- not 3 m on in 30 s, it is sent again from where it stands (five times at most, then left alone); once
					-- a minute, and whenever it is sent again, a line in dcs.log - how far to go, how fast it has been
					-- going, how far apart its men are - so that a stop can be read there. Ends within 30 m of the
					-- point, when the group is gone, or after two hours.
					local t0, last, still, again, told = timer.getTime(), nil, 0, 0, 0
					timer.scheduleFunction(function(_a, now)
						local okw, nxt = pcall(function()
							local g2, p, spread, n = where()
							if not g2 or not p then env.info("C-17A HALO: " .. gname .. " is gone: no longer watched"); return nil end
							local togo = math.sqrt((mx - p.x) ^ 2 + (mz - p.z) ^ 2)
							if togo < 30 then env.info(string.format("C-17A HALO: %s is at its point after %.0f s (sent again %d times)", gname, now - t0, again)); return nil end
							if now - t0 > 7200 then env.info(string.format("C-17A HALO: %s still %.0f m short after two hours: no longer watched", gname, togo)); return nil end
							local step = last and math.sqrt((p.x - last.x) ^ 2 + (p.z - last.z) ^ 2) or nil
							if step and step < 1.0 then still = still + 10 else still = 0 end
							told = told + 10
							local resend = still >= 30 and again < 5
							if resend or told >= 60 then
								told = 0
								env.info(string.format("C-17A HALO: %s %.0f s: %.0f m to go, %.1f m/s over the last 10 s, %d men, %.0f m apart%s", gname, now - t0, togo, (step or 0) / 10, n, spread,
									resend and (", still for " .. still .. " s: sent again") or ""))
							end
							if resend then again = again + 1; still = 0; send(g2, p) end
							last = p
							return now + 10
						end)
						if not okw then env.warning("C-17A HALO: watching " .. gname .. ": " .. tostring(nxt)); return nil end
						return nxt
					end, nil, timer.getTime() + 10)
				end)
				if not ok2 then env.warning("C-17A HALO: " .. gname .. " could not be sent on its way: " .. tostring(err2)) end
			end, nil, timer.getTime() + 2)
		end
	end)
	if not ok then env.warning("C-17A HALO: " .. tostring(err)) end
]==]
local VWATCH = TO_VEHICLE .. [==[
	local info = C17A_PACKED and C17A_PACKED[NAME]
	C17A_TAKEN = C17A_TAKEN or {}                       -- dropped objects a watch has taken as its own, by name
	local mine = nil
	local centre = nil
	pcall(function() centre = ((WHO and Unit.getByName(WHO)) or world.getPlayer()):getPoint() end)
	local function describe(o)
		local t = {}
		pcall(function() t[#t + 1] = "category " .. tostring(Object.getCategory(o)) end)
		pcall(function() t[#t + 1] = "name \"" .. tostring(o:getName()) .. "\"" end)
		pcall(function() t[#t + 1] = "type " .. tostring(o:getTypeName()) end)
		pcall(function() local p = o:getPoint(); t[#t + 1] = string.format("at %.0f, %.0f, height %.0f, %.0f above the ground", p.x, p.z, p.y, p.y - land.getHeight({x = p.x, y = p.z})) end)
		return table.concat(t, ", ")
	end
	-- the cargo: by its name, else the one object of its type that is not another packed vehicle
	-- the cargo: by its name, else the one object of its type that is not another packed vehicle
	local function find(report)
		local st = StaticObject.getByName(NAME)
		if st and st:isExist() then if report then env.info("C-17A cargo: " .. NAME .. " " .. report .. ": a static object of that name, " .. describe(st)) end; return st end
		if not info or not centre then if report then env.info("C-17A cargo: " .. NAME .. " " .. report .. ": not found by name, and nothing to search by") end; return nil end
		local found = {}
		pcall(function()
			world.searchObjects({Object.Category.UNIT, Object.Category.WEAPON, Object.Category.STATIC, Object.Category.CARGO},
				{id = world.VolumeType.SPHERE, params = {point = centre, radius = 60000}},
				function(o)
					local ok, ty = pcall(function() return o:getTypeName() end)
					if ok and ty == info.ctype then
						local ok2, nm = pcall(function() return o:getName() end)
						if not (ok2 and nm ~= NAME and C17A_PACKED[nm]) then found[#found + 1] = o end      -- (not another packed vehicle)
					end
					return true
				end)
		end)
		if report then
			env.info("C-17A cargo: " .. NAME .. " " .. report .. ": not a static object of that name; objects of type " .. info.ctype .. " found: " .. #found)
			for i = 1, math.min(#found, 6) do env.info("C-17A cargo:    " .. describe(found[i])) end
		end
		-- the one this watch took before; else one of this name; else one no other watch has taken
		-- (two dropped vehicles of one type cannot be told apart, and need not be)
		-- the one this watch took before; else one of this name; else one no other watch has taken
		-- (two dropped vehicles of one type cannot be told apart, and need not be)
		local function key(o) local ok, nm = pcall(function() return o:getName() end); return ok and nm ~= nil and tostring(nm) or nil end
		local pick = nil
		for i = 1, #found do if mine and key(found[i]) == mine then pick = found[i] end end
		if not pick and not mine then
			for i = 1, #found do if not pick and key(found[i]) == NAME then pick = found[i] end end
			for i = 1, #found do local k = key(found[i]); if not pick and k and not C17A_TAKEN[k] then pick = found[i] end end
			if not pick and #found == 1 then pick = found[1] end
			if pick then mine = key(pick) or "?"; C17A_TAKEN[mine] = true end
		end
		return pick
	end
	local t0, last, last_t, still_for = timer.getTime(), nil, nil, 0
	local seen, gone_since = nil, nil                   -- what was last known of it; since when it has not been found
	local told5, told30, next_note = false, false, 2
	timer.scheduleFunction(function(_arg, time)
		local ok, again = pcall(function()
			local now = timer.getTime()
			local el = now - t0
			local report = nil
			if not told5 and el >= 5 then told5 = true; report = "5 s after it left" elseif not told30 and el >= 30 then told30 = true; report = "30 s after it left" end
			local st = find(report)
			local note = el >= next_note and el < 120
			if note then next_note = next_note + 2 end
			if not st then
				last, last_t, still_for = nil, nil, 0
				gone_since = gone_since or now
				if seen and now - gone_since >= 0.3 and seen.agl < 60 then
					-- (the fallback: it should have been caught just above the ground, below)
					-- (the fallback: it should have been caught just above the ground, below)
					local vtype = info and info.vtype
					if not vtype then for t, c in pairs(TWINS) do if c[1] == seen.ctype then vtype = t end end end
					if not vtype then env.warning("C-17A cargo: " .. NAME .. " landed, but what vehicle it was is not known: not unpacked"); return false end
					env.info(string.format("C-17A cargo: %s gone from the world %.0f m above the ground after %.1f s: landed; the vehicle is made at %.0f, %.0f", NAME, seen.agl, el, seen.x, seen.z))
					pcall(function() local wreck = StaticObject.getByName(NAME); if wreck then wreck:destroy() end end)      -- what is left of it, if DCS still has it
					trigger.action.outText("C-17: " .. NAME:gsub("^%[V%] ", "") .. " is on the ground: unpacking", 8)
					make_vehicle(vtype, (info and info.ctry) or seen.ctry, seen.x, seen.z, seen.heading)
					return false
				end
				if note then env.info(string.format("C-17A cargo: %s %.0f s: not found", NAME, el)) end
				if el < 1800 then return 0.5 end
				env.warning("C-17A cargo: " .. NAME .. " left the aircraft and was not found in half an hour: not unpacked")
				return false
			end
			gone_since = nil
			local p = st:getPoint()
			local dt = last_t and (now - last_t) or 0
			local speed = (last and dt > 0.01) and math.sqrt((p.x - last.x) ^ 2 + (p.y - last.y) ^ 2 + (p.z - last.z) ^ 2) / dt or nil
			last, last_t = p, now
			if speed and speed < 0.3 then still_for = still_for + dt else still_for = 0 end
			local agl = p.y - land.getHeight({x = p.x, y = p.z})
			seen = seen or {}
			seen.x, seen.z, seen.agl = p.x, p.z, agl
			pcall(function() local q = st:getPosition(); seen.heading = math.atan2(q.x.z, q.x.x) end)
			pcall(function() seen.ctype = st:getTypeName() end)
			pcall(function() seen.ctry = st:getCountry() end)
			seen.heading = seen.heading or 0
			if note then env.info(string.format("C-17A cargo: %s %.0f s: %.0f m above the ground, %.1f m/s", NAME, el, agl, speed or 0)) end
			-- An airdropped cargo is caught just above the ground: DCS takes one that lands as
			-- destroyed and leaves a wreck no script can reach, which the vehicle would stand in.
			-- So within a fifth of a second of the ground (never less than 2.5 m) the cargo, still
			-- whole, is removed and the vehicle made on the ground under it.
			-- An airdropped cargo is caught just above the ground: DCS takes one that lands as
			-- destroyed and leaves a wreck no script can reach, which the vehicle would stand in.
			-- So within a fifth of a second of the ground (never less than 2.5 m) the cargo, still
			-- whole, is removed and the vehicle made on the ground under it.
			if speed and speed > 2 and agl < math.max(2.5, speed * 0.2) then
				env.info(string.format("C-17A cargo: %s caught %.1f m above the ground at %.1f m/s after %.1f s: unpacking", NAME, agl, speed, el))
				trigger.action.outText("C-17: " .. NAME:gsub("^%[V%] ", "") .. " is on the ground: unpacking", 8)
				to_vehicle(st)
				return false
			end
			-- one set down by an unload: standing still on the ground
			-- one set down by an unload: standing still on the ground
			if (still_for >= 1 and agl < 3) or still_for >= 5 then
				find("standing on the ground after " .. string.format("%.1f", el) .. " s")
				trigger.action.outText("C-17: " .. NAME:gsub("^%[V%] ", "") .. " is on the ground: unpacking", 8)
				to_vehicle(st)
				return false
			end
			if el >= 1800 then return false end              -- half an hour: given up
			return (agl < 150 and speed and speed > 2) and 0.05 or 0.5      -- looked at closely on the way down the last 150 m
		end)
		if not ok then env.warning("C-17A cargo: " .. NAME .. ": watch failed: " .. tostring(again)) end
		if ok and again then return time + again end
		return nil
	end, nil, timer.getTime() + 0.5)
]==]
local swap_seq = 0
local function vswap(script, name, who)
	swap_seq = swap_seq + 1
	local code = twins_text() .. string.format("local NAME, SEQ, WHO = %q, %d, %s\n", name, swap_seq, who and string.format("%q", who) or "nil") .. script
	local ok, a, b = pcall(net.dostring_in, "mission", "a_do_script(" .. string.format("%q", code) .. ")")
	if not ok or b ~= true then warn("vehicle / cargo swap for " .. name .. ": " .. tostring(a) .. " / " .. tostring(b)) end
end

local list_state, list_next_t, list_beat, list_failed = nil, 0, 0, false
local list_find_t = 0
local supply_row, supply_next_t = nil, 0

-- supply: the warehouse of the base the aircraft is at, and supply crates
local SUPPLY_LIB = [==[
C17A_SUPPLY = {crates = (C17A_SUPPLY and C17A_SUPPLY.crates) or {}, n = (C17A_SUPPLY and C17A_SUPPLY.n) or 0, version = 3}
local S = C17A_SUPPLY
local function clean(s) return (tostring(s):gsub("[|\r\n]", " ")) end
local function nearest_base(p)
	local best, bd = nil, nil
	for side = 0, 2 do
		for _i, ab in pairs(coalition.getAirbases(side) or {}) do
			local q = ab:getPoint()
			local d = math.sqrt((q.x - p.x) ^ 2 + (q.z - p.z) ^ 2)
			if not bd or d < bd then best, bd = ab, d end
		end
	end
	return best, bd
end
-- the base the aircraft is at (within 8 km), how far, the aircraft. The aircraft: this PC's own,
-- or on a server the one a request came from (S.who, its unit name, set before each call)
-- the base the aircraft is at (within 8 km), how far, the aircraft. The aircraft: this PC's own,
-- or on a server the one a request came from (S.who, its unit name, set before each call)
function S.base()
	local me = nil
	if S.who then me = Unit.getByName(S.who) else me = world.getPlayer() end
	if me then local ok, there = pcall(function() return me:isExist() end); if ok and there == false then me = nil end end
	if not me then return nil, nil, nil end
	local best, bd = nearest_base(me:getPoint())
	if not best or bd > 8000 then return nil, bd, me end
	return best, bd, me
end
-- a warehouse's stock of one thing, and whether it has no limit on it (an unlimited warehouse
-- lists nothing itself and answers a million for any item)
-- a warehouse's stock of one thing, and whether it has no limit on it (an unlimited warehouse
-- lists nothing itself and answers a million for any item)
local function stock(wh, inv, item)
	local listed = (inv.weapon and inv.weapon[item]) or (inv.aircraft and inv.aircraft[item])
	local ok, c = pcall(function() return wh:getItemCount(item) end)
	c = ok and tonumber(c) or 0
	return c, (listed == nil and c >= 1000000)
end
-- THE MOD'S TROOP ITEMS AT A BASE (2026-12-14). A mission's warehouse with a set stock holds only what its
-- maker gave it, and almost no mission will have given it "C-17 troops" - the TROOPS tab then had nobody to load
-- anywhere. So: a base is MANAGED for troops only where it has held any of them - seen with some in stock at any
-- look (remembered: a base emptied by loading stays managed). At a base that is not managed, and where DCS does not
-- know the items at all, any number can be loaded and nothing is taken out of the warehouse. A mission maker who
-- wants bases without stock to give nobody sets C17A_TROOPS_STRICT = true in a mission script.
-- (DCS names the items by their shape, without braces: "weapons.containers.C17_TROOP_M4" - seen 2026-12-14 in the
-- warehouse's own list; looking for "{C17_TROOP_" found none of them, and a stocked base counted as not stocked.)
-- Returns the items DCS knows (key -> the warehouse's name for it), how many, and whether the base is managed.
local function troop_state(ab, wh, inv)
	if not S.troop_names then
		local names, n = {}, 0
		-- (one item for every kind of man since 2026-12-14: "weapons.containers.C17_TROOPS")
		pcall(function() for name in pairs(wh:getResourceMap() or {}) do if tostring(name):find("C17_TROOPS", 1, true) then names[1] = name; n = 1 end end end)
		if n > 0 then S.troop_names, S.troop_known = names, n end
	end
	local names = S.troop_names or {}
	local id = "?"
	pcall(function() id = ab:getName() end)
	S.troop_managed = S.troop_managed or {}
	if not S.troop_managed[id] then
		for _key, item in pairs(names) do
			local c, unl = stock(wh, inv, item)
			if c > 0 and not unl then S.troop_managed[id] = true; break end
		end
	end
	return names, S.troop_known or 0, (S.troop_managed[id] or C17A_TROOPS_STRICT) and true or false
end
local function liquid(wh, inv, i)
	local ok, c = pcall(function() return wh:getLiquidAmount(i) end)
	c = ok and tonumber(c) or 0
	local listed = inv.liquids and tonumber(inv.liquids[i])
	return c, (c >= 1000000 and listed ~= c)
end
-- DCS keeps a store of its own for every cargo object (Warehouse.getCargoAsWarehouse): what a
-- crate holds is put there too, so that DCS, other aircraft's cargo tools and mission scripts
-- that read it see the same contents. It does not change the cargo's weight (tried 2026-11-18:
-- 10 missiles and 500 kg of fuel added, getCargoWeight as before), so the weight is still set by
-- making the crate at the weight of what it holds.
-- DCS keeps a store of its own for every cargo object (Warehouse.getCargoAsWarehouse): what a
-- crate holds is put there too, so that DCS, other aircraft's cargo tools and mission scripts
-- that read it see the same contents. It does not change the cargo's weight (tried 2026-11-18:
-- 10 missiles and 500 kg of fuel added, getCargoWeight as before), so the weight is still set by
-- making the crate at the weight of what it holds.
function S.sync(name, delay)
	local function now()
		pcall(function()
			local c, st = S.crates[name], StaticObject.getByName(name)
			if not c or not st or not st:isExist() then return end
			local cw = Warehouse.getCargoAsWarehouse(st)
			if not cw then return end
			local inv = cw:getInventory() or {}
			for _cat, t in pairs({inv.weapon or {}, inv.aircraft or {}}) do
				for item, n in pairs(t) do if not c.items[item] and (tonumber(n) or 0) > 0 then cw:setItem(item, 0) end end
			end
			for item, n in pairs(c.items) do cw:setItem(item, n) end
			for i = 0, 3 do cw:setLiquidAmount(i, c.liq[i] or 0) end
		end)
	end
	if delay then timer.scheduleFunction(now, nil, timer.getTime() + delay) else now() end
end
-- what DCS's own store for a cargo object holds: items, fuel
-- what DCS's own store for a cargo object holds: items, fuel
local function held(st)
	local items, liq = {}, {}
	pcall(function()
		local inv = Warehouse.getCargoAsWarehouse(st):getInventory() or {}
		for _cat, t in pairs({inv.weapon or {}, inv.aircraft or {}}) do
			for item, n in pairs(t) do if (tonumber(n) or 0) > 0 then items[item] = math.floor(tonumber(n)) end end
		end
		for i = 0, 3 do local k = inv.liquids and tonumber(inv.liquids[i]) or 0; if k > 0 then liq[i] = k end end
	end)
	return items, liq
end
-- cargo objects near the aircraft that are not supply crates of ours (and not packed vehicles):
-- any of them can be given contents too
-- cargo objects near the aircraft that are not supply crates of ours (and not packed vehicles):
-- any of them can be given contents too
local function others(me)
	local list = {}
	pcall(function()
		world.searchObjects({Object.Category.CARGO, Object.Category.STATIC}, {id = world.VolumeType.SPHERE, params = {point = me:getPoint(), radius = 300}}, function(o)
			local okn, name = pcall(function() return o:getName() end)
			if okn and type(name) == "string" and not S.crates[name] and name:sub(1, 4) ~= "[V] " then
				local oka, cargo = pcall(function() return o:hasAttribute("Cargos") end)
				if oka and cargo and #list < 24 then list[#list + 1] = o end
			end
			return true
		end)
	end)
	return list
end
function S.read()
	local ok, res = pcall(function()
		local ab, bd, me = S.base()
		if not me then return "base||0|0|0" end
		local out = {}
		if not ab then out[1] = "base||0|0|" .. tostring(me:getCoalition())
		else out[1] = "base|" .. clean(ab:getName()) .. "|" .. math.floor(bd) .. "|" .. tostring(ab:getCoalition()) .. "|" .. tostring(me:getCoalition()) end
		out[#out + 1] = "me|" .. (me:inAir() and 0 or 1)
		local rows, left = {}, 0
		if ab then
			local wh = ab:getWarehouse()
			local inv = wh:getInventory()
			local l, u = {}, {}
			for i = 0, 3 do local c, un = liquid(wh, inv, i); l[#l + 1] = string.format("%.1f", un and 1000000 or c); u[#u + 1] = un and 1 or 0 end
			out[#out + 1] = "liq|" .. table.concat(l, "|")
			out[#out + 1] = "ulq|" .. table.concat(u, "|")
			local map = {}
			pcall(function() map = wh:getResourceMap() or {} end)
			-- (the mod's troop items, as DCS knows them: none at all means its entry.lua's declarations did not take;
			-- some, with none in stock, that this mission's warehouse has none - EFM GameMenu.cpp, the TROOPS tab)
			do local _names, tk, managed = troop_state(ab, wh, inv); out[#out + 1] = "tk|" .. tk; out[#out + 1] = "tm|" .. (managed and 1 or 0) end
			local function key(name) local t = map[name]; return type(t) == "table" and (tostring(t[1]) .. "." .. tostring(t[2]) .. "." .. tostring(t[3]) .. "." .. tostring(t[4])) or "0" end
			local nw, na = 0, 0
			for name, n in pairs(inv.weapon or {}) do if (tonumber(n) or 0) > 0 then nw = nw + 1; rows[#rows + 1] = "w|" .. clean(name) .. "|" .. string.format("%.0f", n) .. "|" .. key(name) end end
			for name, n in pairs(inv.aircraft or {}) do if (tonumber(n) or 0) > 0 then na = na + 1; rows[#rows + 1] = "a|" .. clean(name) .. "|" .. string.format("%.0f", n) .. "|" .. key(name) end end
			local _c1, unl_w = stock(wh, inv, "weapons.missiles.AIM_120C")
			local _c2, unl_a = stock(wh, inv, "CH-47Fbl1")
			unl_w, unl_a = (nw == 0 and unl_w), (na == 0 and unl_a)
			out[#out + 1] = "unl|" .. (unl_w and 1 or 0) .. "|" .. (unl_a and 1 or 0)
			if unl_w or unl_a then
				for name, t in pairs(map) do
					if type(name) == "string" and type(t) == "table" and not (t[1] == 0 and t[2] == 0) then
						local weapon = name:sub(1, 8) == "weapons."
						if weapon and unl_w then rows[#rows + 1] = "w|" .. clean(name) .. "|1000000|" .. key(name)
						elseif not weapon and unl_a then rows[#rows + 1] = "a|" .. clean(name) .. "|1000000|" .. key(name) end
					end
				end
			end
			table.sort(rows)
		end
		for name, c in pairs(S.crates) do
			local st = StaticObject.getByName(name)
			out[#out + 1] = "crate|" .. clean(name) .. "|" .. clean(c.type) .. "|" .. string.format("%.0f", c.mass) .. "|" .. ((st and st:isExist()) and "ground" or "away") .. "|" .. clean(c.origin or "")
			for item, n in pairs(c.items) do out[#out + 1] = "ci|" .. clean(name) .. "|" .. clean(item) .. "|" .. n .. "|" .. string.format("%.1f", c.each[item] or 0) end
			for i, kg in pairs(c.liq) do out[#out + 1] = "cl|" .. clean(name) .. "|" .. i .. "|" .. string.format("%.0f", kg) end
		end
		for _i, o in ipairs(others(me)) do
			local name = o:getName()
			local okw, kg = pcall(function() return o:getCargoWeight() end)
			out[#out + 1] = "crate|" .. clean(name) .. "|" .. clean(o:getTypeName()) .. "|" .. string.format("%.0f", okw and tonumber(kg) or 0) .. "|ground|"
			local items, liq = held(o)
			for item, n in pairs(items) do out[#out + 1] = "ci|" .. clean(name) .. "|" .. clean(item) .. "|" .. n .. "|0" end
			for i, k in pairs(liq) do out[#out + 1] = "cl|" .. clean(name) .. "|" .. i .. "|" .. string.format("%.0f", k) end
		end
		for i = 1, #rows do if i <= 3000 then out[#out + 1] = rows[i] else left = left + 1 end end
		if left > 0 then out[#out + 1] = "more|" .. left end
		return table.concat(out, "\n")
	end)
	return ok and res or ("error|" .. clean(res))
end
-- "i|item|count|kg each" / "l|fuel|kg" lines -> items, kg each, fuel, the weight of it all
-- an item named by its type number ("weapons.missiles.#4.4.7.106": a client's PC knows the
-- weapons by number only) -> the name the warehouses know it by
-- "i|item|count|kg each" / "l|fuel|kg" lines -> items, kg each, fuel, the weight of it all
-- an item named by its type number ("weapons.missiles.#4.4.7.106": a client's PC knows the
-- weapons by number only) -> the name the warehouses know it by
local function real(item)
	local ws = tostring(item):match("#([%d%.]+)$")
	if not ws then return item end
	if not S.rev then
		S.rev = {}
		pcall(function()
			local done = false
			for side = 0, 2 do
				for _i, ab in pairs(coalition.getAirbases(side) or {}) do
					if not done then
						for name, t in pairs(ab:getWarehouse():getResourceMap() or {}) do
							if type(t) == "table" then S.rev[tostring(t[1]) .. "." .. tostring(t[2]) .. "." .. tostring(t[3]) .. "." .. tostring(t[4])] = name; done = true end
						end
					end
				end
			end
		end)
	end
	return S.rev[ws] or item
end
local function parse(spec)
	local items, each, liq, kg = {}, {}, {}, 0
	for line in tostring(spec):gmatch("[^\n]+") do
		local name, n, w = line:match("^i|([^|]*)|([%d%.]+)|([%d%.]+)$")
		if name then name = real(name) end
		if name and tonumber(n) > 0 then items[name] = math.floor(tonumber(n)); each[name] = tonumber(w); kg = kg + items[name] * each[name] end
		local i, k = line:match("^l|(%d)|([%d%.]+)$")
		if i and tonumber(k) > 0 then liq[tonumber(i)] = tonumber(k); kg = kg + tonumber(k) end
	end
	return items, each, liq, kg
end
local function spawn(name, c, x, z, heading)
	return coalition.addStaticObject(c.country, {type = c.type, name = name, category = "Cargos", canCargo = true, mass = c.mass, x = x, y = z, heading = heading or 0, dead = false})
end
-- moves the difference between what a crate holds (old) and is to hold (new) out of / into the
-- warehouse; nil if all of it could be done, else what there is not enough of (nothing is moved then)
-- moves the difference between what a crate holds (old) and is to hold (new) out of / into the
-- warehouse; nil if all of it could be done, else what there is not enough of (nothing is moved then)
local function transfer(wh, old_items, old_liq, items, liq)
	local inv = wh:getInventory()
	local names = {}
	for k in pairs(old_items) do names[k] = true end
	for k in pairs(items) do names[k] = true end
	local moves = {}
	for name in pairs(names) do
		local d = (items[name] or 0) - (old_items[name] or 0)
		if d ~= 0 then
			local have, unl = stock(wh, inv, name)
			if d > 0 and not unl and have < d then return "not enough " .. name .. " in store (" .. have .. ")" end
			moves[#moves + 1] = {name, d, unl}
		end
	end
	local lmoves = {}
	for i = 0, 3 do
		local d = (liq[i] or 0) - (old_liq[i] or 0)
		if d ~= 0 then
			local have, unl = liquid(wh, inv, i)
			if d > 0 and not unl and have < d then return "not enough fuel in store" end
			lmoves[#lmoves + 1] = {i, d, unl}
		end
	end
	for _i, m in ipairs(moves) do if not m[3] then if m[2] > 0 then wh:removeItem(m[1], m[2]) else wh:addItem(m[1], -m[2]) end end end
	for _i, m in ipairs(lmoves) do if not m[3] then if m[2] > 0 then wh:removeLiquid(m[1], m[2]) else wh:addLiquid(m[1], -m[2]) end end end
	return nil
end
function S.make(ctype, tare, label, spec)
	local ok, res = pcall(function()
		local ab, _bd, me = S.base()
		if not me then return "no aircraft" end
		if me:inAir() then return "only on the ground" end
		if not ab then return "no base within 8 km" end
		local items, each, liq, kg = parse(spec)
		local why = transfer(ab:getWarehouse(), {}, {}, items, liq)
		if why then return why end
		S.n = S.n + 1
		local name = string.format("[S] %02d %s", S.n, clean(label) ~= "" and clean(label) or "supplies")
		local c = {type = ctype, tare = tonumber(tare) or 0, items = items, each = each, liq = liq, origin = ab:getName(), country = me:getCountry()}
		c.mass = c.tare + kg
		S.crates[name] = c
		local pos = me:getPosition()
		local k = (S.n - 1) % 8
		-- (round the cargo door point - C-17A_GM.lua out_door, 12.5 m behind the origin - left and
		--  right of the ramp in turn: DCS's loading reach is short and not ours to set; 30 m behind
		--  was outside it, 2026-11-18, and so were the old outer slots ~14.5 m from the door, 2026-11-20.
		--  Now every slot is within 9 m of it: 4 at 6.5 m (50 / 90 deg off the tail), then 4 at 9 m
		--  (60 / 90 deg) - clear of the ramp (5.5 m wide) and of the fuselage beside the door.)
		-- (round the cargo door point - C-17A_GM.lua out_door, 12.5 m behind the origin - left and
		--  right of the ramp in turn: DCS's loading reach is short and not ours to set; 30 m behind
		--  was outside it, 2026-11-18, and so were the old outer slots ~14.5 m from the door, 2026-11-20.
		--  Now every slot is within 9 m of it: 4 at 6.5 m (50 / 90 deg off the tail), then 4 at 9 m
		--  (60 / 90 deg) - clear of the ramp (5.5 m wide) and of the fuselage beside the door.)
		local SLOTS = {{6.5, 50}, {6.5, 90}, {9.0, 60}, {9.0, 90}}
		local sl = SLOTS[math.floor(k / 2) + 1]
		local a = math.rad(sl[2])
		local back, side = 12.5 + sl[1] * math.cos(a), ((k % 2 == 0) and -1 or 1) * sl[1] * math.sin(a)
		spawn(name, c, pos.p.x - pos.x.x * back + pos.z.x * side, pos.p.z - pos.x.z * back + pos.z.z * side, math.atan2(pos.x.z, pos.x.x))
		S.sync(name, 1)
		return "made " .. name .. ", " .. math.floor(c.mass) .. " kg"
	end)
	return ok and res or ("error: " .. tostring(res))
end
function S.edit(name, aboard, spec)
	local ok, res = pcall(function()
		local c = S.crates[name]
		local ab, _bd, me = S.base()
		if not me then return "no aircraft" end
		if me:inAir() then return "only on the ground" end
		if not ab then return "no base within 8 km" end
		local items, each, liq, kg = parse(spec)
		if c then                                           -- (a weight not given - a client does not know them all - is the one the crate has)
			kg = 0
			for item, n in pairs(items) do if (each[item] or 0) <= 0 then each[item] = c.each[item] or 0 end; kg = kg + n * each[item] end
			for _i, k in pairs(liq) do kg = kg + k end
		end
		if not c then
			-- a cargo object that is not a supply crate of ours yet: taken on as one, with what
			-- DCS's store for it holds and its weight as it stands for the empty crate
			-- a cargo object that is not a supply crate of ours yet: taken on as one, with what
			-- DCS's store for it holds and its weight as it stands for the empty crate
			local st0 = StaticObject.getByName(name)
			if not st0 or not st0:isExist() then return "no such cargo" end
			local okw, w = pcall(function() return st0:getCargoWeight() end)
			local has_items, has_liq = held(st0)
			local held_kg = 0
			for item, n in pairs(has_items) do held_kg = held_kg + n * (each[item] or 0) end
			for _i, k in pairs(has_liq) do held_kg = held_kg + k end
			c = {type = st0:getTypeName(), tare = math.max(0, (okw and tonumber(w) or 0) - held_kg), items = has_items, each = {}, liq = has_liq, origin = "", country = st0:getCountry()}
			c.mass = c.tare + held_kg
			S.crates[name] = c
		end
		-- an aircraft goes in the large ISO container only (anything not "weapons.<...>" is an airframe)
		-- an aircraft goes in the large ISO container only (anything not "weapons.<...>" is an airframe)
		if c.type ~= "iso_container" then
			for item in pairs(items) do if item:sub(1, 8) ~= "weapons." and not c.items[item] then return "aircraft go in the large ISO container only" end end
		end
		local why = transfer(ab:getWarehouse(), c.items, c.liq, items, liq)
		if why then return why end
		c.items, c.each, c.liq, c.mass = items, each, liq, c.tare + kg
		-- a crate standing on the ground is put there again at its new weight (a cargo object's
		-- weight is set when it is made); one on board keeps the weight DCS has for it
		-- a crate standing on the ground is put there again at its new weight (a cargo object's
		-- weight is set when it is made); one on board keeps the weight DCS has for it
		local st = StaticObject.getByName(name)
		if not aboard and st and st:isExist() then
			local pos = st:getPosition()
			st:destroy()
			timer.scheduleFunction(function() pcall(spawn, name, c, pos.p.x, pos.p.z, math.atan2(pos.x.z, pos.x.x)) end, nil, timer.getTime() + 1)
			S.sync(name, 2)
		else S.sync(name) end
		return "changed " .. name .. ", now " .. math.floor(c.mass) .. " kg" .. (aboard and " (on board: DCS keeps its old weight)" or "")
	end)
	return ok and res or ("error: " .. tostring(res))
end
-- a crate is down at x, z: into the warehouse of a base within 5 km, unless it is where it came from
-- a crate is down at x, z: into the warehouse of a base within 5 km, unless it is where it came from
local function deliver(name, x, z)
	local c = S.crates[name]
	if not c then return end
	local ab, d = nearest_base({x = x, z = z})
	local label = name:gsub("^%[S%] ", "")
	if not ab or d > 5000 then trigger.action.outText("C-17: supply crate " .. label .. " is down. No base within 5 km: it keeps its contents.", 10); return end
	if ab:getName() == c.origin then return end
	local wh = ab:getWarehouse()
	local n = 0
	for item, count in pairs(c.items) do pcall(function() wh:addItem(item, count) end); n = n + count end
	local kg = 0
	for i, k in pairs(c.liq) do pcall(function() wh:addLiquid(i, k) end); kg = kg + k end
	local st = StaticObject.getByName(name)
	if st and st:isExist() then st:destroy() end
	S.crates[name] = nil
	trigger.action.outText(string.format("C-17: supply crate %s delivered to %s: %d item(s), %d kg of fuel", label, ab:getName(), n, kg), 12)
	env.info("C-17A cargo: supply crate " .. name .. " delivered to " .. ab:getName())
end
-- a crate has left the aircraft: followed down (an airdropped one is caught just above the
-- ground and stood there again, since DCS takes one that lands as destroyed), then delivered
-- a crate has left the aircraft: followed down (an airdropped one is caught just above the
-- ground and stood there again, since DCS takes one that lands as destroyed), then delivered
function S.left(name)
	local c = S.crates[name]
	if not c then return "no such crate" end
	local t0, last, last_t, still, seen, gone = timer.getTime(), nil, nil, 0, nil, nil
	timer.scheduleFunction(function(_a, time)
		local ok, again = pcall(function()
			local now = timer.getTime()
			local st = StaticObject.getByName(name)
			if not st or not st:isExist() then
				gone = gone or now
				if seen and now - gone >= 0.3 and seen.agl < 60 then          -- landed and gone: stood there again
					spawn(name, c, seen.x, seen.z, seen.heading)
					S.sync(name, 1)
					deliver(name, seen.x, seen.z)
					return false
				end
				return now - t0 < 1800 and 0.5 or false
			end
			gone = nil
			local p = st:getPoint()
			local dt = last_t and (now - last_t) or 0
			local speed = (last and dt > 0.01) and math.sqrt((p.x - last.x) ^ 2 + (p.y - last.y) ^ 2 + (p.z - last.z) ^ 2) / dt or nil
			last, last_t = p, now
			if speed and speed < 0.3 then still = still + dt else still = 0 end
			local agl = p.y - land.getHeight({x = p.x, y = p.z})
			local q = st:getPosition()
			seen = {x = p.x, z = p.z, agl = agl, heading = math.atan2(q.x.z, q.x.x)}
			if speed and speed > 2 and agl < math.max(2.5, speed * 0.2) then
				st:destroy()
				timer.scheduleFunction(function() pcall(function() spawn(name, c, seen.x, seen.z, seen.heading); S.sync(name, 1); deliver(name, seen.x, seen.z) end) end, nil, now + 1)
				return false
			end
			if (still >= 1 and agl < 3) or still >= 5 then deliver(name, p.x, p.z); return false end
			if now - t0 >= 1800 then return false end
			return (agl < 150 and speed and speed > 2) and 0.05 or 0.5
		end)
		if ok and again then return time + again end
		return nil
	end, nil, timer.getTime() + 0.5)
	return "watching"
end
-- TROOPS (the cargo window's TROOPS tab: a chalk is made up of men drawn from the base's warehouse).
-- The men are a warehouse item of the mod's own (Database/db_C17_Troops.lua: "C-17 troops") - a
-- mission maker stocks it at a base like any ammunition. spec: "+M4=8,M249=2" takes them out of the
-- warehouse of the base the aircraft stands at; "-M4=3" puts them back (a chalk unloaded again).
-- Answers "ok", or what was wrong. A warehouse with no limit on weapons has any number of them, and so has a
-- base that has never held any (troop_state above: not managed - nothing is taken from or put into it).
function S.troops(spec)
	spec = tostring(spec or "")
	local give = spec:sub(1, 1) == "-"
	local ab, _d, me = S.base()
	if not me then return "the aircraft was not found" end
	if not ab then return "not at a base: troops are drawn from a base's warehouse" end
	local air = false
	pcall(function() air = me:inAir() end)
	if air then return "on the ground only" end
	local same = true
	pcall(function() same = ab:getCoalition() == me:getCoalition() end)
	if not same and not give then return "this is not a friendly base" end
	local wh = ab:getWarehouse()
	local inv = wh:getInventory() or {}
	local names, _known, managed = troop_state(ab, wh, inv)
	if not managed then return spec:find("=%d") and "ok" or "nothing asked for" end
	-- (the kinds are the chalk's own affair: the warehouse counts men)
	local item, men = names[1], 0
	for _key, n in spec:gmatch("([%w_]+)=(%d+)") do men = men + tonumber(n) end
	if men == 0 then return "nothing asked for" end
	if not item then return "DCS has no warehouse item for the troops (the mod's entry.lua declares it: restart DCS after installing it)" end
	if give then pcall(function() wh:addItem(item, men) end)
	else
		local c = stock(wh, inv, item)
		if c < men then return "the base has " .. string.format("%d", c) .. " troops, " .. men .. " asked for" end
		wh:removeItem(item, men)
	end
	return "ok"
end
]==]
local SUPPLYREQ = DIR .. "C17A_cargo_supplyreq.txt"
local REMOTE_WEIGHTS = [[
	local P = package and package.loaded and package.loaded["CargoResourcePayloadEdit"]
	if type(get_all_available_resource_for_warehouse) ~= "function" then return "" end
	local res = get_all_available_resource_for_warehouse()
	local out = {}
	for k, o in pairs(type(res) == "table" and type(res.resourceMap) == "table" and res.resourceMap or {}) do
		if type(o) == "table" and type(o.wsType) == "table" then
			local w, name, fly = 0, "", "-"
			pcall(function() w = tonumber(P.getWeightOfEntry(k)) or 0 end)
			pcall(function()
				local obj = Objects and Objects[k]
				if obj and obj.DisplayName then
					name = tostring(obj.DisplayName)
					fly = obj.HumanCockpit and "1" or "0"       -- an aircraft: one a player can fly, or not
				else name = tostring(get_weapon_display_name_by_wstype(o.wsType) or "") end
			end)
			out[#out + 1] = tostring(o.wsType[1]) .. "." .. tostring(o.wsType[2]) .. "." .. tostring(o.wsType[3]) .. "." .. tostring(o.wsType[4]) .. "\t" .. string.format("%.1f", w) .. "\t" .. name:gsub("[|\t\r\n]", " ") .. "\t" .. fly
		end
	end
	return table.concat(out, "\n")
]]
local weights = nil
local flyable = nil
local supply_result = nil
local wh_next_t, wh_beat, wh_failed = 0, 0, false
local WH_ROUTES = {
	{"scripting", function(code) return net.dostring_in("scripting", code) end},
	{"server",    function(code) return net.dostring_in("server", code) end},
	{"mission",   function(code) return net.dostring_in("mission", "return a_do_script(" .. string.format("%q", code) .. ")") end},
}
local wh_route = nil                                -- the one that works
local function supply_call(code, who)
	local tried = {}
	code = "if not C17A_SUPPLY or C17A_SUPPLY.version ~= 3 then return 'nolib' end\nC17A_SUPPLY.who = " .. (who and string.format("%q", who) or "nil") .. "\n" .. code
	for i = 1, #WH_ROUTES do
		if not wh_route or wh_route == i then
			local ok, a, b = pcall(WH_ROUTES[i][2], code)
			if ok and a == "nolib" then
				pcall(WH_ROUTES[i][2], SUPPLY_LIB .. "\nreturn 'loaded'")
				ok, a, b = pcall(WH_ROUTES[i][2], code)
			end
			if ok and type(a) == "string" and a ~= "" and a ~= "nolib" then wh_route = i; return a end
			tried[#tried + 1] = WH_ROUTES[i][1] .. ": " .. (ok and ("\"" .. tostring(a):sub(1, 160):gsub("[\r\n]", " ") .. "\" / " .. tostring(b)) or ("failed, " .. tostring(a):sub(1, 160):gsub("[\r\n]", " ")))
		end
	end
	wh_route = nil
	return nil, table.concat(tried, "; ")
end
-- multiplayer
local function info(msg) if LOG then pcall(function() log.write("C17", log.INFO, "C-17A cargo hook: " .. tostring(msg)) end) end end
local function role()
	local mp, srv = false, true
	pcall(function() mp = DCS.isMultiplayer() end)
	pcall(function() srv = DCS.isServer() end)
	if not mp then return "local" end
	return srv and "server" or "client"
end
local function carry_out(kind, who, a, b, c)
	if kind == "vcargo" then vswap(VCARGO, a or "", who)
	elseif kind == "vunit" then vswap(VUNIT, a or "", who)
	elseif kind == "halo" then vswap(HALO, a or "", who)
	elseif kind == "vwatch" then vswap(VWATCH, a or "", who)
	elseif kind == "left" then supply_call(string.format("return C17A_SUPPLY.left(%q)", a or ""), who)
	elseif kind == "make" then
		local ctype, tare, label = tostring(b):match("^([^|]*)|([%d%.]+)|(.*)$")
		if not ctype then return "the request was not understood" end
		return supply_call(string.format("return C17A_SUPPLY.make(%q, %s, %q, %q)", ctype, tare, label, c or ""), who) or "DCS gave no answer"
	elseif kind == "troops" then
		return supply_call(string.format("return C17A_SUPPLY.troops(%q)", tostring(b or "")), who) or "DCS gave no answer"
	elseif kind == "edit" then
		local aboard, name = tostring(b):match("^(%d)|(.*)$")
		if not name then return "the request was not understood" end
		return supply_call(string.format("return C17A_SUPPLY.edit(%q, %s, %q)", name, aboard == "1" and "true" or "false", c or ""), who) or "DCS gave no answer"
	end
	return nil
end
local MP = {ok = false, hello_t = -100, id = 0, waiting = {}, inbox = {}}
local function enc(s) return (tostring(s or ""):gsub("[^%w %.,:;_%-%+%*/%(%)%[%]|=<>!?@&'\"]", function(ch) return string.format("%%%02X", ch:byte()) end)) end
local function dec(s) return (tostring(s or ""):gsub("%%(%x%x)", function(x) return string.char(tonumber(x, 16)) end)) end
local function mp_post(text)
	MP.id = MP.id + 1
	local server = nil
	pcall(function() server = net.get_server_id() end)
	if not server then warn("no server to send to"); return end
	local parts = math.max(1, math.ceil(#text / 150))
	for i = 1, parts do
		pcall(net.send_chat_to, string.format("c17#%d#%d#%d#%s", MP.id, i, parts, text:sub((i - 1) * 150 + 1, i * 150)), server)
	end
end
local function mp_request(kind, a, b, c)
	local text = enc(kind) .. "#" .. enc(a) .. "#" .. enc(b) .. "#" .. enc(c)
	local now = DCS.getRealTime()
	if MP.ok then info("to the server: " .. kind .. " " .. tostring(a)); mp_post(text); return end
	MP.waiting[#MP.waiting + 1] = {text = text, t = now, kind = kind, n = a}
	if now - MP.hello_t > 10 then MP.hello_t = now; info("asking the server whether it runs the C-17 cargo hook"); mp_post("hello") end
end
local function mp_client_tick(now)
	for i = #MP.waiting, 1, -1 do
		local w = MP.waiting[i]
		if MP.ok then info("to the server: " .. w.kind .. " " .. tostring(w.n)); mp_post(w.text); table.remove(MP.waiting, i)
		elseif SHARED.driven and now - w.t > 4 and (w.kind == "make" or w.kind == "edit" or w.kind == "troops" or w.kind == "vcargo" or w.kind == "vunit" or w.kind == "left") then
			info("to the server, unanswered: " .. w.kind .. " " .. tostring(w.n)); mp_post(w.text); table.remove(MP.waiting, i)
			if w.kind == "make" or w.kind == "edit" or w.kind == "troops" then supply_result = "result|" .. tostring(w.n) .. "|sent to the server (its answer cannot be read on this PC)" end
		elseif now - w.t > 15 then
			table.remove(MP.waiting, i)
			warn("the server did not answer: " .. w.kind .. " was not done (does the server have the C-17 cargo hook?)")
			if w.kind == "make" or w.kind == "edit" or w.kind == "troops" then supply_result = "result|" .. tostring(w.n) .. "|the server does not answer: it needs the C-17 cargo hook too" end
		end
	end
end
local function mp_answer(id, text) pcall(net.send_chat_to, text, id) end
local function mp_player_aircraft(id)
	local slot = nil
	pcall(function() slot = net.get_player_info(id, "slot") end)
	local unit = slot and tostring(slot):match("^(%d+)")
	if not unit then return nil, "you are not in an aircraft" end
	local utype, uname = nil, nil
	pcall(function() utype = DCS.getUnitProperty(unit, DCS.UNIT_TYPE); uname = DCS.getUnitProperty(unit, DCS.UNIT_NAME) end)
	if utype ~= "C-17A_GM" then return nil, "you are not flying the C-17" end
	if not uname or uname == "" then return nil, "the server does not know your aircraft's name" end
	return uname
end
-- SKE link between players' C-17s
local SKE = {tx = DIR .. "ske_tx.txt", rx = DIR .. "ske_rx.txt", sent = nil, sent_t = -100, next_t = 0,
             peers = {}, rx_seq = 0, dirty = true, line = nil, alive_t = -100}
local function ske_store(unit, payload)
	SKE.peers[unit] = {p = payload, t = DCS.getRealTime()}
	SKE.dirty = true
end
local function ske_write(now)
	local rows = {}
	for unit, e in pairs(SKE.peers) do
		if now - e.t > 30 then SKE.peers[unit] = nil; SKE.dirty = true
		else rows[#rows + 1] = (unit:gsub("[\t\r\n]", " ")) .. "\t" .. e.p end
	end
	if not SKE.dirty then return end
	SKE.dirty = false
	SKE.rx_seq = SKE.rx_seq + 1
	local f = io.open(SKE.rx, "w")
	if f then f:write(SKE.rx_seq .. "\n" .. table.concat(rows, "\n") .. "\n"); f:close() end
end
local function ske_relay(from_id, unit, payload)
	local list, me = nil, nil
	pcall(function() list = net.get_player_list() end)
	pcall(function() me = net.get_my_player_id() end)
	for _i, pid in ipairs(list or {}) do
		if pid ~= from_id and mp_player_aircraft(pid) then
			if pid == me then ske_store(unit, payload)
			else mp_answer(pid, "C-17 ske " .. enc(unit) .. "#" .. payload) end
		end
	end
end
local function ske_tick(now, as)
	if now < SKE.next_t then return end
	SKE.next_t = now + 0.5
	local f = io.open(SKE.tx, "r")
	if f then
		local line = f:read("*l") or ""
		f:close()
		if line ~= SKE.line then SKE.line, SKE.alive_t = line, now end
		local unit, payload = line:match("^%d+\t([^\t]*)\t([%d,]+)$")
		if unit and now - SKE.alive_t < 15 and (payload ~= SKE.sent or now - SKE.sent_t > 10) then
			if as == "server" then
				local me = nil
				pcall(function() me = net.get_my_player_id() end)
				SKE.sent, SKE.sent_t = payload, now
				ske_relay(me, unit, payload)
			elseif as == "client" then
				if MP.ok then SKE.sent, SKE.sent_t = payload, now; mp_post("ske#" .. payload)
				elseif MP.hello_t < 0 then MP.hello_t = now; info("asking the server whether it runs the C-17 cargo hook (SKE)"); mp_post("hello") end
			end
		end
	end
	ske_write(now)
end
local function mp_server_message(id, msg)
	local mid, part, parts, text = msg:match("^c17#(%d+)#(%d+)#(%d+)#(.*)$")
	part, parts = tonumber(part), tonumber(parts)
	if not mid or not part or not parts or parts < 1 or parts > 60 or part < 1 or part > parts then return end
	local key = tostring(id) .. ":" .. mid
	local box = MP.inbox[key] or {t = DCS.getRealTime(), n = 0, p = {}}
	MP.inbox[key] = box
	if not box.p[part] then box.p[part] = text; box.n = box.n + 1 end
	if box.n < parts then return end
	MP.inbox[key] = nil
	local f = {}
	for field in (table.concat(box.p) .. "#"):gmatch("([^#]*)#") do f[#f + 1] = dec(field) end
	local kind = f[1]
	local name = "?"
	pcall(function() name = tostring(net.get_player_info(id, "name")) end)
	if kind == "hello" then info("player " .. name .. " asked whether the hook is here"); mp_answer(id, "C-17 cargo server: ready"); return end
	local who, why = mp_player_aircraft(id)
	if kind ~= "ske" then info("from player " .. name .. " (" .. tostring(who or why) .. "): " .. tostring(kind) .. " " .. tostring(f[2])) end
	if kind == "ske" and not who then return end
	if not who then
		if kind == "make" or kind == "edit" or kind == "troops" then mp_answer(id, "C-17 supply #" .. tostring(f[2]) .. ": " .. why) else mp_answer(id, "C-17 cargo: " .. why) end
		return
	end
	if kind == "ske" then
		if tostring(f[2]):match("^[%d,]+$") and #f[2] < 60 then ske_relay(id, who, f[2]) end
	elseif kind == "vcargo" or kind == "vunit" or kind == "left" then carry_out(kind, who, f[2])
	elseif kind == "halo" then if tostring(f[2]):match("^%S+ %S+ %S+ [%w:%.%-~_ ]+$") and #f[2] < 3000 then carry_out(kind, who, f[2]) end
	elseif kind == "vwatch" then if tostring(f[2]):sub(1, 4) == "[V] " then carry_out(kind, who, f[2]) end
	elseif kind == "make" or kind == "edit" or kind == "troops" then
		local answer = carry_out(kind, who, f[2], f[3], f[4])
		mp_answer(id, "C-17 supply #" .. tostring(f[2]) .. ": " .. tostring(answer):gsub("[\r\n]", " "))
	end
end
local function request(kind, a, b, c)
	if role() == "client" then mp_request(kind, a, b, c); return nil end
	return carry_out(kind, nil, a, b, c)
end
local TROOP_ASK, TROOP_POINTS = DIR .. "C17A_troop_ll.txt", DIR .. "C17A_troop_points.txt"
local TROOP_CODE = [==[
	local out = {"pts"}
	pcall(function()
		for _i, m in pairs(world.getMarkPanels() or {}) do
			if m.pos then out[#out + 1] = string.format("m|%d|%.1f|%.1f|%s", tonumber(m.idx) or 0, m.pos.x, m.pos.z, (tostring(m.text or ""):gsub("[|%c]", " "))) end
		end
	end)
	for _i, q in ipairs(LL) do
		pcall(function() local p = coord.LLtoLO(q[2], q[3], 0); out[#out + 1] = string.format("l|%s|%.7f|%.7f|%.1f|%.1f", q[1], q[2], q[3], p.x, p.z) end)
	end
	out[#out + 1] = "end"
	return table.concat(out, "\n")
]==]
local function write_troop_points()
	local f = io.open(TROOP_ASK, "r")
	if not f then return end
	local ll = {}
	for line in f:lines() do
		local k, la, lo = line:match("^(%d+) (%-?[%d%.]+) (%-?[%d%.]+)%s*$")
		if k and #ll < 16 then ll[#ll + 1] = string.format("{%q, %s, %s}", k, la, lo) end
	end
	f:close(); os.remove(TROOP_ASK)
	if role() == "client" then return end
	local text = supply_call("local LL = {" .. table.concat(ll, ", ") .. "}\n" .. TROOP_CODE)
	if not text or text:sub(1, 3) ~= "pts" then return end
	local o = io.open(TROOP_POINTS, "w")
	if o then o:write(text, "\n"); o:close() end
end
local function write_warehouse()
	local okt, utype = pcall(DCS.getPlayerUnitType)
	if okt and utype ~= nil and utype ~= "C-17A_GM" then return end       -- only in the C-17
	if role() == "client" then
		wh_beat = wh_beat + 1
		local f = io.open(EXTRAS, "w")
		if f then f:write("beat " .. wh_beat .. "\n" .. (supply_result and (supply_result .. "\n") or "")); f:close() end
		return
	end
	local text, why = supply_call("return C17A_SUPPLY.read()")
	if text and text:sub(1, 5) ~= "base|" and text:sub(1, 6) ~= "error|" then why = "unexpected answer: " .. text:sub(1, 120); text = nil end
	if not text then
		text = "error|" .. tostring(why)
		if not wh_failed then wh_failed = true; warn("the warehouse could not be read. " .. tostring(why)) end
	else
		if weights == nil and list_state then
			weights = {}
			local r, r2 = remote(list_state, REMOTE_WEIGHTS)
			if r and r2 == "true" then
				for k, w, name, fly in r:gmatch("([%d%.]+)\t([%d%.]+)\t([^\t\n]*)\t([^\n]*)") do
					weights[k] = w .. "|" .. name
					if fly == "1" then flyable = flyable or {}; flyable[k] = true end
				end
			end
		end
		local lines = {}
		for line in text:gmatch("[^\n]+") do
			local pre, key = line:match("^([wa]|[^|]*|[^|]*|)([%d%.]+)$")
			if not (pre and flyable and line:sub(1, 2) == "a|" and not flyable[key]) then
				lines[#lines + 1] = pre and (pre .. ((weights and weights[key]) or "0|")) or line
			end
		end
		text = table.concat(lines, "\n")
	end
	wh_beat = wh_beat + 1
	local keep = {}
	for line in text:gmatch("[^\n]+") do
		local tag = line:match("^(%a+)|")
		if tag == "crate" or tag == "ci" or tag == "cl" or tag == "tk" or tag == "tm" then keep[#keep + 1] = line end
	end
	local f = io.open(EXTRAS, "w")
	if f then
		f:write("beat " .. wh_beat .. "\n" .. (supply_result and (supply_result .. "\n") or "") .. table.concat(keep, "\n") .. "\n")
		f:close()
	end
end
local TYPES_FILE = DIR .. "C17A_cargo_types.txt"
local REMOTE_MAKE = [[
	local P = package and package.loaded and package.loaded["CargoResourcePayloadEdit"]
	if type(P) ~= "table" or type(P.createNewCargo) ~= "function" then return "nofn" end
	local payload = {aircrafts = {}, weapons = {}, jet_fuel = 0, gasoline = 0, methanol_mixture = 0, diesel = 0}
	local FUEL = {"jet_fuel", "gasoline", "methanol_mixture", "diesel"}
	local netto = 0
	for line in SPEC:gmatch("[^\n]+") do
		local item, n, kg = line:match("^i|([^|]*)|([%d%.]+)|([%d%.]+)$")
		if item then
			n, kg = tonumber(n) or 0, tonumber(kg) or 0
			if n > 0 then
				local ws = TYPES[item] or item:match("#([%d%.]+)$") or item:match("^type ([%d%.]+)$")
				if ws then payload.weapons[ws] = {amount = n}
				elseif item:sub(1, 8) == "weapons." then return "this PC does not know the type number of " .. item
				else payload.aircrafts[item] = {amount = n} end
				netto = netto + n * kg
			end
		else
			local i, k = line:match("^l|(%d)|([%d%.]+)$")
			local fuel = i and FUEL[tonumber(i) + 1]
			if fuel and tonumber(k) > 0 then payload[fuel] = tonumber(k) / 1000; netto = netto + tonumber(k) end
		end
	end
	local weight = math.max(netto, TARE > 0 and TARE or 150)
	local ok, res = pcall(P.createNewCargo, CTYPE, LABEL, payload, weight)
	if not ok then return "DCS's crate function failed: " .. tostring(res) end
	if res then return string.format("made %s, %.0f kg", LABEL, weight) end
	local why = "DCS did not make the crate"
	pcall(function()
		local t = P.getAllowedAttemptsToCreate()
		local dt = t and (t - P.getAbsoluteModelTime())
		if dt and dt > 0 then why = why .. string.format(" (the next one is allowed in %d s)", dt) end
	end)
	return why
]]
-- nil: DCS's function is not there (then the old way)
local function engine_make(rest, spec)
	local st = list_state or find_state()
	if not st then return nil end
	local ctype, tare, label = tostring(rest):match("^([^|]*)|([%d%.]+)|(.*)$")
	if not ctype then return "the request was not understood" end
	local types = {}
	local f = io.open(TYPES_FILE, "r")
	if f then
		for line in f:lines() do
			local name, ws = line:match("^([^\t]+)\t([%d%.]+)")
			if name and spec:find("|" .. name .. "|", 1, true) then types[#types + 1] = string.format("[%q] = %q", name, ws) end
		end
		f:close()
	end
	SHARED.make_n = (SHARED.make_n or 0) + 1
	label = (label:gsub("[%c|]", " "))
	local name = string.format("[S] %02d %s", SHARED.make_n, label ~= "" and label or "supplies")
	local code = string.format("local CTYPE, TARE, LABEL, SPEC = %q, %s, %q, %q\nlocal TYPES = {%s}\n", ctype, tostring(tonumber(tare) or 0), name, spec or "", table.concat(types, ", ")) .. REMOTE_MAKE
	local r, r2 = remote(st, code)
	if not r or r2 ~= "true" then warn("DCS's crate function could not be called: " .. tostring(r) .. " / " .. tostring(r2)); return nil end
	if r == "nofn" then return nil end
	info("crate through DCS's own function: " .. r)
	return r
end
local function supply_request()
	local f = io.open(SUPPLYREQ, "r")
	if not f then return end
	local all = (f:read("*a") or ""):gsub("\r", "")
	f:close(); os.remove(SUPPLYREQ)
	local head, spec = all:match("^([^\n]*)\n?(.*)$")
	local n, what, rest = (head or ""):match("^(%d+) (%a+) (.*)$")
	local answer = nil
	if what == "make" then answer = engine_make(rest, spec or "") end
	if answer == nil and (what == "make" or what == "edit" or what == "troops") then
		if role() == "client" then
			request(what, n, rest, spec)
			answer = "sent to the server ..."
		else answer = request(what, n, rest, spec) end
	end
	supply_result = "result|" .. tostring(n or 0) .. "|" .. tostring(answer or "the request was not understood, or DCS gave no answer"):gsub("[|\r\n]", " ")
	wh_next_t = 0                                       -- and the warehouse is read again at once
end
local aboard = {}
local efm_beat, efm_t = -1, -100
local function write_list()
	local okt, utype = pcall(DCS.getPlayerUnitType)
	if okt and utype ~= nil and utype ~= "C-17A_GM" then return end       -- only in the C-17
	if not list_state then
		local now = DCS.getRealTime()
		if now < list_find_t then return end
		list_find_t = now + 3
		list_state = find_state()
		if not list_state then return end
	end
	local r, r2 = remote(list_state, REMOTE_LIST)
	if not r or r2 ~= "true" then
		if not list_failed then list_failed = true; warn("the cargo lists could not be read: " .. tostring(r) .. " / " .. tostring(r2)) end
		return
	end
	list_beat = list_beat + 1
	local now = DCS.getRealTime()
	if now >= supply_next_t then
		supply_next_t = now + 2
		local sr, sr2 = remote(list_state, REMOTE_SUPPLY)
		supply_row = (sr and sr2 == "true" and sr:sub(1, 7) == "supply|") and sr or nil
	end
	local theirs = false
	local lf = io.open(LIST, "r")
	if lf then
		local l1, l2 = lf:read("*l"), lf:read("*l")
		lf:close()
		if l2 == "by efm" then
			local b = tonumber((l1 or ""):match("^beat (%d+)")) or -1
			if b ~= efm_beat then efm_beat = b; efm_t = now end
		end
	end
	theirs = (now - efm_t) < 3
	if not theirs then
		local f = io.open(LIST, "w")
		if f then f:write("beat " .. list_beat .. "\n" .. r .. "\n" .. (supply_row and (supply_row .. "\n") or "") .. "end\n"); f:close() end
	end
	local on_board = {}
	for tag, name in r:gmatch("(%a+)|[^|\n]*|[^|\n]*|([^\n]*)") do
		if tag == "board" then on_board[name] = true end
	end
	for name in pairs(on_board) do aboard[name] = 0 end
	for name, missing in pairs(aboard) do
		if not on_board[name] then
			if missing < 2 then aboard[name] = missing + 1
			elseif name:sub(1, 4) == "[V] " then aboard[name] = nil; request("vwatch", name)
			else aboard[name] = nil; request("left", name) end
		end
	end
end

local callbacks, running, next_t = {}, false, 0
function callbacks.onSimulationStart()
	running = true
	os.remove(REQUEST); os.remove(LIST); os.remove(EXTRAS)
	wh_next_t, wh_beat, wh_failed, wh_route = 0, 0, false, nil
	weights, flyable, supply_result = nil, nil, nil
	os.remove(SUPPLYREQ)
	list_state, list_beat, list_failed, aboard = nil, 0, false, {}
	list_find_t = 0
	supply_row, supply_next_t = nil, 0
	MP.ok, MP.hello_t, MP.waiting, MP.inbox = false, -100, {}, {}
	os.remove(SKE.rx)
	SKE.peers, SKE.sent, SKE.sent_t, SKE.dirty, SKE.line, SKE.alive_t = {}, nil, -100, false, nil, -100
	info("mission started, running as: " .. role())
end
function callbacks.onPlayerTrySendChat(id, msg, _to)
	if type(msg) ~= "string" or msg:sub(1, 4) ~= "c17#" then return end
	local ok, err = pcall(mp_server_message, id, msg)
	if not ok then warn("a request from player " .. tostring(id) .. " failed: " .. tostring(err)) end
	return ""
end
function callbacks.onChatMessage(msg, _from)
	if type(msg) ~= "string" or msg:sub(1, 5) ~= "C-17 " then return end
	do
		local u, p = msg:match("^C%-17 ske ([^#]*)#([%d,]+)$")
		if u then ske_store(dec(u), p); return end
	end
	if msg:sub(1, 24) == "C-17 cargo server: ready" then
		if not MP.ok then info("the server runs the C-17 cargo hook") end
		MP.ok = true
		return
	end
	local n, text = msg:match("^C%-17 supply #(%d+): (.*)$")
	if n then
		supply_result = "result|" .. n .. "|" .. text:gsub("[|\r\n]", " ")
		wh_next_t = 0
	end
end
function callbacks.onSimulationStop() running = false end
local function chat_tap()
	if SHARED.tapped then return end
	local C = package.loaded["mul_chat"]
	if type(C) ~= "table" or type(C.onChatMessage) ~= "function" then return end
	SHARED.tapped = true
	local shown = C.onChatMessage
	C.onChatMessage = function(msg, from, ...)
		if type(msg) == "string" and msg:sub(1, 9) == "C-17 ske " then
			if SHARED.tap_on then pcall(callbacks.onChatMessage, msg, from) end
			return
		end
		if SHARED.tap_on and type(msg) == "string" then
			if msg:sub(1, 4) == "c17#" then
				if role() == "server" and type(from) == "number" then pcall(mp_server_message, from, msg) end
				return
			elseif msg:sub(1, 5) == "C-17 " then
				pcall(callbacks.onChatMessage, msg, from)
				if msg:sub(1, 24) == "C-17 cargo server: ready" or msg:match("^C%-17 supply #%d+: ") then return end
			end
		end
		return shown(msg, from, ...)
	end
	info("chat messages are taken from DCS's chat window (the hook is not called by DCS)")
end
function callbacks.onSimulationFrame()
	if not SHARED.driven then SHARED.frame_t = DCS.getRealTime() end
	if not SHARED.driven then
		local tick = rawget(_G, "c17_gui_tick")
		if type(tick) == "function" then SHARED.gui_t = DCS.getRealTime(); pcall(tick) end
	end
	SHARED.tap_on = SHARED.driven and true or false
	pcall(chat_tap)
	if not running then return end
	local t = DCS.getRealTime()
	if t < next_t then return end
	next_t = t + 0.05                                   -- requests: looked for 20 times a second
	local as = role()
	if as == "client" then mp_client_tick(t) end
	if as ~= "local" then pcall(ske_tick, t, as) end
	if as == "server" then
		for key, box in pairs(MP.inbox) do if t - box.t > 30 then MP.inbox[key] = nil end end
		local okt, utype = pcall(DCS.getPlayerUnitType)
		if not okt or utype == nil or utype == "" then return end
	end
	if t >= list_next_t and list_state ~= false then
		list_next_t = t + 0.3                           -- the lists: three times a second
		pcall(supply_request)
		if t >= wh_next_t then wh_next_t = t + 4; pcall(write_warehouse) end
		pcall(write_troop_points)
		local ok, err = pcall(write_list)
		if not ok and not list_failed then list_failed = true; warn("the cargo lists could not be read: " .. tostring(err)) end
	end
	local f = io.open(REQUEST, "r")
	if not f then return end
	local line = f:read("*l") or ""
	f:close(); os.remove(REQUEST)
	local _seq, what, i, name = line:match("^(%d+) (%a+) (%d+) ?(.*)$")
	if what == "loadid" or what == "load" then
		local st = list_state or find_state()
		if not st then warn("a load was asked for, but no Lua state has the rearm window's cargo functions"); return end
		local code = what == "loadid" and string.format(REMOTE_LOAD_ID, tonumber(i)) or string.format(REMOTE_LOAD, tonumber(i), name or "")
		local r, r2 = remote(st, code)
		if r ~= "asked" then warn(what .. " " .. tostring(i) .. ": " .. tostring(r) .. " / " .. tostring(r2)) end
	elseif what == "crateui" or what == "wrapui" then
		local st = list_state or find_state()
		if not st then warn(what .. " was asked for, but no Lua state has the rearm window"); return end
		local r, r2 = remote(st, what == "crateui" and REMOTE_CRATE_UI or REMOTE_WRAP_UI)
		if r ~= "asked" then warn(what .. ": " .. tostring(r) .. " / " .. tostring(r2)) end
	elseif what == "vcargo" or what == "vunit" then
		request(what, name or "")
	elseif what == "halo" then
		local x, z, h, mx, mz = tostring(name or ""):match("^(%S+) (%S+) (%S+) ?(%S*) ?(%S*)$")
		if x then request("halo", ((mx ~= "" and mz ~= "") and (mx .. " " .. mz) or "- -") .. " - " .. tostring(i) .. ":" .. x .. ":" .. z .. ":" .. h)
		else warn("request not understood: \"" .. line .. "\"") end
	elseif what == "halog" then
		request("halo", name or "")
	else
		warn("request not understood: \"" .. line .. "\"")
	end
end
SHARED.callbacks = callbacks
DCS.setUserCallbacks(callbacks)
