-- Helpers that build clickable entries for clickabledata.lua

anim_speed_default = 16

function default_button(hint_, device_, command_, arg_, arg_val_, arg_lim_)
	arg_val_ = arg_val_ or 1
	arg_lim_ = arg_lim_ or {0, 1}
	return {
		class               = {class_type.BTN},
		hint                = hint_,
		device              = device_,
		action              = {command_},
		stop_action         = {command_},
		arg                 = {arg_},
		arg_value           = {arg_val_},
		arg_lim             = {arg_lim_},
		use_release_message = {true},
		use_OBB             = true,
	}
end

function default_2_position_tumb(hint_, device_, command_, arg_, animation_speed_)
	animation_speed_ = animation_speed_ or anim_speed_default
	return {
		class           = {class_type.TUMB, class_type.TUMB},
		hint            = hint_,
		device          = device_,
		action          = {command_, command_},
		arg             = {arg_, arg_},
		arg_value       = {1, -1},
		arg_lim         = {{0, 1}, {0, 1}},
		updatable       = true,
		use_OBB         = true,
		animated        = {true, true},
		animation_speed = {animation_speed_, animation_speed_},
	}
end

-- 3-position switch (-1 / 0 / 1).
function default_3_position_tumb(hint_, device_, command_, arg_, animation_speed_)
	animation_speed_ = animation_speed_ or anim_speed_default
	return {
		class           = {class_type.TUMB, class_type.TUMB},
		hint            = hint_,
		device          = device_,
		action          = {command_, command_},
		arg             = {arg_, arg_},
		arg_value       = {1, -1},
		arg_lim         = {{-1, 1}, {-1, 1}},
		cycle           = false,
		updatable       = true,
		use_OBB         = true,
		animated        = {true, true},
		animation_speed = {animation_speed_, animation_speed_},
	}
end

function default_axis(hint_, device_, command_, arg_, gain_, cycle_)
	return {
		class     = {class_type.LEV},
		hint      = hint_,
		device    = device_,
		action    = {command_},
		arg       = {arg_},
		arg_value = {1},
		arg_lim   = {{0, 1}},
		updatable = true,
		use_OBB   = true,
		gain      = {gain_ or 0.1},
		relative  = {false},
		cycle     = cycle_ or false,
	}
end

function default_endless_knob(hint_, device_, command_, arg_, gain_)
	return {
		class     = {class_type.LEV},
		hint      = hint_,
		device    = device_,
		action    = {command_},
		arg       = {arg_},
		arg_value = {gain_ or 0.05},
		arg_lim   = {{0, 1}},
		updatable = true,
		use_OBB   = true,
		gain      = {gain_ or 0.05},
		relative  = {true},
		cycle     = true,
	}
end

local function side_lim(v) return v < 0 and {-1, 0} or {0, 1} end
function springloaded_3_pos_tumb_mixed(hint_, device_, arg_, left_, right_, animation_speed_)
	animation_speed_ = animation_speed_ or anim_speed_default
	return {
		class               = {left_.spring and class_type.BTN or class_type.TUMB,
		                       right_.spring and class_type.BTN or class_type.TUMB},
		hint                = hint_,
		device              = device_,
		action              = {left_.command, right_.command},
		stop_action         = {left_.spring and left_.command or 0, right_.spring and right_.command or 0},
		arg                 = {arg_, arg_},
		arg_value           = {left_.value, right_.value},
		arg_lim             = {side_lim(left_.value), side_lim(right_.value)},
		use_release_message = {left_.spring and true or false, right_.spring and true or false},
		updatable           = true,
		use_OBB             = true,
		animated            = {true, true},
		animation_speed     = {animation_speed_, animation_speed_},
	}
end

function click_sensor_lr(hint_, device_, command_, dummy_arg_)
	return {
		class               = {class_type.BTN, class_type.BTN},
		hint                = hint_,
		device              = device_,
		action              = {command_, command_},
		stop_action         = {command_, command_},
		arg                 = {dummy_arg_, dummy_arg_},
		arg_value           = {1, -1},
		arg_lim             = {{0, 1}, {-1, 0}},
		use_release_message = {true, true},
		use_OBB             = true,
	}
end

function latched_momentary_3pos(hint_, device_, tumb_cmd_, tumb_val_, btn_cmd_, btn_val_, arg_, left_is_tumb_, animation_speed_)
	animation_speed_ = animation_speed_ or anim_speed_default
	local function lim(v) return v < 0 and {v, 0} or {0, v} end
	local tumb = {cls = class_type.TUMB, cmd = tumb_cmd_, stop = 0,        val = tumb_val_, lim = lim(tumb_val_), rel = false}
	local btn  = {cls = class_type.BTN,  cmd = btn_cmd_,  stop = btn_cmd_, val = btn_val_,  lim = lim(btn_val_),  rel = true}
	local L, R = tumb, btn
	if not left_is_tumb_ then L, R = btn, tumb end
	return {
		class               = {L.cls, R.cls},
		hint                = hint_,
		device              = device_,
		action              = {L.cmd, R.cmd},
		stop_action         = {L.stop, R.stop},
		arg                 = {arg_, arg_},
		arg_value           = {L.val, R.val},
		arg_lim             = {L.lim, R.lim},
		use_release_message = {L.rel, R.rel},
		cycle               = true,          -- latched side toggles back to the middle
		updatable           = true,
		use_OBB             = true,
		animated            = {true, true},
		animation_speed     = {animation_speed_, animation_speed_},
	}
end

function push_toggle(hint_, device_, command_, arg_, animation_speed_)
	animation_speed_ = animation_speed_ or anim_speed_default
	return {
		class           = {class_type.TUMB, class_type.TUMB},
		hint            = hint_,
		device          = device_,
		action          = {command_, command_},
		arg             = {arg_, arg_},
		arg_value       = {1, 1},
		arg_lim         = {{0, 1}, {0, 1}},
		cycle           = true,
		updatable       = true,
		use_OBB         = true,
		animated        = {true, true},
		animation_speed = {animation_speed_, animation_speed_},
	}
end
