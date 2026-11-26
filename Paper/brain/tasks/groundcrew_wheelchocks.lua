-- GROUND CREW, from the wheel's GROUND page (wheel.lua): wheel chocks, engine covers and the
local function moving() return (get("GS") or 0) > 1 end                    -- kt
local function engines_turning()
	for i = 1, 4 do if (get("N2_" .. i) or 0) > 5 then return true end end   -- % N2 (starting or running down too)
	return false
end
local function on_the_ground_stopped()
	if not on_ground() then return "not_trained" end
	if moving() then return "crew_moving" end
end

local function crew_job(name, j)
	local function there() return on(j.state) == (j.want == 1) end
	task(name, function()
		if there() then return j.done end                       -- already so
		local no = j.refuse and j.refuse()
		if no then return no end
		say(j.start)
		wait(j.lead[1], j.lead[2])
		if not press(j.switch) then say(j.failed); return end
		if wait_until(there, 5) then say(j.done) else say(j.failed) end
	end)
end

crew_job("chocks_in",  {want = 1, state = "CHOCKS", switch = "CHOCKS_PLACE",  lead = {1, 2},
	start = "chocks_placing", done = "chocks_in",  failed = "chocks_failed", refuse = on_the_ground_stopped})
crew_job("chocks_out", {want = 0, state = "CHOCKS", switch = "CHOCKS_REMOVE", lead = {1, 2},
	start = "chocks_pulling", done = "chocks_out", failed = "chocks_failed"})

crew_job("covers_on",  {want = 1, state = "COVERS", switch = "COVERS_PLACE",  lead = {2, 3},
	start = "covers_placing", done = "covers_on",  failed = "covers_failed",
	refuse = function() return on_the_ground_stopped() or (engines_turning() and "covers_engines") or nil end})
crew_job("covers_off", {want = 0, state = "COVERS", switch = "COVERS_REMOVE", lead = {2, 3},
	start = "covers_pulling", done = "covers_off", failed = "covers_failed"})

crew_job("extpwr_on",  {want = 1, state = "EXT_PWR", switch = "EXTPWR_CONNECT",    lead = {2, 4},
	start = "extpwr_connecting", done = "extpwr_on",  failed = "extpwr_failed", refuse = on_the_ground_stopped})
crew_job("extpwr_off", {want = 0, state = "EXT_PWR", switch = "EXTPWR_DISCONNECT", lead = {2, 4},
	start = "extpwr_pulling",    done = "extpwr_off", failed = "extpwr_failed"})
