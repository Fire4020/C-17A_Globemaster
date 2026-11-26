-- UHF for DCS (ED class avDefaultLuaRadio): see Systems/comm_radio_x.lua
RADIO = {name = "UHF", min = 225E6, max = 399.975E6, step = 25E3, AM = true, FM = false}   -- Hz
dofile(LockOn_Options.script_path .. "Systems/comm_radio_x.lua")
