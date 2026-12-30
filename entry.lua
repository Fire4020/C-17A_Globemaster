local self_ID = "C-17A_Globemaster"

local TYPE = "C-17A_GM"

declare_plugin(self_ID,
{
	displayName   = _("C-17A Globemaster III"),
	developerName = _("Fire4020"),
	installed     = true,
	dirName       = current_mod_path,
	fileMenuName  = _("C-17A"),
	version       = "0.1.0",
	state         = "installed",
	info          = _("C-17A flyable mod - work in progress. Stock exterior model, custom cockpit."),

	binaries      = { 'C17A_EFM', 'Paper' },

	Options       =
	{
		{
			name   = _("C-17A"),
			nameId = "C17A",
			dir    = "Options",
			CLSID  = "{A2180AAB-250F-4007-B0EC-E19FD3642FB6}",
		},
	},

	Skins         =                    -- module icons: Theme/icon*.png
	{
		{ name = _("C-17A"), dir = "Theme" },
	},

	InputProfiles =
	{
		["c-17"] = current_mod_path .. '/Input/C-17A',
		["c-17-loadmaster"] = current_mod_path .. '/Input/C-17A_Loadmaster',
	},

	LogBook =
	{
		{
			name = _("C-17A"),
			type = TYPE,
		},
	},
})

local OWN_EXTERIOR  = true
local OWN_COLLISION = true

C17_EXT = {
	visual    = OWN_EXTERIOR,
	collision = OWN_EXTERIOR and OWN_COLLISION,
}
C17_EXT.shape = C17_EXT.visual and (C17_EXT.collision and "External_C-17A" or "External_C-17A") or nil
mount_vfs_model_path   (current_mod_path .. "/Shapes")
mount_vfs_texture_path (current_mod_path .. "/Textures")

mount_vfs_model_path    (current_mod_path .. "/Cockpit/Resources/Model/Shape")
mount_vfs_texture_path  (current_mod_path .. "/Cockpit/Resources/Model/Textures")
mount_vfs_texture_path  (current_mod_path .. "/Cockpit/Resources/Fonts")
mount_vfs_liveries_path (current_mod_path .. "/Liveries")
mount_vfs_sound_path    (current_mod_path .. "/Sounds")

mount_vfs_model_path      (current_mod_path .. "/Characters/models")
mount_vfs_animations_path (current_mod_path .. "/Characters/animations")
mount_vfs_texture_path    (current_mod_path .. "/Characters/textures")

dofile(current_mod_path .. "/Views.lua")
make_view_settings(TYPE, ViewSettings, SnapViews)

dofile(current_mod_path .. "/C-17A_GM.lua")

dofile(current_mod_path .. "/FM/config.lua")
FM[1] = self_ID
FM[2] = 'C17A_EFM'
FM.config_path = current_mod_path .. "/FM/config.lua"

make_flyable(TYPE, current_mod_path .. '/Cockpit/Scripts/', FM, current_mod_path .. '/comm.lua')

mount_vfs_model_path   (current_mod_path .. "/Data")
mount_vfs_texture_path("Bazar/Liveries/hummer/desert")
mount_vfs_texture_path("Bazar/Liveries/m1043 hmmwv armament/desert")
mount_vfs_texture_path("Bazar/Liveries/m1045 hmmwv tow/desert")
mount_vfs_texture_path("Bazar/Liveries/lav-25/AUS_summer")
mount_vfs_texture_path("Bazar/Liveries/lav-25/AUS_winter")
mount_vfs_texture_path("Bazar/Liveries/lav-25/desert")
mount_vfs_texture_path("Bazar/Liveries/lav-25/green")
mount_vfs_texture_path("Bazar/Liveries/lav-25/sand")
mount_vfs_texture_path("Bazar/Liveries/m1134/desert")
mount_vfs_texture_path("Bazar/Liveries/m-2 bradley/desert")
dofile(current_mod_path .. "/Database/db_C17_Cargos.lua")
dofile(current_mod_path .. "/Database/db_C17_Troops.lua")

plugin_done()
