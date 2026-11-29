-- Radio menu / comms setup (uses ED's standard airplane radio menu)
local parameters = {
	fighter   = false,
	radar     = false,
	ECM       = false,
	refueling = true,
}
utils.verifyChunk(utils.loadfileIn('Scripts/UI/RadioCommandDialogPanel/Config/LockOnAirplane.lua', getfenv()))(parameters)

local menus = data.menus
menus['DTC Interface'] = {
	name = _('DTC Interface'),
	items = {
		[1] = {name = _('Show'), command = sendMessage.new(Message.wMsgLeaderGroundToggleDTC, true)},
		[2] = {name = _('Hide'), command = sendMessage.new(Message.wMsgLeaderGroundToggleDTC, false)},
	},
}
local CHOCKS_PLACE, CHOCKS_REMOVE = 10301, 10302
local COVERS_PLACE, COVERS_REMOVE = 10303, 10304
local G = getfenv(0)
local LOG = false
local function find_route()
	local E = G.Export
	if G.type(E) == "table" and E.LoSetCommand then return function(c) E.LoSetCommand(c, 1) end end
	if G.LoSetCommand then return function(c) G.LoSetCommand(c, 1) end end
	local net = G.net or (G.package and G.package.loaded and G.package.loaded.net)
	if G.type(net) == "table" and net.dostring_in then
		return function(c) net.dostring_in("export", "LoSetCommand(" .. c .. ", 1)") end
	end
	return nil
end
local function send_cmd(cmd, what)
	return {
		perform = function(self)
			local send = find_route()
			if send then
				local ok, err = G.pcall(send, cmd)
				if not ok and LOG then G.print("C-17A " .. what .. ": " .. G.tostring(err)) end
				return
			end
			if not LOG then return end
			local names = {}
			for k, v in G.pairs(G) do names[#names + 1] = G.tostring(k) .. ":" .. G.type(v) end
			G.table.sort(names)
			local pk = {}
			if G.package and G.package.loaded then
				for k in G.pairs(G.package.loaded) do pk[#pk + 1] = G.tostring(k) end
				G.table.sort(pk)
			end
			G.print("C-17A " .. what .. ": no route to the aircraft. Globals: " .. G.table.concat(names, ", ")
				.. " | modules: " .. G.table.concat(pk, ", "))
		end,
	}
end
local function chocks(on) return send_cmd(on and CHOCKS_PLACE or CHOCKS_REMOVE, "wheel chocks") end
local function covers(on) return send_cmd(on and COVERS_PLACE or COVERS_REMOVE, "engine covers") end
menus['Wheel chocks'] = {
	name = _('Wheel chocks'),
	items = {
		[1] = {name = _('Place'),  command = chocks(true)},
		[2] = {name = _('Remove'), command = chocks(false)},
	},
}
menus['Engine covers'] = {
	name = _('Engine covers'),
	items = {
		[1] = {name = _('Place'),  command = covers(true)},
		[2] = {name = _('Remove'), command = covers(false)},
	},
}
local GNDAIR_CONNECT, GNDAIR_DISCONNECT, GNDAIR_APPLY = 10307, 10308, 10309
local function both(native, cmd, what)
	local ours = send_cmd(cmd, what)
	return {perform = function(self) G.pcall(native.perform, native); ours:perform() end}
end
menus['Ground Air Supply'] = {
	name = _('Ground Air Supply'),
	items = {
		[1] = {name = _('Connect'),    command = both(sendMessage.new(Message.wMsgLeaderGroundToggleAir, true), GNDAIR_CONNECT, "ground air")},
		[2] = {name = _('Disconnect'), command = both(sendMessage.new(Message.wMsgLeaderGroundToggleAir, false), GNDAIR_DISCONNECT, "ground air")},
		[3] = {name = _('Apply'),      command = both(sendMessage.new(Message.wMsgLeaderGroundApplyAir, true), GNDAIR_APPLY, "ground air")},
	},
}
local crew = menus['Ground Crew'].items
crew[#crew + 1] = {name = _('Ground Air Supply'), submenu = menus['Ground Air Supply']}
crew[#crew + 1] = {name = _('Wheel chocks'), submenu = menus['Wheel chocks']}
crew[#crew + 1] = {name = _('Engine covers'), submenu = menus['Engine covers']}
crew[#crew + 1] = {name = _('DTC Interface'), submenu = menus['DTC Interface']}

local function bridge_say(msg)
	if not LOG then return end
	msg = "C-17A cargo bridge: " .. G.tostring(msg)
	G.pcall(function() if G.log and G.log.write then G.log.write("C17", G.log.WARNING, msg) else G.print(msg) end end)
end
local bridge_ok, bridge_err = G.pcall(function()
	local say = function() end
	local DCS = (G.package and G.package.loaded and G.package.loaded.DCS) or (G.require and G.require('DCS')) or G.DCS
	local io, os = G.io, G.os
	if G.type(DCS) ~= "table" or not DCS.setUserCallbacks or not io or not os then
		bridge_say("not started: " .. (G.type(DCS) ~= "table" and "no DCS module" or (not DCS.setUserCallbacks and "no DCS.setUserCallbacks" or "no io / os")))
		return
	end
	local home = os.getenv and os.getenv("USERPROFILE")
	if not home then bridge_say("not started: no USERPROFILE"); return end
	local DIR = home .. "\\Saved Games\\DCS_C17\\"
	local NEARBY, REQUEST = DIR .. "C17A_cargo_nearby.txt", DIR .. "C17A_cargo_request.txt"
	local clock = DCS.getRealTime or os.clock

	local unit = data.pUnit
	local last_t, last_text, beat, last_beat_t, told = -1, nil, 0, -10, {}
	local door_want, door_calls, ramp_seen = nil, 0, nil
	local cache = nil
	local pending = nil
	local function choosing()
		local v = "?"
		G.pcall(function() v = G.tostring(G.coalition.checkChooseCargo(unit:getObjectID())) end)
		return v
	end
	local function once(key, msg) if not told[key] then told[key] = true; bridge_say(msg) end end
	local function list(method)
		local f = unit and unit[method]
		if not f then once(method, "the unit has no " .. method); return {} end
		local ok, t = G.pcall(f, unit)
		if not ok then once(method .. "!", method .. " failed: " .. G.tostring(t)); return {} end
		return G.type(t) == "table" and t or {}
	end
	local function name_of(cargo)
		local ok, n = G.pcall(function() return cargo:getCargoDisplayName() end)
		n = ok and G.tostring(n) or "cargo"
		return (n:gsub("[|\r\n]", " "))
	end
	local function resources()
		local M = G.package and G.package.loaded and G.package.loaded.MissionResourcesDialog
		if G.type(M) ~= "table" then return nil, "MissionResourcesDialog is not loaded in this Lua state" end
		if G.type(M.get_nearby_cargo) ~= "function" or G.type(M.load_selected_cargo) ~= "function" then
			return nil, "MissionResourcesDialog has no get_nearby_cargo / load_selected_cargo"
		end
		return M
	end
	local function resources_load(cargo)
		local M = resources()
		if not M then return false end
		local ok, t = G.pcall(M.get_nearby_cargo)
		if not ok or G.type(t) ~= "table" then return false end
		local want = (function() local ok2, n = G.pcall(function() return cargo:getCargoDisplayName() end); return ok2 and G.tostring(n) or "" end)()
		local pick, pick_score = nil, -1
		for _i, o in G.pairs(t) do
			if G.type(o) == "table" then
				local nm = G.tostring(o.name)
				local score = 0
				if nm ~= "" and (want:find(nm, 1, true) or nm:find(want, 1, true)) then score = 2 end
				if score > pick_score then pick, pick_score = o, score end
			end
		end
		if not pick or pick.id == nil then return false end
		local ok3, err3 = G.pcall(M.load_selected_cargo, pick.id)
		if not ok3 then bridge_say("load_selected_cargo(" .. G.tostring(pick.id) .. "): " .. G.tostring(err3)) end
		return ok3
	end

	local function array(t) local a = {}; for _i, c in G.pairs(t) do a[#a + 1] = c end; return a end

	local gui_seen = -100
	local units_near, units_t = {}, -100
	local groups = {can = {}, seat = {}}
	local function tick(who)
		if who == "gui" then gui_seen = clock() end
		local now = clock()
		if now - last_t < 0.18 then return end
		last_t = now
		if data.pUnit and data.pUnit ~= unit then unit = data.pUnit end
		local req = nil
		if who == "gui" or clock() - gui_seen > 2 then req = io.open(REQUEST, "r") end
		local quiet = req ~= nil or (pending and now - pending.t < 3)
		if not quiet or not cache then
			cache = {near = array(list("getNearestCargosForAircraft")), board = array(list("getCargosOnBoard")), ramp = 1}
			G.pcall(function() if unit.checkOpenRamp and unit:checkOpenRamp() ~= true then cache.ramp = 0 end end)
		end
		local near, board, ramp = cache.near, cache.board, cache.ramp
		if not quiet then
			G.pcall(function()
				local uid = unit:getObjectID()
				groups.can = array(G.coalition.getAllDescents(uid, true) or {})
				groups.seat = array(G.coalition.getDescentsOnBoard(uid) or {})
			end)
		end
		if not quiet and now - units_t >= 1 then
			units_t = now
			local found = {}
			local ok, err = G.pcall(function()
				local E = G.Export
				local me = E.LoGetSelfData()
				local all = E.LoGetWorldObjects("units")
				for id, o in G.pairs(all) do
					if o.Type and o.Type.level1 == 2 and o.Position and me and me.Position then
						local dx, dz = o.Position.x - me.Position.x, o.Position.z - me.Position.z
						local d = G.math.sqrt(dx * dx + dz * dz)
						if d <= 120 then found[#found + 1] = {id = id, d = d, name = G.tostring(o.UnitName), text = G.string.format("%.0f|%s|%s", d, G.tostring(o.Name), G.tostring(o.UnitName))} end
					end
				end
				G.table.sort(found, function(a, b) return a.d < b.d end)
			end)
			if not ok then once("units", "ground units near the aircraft: " .. G.tostring(err)) end
			units_near = found
		end
		local function group_text(d)
			local n, size = "?", 0
			G.pcall(function() n = G.tostring(d:getName()) end)
			G.pcall(function() size = G.tonumber(d:getSize()) or 0 end)
			return size .. "|" .. n
		end
		-- a request from the cargo window
		local f = req
		if f then
			local line = f:read("*l") or ""; f:close(); os.remove(REQUEST)
			local seq, what, i = line:match("^(%d+) (%a+) (%d+)")
			i = G.tonumber(i)
			if what == "cancel" then
				local ok, err = G.pcall(function() unit:cancelChoosingCargo() end)
				if not ok then bridge_say("cancel choosing: " .. G.tostring(err)) end
			elseif what == "load" and ramp == 0 then
				say("load " .. G.tostring(i) .. " not asked: DCS says the ramp is not open")
			elseif what == "load" and near[i] and resources_load(near[i]) then
				pending = {t = now, n = #board, tries = 3}       -- asked the other way: just watch for it
			elseif what == "load" and near[i] then
				local out = io.open(DIR .. "C17A_cargo_hookreq.txt", "w")
				if out then
					out:write(G.tostring(seq) .. " load " .. i .. " " .. name_of(near[i]) .. "\n"); out:close()
					say("load " .. i .. " (" .. name_of(near[i]) .. "): passed to the GameGUI hook; on board " .. #board)
					pending = {t = now, n = #board, tries = 3}
				else
					bridge_say("load " .. i .. ": cannot write the hook's request file")
				end
			elseif what == "boardunit" then
				local name = nil
				for _k, u in G.ipairs(units_near) do if G.tonumber(u.id) == i then name = u.name end end
				local ok, err = G.pcall(function()
					if not name then G.error("unit id " .. G.tostring(i) .. " is not in the list of units nearby") end
					unit.getByName(name):getGroup():embarking(unit:getObjectID())
				end)
				if not ok then bridge_say("board " .. G.tostring(name) .. ": " .. G.tostring(err)) end
			elseif what == "embark" and groups.can[i] then
				local ok, err = G.pcall(function() groups.can[i]:embarking(unit:getObjectID()) end)
				if not ok then bridge_say("embark " .. i .. " (" .. group_text(groups.can[i]) .. "): " .. G.tostring(err)) end
			elseif what == "disembark" and groups.seat[i] then
				local ok, err = G.pcall(function() unit:disembarking(groups.seat[i]:getID()) end)
				if not ok then bridge_say("disembark " .. i .. " (" .. group_text(groups.seat[i]) .. "): " .. G.tostring(err)) end
			elseif what == "unload" and board[i] then
				local ok, err = G.pcall(function() unit:UnloadCargo(board[i]) end)
				if not ok then bridge_say("unload " .. i .. " (" .. name_of(board[i]) .. "): " .. G.tostring(err)) end
			else
				bridge_say("request not understood or nothing there: \"" .. line .. "\"")
			end
		end
		if pending then
			if #board > pending.n then
				say("loaded: on board " .. pending.n .. " -> " .. #board .. " after " .. G.string.format("%.1f", now - pending.t)
					.. " s, LoadOnBoard call " .. pending.tries)
				pending = nil
			elseif (pending.tries == 1 and now - pending.t > 4) or (pending.tries == 2 and now - pending.t > 8) then
				pending.tries = pending.tries + 1
				local ok, err = G.pcall(function() unit:LoadOnBoard() end)
				say("not on board yet (chosen flag " .. choosing() .. "): LoadOnBoard again, call " .. pending.tries
					.. ": " .. (ok and "ok" or G.tostring(err)))
			elseif now - pending.t > 20 then
				say("gave up: nothing came on board in 20 s")
				pending = nil
			end
		end
		local rows = {"ramp " .. ramp}
		for i = 1, G.math.min(#near, 16) do
			rows[#rows + 1] = "near|" .. i .. "|" .. name_of(near[i])
			G.pcall(function()
				local id = G.tonumber(near[i]:getObjectID())
				if not id or id <= 0 then return end
				local kg = 0
				G.pcall(function() kg = G.tonumber(near[i]:getCargoWeight()) or 0 end)
				if kg <= 0 then G.pcall(function() kg = G.tonumber(near[i]:getDesc().mass) or 0 end) end
				rows[#rows + 1] = G.string.format("nid|%d|%.0f|%.1f", i, id, kg)
			end)
			G.pcall(function()
				local b = near[i]:getDesc().box
				rows[#rows + 1] = G.string.format("box|%d|%.3f|%.3f|%.3f|%.3f", i, b.min.x, b.max.x, b.min.z, b.max.z)
			end)
		end
		for i = 1, G.math.min(#board, 32) do rows[#rows + 1] = "board|" .. i .. "|" .. name_of(board[i]) end
		for i = 1, G.math.min(#units_near, 12) do
			rows[#rows + 1] = "unit|" .. G.tostring(units_near[i].id) .. "|" .. units_near[i].text
		end
		for i = 1, G.math.min(#groups.can, 8) do rows[#rows + 1] = "can|" .. i .. "|" .. group_text(groups.can[i]) end
		for i = 1, G.math.min(#groups.seat, 8) do rows[#rows + 1] = "seat|" .. i .. "|" .. group_text(groups.seat[i]) end
		local text = G.table.concat(rows, "\n")
		if text ~= last_text or now - last_beat_t >= 3 then
			last_text, last_beat_t, beat = text, now, beat + 1
			local out = io.open(NEARBY, "w")
			if out then out:write("beat " .. beat .. "\n" .. text .. "\nend\n"); out:close()
			else once("write", "cannot write " .. NEARBY) end
		end
	end

	local S = G._c17_cargo_bridge
	if not S then
		S = {}
		G._c17_cargo_bridge = S
		DCS.setUserCallbacks({
			onSimulationFrame = function()
				if S.tick then
					local ok, err = G.pcall(S.tick, "frame")
					if not ok and not S.failed then S.failed = true; bridge_say("tick failed: " .. G.tostring(err)) end
				end
			end,
			onSimulationStop = function() S.tick = nil end,
		})
	end
	S.tick, S.failed = tick, nil
	S.gen = (S.gen or 0) + 1
	local gen, timer_note = S.gen, "no timer"
	local T = G.timer
	if G.type(T) == "table" and T.scheduleFunction and T.getTime then
		local ok, err = G.pcall(function()
			T.scheduleFunction(function(_arg, time)
				if S.gen ~= gen or S.tick ~= tick then return nil end
				local ok2, err2 = G.pcall(tick, "timer")
				if not ok2 and not S.failed then S.failed = true; bridge_say("tick failed: " .. G.tostring(err2)) end
				return time + 0.2
			end, nil, T.getTime() + 1)
		end)
		timer_note = ok and "timer scheduled" or ("timer failed: " .. G.tostring(err))
	end
	local gui_note = "no UpdateManager"
	G.pcall(function()
		local UM = (G.package and G.package.loaded and G.package.loaded.UpdateManager) or G.require('UpdateManager')
		if G.type(UM) == "table" and UM.add then
			if not S.gui then
				S.gui = true
				UM.add(function()
					if S.tick then
						local ok, err = G.pcall(S.tick, "gui")
						if not ok and not S.failed then S.failed = true; bridge_say("tick failed: " .. G.tostring(err)) end
					end
				end)
			end
			gui_note = "gui update registered"
		end
	end)
end)
if not bridge_ok then bridge_say("failed: " .. G.tostring(bridge_err)) end
