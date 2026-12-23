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

	local career = UI.menu("Career", {})
	local settings = UI.menu("Settings", {})
	local tools = UI.menu("Airfield Tools", {})
	local wardrobe = UI.menu("Wardrobe", {})
	local terms = UI.menu("Pilot Terms", {})
	local home = UI.menu("Leonida Air", {}, { footer = "v" .. D.VERSION })

	-- One page at a time. Opening a page over another leaves both on screen, on top of each other; this way the new one
	-- takes the old one's place and Back returns to it.
	local shown = nil
	local function turn(page, from)
		page.parent = from
		if shown and UI.is_open(shown) then UI.replace(shown, page) else
			UI.close_all()
			page:open()
		end
		shown = page
	end
	local function on_screen()
		local m = shown
		for _ = 1, 4 do -- the last one opened, or one Back went to from there
			if m and UI.is_open(m) then return m end
			m = m and m.parent
		end
		return UI.is_open(home) and home or nil
	end

	local function accept(c)
		UI.close_all()
		later(function()
			local ok, why = J.accept(c)
			if ok then host.wardrobe.begin(c) else host.note(why) end
		end)
	end
	-- A row of the side panel holds about this many letters, both sides together. Nothing longer is ever put in one.
	local ROOM = 36
	local function brief_name(s)
		for _, tail in ipairs({ " Airfield$", " Airport$", " International$", " Air Station$" }) do s = string.gsub(s, tail, "") end
		return s
	end
	local function cash(c) return H.money(c.ticket or c.pay * set.pay) end
	local function bonus(c)
		local last = c.legs[#c.legs]
		if not last or last.t ~= "land" or c.legs[1].dest then return nil end
		local ac = D.aircraft[c.aircraft[1]]
		local label, worth = Guide.short(Guide.field(last), ac)
		if not label then label, worth = Guide.roof(last, ac) end
		return label, label and H.money(worth * set.pay)
	end
	local function row(a, b)
		if b and #a + #b > ROOM then b = nil end
		return UI.info(a, b)
	end
	-- Everything about one contract, in the same side panel. busy: it is the one you are flying.
	local function show(c, x, y, busy)
		shown = on_screen()
		local dist = R.dist(x, y, c.start.x, c.start.y)
		local rows = {}
		if busy then table.insert(rows, UI.action("Back to the Flight", function() UI.close_all() end))
		else table.insert(rows, UI.action("Accept Contract", function() accept(c) end)) end
		table.insert(rows, row(c.ticket and "Ticket" or "Pay", cash(c)))
		local drive = c.ticket and 0 or busy and (J.travel or 0) or R.travel(dist) * set.pay
		if drive > 0 then table.insert(rows, row("Travel pay", H.money(drive))) end
		local label, worth = bonus(c)
		if label then table.insert(rows, row(label, "+" .. worth)) end
		table.insert(rows, row("From", c.start.name))
		if not busy then table.insert(rows, row("Away", H.dist(dist))) end
		table.insert(rows, row("Weather", D.weather[c.weather].label))
		local lo, hi, why = Guide.cruise(c)
		table.insert(rows, row("Cruise at", H.band(lo, hi)))
		table.insert(rows, row((string.gsub(why, "^Short hop, (%l)", string.upper))))
		if c.load then
			local freight = c.mode == "cargo" or c.mode == "escort"
			table.insert(rows, row(c.client and "Client" or c.patient and "Triage" or "Load", c.load.label))
			local how = freight and Goods.RISK[c.load.risk] or c.client and (c.load.wants == "fast" and "In a hurry" or "Likes it smooth")
			if how then table.insert(rows, row(freight and "Risk" or "Mood", how)) end
		end
		if c.patient then table.insert(rows, row("Casualties", tostring(c.casualties or 1))) end
		for _, e in ipairs(c.extras or {}) do table.insert(rows, row(e[1], "+" .. math.floor(e[2] * 100 + 0.5) .. "%")) end
		if c.sky then
			local s, n = D.find(D.sky, c.sky), 0
			for _, w in ipairs(s.waves) do n = n + w[1] end
			table.insert(rows, row("Enemy aircraft", tostring(n)))
			table.insert(rows, row("Your wing", s.wings and s.wings .. (s.wings == 1 and " jet" or " jets") or "Nobody"))
		end
		if c.strike then
			table.insert(rows, row("Targets", tostring(c.strike.targets)))
			table.insert(rows, row("Vehicles", "Up to " .. c.strike.cars))
			table.insert(rows, row("Missile launcher", c.strike.aa and "Yes, on site" or "None"))
			table.insert(rows, row("You fly", c.aircraft[1] == "lazer" and "A jet" or "A helicopter"))
		end
		if c.mode == "airline" or c.mode == "passenger" then table.insert(rows, row("At the runway", "Line up on foot")) end
		if not busy and store.last_mode == c.mode and c.mode ~= "passenger" then
			table.insert(rows, row("Same job again", math.floor(R.repeat_cut((store.streak or 0) + 1) * 100 + 0.5) .. "% less"))
		end
		table.insert(rows, 2, UI.info(#c.title > ROOM and brief_name(c.title) or c.title))
		turn(UI.menu("Contract", rows), shown)
	end
	-- Three contracts at a time in the side panel, so the game stays in view: name and pay, then two lines about it.
	local again
	local function offers(mode)
		local x, y = host.where()
		local opts, list = { bad = store.bad, level = set.events }, {}
		if mode then
			list = R.offers(mode.id, x, y, host.rnd, 3, opts)
		else
			-- three kinds of work at random, nearest first
			local kinds = {}
			for _, m in ipairs(D.modes) do if m.id ~= "passenger" then table.insert(kinds, math.floor(host.rnd() * (#kinds + 1)) + 1, m) end end
			for _, m in ipairs(kinds) do
				local c = #list < 3 and R.offers(m.id, x, y, host.rnd, 1, opts)[1]
				if c then table.insert(list, c) end
			end
			table.sort(list, function(a, b) return R.dist(x, y, a.start.x, a.start.y) < R.dist(x, y, b.start.x, b.start.y) end)
		end
		local rows = {}
		for i, c in ipairs(list) do
			local title, price = brief_name(c.title), cash(c)
			if #title + #price > ROOM then title = string.gsub(title, "^(%d) hurt at ", "%1 at ") end
			if #title + #price > ROOM then title = string.match(title, "^%a+ %a+ (.+)$") or title end
			table.insert(rows, UI.action(title, function() show(c, x, y) end, { badge = price }))
			local sky = D.weather[c.weather].label
			local from = "   " .. brief_name(c.start.name)
			local away = ", " .. H.dist(R.dist(x, y, c.start.x, c.start.y))
			table.insert(rows, row(#from + #away + #sky <= ROOM and from .. away or from, sky))
			local _, worth = bonus(c)
			local extra = worth and worth .. " bonus" or nil
			local dog = c.sky and D.find(D.sky, c.sky)
			local who = "   " .. (dog and (dog.wings and "You and " .. dog.wings .. (dog.wings == 1 and " wingman" or " wingmen") or "On your own")
				or c.strike and (c.aircraft[1] == "lazer" and "Jet, " or "Helicopter, ") .. c.strike.targets .. (c.strike.targets == 1 and " target" or " targets") or c.load and c.load.label or c.ticket and "Sit back and relax" or c.pax > 0 and c.pax .. " passengers" or "Sensors aboard")
			local mood = c.client and (c.load.wants == "fast" and ", in a hurry" or ", smooth ride") or ""
			table.insert(rows, row(#who + #mood + #(extra or "") <= ROOM and who .. mood or who, extra))
			if i < #list then table.insert(rows, UI.info("")) end
		end
		if #list == 0 then table.insert(rows, UI.info("Nothing right now", "Refresh or move on")) end
		table.insert(rows, UI.action("Refresh", function() again(mode) end))
		shown = on_screen()
		turn(UI.menu(mode and mode.name or "Near You", rows), home)
	end
	again = function(mode) later(function() offers(mode) end) end
	-- The one you are flying.
	local function current()
		local x, y = host.where()
		show(J.c, x, y, true)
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
		UI.choice("Enemy Pilots", { "Easy", "Normal", "Ace" }, index({ "easy", "normal", "ace" }, set.enemies, 2), save_and(function(_, i) set.enemies = ({ "easy", "normal", "ace" })[i] end)),
		UI.toggle("Fuel", set.fuel ~= false, save_and(function(on) set.fuel = on end)),
		UI.choice("Guided Missiles", { "My Button", "Automatic" }, index({ "trigger", "auto" }, set.missiles, 1), save_and(function(_, i) set.missiles = ({ "trigger", "auto" })[i] end)),
		UI.choice("Radio Voices", { "On", "Quiet", "Off" }, index({ "on", "quiet", "off" }, set.voices, 1), save_and(function(_, i) set.voices = ({ "on", "quiet", "off" })[i] if i == 3 then host.hush() end end)),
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
		UI.action("Refuel My Aircraft", function()
			UI.close_all()
			later(function()
				local ok, why = J.refuel()
				host.note(ok and "Tank is full." or why)
			end)
		end),
		UI.action("Change Air Ambulance Look", function()
			later(function()
				local _, text = J.next_look()
				host.note(text)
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
			if J.c then table.insert(rows, UI.action("Contract Info", current)) else table.insert(rows, UI.info("Finishing up", "")) end
			table.insert(rows, UI.action("Cancel Contract", function() UI.close_all() later(J.cancel) end))
		else
			table.insert(rows, UI.action("Contracts Near You", function() offers(nil) end))
			for _, m in ipairs(D.modes) do
				table.insert(rows, UI.action(m.name, function() offers(m) end))
			end
		end
		table.insert(rows, UI.submenu("Wardrobe", wardrobe))
		table.insert(rows, UI.submenu("Airfield Tools", tools))
		table.insert(rows, UI.action("Career", function() fill_career() shown = home turn(career, home) end))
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
		shown = nil
		turn(home, nil)
	end
	return M
end
