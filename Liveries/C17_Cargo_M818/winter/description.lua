-- C-17A: the "winter" paint of the m 818 for its cargo twin C17_Cargo_M818
-- (this copy is under the cargo's shape name, the other under its type name: DCS finds a static object's paint by one of them) (Database/db_C17_Cargos.lua), so a packed
-- vehicle keeps its camouflage. Taken from DCS's own Bazar/Liveries/m 818/winter/description.lua.
livery = {
	
	{"m939_body",	DIFFUSE			,	"m939_body_winter", true};
	{"m939_body",	NORMAL_MAP			,	"m939_body_winter_normal", true};
	{"m939_body",	ROUGHNESS_METALLIC			,	"m939_body_winter_roughmet", true};
	
	{"m939_glass",	DIFFUSE			,	"m939_body_winter", true};
	{"m939_glass",	ROUGHNESS_METALLIC			,	"m939_body_winter_roughmet", true};
	
	
	
	{"m939_wheels",	DIFFUSE			,	"m939_wheels_winter", true};
	{"m939_wheels",	NORMAL_MAP			,	"m939_wheels_winter_normal", true};
	{"m939_wheels",	ROUGHNESS_METALLIC			,	"m939_wheels_winter_roughmet", true};
}
name = "winter";
