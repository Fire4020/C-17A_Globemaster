-- C-17A EFM: data DCS needs before the DLL runs (mass layout + landing gear)
local OWN_COLLISION = C17_EXT and C17_EXT.collision
local WHEEL_SHELL = OWN_COLLISION and { "WHEEL_F", "WHEEL_L", "WHEEL_R" }
                                   or { "C-17-K-P", "C-17-K-O-L", "C-17-K-O-R-01" }

local G        = 9.81
local RAMP_KG  = 200000

local function strut(o)
	local load   = RAMP_KG * G * o.share          -- N on this strut at rest
	local static = 0.5 * load
	local factor = (load - static) / (o.rest ^ 2) -- ... half from the spring at rest_comp
	return {
		damage_element       = o.cell,
		collision_shell_name = o.shell,
		mass                 = 150,               -- wheel(s) mass, kg
		moment_of_inertia    = {10.0, 0.5, 10.0}, -- leg
		wheel_axle_offset    = 0.0,
		self_attitude        = false,
		yaw_limit            = o.steer and math.rad(60) or 0,
		damper_coeff         = 300,
		anti_skid_installed  = o.brakes,

		amortizer_min_length                 = 0.0,
		amortizer_max_length                 = o.travel,
		amortizer_basic_length               = o.travel,
		amortizer_reduce_length              = 0.01,
		amortizer_static_force               = static,
		amortizer_spring_force_factor        = factor,
		amortizer_spring_force_factor_rate   = 2.0,
		amortizer_direct_damper_force_factor = o.damp,          -- compressing
		amortizer_back_damper_force_factor   = o.damp * 1.6,    -- extending
		allowable_hard_contact_length        = 0.3,

		wheel_radius                 = o.radius,
		wheel_moment_of_inertia      = o.brakes and 40 or 8,
		wheel_static_friction_factor = 0.65,   -- parked: holds against idle thrust
		wheel_side_friction_factor   = o.side or 0.65,
		wheel_roll_friction_factor   = 0.02,
		wheel_glide_friction_factor  = o.glide or 0.28,
		wheel_brake_moment_max       = o.brakes and 2.5e5 or 0.0,   -- N*m, ~0.45 mu at ramp weight
		wheel_kz_factor              = 0.3,
		noise_k                      = 0.4,
		wheel_damage_force_factor    = 850.0,
		wheel_damage_speedX          = 115,    -- m/s (~225 kt)
		wheel_damage_delta_speedX    = 15,
		rigid_body_default_force_max = 5e6,

		-- the EFM draws the gear itself (ed_fm_set_draw_args_v2)
		arg_post           = -1,
		arg_amortizer      = -1,
		arg_wheel_rotation = -1,
		arg_wheel_yaw      = -1,
	}
end

local GEAR = {
	strut{ shell = WHEEL_SHELL[1], cell = 83, share = 0.10, rest = 0.09, travel = 0.50,
	       radius = 1.022 / 2, steer = true,  brakes = false, damp = 1.5e5,
	       side = 1.0, glide = 0.8 },
	                                      -- bites, and little lost if it does scrub sideways
	strut{ shell = WHEEL_SHELL[2], cell = 84, share = 0.45, rest = 0.15, travel = 0.45,
	       radius = 1.152 / 2, steer = false, brakes = true,  damp = 5.0e5 },   -- left main
	strut{ shell = WHEEL_SHELL[3], cell = 85, share = 0.45, rest = 0.15, travel = 0.45,
	       radius = 1.152 / 2, steer = false, brakes = true,  damp = 5.0e5 },   -- right main
}

FM =
{
	-- [1] and [2] are filled in by entry.lua
	center_of_mass    = {0.50, -0.50, 0.0},          -- empty aircraft (TUNE)
	moment_of_inertia = {1.9e7, 4.4e7, 2.9e7, 0.0},

	disable_built_in_oxygen_system = true,

	suspension = GEAR,

	-- view shake
	minor_shake_ampl = 0.08,
	major_shake_ampl = 0.25,
}
