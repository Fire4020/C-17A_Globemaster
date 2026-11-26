local function checklist(name, done, items)
	task(name, function()
		for _i, it in ipairs(items) do
			if not it.ok() then
				if it.fix then
					if not it.fix() then say("switch_failed"); return end
				end
				if not it.ok() then say(it.say); return end
			end
		end
		say(done)
	end)
end

local function v(item) return get(item) or 0 end
local function all(names) for _i, n in ipairs(names) do if not on(n) then return false end end return true end

-- the items
local battery    = {ok = function() return on("BATTERY") end,                     say = "chk_battery"}
local apu        = {ok = function() return v("APU_RPM") > 90 end,                 say = "chk_apu"}
local covers_off = {ok = function() return not on("COVERS") end,                  say = "chk_covers"}
local chocks_out = {ok = function() return not on("CHOCKS") end,                  say = "chk_chocks"}
local ramp_shut  = {ok = function() return v("RAMP") < 0.01 end,                  say = "chk_ramp"}
local irus       = {ok = function() return all({"IRU_1", "IRU_2", "IRU_3", "IRU_4"}) end, say = "chk_irus"}
local park_brake = {ok = function() return on("PARK_BRAKE") end,                  say = "chk_park_brake"}
local engines    = {ok = function() return engines_running() == 4 end,            say = "chk_engines"}
local gens       = {ok = function() return all({"GEN_1", "GEN_2", "GEN_3", "GEN_4"}) end, say = "chk_gens"}
local flaps_set  = {ok = function() return v("FLAPS") > 0.05 end,                 say = "chk_flaps_set"}
local flaps_up   = {ok = function() return v("FLAPS") < 0.02 end,                 say = "chk_flaps_up"}
local flaps_ldg  = {ok = function() return v("FLAPS") > 0.4 end,                  say = "chk_flaps_ldg"}
local slats_out  = {ok = function() return on("SLATS") end,                       say = "chk_slats"}
local spoilers   = {ok = function() return v("SPOILERS") < 0.05 end,              say = "chk_spoilers"}
local tcas       = {ok = function() local m = v("TCAS"); return m == 2 or m == 4 end, say = "chk_tcas"}   -- TA ONLY / TA/RA
local gear_up    = {ok = function() return v("GEAR") < 0.05 end,                  say = "chk_gear_up"}
local gear_down  = {ok = function() return v("GEAR") > 0.9 end,                   say = "chk_gear_down"}
-- his own switches: he sets them
local ldg_on   = {ok = lights_landing_on, fix = function() return lights_landing(true) end,  say = "switch_failed"}
local ldg_off  = {ok = lights_landing_off, fix = function() return lights_landing(false) end, say = "switch_failed"}
local taxi_on  = {ok = lights_taxi_on,    fix = function() return lights_taxi(true) end,     say = "switch_failed"}
local acol_on  = {ok = lights_acol_on,    fix = function() return lights_acol(true) end,     say = "switch_failed"}
local nav_on   = {ok = lights_nav_on,     fix = function() return lights_nav(true) end,      say = "switch_failed"}

checklist("before_start",   "before_start_done",   {battery, apu, covers_off, ramp_shut, irus, park_brake, nav_on})
checklist("before_taxi",    "before_taxi_done",    {engines, gens, covers_off, chocks_out, ramp_shut, flaps_set, acol_on, taxi_on})
checklist("before_takeoff", "before_takeoff_done", {flaps_set, slats_out, spoilers, tcas, ramp_shut, acol_on, ldg_on})
checklist("after_takeoff",  "after_takeoff_done",  {gear_up, flaps_up, ldg_off})
checklist("descent",        "descent_done",        {tcas, ramp_shut, acol_on, ldg_on})
checklist("before_landing", "before_landing_done", {gear_down, flaps_ldg, slats_out, spoilers, ldg_on})
checklist("after_landing",  "after_landing_done",  {flaps_up, spoilers, ldg_off, taxi_on})
