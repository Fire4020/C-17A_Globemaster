local ENABLE_ED_DTC = true

local TYPE = 'C-17A_GM'

local CARGO_DOOR_MECHANISM = false

local function channels(list, mod)
	local t = {}
	for i, f in ipairs(list) do
		t[i] = {name = _("Channel") .. " " .. i, default = f, modulation = _(mod), connect = (i == 1)}
	end
	return t
end
local COMM1_DEFAULT = {251.0, 264.0, 265.0, 256.0, 254.0, 250.0, 270.0, 257.0, 255.0, 262.0,
                       259.0, 268.0, 269.0, 260.0, 263.0, 261.0, 267.0, 251.5, 253.0, 266.0}
local COMM2_DEFAULT = {124.3, 121.5, 118.25, 126.4, 119.1, 120.6, 122.8, 127.5, 132.3, 135.9,
                       118.0, 118.5, 119.0, 119.5, 120.0, 120.5, 121.0, 121.9, 123.45, 128.0}
local AM_FM_RANGES = {
	{min = 30.0,  max = 87.975,  modulation = MODULATION_FM},
	{min = 108.0, max = 155.975, modulation = MODULATION_AM},
	{min = 156.0, max = 173.975, modulation = MODULATION_FM},
	{min = 225.0, max = 399.975, modulation = MODULATION_AM},
}

-- mission editor properties
local function keep(text) return text end
local function text_default(v) return function() return v end end
local function editbox(id, label, default, maxlen)
	return {id = id, control = 'editbox', label = label, defValue = default,
	        getDefault = text_default(default), onChange = keep, onFocus = keep,
	        playerOnly = true, maxLength = maxlen}
end

-- stock light prototypes
local LIGHT_LANDING = {
									angle_change_rate = 0.039269908169872,
									angle_max = 0.15707963267949,
									angle_min = 0.087266462599716,
									color = { 255, 201, 125, 0.31793876913398 },
									power_up_t = 1.75,
									range = 4800
								}
local LIGHT_TAXI = {
									angle_change_rate = -0.11780972450962,
									angle_max = 0.47123889803847,
									angle_min = 0.37699111843078,
									color = { 255, 201, 125, 0.18499689437998 },
									power_up_t = 0.9,
									range = 300
								}

C_17A_GM = {
	Name                 = TYPE,
	C17_mod_path         = current_mod_path,
	DisplayName          = _('C-17A Globemaster III'),
	DisplayNameShort     = _('C-17A'),
	date_of_introduction = 1993.01,
	country_of_origin    = "USA",
	Picture              = "C-17A.png",
	Rate                 = 100,
	Shape                = (C17_EXT and C17_EXT.shape) or "C-17A",
	WorldID              = WSTYPE_PLACEHOLDER,
	livery_entry         = (C17_EXT and C17_EXT.shape) and "C-17A_GM" or "C-17A",
	input_profile_entry  = "c-17",           -- same key as entry.lua InputProfiles
	defFuelRatio         = 0.5,

	shape_table_data = {
		{
			file     = (C17_EXT and C17_EXT.shape) or 'C-17A',
			username = 'C-17A_GM',
			index    = WSTYPE_PLACEHOLDER,
			life     = 100,
			vis      = 3,
			desrt    = 'Bomber-crush',
			fire     = {300, 3},
		},
	},

	mapclasskey = "P0091000029",
	attribute   = {wsType_Air, wsType_Airplane, wsType_Cruiser, WSTYPE_PLACEHOLDER,
	               "Transports", "Refuelable", "Datalink", "Link16"},
	Categories  = {},

	-- masses / performance (stock)
	M_empty      = 128140,   -- USAF / Brassey's: 282,500 lb
	M_nominal    = 193000,
	M_max        = 265350,
	M_fuel_max   = 111233,
	H_max        = 13715,
	average_fuel_consumption = 0.2,
	has_afteburner  = false,
	has_speedbrake  = false,
	has_differential_stabilizer = false,
	wing_area    = 353,
	wing_span    = 51.76,
	length       = 53.04,
	height       = 16.79,
	thrust_sum_max = 90000,
	thrust_sum_ab  = 90000,
	RCS          = 80,
	IR_emission_coeff    = 3,
	IR_emission_coeff_ab = 0,
	wing_tip_pos = { -13.527, 4.161, 25.87 },
	air_refuel_receptacle_pos = { 15.366, 3.195, 0 },
	tanker_type  = 1,
	bigParkingRamp = true,
	singleInFlight = false,
	openRamp     = 1,

	-- AI flight parameters (stock)
	CAS_min        = 54,
	V_opt          = 147.2,
	V_take_off     = 60,
	V_land         = 60,
	V_max_sea_level = 194,
	V_max_h        = 180,
	Vy_max         = 8,
	Mach_max       = 0.825,
	Ny_min         = -1,
	Ny_max         = 2.5,
	Ny_max_e       = 2,
	AOA_take_off   = 0.17,
	bank_angle_max = 45,
	flaps_maneuver = 0.5,
	range          = 12993,
	brakeshute_name = 0,
	engines_count  = 4,

	-- landing gear (sets the spawn height)
	tand_gear_max            = 1.732,
	nose_gear_pos            = {17.019, -3.712, 0},
	nose_gear_wheel_diameter = 1.022,
	main_gear_pos            = {-0.694, -3.826, 4.647},
	main_gear_wheel_diameter = 1.152,
	nose_gear_amortizer_direct_stroke        = 0,
	nose_gear_amortizer_reversal_stroke      = -0.50,
	nose_gear_amortizer_normal_weight_stroke = -0.09,
	main_gear_amortizer_direct_stroke        = 0,
	main_gear_amortizer_reversal_stroke      = -0.45,
	main_gear_amortizer_normal_weight_stroke = -0.15,

	-- crew (stock)
	crew_members = { {
		bailout_arg = -1,
		drop_canopy_name = 0,
		ejection_seat_name = 0,
		pos = { 7.916, 0.986, 0 },
		can_be_playable = true,
		role = "pilot",
		role_display_name = "Pilot in command"
	}, {
		bailout_arg = -1,
		drop_canopy_name = 0,
		ejection_seat_name = 0,
		pos = { 3.949, 1.01, 0 },
		can_be_playable = true,
		role = "copilot",
		role_display_name = "Copilot"
	}, {
		-- seat 3: cockpit Seat_Navigator connector (aircraft coords)
		bailout_arg = -1,
		drop_canopy_name = 0,
		ejection_seat_name = 0,
		pos = { 16.915, 1.848, 1.004 },
		can_be_playable = true,
		role = "navigator",
		role_display_name = "Navigator"
	}, {
		-- seat 4: cockpit Seat_LoadmasterSeat connector (aircraft coords)
		bailout_arg = -1,
		drop_canopy_name = 0,
		ejection_seat_name = 0,
		pos = { 15.240, -0.240, 1.513 },
		can_be_playable = true,
		role = "loadmaster",
		role_display_name = "Loadmaster"
	}, {
		bailout_arg = -1,
		drop_canopy_name = 0,
		ejection_seat_name = 0,
		pos = { 17.368, 1.848, -0.006 },
		can_be_playable = true,
		role = "observer",
		role_display_name = "Observer (AFCS panel view)"
	}, {
		bailout_arg = -1,
		drop_canopy_name = 0,
		ejection_seat_name = 0,
		pos = { 16.922, 1.848, -0.984 },
		can_be_playable = false,
		role = "acm",
		role_display_name = "Additional crew member"
	}, {
		bailout_arg = -1,
		drop_canopy_name = 0,
		ejection_seat_name = 0,
		pos = { 15.240, -0.240, 1.513 },
		can_be_playable = false,
		role = "loadmaster_walk",
		role_display_name = "Loadmaster (walking)"
	} },
	crew_stations = "Hybrid",

	-- sensors / radio / nav
	detection_range_max  = 0,
	radar_can_see_ground = false,
	CanopyGeometry = { -0.34202014332567, -0.4924038765061, -0.64278760968654, 0.11161889704895, 0.86602540378444 },
	Waypoint_Custom_Panel = true,

	HumanRadio = {
		frequency      = 251.0,
		editable       = true,
		minFrequency   = 30.000,
		maxFrequency   = 399.975,
		rangeFrequency = AM_FM_RANGES,
		modulation     = MODULATION_AM,
	},
	TACAN    = true,
	TACAN_AA = true,

	panelRadio = {
		[1] = {name = _("COM1 (UHF/VHF)"), range = AM_FM_RANGES, channels = channels(COMM1_DEFAULT, "AM")},
		[2] = {name = _("COM2 (VHF/UHF)"), range = AM_FM_RANGES, channels = channels(COMM2_DEFAULT, "AM")},
	},

	DTC = ENABLE_ED_DTC,

	AddPropAircraft = {
		editbox("DTC_TACAN",    _('TACAN channel (e.g. 71X)'), "71X",    4),
		editbox("DTC_IFF_M3A",  _('IFF Mode 3/A code'),        "4543",   4),
		editbox("DTC_VOR1",     _('NAV 1 freq (MHz)'),         "110.30", 7),
		editbox("DTC_VOR1_CRS", _('NAV 1 course (deg)'),       "0",      3),
		editbox("DTC_ADF",      _('ADF freq (kHz)'),           "375",    4),
		{id = "DTC_LOAD_ROUTE", control = 'checkbox', label = _('Load flight plan from route'), defValue = true, playerOnly = true},
		{id = "RAMP_TOES", control = 'checkbox', label = _('Ramp toes installed'), defValue = true, arg = 28, boolean_arg = true},
		{id = "RAMP_DOWN_START", control = 'checkbox', label = _('Ramp down at start'), defValue = false},
		{id = "ALERT", control = 'checkbox', label = _('Alert aircraft'), defValue = false},
	},

	-- countermeasures
	passivCounterm = {
		CMDS_Edit = true,
		SingleChargeTotal = 360,
		chaff = {
			chargeSz = 1,
			default = 0,
			increment = 30
		},
		flare = {
			chargeSz = 1,
			default = 360,
			increment = 30
		}
	},

	net_animation = {
		0, 3, 5,            -- nose / right / left gear
		2,                  -- nose wheel steering
		9, 10,              -- flaps right / left
		11, 12,             -- ailerons right / left
		13, 14,             -- slats right / left
		15, 16,             -- elevators
		17, 18,             -- rudder upper / lower
		21,                 -- spoilers / speedbrake
		22,                 -- air refuelling slipway doors
		24, 86, 27, 28,
		38,
		40, 499,
		45, 46, 47, 48,     -- thrust reversers, engines 1-4
		497,                -- IRCM lasers engaging  (Systems/ircm.lua)
		-- lights (Systems/lights.lua)
		1010, 1011, 1012, 1013, 1014, 1015,                      -- landing, taxi / runway turnoff
		1016, 1017,                                              -- cockpit glow: white, NVG green
		1021, 1022, 1023, 1024, 1025, 1026, 1027, 1029, 1030, 1031,   -- nav, beacons, strobes, formation, AR
		1214, 1215, 1216,
		1217, 1218, 1219,
		94, 95,
		1220, 1221, 1222,
	},

	chaff_flare_dispenser = {
		{dir = {0, -0.95, -0.3}, pos = {12.080, -4.533, -2.352}},   -- fuselage left 1
		{dir = {0, -0.95, 0.3}, pos = {12.080, -3.579, 2.057}},   -- fuselage right 1
		{dir = {0, -0.95, -0.3}, pos = {11.750, -4.533, -2.352}},   -- fuselage left 2
		{dir = {0, -0.95, 0.3}, pos = {11.750, -3.579, 2.057}},   -- fuselage right 2
		{dir = {0, -0.95, -0.3}, pos = {11.420, -4.533, -2.352}},   -- fuselage left 3
		{dir = {0, -0.95, 0.3}, pos = {11.420, -3.579, 2.057}},   -- fuselage right 3
		{dir = {0, -0.7, -0.7}, pos = {2.637, -4.191, -5.906}},   -- left gear pod 1
		{dir = {0, -0.7, 0.7}, pos = {2.637, -3.484, 5.249}},   -- right gear pod 1
		{dir = {0, -0.7, -0.7}, pos = {2.437, -4.191, -5.906}},   -- left gear pod 2
		{dir = {0, -0.7, 0.7}, pos = {2.437, -3.484, 5.249}},   -- right gear pod 2
		{dir = {0, -0.7, -0.7}, pos = {2.237, -4.191, -5.906}},   -- left gear pod 3
		{dir = {0, -0.7, 0.7}, pos = {2.237, -3.484, 5.249}},   -- right gear pod 3
	},

	-- engines / fires (stock)
	engines_nozzles = { {
		diameter = 1.085,
		elevation = 0,
		exhaust_length_ab = 8.629,
		exhaust_length_ab_K = 0.76,
		pos = { -2.988, 0.49, -14.527 },
		smokiness_level = 0.02
	}, {
		diameter = 1.085,
		elevation = 0,
		exhaust_length_ab = 8.629,
		exhaust_length_ab_K = 0.76,
		pos = { -0.471, 1.099, -7.93 },
		smokiness_level = 0.02
	}, {
		diameter = 1.085,
		elevation = 0,
		exhaust_length_ab = 8.629,
		exhaust_length_ab_K = 0.76,
		pos = { -0.471, 1.099, 7.93 },
		smokiness_level = 0.02
	}, {
		diameter = 1.085,
		elevation = 0,
		exhaust_length_ab = 8.629,
		exhaust_length_ab_K = 0.76,
		pos = { -2.988, 0.49, 14.527 },
		smokiness_level = 0.02
	} },
	fires_pos = { { -1.503, 3.288, 0 }, { -1.503, 3.288, 4.191 }, { -1.503, 3.288, -4.191 }, { -0.82, 0.265, 2.774 }, { -0.82, 0.265, -2.774 }, { -0.82, 0.255, 4.274 }, { -0.82, 0.255, -4.274 }, { 2.538, 1.154, 7.93 }, { 2.538, 1.154, -7.93 }, { -0.868, 0.546, 14.527 }, { -0.868, 0.546, -14.527 } },

	-- damage model
	Damage      = {
		[0]   = { critical_damage = 4 },
		[99]  = { critical_damage = 12 },
		[10]  = { critical_damage = 20 },
		[58]  = { critical_damage = 12 },
		[55]  = { critical_damage = 10 },
		[35]  = { critical_damage = 12 },
		[36]  = { critical_damage = 12 },
		[103] = { critical_damage = 6 },
		[104] = { critical_damage = 6 },
		[105] = { critical_damage = 6 },
		[106] = { critical_damage = 6 },
		[13]  = { critical_damage = 8 },
		[14]  = { critical_damage = 8 },
		[8]  = { critical_damage = 6 },      -- nose gear  (shell "GEAR_F")
		[15] = { critical_damage = 6 },      -- left gear  (shell "GEAR_L")
		[16] = { critical_damage = 6 },      -- right gear (shell "GEAR_R")
		[83] = { critical_damage = 3 },      -- nose wheel  (line "WHEEL_F")
		[84] = { critical_damage = 3 },      -- left wheel  (line "WHEEL_L")
		[85] = { critical_damage = 3 },      -- right wheel (line "WHEEL_R")
		cell_indices = {
			NoseCone    = 0,
			Cockpit     = 99,
			Fuselage    = 10,
			Fuselage_Tail = 58,
			Tail        = 55,
			Wing_L      = 35,
			Wing_R      = 36,
			Engine_1    = 103,
			Engine_2    = 104,
			Engine_3    = 105,
			Engine_4    = 106,
			WheelWell_L = 13,
			WheelWell_R = 14,
			GEAR_F  = 8,
			GEAR_L  = 15,
			GEAR_R  = 16,
			WHEEL_F = 83,
			WHEEL_L = 84,
			WHEEL_R = 85,
			Line_MAIN     = 10,
			Line_NOSE     = 0,
			Line_TAIL     = 58,
			Line_WING_L   = 35,
			Line_WING_R   = 36,
			Line_STABIL_L = 55,
			Line_STABIL_R = 55,
			Line_KIL_L    = 55,
			Line_ENGINE_1 = 103,
			Line_ENGINE_2 = 104,
			Line_ENGINE_3 = 105,
			Line_ENGINE_4 = 106,
			Line_POD_L    = 13,
			Line_POD_R    = 14,
		}
	},
	DamageParts = { "C-17-OBLOMOK-WING-R", "C-17-OBLOMOK-WING-L" },
	Failures = (function()
		local t = {}
		for n = 1, 4 do
			for k, f in ipairs({{"FAIL", "FAILURE"}, {"FIRE", "FIRE"}, {"OIL_LEAK", "OIL LEAK"}}) do
				t[#t + 1] = {id = "C17_ENG_" .. n .. "_" .. f[1], label = _("ENGINE " .. n .. " " .. f[2]),
				             enable = false, hh = 0, mm = 0, mmint = 1, prob = 100}
			end
		end
		return t
	end)(),

	-- cargo ramp mechanism + internal cargo
	mechanimations = CARGO_DOOR_MECHANISM and {
		CargoBayGates = {
			{ Transition = { "Close", "Open" }, Sequence = { { C = { { "Sleep", "for", 0.0 } } } }, Flags = { "Reversible" } },
			{ Transition = { "Open", "Close" }, Sequence = { { C = { { "Sleep", "for", 0.0 } } } }, Flags = { "Reversible", "StepsBackwards" } },
		},
	} or nil,

	cargo_radius_in_menu = 2000.0, -- Found this does nothing
	cargo_max_weight     = 77500.0,
	InternalCargo  = {
		nominalCapacity = 56245,
		maximalCapacity = 77500,
		para_unit_point = 102,
		unit_point      = 102,
		unit_block      = { 0.59, 1.32 },
		area            = { 19.72, 5.28, 3.96 },          -- length, width, height (m)
		far_wall_pos    = { 13.456, -1.699, 0 },          -- floor / front wall corner, centreline
		deck_connector  = "CARGO_VOLUME",
		ramp_connector  = "RAMPA_PLATFORM",
		seat_connector  = "SIT_POINT",
		out_door = {
			cargo_generic = {
				large = true, x = -12.5, z = 0, heading = math.rad(180),
				door_connector_name = "AIRDROP_RAMP",
				mechanicals = {
					close  = {"CargoBayGates", "Close"},
					board  = {"CargoBayGates", "Open"},
					boardable = CARGO_DOOR_MECHANISM and {{mechanism = "CargoBayGates", states = {"Open"}}}
						or {{mechanism = "CargoBayGates", states = {"Open"}}, {mechanism = "CargoBayGate0", states = {"Open"}},},
				},
			},
		},
	},

	-- exterior lights (stock)
	lights_data = {
		lights = {
			[WOLALIGHT_LANDING_LIGHTS or 2] = {
				typename = "collection",
				lights = { { typename = "argumentlight", argument = 1010 },
					{ typename = "argumentlight", argument = 1011 },
					{ typename = "argumentlight", argument = 1012 },
					{ typename = "argumentlight", argument = 1013 } }
			},
			-- nav lights (49: the stock arg, kept; 1021: ours)
			[WOLALIGHT_NAVLIGHTS or 3] = {
				typename = "collection",
				lights = { { typename = "argumentlight", argument = 49 },
					{ typename = "argumentlight", argument = 1021 } }
			},
			[WOLALIGHT_STROBES or 1] = {
				typename = "collection",
				lights = { { typename = "argumentlight", argument = 1024 },
					{ typename = "argumentlight", argument = 1025 } }
			},
			-- formation: side green strips, trail white
			[WOLALIGHT_FORMATION_LIGHTS or 4] = {
				typename = "collection",
				lights = { { typename = "argumentlight", argument = 1026 },
					{ typename = "argumentlight", argument = 1027 } }
			},
			-- anti-collision beacons, tail and lower
			[WOLALIGHT_BEACONS or 7] = {
				typename = "collection",
				lights = { { typename = "argumentlight", argument = 1022 },
					{ typename = "argumentlight", argument = 1023 } }
			},
			-- taxi lights: the runway turnoff lamps (L / R NOSE in TAXI)
			[WOLALIGHT_TAXI_LIGHTS or 6] = {
				typename = "collection",
				lights = { { typename = "argumentlight", argument = 1014 },
					{ typename = "argumentlight", argument = 1015 } }
			}
		},
		typename = "collection"
	},

	-- tasks / countries
	Tasks       = {aircraft_task(Transport), aircraft_task(Refueling)},
	DefaultTask = aircraft_task(Transport),
	Countries   = {"USA", "UK", "Australia", "Canada", "India", "Qatar", "Kuwait",
	               "United Arab Emirates", "USAF Aggressors", "Combined Joint Task Forces Blue"},

	-- AI flight model (stock)
	SFM_Data = {
		aerodynamics = {
			Cy0 = 0,
			Czbe = -0.012,
			Mzalfa = 6.6,
			Mzalfadt = 1,
			cx_brk = 0.06,
			cx_flap = 0.08,
			cx_gear = 0.015,
			cy_flap = 1.6,
			kjx = 2.85,
			kjz = 0.00125,
			table_data = { { 0, 0.023, 0.1, 0.0531, 0, 0.5, 20, 1.4 }, { 0.2, 0.023, 0.1, 0.0531, 0, 1.5, 20, 1.4 }, { 0.4, 0.023, 0.1, 0.0531, 0, 2.5, 20, 1.4 }, { 0.6, 0.025, 0.1, 0.0531, 0.022, 3.5, 20, 1.4 }, { 0.7, 0.028, 0.1, 0.054, 0.031, 3.5, 20, 1.2 }, { 0.8, 0.034, 0.1, 0.063, 0.04, 3.5, 20, 1 }, { 0.9, 0.045, 0.1, 0.1, 0.058, 3.5, 20, 0.8 }, { 1, 0.054, 0.1, 0.148, 0.1, 3.5, 20, 0.7 }, { 1.5, 0.054, 0.1, 0.148, 0.1, 3.5, 20, 0.2 } }
		},
		engine = {
			ForsRUD = 1,
			MaksRUD = 1,
			MaxRUD = 1,
			MinRUD = 0,
			Nmg = 60.00001,
			cefor = 0.37,
			cemax = 0.37,
			dcx_eng = 0.0085,
			dpdh_f = 8000,
			dpdh_m = 8000,
			hMaxEng = 19.5,
			table_data = { { 0, 720000, 720000 }, { 0.2, 602742.9, 602742.9 }, { 0.4, 509142.9, 509142.9 }, { 0.6, 465000, 465000 }, { 0.7, 444342.9, 444342.9 }, { 0.8, 429942.9, 429942.9 }, { 0.9, 425828.6, 425828.6 }, { 1, 421714.3, 421714.3 } },
			type = "TurboJet"
		}
	},
}

add_aircraft(C_17A_GM)
