--!nonstrict
-- Copyright (c) 2026 ywsav. All rights reserved. Not open source, do not reuse or re-upload: see LICENSE.txt.
-- Leonida Air map resources are scoped to this script. VISE releases the holds on unload.
-- Only create styles on the script tick, once per load. Never swap a shared title sprite.
local D = require("FlightData")
local W = require("FlightWorld")
local Nav = require("world_nav")
local badges = {
	{ "airport", "circle", 1.07, 0x66E4D4 },
	{ "airfield", "circle", 0.94, 0xFFFFFF },
	{ "station", "shield", 1.10, 0xFFDC90 },
	{ "destination", "pin", 1.42, 0xFFFFFF },
}
local function register(fn, ...)
	if type(fn) ~= "function" then return nil end
	local ok, id = pcall(fn, ...)
	if ok and type(id) == "number" and id > 0 then return id end
	return nil
end

return function(tracker, settings)
	local styles, labels, visible = {}, {}, {}
	local initialized, active = false, nil
	local M = {}
	local function init()
		if initialized then return end
		initialized = true
		local ui = vise.gameui
		local map = ui and ui.map
		if not map then return end
		local row
		local count = 0
		for _, spec in ipairs(badges) do
			local key = spec[1]
			local sprite = register(map.sprite_add, "la_" .. key, {
				image = "LeonidaAir/" .. key .. ".png", shape = spec[2], fit = "cover",
				rim = 7, rim_color = spec[4],
			})
			if sprite then
				if not row and count == 0 then
					row = register(map.row_add, "la_airports", { label = "Leonida Air", image = "LeonidaAir/airport.png" })
				end
				local opts = { sprite = sprite, sprite_color = 0xFFFFFF, size = spec[3], category = row }
				local id = register(map.style_add, "la_" .. key, opts)
				if not id then
					-- Some builds have the sprite hook without the category or scale hooks.
					id = register(map.style_add, "la_" .. key, { sprite = sprite, sprite_color = 0xFFFFFF })
				end
				styles[key] = id
				if id then count = count + 1 end
			end
		end
		for _, f in ipairs(D.fields) do labels[f.id] = register(ui.text_key, f.name) end
		vise.log("flight_deck: airport logos " .. count .. " of 4")
	end
	local function add(owner, f, selected)
		local key = f.military and "station" or f.big and "airport" or "airfield"
		local style = (selected and styles.destination) or styles[key]
		local id
		if style then id = owner:add_coord_blip(f.x, f.y, f.z, { style = style }) end
		local custom = id ~= nil
		if not id then
			id = owner:add_coord_blip(f.x, f.y, f.z, {
				color = selected and Nav.COLORS.YELLOW or Nav.COLORS.WHITE,
				scale = selected and 1.1 or 0.7,
			})
		end
		if id and labels[f.id] then W.call("MAP::_BLIP_SET_TEXT_BY_HASH", "i32,u32->", id, labels[f.id]) end
		return id, custom
	end
	local function show(f)
		if settings.map and f ~= active and not visible[f.id] then visible[f.id] = add(tracker, f, false) end
	end
	function M.refresh()
		tracker:cleanup()
		visible = {}
		if not settings.map then return end
		init()
		for _, f in ipairs(D.fields) do show(f) end
	end
	-- Loading a save clears pins that were made during the loading screen: put back what is gone.
	local rounds = 0
	local function alive(id, f)
		local ok, there = pcall(vise.native.call, "MAP::DOES_BLIP_EXIST", "i32->b", id)
		if not ok then return true end
		if there ~= true then return false end
		local okc, x, y = pcall(vise.native.call, "MAP::GET_BLIP_COORDS", "i32->v3", id)
		if not okc or type(x) ~= "number" or type(y) ~= "number" then return true end
		return math.abs(x - f.x) < 5 and math.abs(y - f.y) < 5
	end
	function M.heal()
		if not settings.map or not initialized or rounds >= 30 then return end
		local back = 0
		for _, f in ipairs(D.fields) do
			local id = visible[f.id]
			if id and not alive(id, f) then
				if tracker._blips then tracker._blips[id] = nil end -- the number may belong to another pin by now
				visible[f.id], id = nil, nil
			end
			if not id and f ~= active then
				show(f)
				if visible[f.id] then back = back + 1 end
			end
		end
		if back > 0 then
			rounds = rounds + 1
			vise.log("flight_deck: airfield pins put back: " .. back)
		end
	end
	function M.restore()
		local f = active
		active = nil
		if f then show(f) end
	end
	function M.select(owner, x, y)
		for _, f in ipairs(D.fields) do
			if math.abs(x - f.x) < 1 and math.abs(y - f.y) < 1 then
				init()
				if visible[f.id] then tracker:remove_blip(visible[f.id]) visible[f.id] = nil end
				active = f
				local id, custom = add(owner, f, true)
				if not id then M.restore() end
				return id, custom
			end
		end
		return nil, false
	end
	return M
end
