dofile(LockOn_Options.common_script_path .. "Radio.lua")    -- ED helpers: getInnerNoise, rangeUtoDb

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
	range = {min = RADIO.min, max = RADIO.max, step = RADIO.step},   -- Hz
	displayName = RADIO.name,
	AM = RADIO.AM,
	FM = RADIO.FM,
}

function post_initialize() end
function SetCommand(command, value) end

need_to_be_closed = false
