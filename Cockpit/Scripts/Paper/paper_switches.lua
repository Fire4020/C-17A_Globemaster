-- Switches Paperweight may work, by name
PAPER_SWITCHES = {
	-- copilot MFD POWER knobs: -1 OFF, 0 NIGHT, 1 DAY
	MFD_3_POWER = {dev = devices.MFD_3, cmd = device_commands.Button_117},
	MFD_4_POWER = {dev = devices.MFD_4, cmd = device_commands.Button_123},
	-- IRU 3 / 4 knobs: 0 OFF, 1 ON
	IRU_3 = {dev = devices.IRS, cmd = device_commands.Button_3},
	IRU_4 = {dev = devices.IRS, cmd = device_commands.Button_4},
	NAV_SEL_L = {dev = devices.AFCSCP, cmd = device_commands.Button_23, scale = 0.2},
	NAV_SEL_R = {dev = devices.AFCSCP, cmd = device_commands.Button_24, scale = 0.2},
	RAMP_TOGGLE = {action = 71, dev = devices.CARGO_RAMP, cmd = 71},
	LM_RIG    = {dev = devices.LOADMASTER, cmd = device_commands.Button_95},
	LM_SECURE = {dev = devices.LOADMASTER, cmd = device_commands.Button_96},
	CHOCKS_PLACE  = {dev = devices.GROUND_CREW, cmd = global_commands.CHOCKS_PLACE},
	CHOCKS_REMOVE = {dev = devices.GROUND_CREW, cmd = global_commands.CHOCKS_REMOVE},
	COVERS_PLACE  = {dev = devices.GROUND_CREW, cmd = global_commands.COVERS_PLACE},
	COVERS_REMOVE = {dev = devices.GROUND_CREW, cmd = global_commands.COVERS_REMOVE},
	EXTPWR_CONNECT    = {dev = devices.GROUND_CREW, cmd = global_commands.EXTPWR_CONNECT},
	EXTPWR_DISCONNECT = {dev = devices.GROUND_CREW, cmd = global_commands.EXTPWR_DISCONNECT},
	LDG_WING_L = {dev = devices.LIGHTS, cmd = device_commands.Button_9},
	LDG_WING_R = {dev = devices.LIGHTS, cmd = device_commands.Button_10},
	LDG_NOSE_L = {dev = devices.LIGHTS, cmd = device_commands.Button_11},
	LDG_NOSE_R = {dev = devices.LIGHTS, cmd = device_commands.Button_12},
	ACOL       = {dev = devices.LIGHTS, cmd = device_commands.Button_21, scale = 1 / 3},
	NAV_LT     = {dev = devices.LIGHTS, cmd = device_commands.Button_20},
}
