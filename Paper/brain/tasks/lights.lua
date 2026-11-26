local NOSE = {"LDG_NOSE_L", "LDG_NOSE_R"}
local function at(sw, v) return math.abs((get(sw) or -9) - v) < 0.25 end

function lights_landing_on()  return at("LDG_WING_L", 1) and at("LDG_WING_R", 1) and at(NOSE[1], 1) and at(NOSE[2], 1) end
function lights_landing_off() return at("LDG_WING_L", 0) and at("LDG_WING_R", 0) and not at(NOSE[1], 1) and not at(NOSE[2], 1) end
function lights_taxi_on()     return (get(NOSE[1]) or -1) > -0.5 and (get(NOSE[2]) or -1) > -0.5 end   -- TAXI or LAND
function lights_acol_on()     return (get("ACOL") or 0) > 0.5 end
function lights_nav_on()      return (get("NAV_LT") or 0) > 0.05 end

function lights_landing(want)
	if want then
		return set("LDG_WING_L", 1) and set("LDG_WING_R", 1) and set(NOSE[1], 1) and set(NOSE[2], 1)
	end
	local ok = set("LDG_WING_L", 0) and set("LDG_WING_R", 0)
	for _i, sw in ipairs(NOSE) do
		if at(sw, 1) then ok = set(sw, -1) and ok end
	end
	return ok
end
function lights_taxi(want)
	local ok = true
	for _i, sw in ipairs(NOSE) do
		if want and at(sw, -1) then ok = set(sw, 0) and ok        -- OFF -> TAXI (LAND is left alone)
		elseif not want and at(sw, 0) then ok = set(sw, -1) and ok end
	end
	return ok
end
function lights_acol(want) return set("ACOL", want and 3 or 0) end
function lights_nav(want)  return set("NAV_LT", want and 1 or 0) end

local function job(name, fn, want, done)
	task(name, function()
		if fn(want) then say(done) else say("switch_failed") end
	end)
end
job("landing_lights_on",  lights_landing, true,  "landing_on")
job("landing_lights_off", lights_landing, false, "landing_off")
job("taxi_lights_on",     lights_taxi,    true,  "taxi_on")
job("taxi_lights_off",    lights_taxi,    false, "taxi_off")
job("acol_lights_on",     lights_acol,    true,  "acol_on")
job("acol_lights_off",    lights_acol,    false, "acol_off")
job("nav_lights_on",      lights_nav,     true,  "nav_on")
job("nav_lights_off",     lights_nav,     false, "nav_off")
