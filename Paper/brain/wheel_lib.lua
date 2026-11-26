PAPER_MENU, PAPER_REPLY, PHRASES = {}, {}, {}
PAPER_WHEEL_PROBLEMS = {}

local SLOTS = 8
local ICONS = {info = 0, checklist = 1, bulb = 2, lights = 2, radio = 3, compass = 4, nav = 4,
               cargo = 5, engine = 6, engines = 6, chat = 7}
local function hash(s, h)
	h = h or 7
	for i = 1, #s do h = (h * 31 + s:byte(i)) % 16777213 end
	return h
end
PAPER_WHEEL_SIG = 0
local function problem(s) PAPER_WHEEL_PROBLEMS[#PAPER_WHEEL_PROBLEMS + 1] = s end

function page(name)
	return function(items)
		local list = {}
		for i, it in ipairs(items) do
			if i > SLOTS then problem("page " .. name .. ": more than " .. SLOTS .. " items, the rest left off"); break end
			list[#list + 1] = it
		end
		PAPER_MENU[#PAPER_MENU + 1] = {title = name, items = list,
			header = items.header or "PAPERWEIGHT", shown = items.title or name}
	end
end

function item(label)
	return function(t)
		t = t or {}
		t[1] = label
		if type(t.icon) == "string" then
			local n = ICONS[t.icon]
			if not n then problem("item " .. label .. ": no icon '" .. t.icon .. "'") end
			t.icon = n
		end
		return t
	end
end

function back() return {"BACK", back = true} end

function one_of(list)
	local alts = {}
	for _i, it in ipairs(list) do alts[#alts + 1] = it end
	if #alts == 0 then problem("one_of with no items"); return {"?", alts = {}} end
	local first = alts[1]
	first.alts = alts
	return first
end
-- the items a slot can show (one, or a one_of's)
function slot_items(it) return it.alts or {it} end

function phrase(id, name, text, speaker)
	PAPER_REPLY[id] = {speaker or "PAPERWEIGHT", text}
	PHRASES[name] = id
end

function wheel_finish()
	local by_title = {}
	for n, pg in ipairs(PAPER_MENU) do by_title[pg.title] = n end
	local used, sig = {}, 7
	for _n, pg in ipairs(PAPER_MENU) do
		sig = hash("P" .. pg.title, sig)
		for s, slot in ipairs(pg.items) do for k, it in ipairs(slot_items(slot)) do
			if type(it.page) == "string" then
				local n = by_title[it.page]
				if n then it.page = n
				else
					problem("item " .. it[1] .. ": no page '" .. it.page .. "'")
					it.page = nil
				end
			end
			if not it.page and not it.back and not it.act then
				local a = hash(pg.title .. "/" .. it[1]) + 1
				if used[a] then problem("page " .. pg.title .. ": two items called " .. it[1]) end
				while used[a] do a = a % 16777213 + 1 end
				used[a] = true
				it.act = a
			end
			sig = hash(s .. "." .. k .. ":" .. tostring(it[1]) .. (it.page and ">" or (it.back and "<" or "!")), sig)
		end end
	end
	PAPER_WHEEL_SIG = sig
	if #PAPER_MENU == 0 then
		problem("no pages")
		PAPER_MENU[1] = {title = "PAPERWEIGHT", items = {}}
	end
	return PAPER_WHEEL_PROBLEMS
end
