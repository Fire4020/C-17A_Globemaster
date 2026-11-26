-- LOADMASTER: cargo ramp and door, from the wheel's CARGO page (wheel.lua)
local MOVE_TIME = 45
local MAX_DP_PSI, MAX_OPEN_KT = 0.3, 250
local MAX_ROLL_KT = 5

local function ramp() return get("RAMP") or 0 end
local function moving() return math.abs(ramp() - 0.5) < 0.01 end

local function settle() wait_until(function() return not moving() end, MOVE_TIME) end

task("loadmaster_ramp_down", function()
	settle()
	if ramp() > 0.6 then say("ramp_down"); return end      -- open already
	if on_ground() then
		if (get("GS") or 0) > MAX_ROLL_KT then say("ramp_rolling"); return end
	else
		if (get("CABIN_DP") or 0) > MAX_DP_PSI then say("ramp_pressurized"); return end
		if (get("IAS") or 0) > MAX_OPEN_KT then say("ramp_too_fast"); return end
	end
	wait(1.5, 2.5)
	say("ramp_coming_down")
	if not press("RAMP_TOGGLE") then say("switch_failed"); return end
	if wait_until(function() return ramp() > 0.6 end, MOVE_TIME) then say("ramp_down")
	else say("ramp_stuck") end
end)

task("loadmaster_ramp_up", function()
	settle()
	if ramp() < 0.01 then say("ramp_up"); return end       -- closed already
	wait(1.5, 2.5)
	say("ramp_coming_up")
	if not press("RAMP_TOGGLE") then say("switch_failed"); return end
	if wait_until(function() return ramp() < 0.01 end, MOVE_TIME) then say("ramp_up")
	else say("ramp_stuck") end
end)
