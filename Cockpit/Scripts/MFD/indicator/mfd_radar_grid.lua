-- Radar picture TEXTURE: one textured polygon over the glass showing
RADAR_TEX_ENABLED = true             -- false: leave the texture out
function mfd_radar_texture(clip, material)
	if not RADAR_TEX_ENABLED then return end
	local e = CreateElement "ceTexPoly"
	e.name           = MFD_PREFIX .. "_wxr_texture"
	e.material       = (material or "mfd_wxr_radar") .. ((MFD_SIDE == 2) and "_r" or "")
	e.vertices       = {{-1.0, 0.94}, {1.0, 0.94}, {1.0, -0.94}, {-1.0, -0.94}}
	e.indices        = {0, 1, 2, 2, 3, 0}
	e.tex_coords     = {{0, 0}, {1, 0}, {1, 1}, {0, 1}}
	e.init_pos       = {0, 0, 0}
	e.parent_element = MFD_ROOT
	local c = clip(nil)
	e.h_clip_relation, e.level = c.h_clip_relation, c.level
	Add(e)
	mfd_dim_layers("MFD_" .. MFD_NUM .. "_BKG_DIM", -1.0, 1.0, -0.94, 0.94,
	               {h_clip_relation = c.h_clip_relation, level = c.level})
end

local ANN = {"WX", "MAP1", "MAP2", "BCN WX", "BCN MAP1", "BCN MAP2", "BCN", "RDR FAIL", "TAWS", "TAWS TAC", "TAWS RWY"}
function mfd_radar_status(x, y, align, sx, sy)
	local SMD = mfd_textdef(0.040)
	for v, s in ipairs(ANN) do
		mfd_text(s, x, y, SMD, (v == 8) and MFD_FONT.amber or MFD_FONT.cyan, align,
		         {element_params = {"RDR" .. SIDE_SFX .. "_ANN"}, controllers = {{"parameter_in_range", 0, v - 0.5, v + 0.5}}})
	end
	local ST = mfd_textdef(0.032)
	local g = mfd_group(0, 0, {element_params = {"RDR" .. SIDE_SFX .. "_SHOW_STAT"}, controllers = {{"parameter_in_range", 0, 0.5, 1.5}}}).name
	mfd_ptext("RDR_TILT", "TILT %+.1f", sx, sy, ST, MFD_FONT.cyan, "RightCenter", nil, {parent_element = g})
	mfd_ptext("RDR_GAIN", "GAIN %.0f", sx, sy - 0.05, ST, MFD_FONT.cyan, "RightCenter", {"RDR_GAIN", -0.5, 10.5}, {parent_element = g})
	mfd_text("GAIN AUTO", sx, sy - 0.05, ST, MFD_FONT.cyan, "RightCenter",
	         {parent_element = g, element_params = {"RDR_GAIN"}, controllers = {{"parameter_in_range", 0, 10.5, 11.5}}})
	mfd_text("FAN", sx, sy - 0.10, ST, MFD_FONT.cyan, "RightCenter",
	         {parent_element = g, element_params = {"RDR_BEAM", "RDR_MODE"},
	          controllers = {{"parameter_in_range", 0, 0.5, 1.5}, {"parameter_in_range", 1, 1.5, 3.5}}})
	mfd_text("STBY", sx, sy - 0.15, ST, MFD_FONT.cyan, "RightCenter",
	         {parent_element = g, element_params = {"RDR_EMCON"}, controllers = {{"parameter_in_range", 0, 0.5, 1.5}}})
end
