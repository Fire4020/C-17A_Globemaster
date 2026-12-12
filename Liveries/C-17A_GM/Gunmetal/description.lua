-- Gunmetal: dark gunmetal paint, no markings, silver engine metal and chrome inlet lips. Changes the fuselage an
livery = {
	{"C-17_body", 0, "c17_fuse_gunmetal", false};   -- fuselage paint
	{"C-17_body", ROUGHNESS_METALLIC, "c17_fuse_gunmetal_roughmet", false};   -- fuselage roughness / metallic
	{"Body_Lowpoly", 0, "c17_fuse_gunmetal", false};   -- distant model
	{"Body_Lowpoly", ROUGHNESS_METALLIC, "c17_fuse_gunmetal_roughmet", false};
	{"vray C-17_wings", 0, "c17_wings_gunmetal", false};   -- wings and engines
	{"vray C-17_wings", ROUGHNESS_METALLIC, "c17_wings_gunmetal_roughmet", false};
	{"LIGHTS", 0, "c17_lights_gunmetal", false};   -- formation light strip dark by day (still glows)
	{"LIGHTS.001", 0, "c17_lights_gunmetal", false};
	{"Livery", 0, "c17_markings_none", false};   -- no markings
	{"Livery", 3, "c17_markings_none", false};
}
name      = "Gunmetal (no markings)"
countries = {"USA"}
