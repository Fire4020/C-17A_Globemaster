-- COM 1 radio for the radio menu (devices.COMM_RADIO, ED class avUHF_ARC_164)
dofile(LockOn_Options.common_script_path .. "Radio.lua")    -- ED helpers: getInnerNoise, rangeUtoDb
dofile(LockOn_Options.script_path .. "devices.lua")

local dev = GetSelf()

innerNoise         = getInnerNoise(2.5E-6, 10.0)  -- V/m
frequency_accuracy = 500.0                        -- Hz
band_width         = 12E3                         -- Hz
power              = 10.0                         -- W
goniometer = {isLagElement = true, T1 = 0.3, bias = {{valmin = math.rad(0), valmax = math.rad(360), bias = math.rad(1)}}}

agr = {
	input_signal_deviation  = rangeUtoDb(4E-6, 0.5),
	output_signal_deviation = 9,
	input_signal_linear_zone = 10.0,
	regulation_time = 0.25,
}

GUI = {
	range = {min = 225E6, max = 399.975E6, step = 25E3},   -- Hz
	displayName = "COM 1",
	AM = true,
	FM = false,
}

local START_FREQ = 251E6

local p_link  = get_param_handle("C17_RADIO_LINK")
local p_wired = get_param_handle("C17_RADIO_WIRED")

function post_initialize()
	if dev.set_frequency then dev:set_frequency(START_FREQ) end
	p_link:set(tostring(dev.link))
	p_wired:set(0)
end

function SetCommand(command, value)
end

need_to_be_closed = false
