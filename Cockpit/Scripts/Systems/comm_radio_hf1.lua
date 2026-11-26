-- HF 1 for DCS (ED class avDefaultLuaRadio): see Systems/comm_radio_x.lua
RADIO = {name = "HF 1", min = 2E6, max = 29.999E6, step = 1E3, AM = true, FM = false}   -- Hz
dofile(LockOn_Options.script_path .. "Systems/comm_radio_x.lua")
