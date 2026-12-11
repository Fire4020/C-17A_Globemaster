dofile(LockOn_Options.common_script_path.."elements_defs.lua")
-- ED's common font helpers
dofile(LockOn_Options.common_script_path.."Fonts/symbols_locale.lua")
dofile(LockOn_Options.common_script_path.."Fonts/fonts_cmn.lua")
dofile(LockOn_Options.common_script_path.."tools.lua")
fontdescription = {}

function rgb_hex_to_numbers(hex)
	local r, g, b = hex:match "^(%x%x)(%x%x)(%x%x)$"
	r, g, b = tonumber(r, 16), tonumber(g, 16), tonumber(b, 16)
	if r and g and b then
		return r, g, b
	else
		error("Invalid RGB color: " .. hex)
	end
end

materials = {}
fonts = {}
textures = {}
local tx_base = LockOn_Options.script_path.."../Resources/"
symbologyPaths = {
	LockOn_Options.script_path.."../Resources/",
	LockOn_Options.script_path.."../Resources/Fonts",
}

r1, g1, b1 = rgb_hex_to_numbers("5d2818")
r2, g2, b2 = rgb_hex_to_numbers("1b4dff")

r3, g3, b3 = 176, 128, 64
-- materials
materials["green"]				= {35, 220, 20, 255}
materials["green2"]				= {0, 255, 0, 255}
materials["white"]				= {255, 255, 255, 255}
materials["white2"]				= {255, 255, 255, 255}
materials["cyan"]				= {0, 245, 245, 255}
materials["amber"]				= {255, 194, 0, 255}
materials["red"]				= {215, 15, 0, 255}
materials["black"]				= {1, 1, 1, 255}
materials["black2"]				= {25, 25, 25, 255}
materials["magenta"]        	= {255, 25, 255, 255}
materials["green_soft"]     	= {20, 255, 20, 255}
materials["blue"]           	= {0, 0, 255, 255}
materials["green_blue"]     	= {5, 255, 63, 255}
materials["yellow"]         	= {220, 220, 5, 255}
materials["adi_ground"]     	= {151, 54, 18, 50}
materials["adi_sky"]        	= {3, 145, 255, 50}
materials["LED7seg_mat"]		= {20, 255, 20, 255}
materials["grey_white"]			= {150, 150, 150, 255}
materials["orange"]				= {255, 127, 80, 255}
materials["tan"]				= {210, 180, 140, 255}
materials["brown"]				= {165, 42, 42, 255}
materials["amber"]				= {255, 194, 0, 255}
materials["yellow_green"]		= {154, 205, 50, 255}
materials["bluish_green"]  		= {13, 152, 186, 255}
materials["sky_blue"]	    	= {135, 170, 225, 255}
materials["lavender"]	    	= {230, 230, 250, 255}
materials["rose"]    	    	= {255, 77, 165, 255}
materials["gray"]    	    	= {169, 169, 169, 255}
materials["dark_gray"] 	    	= {128, 128, 128,  255}
materials["taws_mask"]      	= {250, 0, 0, 0}
materials["map_shading"]    	= {0,  5, 5, 150}
materials["WHITE_MASK"]			= {255, 255, 255, 255}
materials["HUD_SVG_SYMBOLS"]	= {2, 255, 20, 255}
materials["HUD_SVG_SYMBOLS2"]	= {2, 255, 20, 255}
materials["HEAD"]				= {  0,  255,   0, 55}
materials["ARC210_GREEN"]  		= {  85, 248, 129, 255}
materials["royal_blue"]  		= {  36, 117, 231, 255}
materials["ecb_red"]            = {213,54,0, 255}

materials["INDICATION_COMMON_RED"]		= {255, 0, 0, 255}
materials["INDICATION_COMMON_WHITE"]	= {255, 255, 255, 255}
materials["INDICATION_COMMON_GREEN"]	= {0, 255, 0, 255}
materials["INDICATION_COMMON_AMBER"]	= {255,161,45,255}
materials["MASK_MATERIAL_PURPLE"]		= {255, 0, 255, 30}
materials["MASK_MATERIAL_PURPLE_2"]		= {255, 0, 255, 100}
materials["MASK_MATERIAL_2"]			= {0, 255, 255, 30}
textures["ARCADE"]							= {"arcade.tga",	materials["INDICATION_COMMON_RED"]}   -- Control Indicator
textures["ARCADE_WHITE"]					= {"arcade.tga",	materials["SIMPLE_WHITE"]}   -- Control Indicator
materials["cnc_amber_line"]	= {255, 165, 30, 255}
materials["cnc_green_line"]	= {40, 230, 60, 255}
materials["cnc_black"]		= {0, 0, 0, 255}
do
	local chars = {}
	for i = 1, 95 do chars[i] = {31 + i, 64, 128} end
	chars[96] = {178, 64, 128}
	fontdescription["cnc_font"] = {
		texture    = LockOn_Options.script_path .. "../Resources/Fonts/c17_cnc_font.dds",
		size       = {8, 16},   -- rows, columns
		resolution = {1024, 1024},
		default    = {64, 128},
		chars      = chars,
	}
end
fonts["cnc_amber"]			= {fontdescription["cnc_font"], 10, {255, 165, 30, 255}}
fonts["cnc_green"]			= {fontdescription["cnc_font"], 10, {40, 230, 60, 255}}

-- WACS
materials["wacs_black"]		= {0, 0, 0, 255}
do
	local chars = {}
	for i = 1, 95 do chars[i] = {31 + i, 64, 128} end
	fontdescription["wacs_font"] = {
		texture    = LockOn_Options.script_path .. "../Resources/Fonts/c17_wacs_font.dds",
		size       = {8, 16},   -- rows, columns
		resolution = {1024, 1024},
		default    = {64, 128},
		chars      = chars,
	}
end
-- colours from the close-up photo
fonts["wacs_red"]			= {fontdescription["wacs_font"], 10, {255, 75, 60, 255}}
fonts["wacs_amber"]			= {fontdescription["wacs_font"], 10, {215, 245, 85, 255}}
fonts["wacs_green"]			= {fontdescription["wacs_font"], 10, {110, 255, 70, 255}}
materials["wacs_led_amber"]	= {215, 245, 85, 255}
materials["wacs_led_green"]	= {110, 255, 70, 255}
materials["wacs_led_red"]	= {255, 75, 60, 255}
fonts["wacs_white"]			= {fontdescription["wacs_font"], 10, {240, 240, 240, 255}}
-- Missile Warning System control indicator
fonts["mws_green"]			= {fontdescription["wacs_font"], 10, {120, 255, 110, 255}}
materials["mws_bright"]		= {255, 190, 45, 255}
materials["mws_dim"]		= {120, 88, 22, 255}
fonts["mws_amber"]			= {fontdescription["wacs_font"], 10, {255, 190, 45, 255}}
fonts["mws_amber_dim"]		= {fontdescription["wacs_font"], 10, {120, 88, 22, 255}}
-- MFD lines / arcs
materials["mfd_line_white"]	= {235, 235, 235, 255}
materials["mfd_line_green"]	= {60, 230, 70, 255}
materials["mfd_line_amber"]	= {255, 190, 30, 255}
materials["mfd_line_red"]	= {255, 40, 30, 255}
materials["mfd_line_cyan"]	= {40, 170, 255, 255}
materials["mfd_line_magenta"]	= {255, 60, 255, 255}   -- deviation diamonds (PFD / PPI SKE)
materials["mfd_line_halfwhite"]	= {55, 55, 55, 255}   -- half-luminance white (CFG aircraft / brackets)
materials["mfd_wxr_cell"]	= {255, 255, 255, 255}
fonts["esd_lcd"]			= {fontdescription["wacs_font"], 10, {215, 215, 210, 255}}
fonts["esd_lcd_dim"]		= {fontdescription["wacs_font"], 10, {170, 170, 165, 255}}
materials["mfd_sky"]		= {20, 110, 210, 255}
materials["mfd_ground"]		= {58, 22, 4, 255}
materials["mfd_black"]		= {0, 0, 0, 255}   -- readout box backgrounds
-- MFD text
fonts["mfd_white"]			= {fontdescription["wacs_font"], 10, {235, 235, 235, 255}}
fonts["mfd_green"]			= {fontdescription["wacs_font"], 10, {60, 230, 70, 255}}
fonts["mfd_amber"]			= {fontdescription["wacs_font"], 10, {255, 190, 30, 255}}
fonts["mfd_red"]			= {fontdescription["wacs_font"], 10, {255, 40, 30, 255}}
fonts["mfd_cyan"]			= {fontdescription["wacs_font"], 10, {40, 170, 255, 255}}
fonts["paper_white"]		= {fontdescription["wacs_font"], 10, {235, 235, 235, 255}}
fonts["paper_dim"]			= {fontdescription["wacs_font"], 10, {150, 156, 160, 255}}
fonts["paper_green"]		= {fontdescription["wacs_font"], 10, {60, 230, 70, 255}}
fonts["paper_cyan"]			= {fontdescription["wacs_font"], 10, {60, 200, 255, 255}}
fonts["paper_amber"]		= {fontdescription["wacs_font"], 10, {255, 190, 30, 255}}
fonts["mcd_green"]			= {fontdescription["wacs_font"], 10, {140, 255, 100, 255}}
fonts["mcd_black"]			= {fontdescription["wacs_font"], 10, {0, 0, 0, 255}}
materials["mcd_box_green"]	= {140, 255, 100, 255}
fonts["wacs_red_glow"]		= {fontdescription["wacs_font"], 10, {235, 35, 35, 28}}
fonts["wacs_amber_glow"]	= {fontdescription["wacs_font"], 10, {190, 220, 0, 28}}
fonts["wacs_green_glow"]	= {fontdescription["wacs_font"], 10, {20, 220, 0, 28}}
fonts["wacs_white_glow"]	= {fontdescription["wacs_font"], 10, {200, 200, 200, 28}}

do
	local chars = {}
	for i = 1, 95 do chars[i] = {31 + i, 64, 128} end
	fontdescription["c17_seg_font"] = {
		texture    = LockOn_Options.script_path .. "../Resources/Fonts/c17_seg_font.dds",
		size       = {8, 16},
		resolution = {1024, 1024},
		default    = {64, 128},
		chars      = chars,
	}
end
fonts["seg_green"] = {fontdescription["c17_seg_font"], 10, {25, 190, 100, 255}}
fonts["seg_grey"]  = {fontdescription["c17_seg_font"], 10, {200, 200, 200, 255}}
fonts["afcs_lcd"]  = {fontdescription["wacs_font"], 10, {200, 200, 200, 255}}
fonts["seg_ghost"] = {fontdescription["c17_seg_font"], 10, {4, 12, 7, 255}}   -- unlit "888" (very dim)
do
	local chars = {}
	for i = 1, 95 do chars[i] = {31 + i, 64, 128} end
	fontdescription["wacs_font_mirror"] = {
		texture    = LockOn_Options.script_path .. "../Resources/Fonts/c17_wacs_font_mirror.dds",
		size       = {8, 16},
		resolution = {1024, 1024},
		default    = {64, 128},
		chars      = chars,
	}
end
fonts["lm_anvis_m"]			= {fontdescription["wacs_font_mirror"], 10, {110, 255, 70, 255}}
fonts["lm_white_m"]			= {fontdescription["wacs_font_mirror"], 10, {235, 235, 235, 255}}
fonts["lm_off_m"]			= {fontdescription["wacs_font_mirror"], 10, {28, 28, 28, 255}}
fonts["lm_anvis"]			= {fontdescription["wacs_font"], 10, {110, 255, 70, 255}}
materials["lm_mat_anvis"]	= {110, 255, 70, 255}
fonts["lm_green"]			= {fontdescription["wacs_font"], 10, {40, 220, 80, 255}}
fonts["lm_amber"]			= {fontdescription["wacs_font"], 10, {255, 176, 0, 255}}
fonts["lm_white"]			= {fontdescription["wacs_font"], 10, {235, 235, 235, 255}}
fonts["lm_off"]				= {fontdescription["wacs_font"], 10, {28, 28, 28, 255}}
fonts["lm_lcd"]				= {fontdescription["wacs_font"], 10, {215, 215, 210, 255}}
materials["lm_mat_green"]	= {40, 220, 80, 255}
materials["lm_mat_amber"]	= {255, 176, 0, 255}
materials["lm_mat_white"]	= {235, 235, 235, 255}
materials["lm_mat_off"]		= {22, 22, 22, 255}
materials["lm_mat_cell"]	= {12, 12, 12, 255}   -- the maintenance monitor's blank character cells

materials["hud_green"] = {4, 255, 16, 255}
materials["hud_mask_dbg"] = {0, 255, 0, 40}   -- debug: visible clip masks
do
	local chars = {}
	for i = 1, 95 do chars[i] = {31 + i, 64, 128} end
	fontdescription["c17_hud_font"] = {
		texture    = LockOn_Options.script_path .. "../Resources/Fonts/c17_hud_font.dds",
		size       = {8, 16},
		resolution = {1024, 1024},
		default    = {64, 128},
		chars      = chars,
	}
end
fonts["hud_font"] = {fontdescription["c17_hud_font"], 10, {60, 255, 110, 255}}

fontdescription["c17_hud_stroke"] = {
	class        = "ceSLineFont",
	symb_storage = "c17_hud_stroke",
	thickness    = 0.9,
	fuzziness    = 0.5,
	draw_as_wire = false,
	default      = {12, 20},
	chars        = {
		[1] = {32, "c32"},
		[2] = {33, "c33"},
		[3] = {34, "c34"},
		[4] = {35, "c35"},
		[5] = {36, "c36"},
		[6] = {37, "c37"},
		[7] = {38, "c38"},
		[8] = {39, "c39"},
		[9] = {40, "c40"},
		[10] = {41, "c41"},
		[11] = {42, "c42"},
		[12] = {43, "c43"},
		[13] = {44, "c44"},
		[14] = {45, "c45"},
		[15] = {46, "c46"},
		[16] = {47, "c47"},
		[17] = {48, "c48"},
		[18] = {49, "c49"},
		[19] = {50, "c50"},
		[20] = {51, "c51"},
		[21] = {52, "c52"},
		[22] = {53, "c53"},
		[23] = {54, "c54"},
		[24] = {55, "c55"},
		[25] = {56, "c56"},
		[26] = {57, "c57"},
		[27] = {58, "c58"},
		[28] = {59, "c59"},
		[29] = {60, "c60"},
		[30] = {61, "c61"},
		[31] = {62, "c62"},
		[32] = {63, "c63"},
		[33] = {64, "c64"},
		[34] = {65, "c65"},
		[35] = {66, "c66"},
		[36] = {67, "c67"},
		[37] = {68, "c68"},
		[38] = {69, "c69"},
		[39] = {70, "c70"},
		[40] = {71, "c71"},
		[41] = {72, "c72"},
		[42] = {73, "c73"},
		[43] = {74, "c74"},
		[44] = {75, "c75"},
		[45] = {76, "c76"},
		[46] = {77, "c77"},
		[47] = {78, "c78"},
		[48] = {79, "c79"},
		[49] = {80, "c80"},
		[50] = {81, "c81"},
		[51] = {82, "c82"},
		[52] = {83, "c83"},
		[53] = {84, "c84"},
		[54] = {85, "c85"},
		[55] = {86, "c86"},
		[56] = {87, "c87"},
		[57] = {88, "c88"},
		[58] = {89, "c89"},
		[59] = {90, "c90"},
		[60] = {91, "c91"},
		[61] = {92, "c92"},
		[62] = {93, "c93"},
		[63] = {94, "c94"},
		[64] = {95, "c95"},
		[65] = {96, "c96"},
		[66] = {97, "c97"},
		[67] = {98, "c98"},
		[68] = {99, "c99"},
		[69] = {100, "c100"},
		[70] = {101, "c101"},
		[71] = {102, "c102"},
		[72] = {103, "c103"},
		[73] = {104, "c104"},
		[74] = {105, "c105"},
		[75] = {106, "c106"},
		[76] = {107, "c107"},
		[77] = {108, "c108"},
		[78] = {109, "c109"},
		[79] = {110, "c110"},
		[80] = {111, "c111"},
		[81] = {112, "c112"},
		[82] = {113, "c113"},
		[83] = {114, "c114"},
		[84] = {115, "c115"},
		[85] = {116, "c116"},
		[86] = {117, "c117"},
		[87] = {118, "c118"},
		[88] = {119, "c119"},
		[89] = {120, "c120"},
		[90] = {121, "c121"},
		[91] = {122, "c122"},
		[92] = {123, "c123"},
		[93] = {124, "c124"},
		[94] = {125, "c125"},
		[95] = {126, "c126"},
	},
}
fonts["hud_stroke"] = {fontdescription["c17_hud_stroke"], 10, {4, 255, 16, 255}}   -- = hud_green

textures["c17_hud_knt"] = {"c17_hud_knt.dds", materials["hud_green"]}
textures["c17_hud_alt"] = {"c17_hud_alt.dds", materials["hud_green"]}
textures["c17_hud_hdg"] = {"c17_hud_hdg.dds", materials["hud_green"]}
textures["mfd_wxr_radar"] = {"c17_wxr_radar.dds", materials["mfd_wxr_cell"]}
textures["mfd_wxr_radar_nd"] = {"c17_wxr_radar_nd.dds", materials["mfd_wxr_cell"]}   -- ND MAP
-- copilot side : their own pictures
textures["mfd_wxr_radar_r"]    = {"c17_wxr_radar_r.dds",    materials["mfd_wxr_cell"]}   -- PPI
textures["mfd_wxr_radar_nd_r"] = {"c17_wxr_radar_nd_r.dds", materials["mfd_wxr_cell"]}   -- ND MAP
materials["mfd_dim"] = {0, 0, 0, 21}
materials["ro_dim"]   = {0, 0, 0, 102}
materials["ro_black"] = {0, 0, 0, 255}

preload_texture =
{
-- FONTS
	LockOn_Options.script_path.."../Resources/Fonts/c17_cnc_font.dds",
	LockOn_Options.script_path.."../Resources/Fonts/c17_wacs_font.dds",
	LockOn_Options.script_path.."../Resources/Fonts/c17_hud_font.dds",
}
