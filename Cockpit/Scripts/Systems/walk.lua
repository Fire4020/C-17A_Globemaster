dofile(LockOn_Options.script_path .. "command_defs.lua")

local dev = GetSelf()
local DT  = 0.02
make_default_activity(DT)

local G = global_commands
local KEYS = {"WALK_TOGGLE", "WALK_FWD", "WALK_FWD_STOP", "WALK_BACK", "WALK_BACK_STOP", "WALK_LEFT", "WALK_LEFT_STOP",
              "WALK_RIGHT", "WALK_RIGHT_STOP", "WALK_JUMP", "WALK_CROUCH", "WALK_CROUCH_STOP",
              "WALK_SEAT_1", "WALK_SEAT_2", "WALK_SEAT_3", "WALK_SEAT_4", "WALK_SEAT_5", "WALK_NOP", "WALK_USE", "WALK_SEAT_6", "WALK_LM_SEAT"}
local NAME = {}
for _i, k in ipairs(KEYS) do NAME[G[k]] = k; dev:listen_command(G[k]) end
-- the mouse while walking : its two axes come here
local LOOK_X, LOOK_Y = device_commands.Button_391, device_commands.Button_392
dev:listen_command(LOOK_X); dev:listen_command(LOOK_Y)
local LOOK_SENS_X, LOOK_SENS_Y = 1300.0, 1300.0
local LOOK_UP, LOOK_DOWN = 80.0, -75.0
local LOOK_LOG = false
local look_log_n, look_log_dir = 0, nil
do
	local ok, w = pcall(function() return lfs and lfs.writedir() end)
	if ok and w then
		local parent = w:gsub("[/\\]+$", ""):match("^(.*[/\\])[^/\\]+$")
		if parent then look_log_dir = parent .. "DCS_C17/" end
	end
end
local function look_log(text)
	if not (LOOK_LOG and look_log_dir and io and io.open) or look_log_n >= 400 then return end
	local f = io.open(look_log_dir .. "walk_mouse.log", look_log_n == 0 and "w" or "a")
	look_log_n = look_log_n + 1
	if f then f:write(text .. "\n"); f:close() end
end

local P = {}
local function out(name, v)
	P[name] = P[name] or get_param_handle(name)
	P[name]:set(v)
end
local function pnum(name)
	P[name] = P[name] or get_param_handle(name)
	return tonumber(P[name]:get()) or 0
end

local S = {on = false, fwd = false, back = false, left = false, right = false, crouch = false, jump = 0, yaw = 0,
           want = false, want_t = 0, want_seq = 0, pitch = 0, t = 0, seat = 4,
           away = false, away_t = 0, away_left = false}   -- away: he stands, this player is in another seat
local AWAY_MIN_S = 0.6
local SEAT = {15.24, -0.24, 1.51}
local SEAT_TOL = {6.0, 0.9, 1.2}
local SPOTS = {
	{seat = 4, name = "loadmaster seat", head = SEAT, tol = SEAT_TOL, stand = {15.24, -1.436, 1.51}},
	{seat = 6, name = "extra crew seat", head = {16.922, 1.848, -0.984}, tol = {6.0, 0.5, 0.22}, stand = {16.55, 0.687, -0.70}},
}
local SIT_REACH = 1.0
local flaps_n = 0
local go_n = 0
local function say(text) pcall(print_message_to_user, text, 5) end
local HELD = {WALK_FWD = "fwd", WALK_BACK = "back", WALK_LEFT = "left", WALK_RIGHT = "right"}
local function publish()
	out("C17_WALK_ON", S.on and 1 or 0)
	out("C17_WALK_VIEW", (S.on and not S.away) and 1 or 0)
	out("C17_WALK_SEAT", S.seat)
end

function SetCommand(command, value)
	if command == LOOK_X or command == LOOK_Y then
		look_log(string.format("%.2f s  %s  %.5f", S.t, command == LOOK_X and "x" or "y", tonumber(value) or -999))
		if not S.on or S.away then
			local cmd = command == LOOK_X and (rawget(_G, "iCommandPlaneViewHorizontal") or 2007) or (rawget(_G, "iCommandPlaneViewVertical") or 2008)
			pcall(dispatch_action, nil, cmd, tonumber(value) or 0)
			return
		end
		if command == LOOK_X then S.yaw = S.yaw + math.rad((tonumber(value) or 0) * LOOK_SENS_X)
		else S.pitch = math.max(LOOK_DOWN, math.min(LOOK_UP, S.pitch - (tonumber(value) or 0) * LOOK_SENS_Y)) end
		return
	end
	local k = NAME[command]
	if not k then return end
	if k == "WALK_NOP" then return end
	if k == "WALK_LM_SEAT" then
		local to = (S.on and 4) or S.home or 4
		go_n = go_n + 1
		out("C17_SEAT_GO", to); out("C17_SEAT_GO_N", go_n)
		local id = rawget(_G, "iCommandViewCockpitChangeSeat")
		if id then pcall(dispatch_action, nil, id, to) end
		return
	end
	local to_seat = tonumber(k:match("^WALK_SEAT_(%d)$"))
	if to_seat then
		S.fwd, S.back, S.left, S.right, S.crouch = false, false, false, false, false
		if not S.on or S.away then return end
		if to_seat == 4 then return end
		S.seat = to_seat
		S.away, S.away_t, S.away_left, S.want_seq = true, 0, false, pnum("C17_CAM_SEQ")   -- another seat: he stays standing
		publish()
		return
	end
	if k == "WALK_USE" then
		if S.on and not S.away then   -- walking: sit down, if he stands by a seat
			local spot = S.near
			if not spot then say("No seat here (F sits down by the loadmaster seat or the extra crew seat)"); return end
			S.fwd, S.back, S.left, S.right, S.crouch = false, false, false, false, false
			S.seat, S.on, S.sat_t = spot.seat, false, S.t
			S.home = spot.seat
			publish()
		elseif S.sat_t and S.t - S.sat_t < 1.2 then
		elseif not S.want then
			S.want, S.want_t, S.want_seq, S.want_use = true, 0, pnum("C17_CAM_SEQ"), true
		end
		return
	end
	if k == "WALK_TOGGLE" then
		S.fwd, S.back, S.left, S.right, S.crouch = false, false, false, false, false
		if S.on and S.away then S.on, S.away = false, false; say("The loadmaster sat down")   -- from another seat: no seat change
		elseif S.on then S.seat, S.on, S.home = 4, false, 4   -- sit down
		elseif not S.want then S.want, S.want_t, S.want_seq, S.want_use = true, 0, pnum("C17_CAM_SEQ"), false end   -- get up: first, which seat
		publish()
	elseif k == "WALK_CROUCH" then S.crouch = not S.crouch
	elseif k == "WALK_JUMP" then S.jump = S.jump + 1
	elseif HELD[k] then S[HELD[k]] = true
	else
		local base = k:match("^(.*)_STOP$")
		if base and HELD[base] then S[HELD[base]] = false end
	end
end

local BANK_SIGN = 1
local function axes()
	local B = get_base_data and get_base_data()
	if not B then return nil end
	local function g(f) local ok, v = pcall(function() return B[f](B) end); return (ok and tonumber(v)) or 0 end
	local h, p, b = 2 * math.pi - g("getHeading"), g("getPitch"), BANK_SIGN * g("getRoll")
	local ch, sh, cp, sp, cb, sb = math.cos(h), math.sin(h), math.cos(p), math.sin(p), math.cos(b), math.sin(b)
	local f  = {cp * ch, sp, cp * sh}
	local r0 = {-sh, 0, ch}
	local u0 = {-sp * ch, cp, -sp * sh}
	local r = {r0[1] * cb - u0[1] * sb, r0[2] * cb - u0[2] * sb, r0[3] * cb - u0[3] * sb}
	local u = {u0[1] * cb + r0[1] * sb, u0[2] * cb + r0[2] * sb, u0[3] * cb + r0[3] * sb}
	return f, u, r
end
local function dot(a, x, y, z) return a[1] * x + a[2] * y + a[3] * z end
local function view_now()
	if pnum("C17_CAM_SEQ") <= 0 then return nil end
	local f, u, r = axes()
	if not f then return nil end
	local vx, vy, vz = pnum("C17_CAM_X"), pnum("C17_CAM_Y"), pnum("C17_CAM_Z")
	local fx, fy, fz = dot(f, vx, vy, vz), dot(u, vx, vy, vz), dot(r, vx, vy, vz)
	if fx * fx + fz * fz < 0.01 then return nil end
	local atan2 = math.atan2 or math.atan
	return atan2(fz, fx), math.deg(atan2(fy, math.sqrt(fx * fx + fz * fz)))
end
local function which_seat()
	if pnum("C17_CAM_SEQ") == S.want_seq then return nil end
	local f, u, r = axes()
	if not f then return nil end
	local dx, dy, dz = pnum("C17_CAM_DX"), pnum("C17_CAM_DY"), pnum("C17_CAM_DZ")
	local p = {dot(f, dx, dy, dz), dot(u, dx, dy, dz), dot(r, dx, dy, dz)}
	for _i, spot in ipairs(SPOTS) do
		local here = true
		for i = 1, 3 do if math.abs(p[i] - spot.head[i]) > spot.tol[i] then here = false end end
		if here then return spot end
	end
	return false
end
local function at_seat()
	local spot = which_seat()
	if spot == nil then return nil end
	return spot ~= false and spot.seat == 4
end
-- the seat he stands by , or nil
local function near_spot()
	local x, y, z = pnum("C17_WALK_X"), pnum("C17_WALK_Y"), pnum("C17_WALK_Z")
	for _i, spot in ipairs(SPOTS) do
		local ddx, ddz = x - spot.stand[1], z - spot.stand[3]
		if math.abs(y - spot.stand[2]) < 0.5 and ddx * ddx + ddz * ddz < SIT_REACH * SIT_REACH then return spot end
	end
	return nil
end

local SEAT_LOOK_S, SEAT_LOOK_ON_S = 2.0, 0.4
local seat_look_t, was_looking, lm_seat = 0, false, false
function update()
	if S.want then
		S.want_t = S.want_t + DT
		local spot = which_seat()
		if spot and S.on then
			S.want = false
			say("The loadmaster is already up - seat 4 puts you back in him")
		elseif spot then
			S.want, S.on, S.from = false, true, spot.seat
			S.near, S.near_t = spot, 0
			out("C17_WALK_FROM", S.from)
			local y, p = view_now()   -- looks on the way he was looking
			S.yaw, S.pitch = y or math.rad(-120), p or 0
			publish()
		elseif spot == false or S.want_t > (S.want_use and 0.3 or 1.5) then
			S.want = false
			if S.want_use then flaps_n = flaps_n + 1   -- F in any other seat (or outside): the flaps
			elseif spot == false then say("Only the loadmaster seat or the extra crew seat can get up and walk")
			else say("Cannot get up: the view is not in the cockpit") end
		end
	end
	out("C17_WALK_FLAPS", flaps_n)
	if S.on and not S.away then   -- by a seat: say so, once as he comes to it
		S.near_t = (S.near_t or 0) + DT
		if S.near_t > 0.5 then
			local spot = near_spot()
			if spot and spot ~= S.near then say("F - sit down (" .. spot.name .. ")") end
			S.near = spot   -- nil away from the seats: F does nothing there
		end
	else S.near = nil end
	if S.away then
		S.away_t = S.away_t + DT
		if S.away_t > AWAY_MIN_S then
			local seat = at_seat()
			if seat == false then S.away_left = true
			elseif seat == true and (S.away_left or S.away_t > 3.0) then S.away, S.seat = false, 4 end
		end
	end
	seat_look_t = seat_look_t + DT
	if seat_look_t >= SEAT_LOOK_S then seat_look_t = 0 end
	local looking = seat_look_t < SEAT_LOOK_ON_S
	if was_looking and not looking then
		local seat = at_seat()
		if seat ~= nil then lm_seat = seat end
	end
	was_looking = looking
	out("C17_SEAT_WANT", looking and 1 or 0)
	out("C17_LM_HERE", ((S.on and not S.away) or lm_seat) and 1 or 0)
	out("C17_WALK_WANT", S.want and 1 or 0)
	out("C17_WALK_VIEW", (S.on and not S.away) and 1 or 0)
	S.t = S.t + DT
	if S.yaw > math.pi then S.yaw = S.yaw - 2 * math.pi elseif S.yaw < -math.pi then S.yaw = S.yaw + 2 * math.pi end
	out("C17_WALK_ON", S.on and 1 or 0)
	out("C17_WALK_FB", (S.fwd and 1 or 0) - (S.back and 1 or 0))
	out("C17_WALK_LR", (S.right and 1 or 0) - (S.left and 1 or 0))
	out("C17_WALK_JUMP", S.jump)
	out("C17_WALK_CROUCH", S.crouch and 1 or 0)
	out("C17_WALK_YAW", S.yaw)
	out("C17_WALK_SEAT", S.seat)   -- the seat the flight model chooses as he sits
	out("C17_WALK_PITCH", S.pitch)
end

function post_initialize()
	-- the head bob special option for the EFM's walker
	local bob = 0.5
	if get_plugin_option_value then
		local ok, v = pcall(get_plugin_option_value, "C17A", "HeadBob", "local")
		if ok and type(v) == "number" then bob = math.max(0, math.min(1, v / 100)) end
	end
	get_param_handle("C17_WALK_BOB"):set(bob)
	update()
end

need_to_be_closed = false
