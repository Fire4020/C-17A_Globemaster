task("engines_report", function()
	return "engines_" .. engines_running()             -- engines_0 .. engines_4 (phrases.lua)
end)

local function nav(name, pos, done)
	task(name, function()
		if set("NAV_SEL_R", pos) then say(done) else say("switch_failed") end
	end)
end
nav("nav_to_msn", 3, "nav_msn")
nav("nav_to_vor", 4, "nav_vor")
nav("nav_to_tac", 0, "nav_tac")
