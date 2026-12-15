-- C-17A: troops as a warehouse item
declare_loadout({
	category     = CAT_PODS,
	CLSID        = "{C17_TROOPS}",
	attribute    = {wsType_Weapon or 4, wsType_GContainer or 15, wsType_Control_Cont or 44, WSTYPE_PLACEHOLDER},
	displayName  = _("C-17 troops"),
	Weight       = 136,
	Weight_Empty = 136,
	Cx_pil       = 0,
	shape_table_data =
	{
		{
			name     = "C17_TROOPS",
			file     = "C-17A_ADS",
			life     = 1,
			fire     = {0, 1},
			username = "C17_TROOPS",
			index    = WSTYPE_PLACEHOLDER,
		},
	},
	Elements = {{Position = {0, 0, 0}, ShapeName = "C17_TROOPS"}},
})
