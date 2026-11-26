-- USAF, McChord AFB (62nd AW / 446th AW, AMC): the McChord tail flash and USAF markings, and the
-- US flag in the cargo bay. Only those change - the markings sheet (the model's "Livery"
-- material, a decal over the paint) and the "Flag" material; everything else uses the default
-- textures. Both textures are in this folder (false = here).
livery = {
	{"Livery", 0, "c17_markings_mcchord", false};     -- base colour
	{"Livery", 3, "c17_markings_mcchord", false};     -- decal
	{"Flag",   0, "c17_flag_usa", false};             -- cargo bay flag
}
name      = "USAF McChord (62nd / 446th AW)"
countries = {"USA"}
