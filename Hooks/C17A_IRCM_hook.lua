local SCRIPT = [==[
if C17A_IRCM then return end
C17A_IRCM = {}

local TYPE        = "C-17A_GM"
local ARG_JAM     = 497
local LASER_RANGE = 6000
local CONE_COS    = math.cos(math.rad(30))
local NEED_S      = {4.0, 10.0}
local IMMUNE      = 0.10
local TICK        = 0.25
local MAX_AGE     = 60

local tracked, count = {}, 0
local aircraft, listed_at = {}, -100
local lock = {}
local running = false

local function list_aircraft(now)
	if now - listed_at < 5 then return end
	listed_at = now
	aircraft = {}
	for side = 0, 2 do
		local ok, groups = pcall(coalition.getGroups, side, Group.Category.AIRPLANE)
		for _, g in ipairs(ok and groups or {}) do
			local ok2, units = pcall(g.getUnits, g)
			for _, u in ipairs(ok2 and units or {}) do
				local ok3, name = pcall(u.getTypeName, u)
				if ok3 and name == TYPE then aircraft[#aircraft + 1] = u end
			end
		end
	end
end

local function engaging(u)
	local ok, v = pcall(u.getDrawArgumentValue, u, ARG_JAM)
	return ok and v and v > 0.5
end

local function workable(w, u)
	local okw, alive = pcall(w.isExist, w)
	if not okw or not alive then return nil end
	local p, v, a = w:getPoint(), w:getVelocity(), u:getPoint()
	local speed = math.sqrt(v.x * v.x + v.y * v.y + v.z * v.z)
	local dx, dy, dz = a.x - p.x, a.y - p.y, a.z - p.z
	local d = math.sqrt(dx * dx + dy * dy + dz * dz)
	if d < LASER_RANGE and d > 1 and speed > 1 and (dx * v.x + dy * v.y + dz * v.z) / (d * speed) > CONE_COS then return d end
	return nil
end

local function tick(_, now)
	list_aircraft(now)
	for w, m in pairs(tracked) do
		local ok, alive = pcall(w.isExist, w)
		if not ok or not alive or now - m.born > MAX_AGE then tracked[w] = nil; count = count - 1 end
	end
	for _, u in ipairs(aircraft) do
		local oku, here = pcall(u.isExist, u)
		local okn, name = pcall(u.getName, u)
		if oku and here and okn and name then
			if not engaging(u) then
				lock[name] = nil
			else
				local w = lock[name]
				if not (w and tracked[w] and workable(w, u)) then
					w = nil
					local best
					for cand in pairs(tracked) do
						local d = workable(cand, u)
						if d and (not best or d < best) then w, best = cand, d end
					end
					lock[name] = w
				end
				if w then
					local m = tracked[w]
					m.jammed = m.jammed + TICK
					if m.jammed >= m.need then
						pcall(w.destroy, w)
						tracked[w] = nil; count = count - 1
						lock[name] = nil
					end
				end
			end
		end
	end
	if count <= 0 then count = 0; running = false; lock = {}; return nil end
	return now + TICK
end

local handler = {}
function handler:onEvent(e)
	if not e or e.id ~= world.event.S_EVENT_SHOT or not e.weapon then return end
	local w = e.weapon
	local ok, d = pcall(w.getDesc, w)
	if not ok or not d or d.category ~= Weapon.Category.MISSILE or d.guidance ~= Weapon.GuidanceType.IR then return end
	local need = NEED_S[1] + math.random() * (NEED_S[2] - NEED_S[1])
	if math.random() < IMMUNE then need = math.huge end
	tracked[w] = {need = need, jammed = 0, born = timer.getTime()}
	count = count + 1
	if not running then
		running = true
		timer.scheduleFunction(tick, nil, timer.getTime() + TICK)
	end
end
world.addEventHandler(handler)
]==]

local callbacks = {}

function callbacks.onSimulationStart()
	if DCS.isMultiplayer and DCS.isMultiplayer() and DCS.isServer and not DCS.isServer() then return end
	local ok, res = pcall(net.dostring_in, "mission", "a_do_script(" .. string.format("%q", SCRIPT) .. ")")
	if not ok and log and log.write then
		log.write("C17A_IRCM", log.ERROR, "could not load the server script: " .. tostring(res))
	end
end

DCS.setUserCallbacks(callbacks)
