-- C-17A: vehicles as cargo

local function add_cargo(f)
	f.mapclasskey = "P0091000352"
	f.attribute   = {"Cargos"}
	f.category    = 'Cargo'
	f.couldCargo  = true
	if not f.minMass then f.minMass = f.mass end
	if not f.maxMass then f.maxMass = f.mass end
	if not f.shape_table_data then
		f.shape_table_data =
		{
			{
				file     = f.ShapeName,
				life     = f.Life,
				username = f.Name,
				desrt    = f.ShapeNameDestr or "self",
			}
		}
	end
	if not f.ShapeNameDstr then f.ShapeNameDstr = f.ShapeName end
	add_surface_unit(f)
end

local function vehicle(name, display, shape, mass, vehicle_type)
	add_cargo({
		Name            = name,
		DisplayName     = _(display),
		ShapeName       = shape,
		Life            = 50,
		Rate            = 1,
		mass            = mass,
		livery_entry    = vehicle_type,
	})
end
vehicle("C17_Cargo_HMMWV",       "HMMWV (C-17 cargo)",            "c17_cargo_hmmwv",  2400, "Hummer")
vehicle("C17_Cargo_HMMWV_M1043", "HMMWV M1043 (C-17 cargo)",      "c17_cargo_hmmwv_m1043",  3000, "M1043 HMMWV Armament")
vehicle("C17_Cargo_HMMWV_M1045", "HMMWV M1045 TOW (C-17 cargo)",  "c17_cargo_hmmwv_m1045",  3000, "M1045 HMMWV TOW")
vehicle("C17_Cargo_M818",        "M818 truck (C-17 cargo)",       "c17_cargo_m818",        9500, "M 818")
vehicle("C17_Cargo_LAV25",       "LAV-25 (C-17 cargo)",           "c17_cargo_lav25",      12800, "LAV-25")
vehicle("C17_Cargo_M1134",       "M1134 Stryker (C-17 cargo)",    "c17_cargo_m1134",       18700, "M1134 Stryker ATGM")
vehicle("C17_Cargo_M2",          "M2 Bradley (C-17 cargo)",       "c17_cargo_m2",         27600, "M-2 Bradley")
vehicle("C17_Cargo_BRDM2",       "BRDM-2 (C-17 cargo)",           "c17_cargo_brdm2",       7000, "BRDM-2")
vehicle("C17_Cargo_M1A2",          "M1A2 Abrams (C-17 cargo)",          "c17_cargo_m1a2",          63000, "M-1 Abrams")
vehicle("C17_Cargo_M1A2C_SEP_V3",  "M1A2C SEP v3 Abrams (C-17 cargo)",  "c17_cargo_m1a2c_sep_v3",  66800, "M1A2C_SEP_V3")

add_cargo({
	Name            = "C17_Cargo_RapidDragon",
	DisplayName     = _("Rapid Dragon box (C-17 cargo)"),
	ShapeName       = "c17_cargo_rapid_dragon",
	Life            = 50,
	Rate            = 1,
	mass            = 8600,
})
