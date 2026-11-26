local STEPS = {
	{"MFD_3_POWER", 1},     -- his inboard MFD: DAY
	{"MFD_4_POWER", 1},     -- his outboard MFD: DAY
	{"IRU_3", 1},           -- IRU 3 ON (starts aligning)
	{"IRU_4", 1},
	{"NAV_SEL_R", 3},       -- his NAV SELECT: MSN
	{"NAV_LT", 1},          -- nav lights on (overhead)
}
local RETRY_S, RETRIES = 30, 2

local function powered() return on("BUS_AV_AC_2") or on("BUS_AV_AC_3") end
local function is_set(s) return math.abs((get(s[1]) or -9) - s[2]) < 0.25 end
local function all_set()
	for _i, s in ipairs(STEPS) do if not is_set(s) then return false end end
	return true
end

local failed_at, tries = nil, 0

task("power_up", function()
	if all_set() then failed_at = nil; return "power_up_done" end
	wait(1.5, 2.5)                                                   -- a moment to react
	say("power_up_start")
	for _i, s in ipairs(STEPS) do
		if not powered() then return end                             -- power went away: stop quietly
		if not set(s[1], s[2]) then
			failed_at, tries = now(), tries + 1
			say("switch_failed")
			return
		end
	end
	failed_at = nil
	say("power_up_done")
end)

rule {
	name  = "Power up (Co-Pilot)",
	when  = function() return powered() and on_ground() end,
	rearm = function()
		if not powered() then failed_at, tries = nil, 0; return true end         -- the next power-up
		return failed_at ~= nil and tries <= RETRIES and now() - failed_at > RETRY_S   -- another go
	end,
	run   = "power_up",
}
