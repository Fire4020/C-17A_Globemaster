-- C-17A: the "desert" paint of the m1045 hmmwv tow for its cargo twin C17_Cargo_HMMWV_M1045
-- (this copy is under the cargo's shape name, the other under its type name: DCS finds a static object's paint by one of them) (Database/db_C17_Cargos.lua), so a packed
-- vehicle keeps its camouflage. Taken from DCS's own Bazar/Liveries/m1045 hmmwv tow/desert/description.lua;
-- its textures are in that folder, which entry.lua mounts as a texture path.
livery = {
	{"M1045_Main", 0, "M1045_TOU_des", true},
	{"M1045_Main_2-Sides", 0, "M1045_TOU_des", true};
	{"M1045_Soldier", 0, "M1045_Soldiers_des", true},
	{"M1045_TOUcont", 0, "m1045_toucont_des", true};
	--{"Hammer_AVENGER", 0, "hummer_aveng_summer", true};
}
name = "Desert"
