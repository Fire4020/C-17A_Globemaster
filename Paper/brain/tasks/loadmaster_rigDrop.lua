-- LOADMASTER
local RIG_TIME = 12   -- s he takes over it (the locks run 2.5 s)

task("loadmaster_rig_drop", function()
	if on("LM_CREW") then return "rig_lm_aboard" end
	local t = math.floor((get("LM_DROP_TYPE") or 3) + 0.5)
	if on("LM_TYPE_MC") then say((t == 2 and "rig_start_he") or (t == 1 and "rig_start_pers") or "rig_start_cds")
	else say((t == 2 and "rig_guess_he") or (t == 1 and "rig_guess_pers") or "rig_guess_cds") end
	wait(4, 6)
	local n0 = get("LM_RIG_N") or 0
	if not press("LM_RIG") then say("switch_failed"); return end
	if not wait_until(function() return (get("LM_RIG_N") or 0) ~= n0 end, RIG_TIME) then say("rig_no_power"); return end
	local err = math.floor((get("LM_RIG_ERR") or 0) + 0.5)
	if err == 0 then
		wait(3, 4)
		say(((get("AD_GROUP") or 0) >= 1.5) and "rig_done_group" or "rig_done")
	else
		say(({"rig_no_power", "rig_no_drogue", "rig_lm_aboard", "rig_no_rails", "rig_wrong_rails"})[err] or "switch_failed")
	end
end)

task("loadmaster_secure", function()
	if on("LM_CREW") then return "rig_lm_aboard" end
	say("secure_start")
	wait(3, 5)
	if not press("LM_SECURE") then say("switch_failed"); return end
	wait_until(function() return not on("LM_RIGGED") end, RIG_TIME)
	wait(3, 4)
	say("secure_done")
end)
