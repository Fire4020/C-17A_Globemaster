-- VHF for DCS (ED class avDefaultLuaRadio): see Systems/comm_radio_x.lua
RADIO = {name = "VHF", min = 30E6, max = 87.975E6, step = 25E3, AM = false, FM = true}   -- Hz
dofile(LockOn_Options.script_path .. "Systems/comm_radio_x.lua")
