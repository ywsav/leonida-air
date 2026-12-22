--!nonstrict
-- Copyright (c) 2026 ywsav. All rights reserved. Not open source, do not reuse or re-upload: see LICENSE.txt.
-- Leonida Air: the menu. Rows are built fresh each time it opens; choices that touch the game are done on the tick.
local D = require("FlightData")
local R = require("FlightRules")
local Goods = require("FlightGoods")
local Terms = require("FlightTerms")
local Guide = require("FlightGuide")

return function(UI, J, H, host)
	local store, set = host.store, host.settings
	local M = {}
	local do_next = {}
	local function later(fn) table.insert(do_next, fn) end
	function M.pump()
		while #do_next > 0 do table.remove(do_next, 1)() end
	end

	local board = UI.menu("Contracts", {})
	local brief = UI.menu("Contract Details", {})
	local career = UI.menu("Career", {})
	local settings = UI.menu("Settings", {})
	local tools = UI.menu("Airfield Tools", {})
	local wardrobe = UI.menu("Wardrobe", {})
	local terms = UI.menu("Pilot Terms", {})
	local home = UI.menu("Leonida Air", {}, { footer = "v" .. D.VERSION })

	local function accept(c)
		UI.close_all()
		later(function()
			local ok, why = J.accept(c)
			if ok then host.wardrobe.begin(c) else host.note(why) end
		end)
	end
	-- One contract on a page of its own: everything about it, and nothing about the others.
	local function show(c, x, y)
		local dist = R.dist(x, y, c.start.x, c.start.y)
		local drive = c.ticket and 0 or R.travel(dist) * set.pay
		local rows = {
			UI.action("Accept Contract", function() accept(c) end),
			UI.header(c.title),
			c.ticket and UI.info("Ticket", H.money(c.ticket)) or UI.info("Base pay", H.money(c.pay * set.pay)),
		}
		if drive > 0 then table.insert(rows, UI.info("Travel pay", H.money(drive))) end
		table.insert(rows, UI.info("From", c.start.name))
		local last = c.legs[#c.legs]
		if last and last.name and last.name ~= c.start.name and last.t ~= "escort" then table.insert(rows, UI.info("To", last.name)) end
		table.insert(rows, UI.info("Away", H.dist(dist)))
		table.insert(rows, UI.info("Weather", D.weather[c.weather].label))
		local lo, hi, why = Guide.cruise(c)
		table.insert(rows, UI.info("Cruise at", H.band(lo, hi)))
		table.insert(rows, UI.info("Fly", why))
		if last and last.t == "land" and not c.legs[1].dest then
			local tight = Guide.short(Guide.field(last), D.aircraft[c.aircraft[1]]) or Guide.roof(last, D.aircraft[c.aircraft[1]])
			if tight then table.insert(rows, UI.info("Landing bonus", tight)) end
		end
		if c.load then
			local freight = c.mode == "cargo" or c.mode == "escort"
			table.insert(rows, UI.info(c.client and "Client" or c.patient and "Triage" or "Load", c.load.label))
			local how = freight and Goods.RISK[c.load.risk] or c.client and (c.load.wants == "fast" and "In a hurry" or "Likes it smooth")
			if how then table.insert(rows, UI.info(freight and "Risk" or "Mood", how)) end
		end
		if c.mode == "airline" or c.mode == "passenger" then table.insert(rows, UI.info("At the runway", "Line up on foot")) end
		if store.last_mode == c.mode and c.mode ~= "passenger" then
			table.insert(rows, UI.info("Same job again", "Pays " .. math.floor(R.repeat_cut((store.streak or 0) + 1) * 100 + 0.5) .. "% less"))
		end
		brief:set_rows(rows)
		brief:open()
	end
	-- The list: one line for one contract. mode nil mixes every kind, nearest first.
	local again
	local function fill_offers(mode)
		local x, y = host.where()
		local opts, list = { bad = store.bad, level = set.events }, {}
		if mode then list = R.offers(mode.id, x, y, host.rnd, 6, opts)
		else
			for _, m in ipairs(D.modes) do
				if m.id ~= "passenger" then
					for _, c in ipairs(R.offers(m.id, x, y, host.rnd, 1, opts)) do
						c.kind = m.name
						table.insert(list, c)
					end
				end
			end
			table.sort(list, function(a, b) return R.dist(x, y, a.start.x, a.start.y) < R.dist(x, y, b.start.x, b.start.y) end)
		end
		local rows = { UI.action("Refresh Contracts", function() again(mode) end), UI.header(mode and mode.name or "One of each, nearest first") }
		for _, c in ipairs(list) do
			local price = c.ticket and H.money(c.ticket) or H.money(c.pay * set.pay)
			-- a row fits about 30 letters, so the pay comes first
			table.insert(rows, UI.action(price .. "  " .. (c.kind or c.title), function() show(c, x, y) end))
		end
		if #list == 0 then table.insert(rows, UI.info("Nothing right now", "Refresh or move on")) end
		board:set_rows(rows)
	end
	again = fill_offers
	local function offers(mode)
		fill_offers(mode)
		board:open()
	end

	local function fill_career()
		local xp = store.xp or 0
		local rank = R.rank(xp)
		local rows = {
			UI.info(R.title(rank), "Rank " .. rank),
			UI.info("Experience", xp .. " / " .. 250 * rank * (rank + 1)),
			UI.info("Contracts flown", tostring(store.flights or 0)),
			UI.info("Failed", tostring(store.failed or 0)),
			UI.info("Distance", H.dist((store.km or 0) * 1000)),
			UI.info("Earned", H.money(store.earned or 0)),
			UI.info("Best payday", H.money(store.best or 0)),
		}
		if (store.owed or 0) > 0 then table.insert(rows, UI.info("Owed to you", H.money(store.owed))) end
		career:set_rows(rows)
	end

	local function save_and(fn)
		return function(...) fn(...) host.save_settings() end
	end
	local PAY = { 0.75, 1, 1.25 }
	local function index(list, v, d)
		for i, x in ipairs(list) do if x == v then return i end end
		return d
	end
	local SITUATIONS = { "off", "some", "often" }
	local EVENTS, STRICT = { "calm", "normal", "busy" }, { 0.5, 1, 1.6 }
	settings:set_rows({
		UI.toggle("Contracts Set the Weather", set.weather, save_and(function(on) set.weather = on end)),
		UI.choice("In-Flight Events", { "None", "Normal", "Busy" }, index(EVENTS, set.events, 2), save_and(function(_, i) set.events = EVENTS[i] end)),
		UI.choice("Delays and Diversions", { "Off", "Sometimes", "Often" }, index(SITUATIONS, set.situations, 2), save_and(function(_, i) set.situations = SITUATIONS[i] end)),
		UI.toggle("Airliner Boarding Crowds", set.crowds, save_and(function(on) set.crowds = on end)),
		UI.choice("Passengers", { "Easygoing", "Normal", "Picky" }, index(STRICT, set.strict, 2), save_and(function(_, i) set.strict = STRICT[i] end)),
		UI.choice("Pay", { "Low", "Normal", "High" }, index(PAY, set.pay, 2), save_and(function(_, i) set.pay = PAY[i] end)),
		UI.toggle("No Wanted Level On Contracts", set.clearance, save_and(function(on) set.clearance = on end)),
		UI.choice("Airliner", { "Four Engines", "Two Engines", "Mix" }, index({ "big", "small", "any" }, set.jumbo, 1), save_and(function(_, i) set.jumbo = ({ "big", "small", "any" })[i] end)),
		UI.toggle("Fly With Your Partner", set.crew, save_and(function(on) set.crew = on later(host.wardrobe.refresh) end)),
		UI.choice("Escort Crew Member", { "Always", "When Alone", "Off" }, index({ "always", "alone", "off" }, set.wingman, 1), save_and(function(_, i) set.wingman = ({ "always", "alone", "off" })[i] end)),
		UI.toggle("Metric Units", set.metric, save_and(function(on) set.metric = on end)),
		UI.toggle("Landing and Altitude Guide", set.guide, save_and(function(on) set.guide = on end)),
		UI.toggle("Flight Strip", set.hud, save_and(function(on) set.hud = on end)),
		UI.choice("Set Waypoints", { "Every Stop", "To My Aircraft", "Off" }, index({ "all", "start", "off" }, set.waypoints, 1), save_and(function(_, i) set.waypoints = ({ "all", "start", "off" })[i] end)),
		UI.toggle("Airfields on the Map", set.map, save_and(function(on) set.map = on later(host.refresh_map) end)),
	})
	local USE, looks, labels = { "default", "match", "own" }, {}, {}
	for _, l in ipairs(D.looks) do
		table.insert(looks, l.id)
		table.insert(labels, l.label)
	end
	local function dress(fn)
		return save_and(function(_, i) fn(i) later(host.wardrobe.refresh) end)
	end
	wardrobe:set_rows({
		UI.choice("On Contracts", { "My Uniform", "Match the Contract", "My Own Clothes" }, index(USE, set.uniform, 1), dress(function(i) set.uniform = USE[i] end)),
		UI.choice("My Uniform", labels, index(looks, set.look, 1), dress(function(i) set.look = looks[i] end)),
		UI.action("Try It On", function()
			UI.close_all()
			later(function() host.wardrobe.try(D.find(D.looks, set.look) or D.looks[1]) end)
		end),
		UI.action("Back to My Own Clothes", function()
			UI.close_all()
			later(function() if not host.wardrobe.own_clothes() then host.note("You're already in your own clothes.") end end)
		end),
	})
	tools:set_rows({
		UI.action("Bring My Aircraft Here", function()
			UI.close_all()
			later(function()
				local ok, why = J.bring_here()
				if not ok then host.note(why) end
			end)
		end),
		UI.action("Move My Aircraft", function()
			UI.close_all()
			later(function()
				local ok, why = J.move_aircraft()
				host.note(ok and "Bringing it somewhere else. That spot won't be used again." or why)
			end)
		end),
		UI.info("Jumbos need a fresh lineup", "On foot"),
		UI.action("Forget Saved Parking Spots", function()
			store.stands = {}
			store.avoid = {}
			store.bad = {}
			host.save()
			UI.notify("Parking spots and closed rooftops cleared.", { title = "Leonida Air" })
		end),
		UI.action("Run System Check", function() UI.close_all() later(host.check) end),
	})

	local function fill_home()
		local rows = {}
		if J.busy() then
			table.insert(rows, UI.header("Current contract"))
			table.insert(rows, UI.info(J.c and J.c.title or "Finishing up", ""))
			table.insert(rows, UI.action("Cancel Contract", function() UI.close_all() later(J.cancel) end))
		else
			table.insert(rows, UI.action("Contracts Near You", function() offers(nil) end))
			for _, m in ipairs(D.modes) do
				table.insert(rows, UI.action(m.name, function() offers(m) end))
			end
		end
		table.insert(rows, UI.submenu("Wardrobe", wardrobe))
		table.insert(rows, UI.submenu("Airfield Tools", tools))
		table.insert(rows, UI.action("Career", function() fill_career() career:open() end))
		local words = {}
		for _, t in ipairs(Terms(H.alt)) do
			table.insert(words, UI.action(t[1], function() UI.close_all() later(function() host.note(t[1] .. ": " .. t[2]) end) end))
		end
		terms:set_rows(words)
		table.insert(rows, UI.submenu("Pilot Terms", terms))
		table.insert(rows, UI.submenu("Settings", settings))
		home:set_rows(rows)
	end
	function M.toggle()
		if UI.busy() then UI.close_all() return end
		fill_home()
		home:open()
	end
	return M
end
