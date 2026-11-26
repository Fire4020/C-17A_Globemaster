-- C-17A built-in cartridge: what the CNC holds when nothing else is loaded
cartridge = {
	COM1  = {act = 118.25, stby = 126.4},
	COM2  = {act = 121.5,  stby = 124.3},
	UHF   = {act = 243.0,  stby = 251.0},
	VHF   = {act = 40.0,   stby = 30.0},
	HF    = {act = 11.175, stby = 8.992},
	NAV   = {act = 110.30, stby = 113.90, crs = 0},
	TACAN = {act = "71X",  stby = "29X"},
	ADF   = {act = 375,    stby = 1000},
	IFF   = {mode3a = 4543, stby = 3703, standby = true},
	load_route = true,
	waypoints  = {},
}
