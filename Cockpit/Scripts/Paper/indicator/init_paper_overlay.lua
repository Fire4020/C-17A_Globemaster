-- Paper's interaction wheel: a screen overlay (not on a cockpit surface), drawn the way ED's
dofile(LockOn_Options.common_script_path .. "devices_defs.lua")

indicator_type = indicator_types.COMMON
purposes       = {render_purpose.SCREENSPACE_INSIDE_COCKPIT, render_purpose.HUD_ONLY_VIEW}

page_subsets = {LockOn_Options.script_path .. "Paper/indicator/paper_overlay_page.lua"}
pages        = {{1}}
init_pageID  = 1
use_parser   = false
