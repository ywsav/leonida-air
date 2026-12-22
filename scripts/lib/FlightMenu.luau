--!nonstrict
-- Copyright (c) 2026 ywsav. All rights reserved. Not open source, do not reuse or re-upload: see LICENSE.txt.
-- Leonida Air: the menu. Rows are built fresh each time it opens; choices that touch the game are done on the tick.
local D = require("FlightData")
local R = require("FlightRules")
local Goods = require("FlightGoods")
local Terms = require("FlightTerms")

return function(UI, J, H, host)
	local store, set = host.store, host.settings
	local M = {}
	local do_next = {}
	local function later(fn) table.insert(do_next, fn) end
	function M.pump()
		while #do_next > 0 do table.remove(do_next, 1)() end
	end

	local board = UI.menu("Contracts", {})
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
	local function offers(mode)
		local x, y = host.where()
		local rows = {}
		if store.last_mode == mode.id and mode.id ~= "passenger" then
			local cut = R.repeat_cut((store.streak or 0) + 1)
			table.insert(rows, UI.info("Flown last time", "Pays " .. math.floor(cut * 100 + 0.5) .. "% less"))
		end
		for _, c in ipairs(R.offers(mode.id, x, y, host.rnd, 4, { bad = store.bad, level = set.events })) do
			local w = D.weather[c.weather].label
			local away = H.dist(R.dist(x, y, c.start.x, c.start.y))
			local price = c.ticket and "Ticket " .. H.money(c.ticket) or H.money(c.pay * set.pay)
			table.insert(rows, UI.action(c.title .. "   " .. price, function() accept(c) end))
			local drive = c.ticket and 0 or R.travel(R.dist(x, y, c.start.x, c.start.y)) * set.pay
			table.insert(rows, UI.info("From " .. c.start.name .. ", " .. away .. " away", drive > 0 and w .. ", travel pay " .. H.money(drive) or w))
			if c.load then
				local freight = c.mode == "cargo" or c.mode == "escort"
				table.insert(rows, UI.info((c.client and "Client: " or c.patient and "Triage: " or "Load: ") .. c.load.label, freight and Goods.RISK[c.load.risk] or c.client and (c.load.wants == "fast" and "In a hurry" or "Likes it smooth") or ""))
			end
		end
		if #rows == 0 then table.insert(rows, UI.info("Nothing right now", "Try again later")) end
		if mode.id == "airline" or mode.id == "passenger" then
			table.insert(rows, UI.info("VCIA and Mile Zero only", "Line up on foot"))
		end
		table.insert(rows, UI.action("Show Other Contracts", function() offers(mode) end))
		board:set_rows(rows)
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
			for _, m in ipairs(D.modes) do
				table.insert(rows, UI.action(m.name, function() offers(m) board:open() end))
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
