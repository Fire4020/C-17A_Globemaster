-- Cockpit devices
local count = 0
local function counter()
	count = count + 1
	return count
end

devices = {}
devices["ELEC_SYSTEM"] = counter()   -- 1
devices["MFD_1"]       = counter()   -- 2  pilot outboard
devices["MFD_2"]       = counter()   -- 3  pilot inboard
devices["MFD_3"]       = counter()   -- 4  copilot inboard
devices["MFD_4"]       = counter()   -- 5  copilot outboard
devices["KNEEBOARD"]   = counter()   -- 6
devices["CNC_LEFT"]    = counter()   -- 7  pilot CNC (test display)
devices["FIRE_DETECTION"] = counter()   -- 8  fire / smoke detection panel
devices["WACS"]           = counter()   -- 9  warning and caution system (3 windows)
devices["HUD"]            = counter()   -- 10 head-up displays (data for both HUDs)
devices["SOUNDS"]         = counter()   -- 11 cockpit sounds (Systems/cockpit_sounds.lua)
devices["FUEL_SYSTEM"]    = counter()   -- 12 fuel tanks (Systems/fuel_system.lua)
devices["ENGINE_CONTROLS"] = counter()
devices["INTERCOM"]        = counter()
devices["COMM_RADIO"]      = counter()
devices["GROUND_CREW"]     = counter()
devices["AIR_SYSTEM"]      = counter()
devices["HYD_SYSTEM"]      = counter()
devices["CARGO_RAMP"]      = counter()
devices["FLAP_CONTROL"]    = counter()
devices["MCD_1"]           = counter()
devices["IRS"]             = counter()
devices["MFCP_1"]          = counter()
devices["SKE"]             = counter()   -- 24 Stationkeeping Equipment (Systems/ske.lua)
devices["WXR"]             = counter()
devices["MFCP_2"]          = counter()
devices["TCAS"]            = counter()
devices["PAPER"]           = counter()
devices["TACAN_AA"]        = counter()
devices["ELEC_RADIO"]      = counter()
devices["RADIO_COM2"]      = counter()   -- 31 COM 2
devices["RADIO_UHF"]       = counter()   -- 32 UHF
devices["RADIO_VHF"]       = counter()   -- 33 VHF (FM)
devices["RADIO_HF1"]       = counter()   -- 34 HF 1
devices["RADIO_HF2"]       = counter()   -- 35 HF 2
devices["AFCSCP"]          = counter()
devices["MWS"]             = counter()
devices["MLWS_ED"]         = counter()
devices["CMDS"]            = counter()
devices["IRCM"]            = counter()
devices["FCS_ACTR"]        = counter()
devices["OBIGGS"]          = counter()
devices["PRESSURIZATION"]  = counter()
devices["LIGHTS"]          = counter()
devices["NVG"]             = counter()
devices["WALK"]            = counter()
devices["ADS"]             = counter()
devices["LOADMASTER"]      = counter()
devices["TROOP_DOORS"]     = counter()
