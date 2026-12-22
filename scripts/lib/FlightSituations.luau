--!nonstrict
-- Delays and diversions: the things that really happen to flights. On the ground before you leave, and in the air.
-- Every one is a single question with a safe answer if you do nothing, or something to fly. All of it can be switched off.
-- Unplanned time is paid (R.overtime), so a delay is never a punishment.
local W = require("FlightWorld")
local D = require("FlightData")
local R = require("FlightRules")
local Scenes = require("FlightScenes")
local X = {}

-- How often: chance of one on the ground, chance of one in the air, chance of a second in the air.
local LEVEL = { off = { 0, 0, 0 }, some = { 0.35, 0.65, 0 }, often = { 0.85, 1, 0.7 } }

local AIR = {
	airline = { "closed", "cell", "goaround" },
	vip = { "closed", "detour", "hurry", "cell" },
	charter = { "closed", "cell", "goaround", "detour", "hurry", "fuel" },
	cargo = { "closed", "cell", "goaround", "fuel", "shift" },
	low = { "patrol", "drop", "shift" },
	medevac = { "worse", "full" },
	storm = { "strike", "resample" },
	tour = { "detour", "cell" },
}

-- On the ground -------------------------------------------------------------------
-- ask, yes: the question and the action. secs: how long to decide. wait(d): seconds held after the answer.
-- on and off return what is said. fits(J) says whether it can happen now.
local GROUND = {
	{
		id = "slot", jobs = { airline = true, charter = true }, who = "Tower", secs = 7,
		text = "%c, ground stop. Too many arrivals. Expect a short delay.",
		ask = "Ground stop", yes = "Ask for an earlier slot",
		on = function(_, d, rnd)
			if rnd() < 0.6 then d.hold = 3 return "%c, you're in luck. We can fit you in now." end
			d.hold = 14
			return "Negative, %c. Everybody wants to leave. Hold there."
		end,
		off = function(_, d) d.hold = 14 return "%c, thank you for waiting. Not long now." end,
	},
	{
		id = "light", jobs = { airline = true, charter = true, cargo = true, vip = true, storm = true }, who = "Co-pilot", secs = 9, person = "mechanic",
		text = "Caution light on one of the engines. Could be the engine, could be the bulb.",
		ask = "Engine caution light", yes = "Have it checked",
		on = function(J, d)
			d.hold, d.person = 12, true
			J.sit.fixed = true
			table.insert(J.sit.bonus, { "Had it checked", 60 })
			return "Smart. The mechanic is coming over."
		end,
		off = function(J, d, rnd)
			d.hold = 0
			if rnd() < 0.5 then J.sit.engine = true end
			return "Your call. Let's hope it's the bulb."
		end,
	},
	{
		id = "weather", jobs = { airline = true, charter = true, cargo = true, vip = true, tour = true }, who = "Tower", secs = 9,
		fits = function(J) return J.c.weather == "storm" or J.c.weather == "rain" end,
		text = "%c, there's a cell sitting right on the departure end. It should move off soon.",
		ask = "Weather on the runway", yes = "Wait for it to pass",
		on = function(J, d)
			d.hold = 14
			J.c.weather = J.c.weather == "storm" and "rain" or "cloudy"
			J.sit.cleared = true
			return "Good choice, %c. It's already thinning out."
		end,
		off = function(J, d)
			d.hold = 0
			table.insert(J.sit.bonus, { "Flew through the weather", 120 })
			return "Roger, %c. Expect it rough on the way out."
		end,
	},
	{
		id = "fuel", jobs = { charter = true, cargo = true }, who = "Dispatch", secs = 9, person = "ground",
		text = "Headwinds are stronger than forecast. Do you want extra fuel for the trip?",
		ask = "Headwinds on the route", yes = "Take extra fuel",
		on = function(J, d)
			d.hold, d.person = 10, true
			J.sit.fuelled = true
			return "Topping you up now."
		end,
		off = function(J, d)
			d.hold = 0
			J.sit.short = true
			return "Okay. You might need to stop on the way."
		end,
	},
	{
		id = "bags", jobs = { airline = true }, who = "Ground", secs = 8, person = "ground",
		text = "We've got bags aboard and nobody in the seat. They have to come off before you go.",
		ask = "Bags without a passenger", yes = "Send extra hands",
		on = function(J, d) d.hold = 6 d.person = true table.insert(J.sit.bonus, { "Extra ground crew", -30 }) return "Two more on it. Nearly done." end,
		off = function(_, d) d.hold, d.person = 14, true return "Found the first one. Give us a minute." end,
	},
	{
		id = "case", jobs = { vip = true, charter = true }, who = "Assistant", secs = 8, person = "assistant",
		text = "Wait! The briefcase! It's on its way over, one minute!",
		ask = "Forgotten briefcase", yes = "Wait for the briefcase",
		on = function(J, d)
			d.hold, d.person = 10, true
			table.insert(J.sit.bonus, { "Waited for the briefcase", 160 })
			return "Thank you, thank you. They would have fired me."
		end,
		off = function(J, d) d.hold = 0 J.sit.unease = 6 return "They're going to be so mad at me." end,
	},
	{
		id = "gate", jobs = { low = true }, who = "Fixer", secs = 7,
		text = "Patrol car at the gate. Kill the lights and sit tight.",
		ask = "Patrol car at the gate", yes = "Go now, before they look",
		on = function(J, d)
			d.hold = 0
			J.sit.heat = 0.35
			table.insert(J.sit.bonus, { "Gone in a hurry", 120 })
			return "You're crazy. Go, go! Stay on the deck!"
		end,
		off = function(_, d) d.hold = 9 return "Don't move... don't move... okay, they're rolling off." end,
	},
}
X.GROUND, X.AIR = GROUND, AIR

-- Radio calls use a callsign: "Leonida 412".
local function words(J, s) return (string.gsub(s, "%%c", J.callsign or "Leonida")) end

-- Called when a contract is accepted. Decides what will happen on this one.
function X.plan(J, level, rnd)
	local c = J.c
	J.callsign = "Leonida " .. (string.match(c.title or "", "^Flight (%d+)") or tostring(100 + math.floor(rnd() * 800)))
	J.sit = { bonus = {}, air = {} }
	local l = LEVEL[level] or LEVEL.some
	if c.mode == "passenger" or c.mode == "escort" then return end
	local job = c.low and "low" or c.mode
	if rnd() < l[1] then
		local pool = {}
		for _, g in ipairs(GROUND) do
			if g.jobs[job] and g.id ~= J.last_ground and not (g.fits and not g.fits(J)) then table.insert(pool, g) end
		end
		if #pool > 0 then J.sit.ground = pool[math.min(#pool, math.floor(rnd() * #pool) + 1)] end
	end
	local pool = {}
	for _, id in ipairs(AIR[job] or {}) do if id ~= J.last_air then table.insert(pool, id) end end
	for i = 2, 3 do
		if rnd() < l[i] and #pool > 0 then
			table.insert(J.sit.air, table.remove(pool, math.min(#pool, math.floor(rnd() * #pool) + 1)))
		end
	end
end

-- Runs while the doors are shut and before clearance. True while the aircraft has to wait.
function X.ground(J, d, dt)
	local s = J.sit and J.sit.ground
	if not s or J.ride or d.pickup or d.skip then return false end
	local g = d.delay
	if not g then
		g = { left = s.secs, step = "ask" }
		d.delay = g
		d.extra = (d.extra or 0) + s.secs + 18
		J.last_ground = s.id
		vise.log("flight_deck: situation " .. s.id)
		J.say(s.who, words(J, s.text))
		J.ask(s.yes, function() if J.departure == d and g.step == "ask" then g.yes = true end end)
		return true
	end
	if g.step == "ask" then
		g.left = g.left - dt
		J.line = s.ask .. " (" .. math.max(0, math.ceil(g.left)) .. ")"
		if not g.yes and g.left > 0 then return true end
		J.action = nil
		d.offer_skip()
		local line = (g.yes and s.on or s.off)(J, g, J.rnd)
		J.say(s.who, words(J, line))
		g.step, g.left, g.total = "hold", g.hold or 0, math.max(1, g.hold or 0)
		if g.left > 0 then R.overtime(J.c, g.left) end
		if g.person and s.person and #J.guests < 4 then
			local x, y, z, h = Scenes.place(d.v, J.def.size, s.person == "assistant" and 16 or 11, 1, 0, J.def.big)
			if x then
				table.insert(d.requests, W.spawn("ped", D.people[s.person], x, y, z + 1, h, function(p)
					if not p then return end
					if J.departure ~= d or not W.valid(d.v) then W.delete(p, "ped") return end
					W.calm(p)
					table.insert(d.people, { ped = p, done = true, extra = true })
					W.approach(p, d.v, math.max(2.5, J.def.size * 0.4), s.person == "assistant" and 2.4 or 1.4)
				end))
			end
		end
		return true
	end
	g.left = g.left - dt
	if g.left <= 0 then
		J.bar = nil
		J.sit.ground = nil
		for _, q in ipairs(d.people) do
			if q.extra and q.ped then
				if W.valid(q.ped) then W.wander(q.ped) end
				W.release(q.ped)
				q.ped = nil
			end
		end
		return false
	end
	J.line = s.ask
	J.bar = { 1 - g.left / g.total, "Delay, paid time" }
	return true
end

-- When the flight has a score: what the ground part earned or cost.
function X.apply(J)
	local s = J.sit
	if not s then return end
	for _, b in ipairs(s.bonus) do J.bonus(b[1], b[2]) end
	s.bonus = {}
	if s.unease then J.score.comfort = math.max(0, J.score.comfort - s.unease) end
	if s.cleared then
		J.set_weather(20)
		if J.def.kind == "plane" then W.chop(J.ac, D.weather[J.c.weather].chop) end
	end
	if s.heat then J.heat = s.heat end
	-- What you decided on the ground comes back in the air, or doesn't.
	local q = J.queue_events
	if not q then return end
	local function drop(id) for i = #q, 1, -1 do if q[i].id == id then table.remove(q, i) end end end
	if s.fixed or s.engine then drop("engine") end
	if s.engine then table.insert(q, 1, { id = "engine", at = 0.3 }) end
	if s.fuelled or s.short then drop("fuel") end
	if s.short then table.insert(q, 1, { id = "fuel", at = 0.3, situation = true }) end
end

-- In the air ----------------------------------------------------------------------
local CLOSED = {
	{ "A disabled aircraft is blocking the runway.", "It's been towed. Runway open, cleared to land." },
	{ "Standing water on the runway. It's closed for now.", "The water's drained. Cleared to land." },
	{ "Power is out on the field. No runway lights.", "Lights are back. Cleared to land." },
	{ "There's a gator on the runway. Yes, really.", "The gator has left the airfield. Cleared to land." },
	{ "Police have closed the field for a chase.", "They've got him. Field open, cleared to land." },
}
local ROOF_CLOSED = {
	{ "The pad is occupied. Somebody's late leaving.", "Pad's clear. Come on in." },
	{ "Window cleaners on the roof. They need a minute.", "They're down. Pad's yours." },
	{ "The pad lights have failed. We're working on it.", "Lights on. Pad's yours." },
}

-- EV gets one entry each. o: insert_leg, begin_leg, next_field(fn, n) from the jobs module.
function X.install(J, EV, host, o)
	local rnd = J.rnd
	local function pick(list) return list[math.min(#list, math.floor(rnd() * #list) + 1)] end
	local function tower(s) J.say("Tower", words(J, s)) end
	local function alt_for(leg)
		if J.c.start_kind == "roof" and leg.r < 60 then
			return R.nearest(D.roofs, J.T.x, J.T.y, 1, function(f) return f.id ~= leg.place and not (host.store.bad or {})[f.id] end)[1], 45
		end
		local f = R.nearest(D.fields, J.T.x, J.T.y, 1, function(v) return v.id ~= leg.place and (not J.def.big or D.commercial[v.id]) and (J.def.big or not v.military) end)[1]
		return f, f and f.r
	end
	-- Go somewhere else for good. The extra distance is paid.
	local function send(leg, to, r)
		local before = R.dist(J.T.x, J.T.y, leg.x, leg.y)
		leg.name, leg.x, leg.y, leg.z, leg.r, leg.place = to.name, to.x, to.y, to.z, r, to.id
		local more = R.dist(J.T.x, J.T.y, to.x, to.y) - before
		R.overtime(J.c, math.max(20, more / (J.def.speed * 0.62)))
		o.begin_leg(J.leg_i)
	end
	-- Hold a turn or a level cabin for a while. text: strip line. won, lost: said at the end.
	local function steady(e)
		return function(ev, dt)
			ev.left = ev.left - dt
			local calm = math.abs(J.T.roll or 0) < e.bank and math.abs(J.T.pitch or 0) < 12
			if calm then ev.good = ev.good + dt else J.score.comfort = math.max(0, J.score.comfort - 0.5 * dt) end
			J.line = calm and e.line or e.shout
			J.bar = { math.min(1, ev.good / e.secs), e.label, warn = not calm }
			if ev.good >= e.secs then
				J.bar = nil
				J.bonus(e.bonus, e.points)
				J.say(e.who, e.won)
				return true
			elseif ev.left <= 0 then
				J.bar = nil
				J.score.comfort = math.max(0, J.score.comfort - 6)
				J.say(e.who, e.lost)
				return true
			end
			return false
		end
	end
	local function done() return true end
	local function offer(ev, dt, on_time_up)
		if ev.took then return true end
		ev.left = ev.left - dt
		if ev.left > 0 then return false end
		if on_time_up then on_time_up() end
		return true
	end

	-- The field shuts while you are on the way. Hold until it opens, or take them somewhere else.
	EV.closed = {
		start = function()
			local leg = J.leg
			if leg.t ~= "land" or (J.dist or 0) < 1500 and J.c.start_kind ~= "roof" then return nil end
			local roof = J.c.start_kind == "roof" and leg.r < 60
			local why = pick(roof and ROOF_CLOSED or CLOSED)
			local to, r = alt_for(leg)
			tower((roof and "" or "%c, " .. leg.name .. " is closed. ") .. why[1])
			R.overtime(J.c, 45)
			local name = leg.name
			o.insert_leg({ t = "orbit", name = name, hold = name, x = leg.x, y = leg.y, z = leg.z, r = roof and 700 or 1700, secs = roof and 15 or 30, extra = true,
				min_agl = roof and 40 or 110, bonus = "Held for the field", done = why[2] })
			J.bonus("Held for the field", 100)
			local ev = { left = 20, leg = leg }
			if to then
				J.ask("Divert to " .. to.name, function()
					if J.phase ~= "fly" or not J.leg.hold then return end
					ev.took = true
					o.drop_leg()
					send(leg, to, r)
					J.bonus("Diverted safely", 220)
					J.say("Dispatch", "Copy. We'll have cars waiting at " .. to.name .. ".")
				end, 20)
			end
			return ev
		end,
		tick = function(ev, dt) return offer(ev, dt) end,
	}
	-- Short final, and something is on the runway.
	EV.goaround = {
		at = 0.86,
		start = function()
			local leg, T = J.leg, J.T
			if leg.t ~= "land" or J.def.kind ~= "plane" or not T.fx then return nil end
			local n = math.max(0.01, math.sqrt(T.fx ^ 2 + T.fy ^ 2))
			tower("%c, go around! " .. pick({ "Vehicle on the runway!", "Traffic hasn't cleared the runway!", "Animals on the runway!" }))
			J.bonus("Clean go-around", 160)
			R.overtime(J.c, 40)
			local far = J.def.big and 2600 or 1500
			o.insert_leg({ t = "fly", name = "Go around", x = leg.x + T.fx / n * far, y = leg.y + T.fy / n * far, z = leg.z, r = J.def.big and 1100 or 700, min_agl = 120, extra = true,
				bonus = "Clean go-around", done = "Runway's clear now. Turn back in, cleared to land." })
			return {}
		end,
		tick = done,
	}
	-- Weather builds ahead: round it, or straight through.
	EV.cell = {
		start = function()
			local leg, T = J.leg, J.T
			local dist = R.dist(T.x, T.y, leg.x, leg.y)
			if leg.t ~= "land" and leg.t ~= "orbit" or dist < 2200 then return nil end
			J.say("Co-pilot", "Storm cell building dead ahead. We can go around it, or take the bumps.")
			local ev = { left = 12 }
			J.ask("Fly around the storm", function()
				ev.took = true
				local side = rnd() < 0.5 and 1 or -1
				local nx, ny = (leg.x - T.x) / dist, (leg.y - T.y) / dist
				local off = math.min(1500, dist * 0.3)
				R.overtime(J.c, 35)
				J.bonus("Kept them out of the storm", 120)
				o.insert_leg({ t = "fly", name = "Around the storm", x = T.x + nx * dist * 0.5 - ny * off * side, y = T.y + ny * dist * 0.5 + nx * off * side, z = 0, r = 750, extra = true,
					bonus = "Kept them out of the storm", done = "You're clear of the weather. Back on course." })
			end, 12)
			return ev
		end,
		tick = function(ev, dt)
			if ev.took then return true end
			if not ev.inside then
				ev.left = ev.left - dt
				if ev.left > 0 then return false end
				ev.inside, ev.t = true, 0
				if host.settings.weather then W.weather(D.weather.storm, 4) end
				if J.def.kind == "plane" then W.chop(J.ac, 1) end
				J.rough = true
				J.say("Co-pilot", "Here it comes. Hold on.")
				return false
			end
			ev.t = ev.t + dt
			ev.flash = (ev.flash or 2) - dt
			if ev.flash <= 0 then ev.flash = 5 + rnd() * 6 W.lightning() end
			J.line = "Inside the storm. Keep it level"
			if ev.t < 26 then return false end
			local w = D.weather[J.c.weather]
			if host.settings.weather then W.weather(w, 12) end
			if J.def.kind == "plane" then W.chop(J.ac, w.chop) end
			J.rough = nil
			J.bonus("Flew through the storm", 180)
			J.say("Co-pilot", "And we're out. Everybody still got their lunch?")
			return true
		end,
		stop = function() J.rough = nil end,
	}
	-- Not enough left in the tanks for comfort.
	EV.fuel = {
		start = function()
			local leg, T = J.leg, J.T
			if leg.t ~= "land" then return nil end
			local left = R.dist(T.x, T.y, leg.x, leg.y)
			local f = R.nearest(D.fields, T.x, T.y, 1, function(v) return v.id ~= leg.place and v.id ~= J.c.start.id and not v.military and not J.def.big and R.dist(v.x, v.y, leg.x, leg.y) < left * 1.1 end)[1]
			if not f then return nil end
			J.say("Co-pilot", "We're burning more than planned. " .. f.name .. " has fuel, or we stretch it.")
			local ev = { left = 16 }
			J.ask("Stop at " .. f.name, function()
				ev.took = true
				R.overtime(J.c, 80)
				J.bonus("Safe fuel stop", 200)
				o.insert_leg({ t = "land", name = f.name, x = f.x, y = f.y, z = f.z, r = f.r, place = f.id, act = "fuel", extra = true })
			end, 16)
			return ev
		end,
		tick = function(ev, dt)
			return offer(ev, dt, function()
				J.score.comfort = math.max(0, J.score.comfort - 5)
				J.bonus("Made it on fumes", 80)
				J.say("Co-pilot", "Okay. Easy on the throttle, then.")
			end)
		end,
	}
	-- Passengers with ideas. Another sight on the way.
	EV.detour = {
		start = function()
			local leg, T = J.leg, J.T
			if leg.extra then return nil end
			local later = {}
			for i = J.leg_i, #J.c.legs do later[J.c.legs[i].place or ""] = true end
			local s = R.nearest(D.sights, T.x, T.y, 1, function(v) return not later[v.id] and R.dist(v.x, v.y, T.x, T.y) > 500 and R.dist(v.x, v.y, T.x, T.y) < 3500 end)[1]
			if not s then return nil end
			J.say(J.c.mode == "tour" and "Guest" or "Client", "Could we swing past " .. s.name .. "? I'd love to see it from up here.")
			local ev = { left = 14 }
			J.ask("Sure, let's take a look", function()
				ev.took = true
				R.overtime(J.c, 40)
				J.bonus("Scenic detour", 220)
				o.insert_leg({ t = "fly", name = s.name, x = s.x, y = s.y, z = s.z, r = J.def.kind == "heli" and 260 or 520, extra = true, bonus = "Scenic detour", from = "Client", done = "Oh, wow. Worth every dollar. Okay, carry on." })
			end, 14)
			return ev
		end,
		tick = function(ev, dt) return offer(ev, dt, function() J.say("Client", "Next time, then.") end) end,
	}
	-- Their meeting moved. Promise to be quick, and it pays if you are.
	EV.hurry = {
		start = function()
			if J.leg.t ~= "land" or J.deadline then return nil end
			J.say("Client", "They've moved the meeting up. Can you get me there faster?")
			local ev = { left = 12 }
			J.ask("Push it up", function()
				ev.took = true
				-- three quarters of what a normal flight would still need from here
				local need = R.dist(J.T.x, J.T.y, J.leg.x, J.leg.y) / (J.def.speed * 0.62) + 60
				J.deadline = { at = J.clock + math.max(45, need * 0.8), label = "Made the meeting", points = 300 }
				J.say("Client", "I'll remember this.")
			end, 12)
			return ev
		end,
		tick = function(ev, dt) return offer(ev, dt, function() J.say("Client", "Fine. I'll call them.") end) end,
	}
	-- Something heavy came loose.
	EV.shift = {
		start = function()
			if J.c.mode ~= "cargo" then return nil end
			J.say("Co-pilot", "A strap just let go. The load is sliding. Keep her level!")
			return { good = 0, left = 60 }
		end,
		tick = steady({ bank = 14, secs = 14, label = "Securing the load", line = "Hold it level", shout = "Too much bank. Level out", who = "Co-pilot", bonus = "Saved the load", points = 180,
			won = "Got it. Strapped down again.", lost = "Something broke back there. We'll hear about it." }),
	}
	-- A patrol plane with a better radar.
	EV.patrol = {
		start = function()
			if not J.leg.low then return nil end
			J.say("Fixer", "Coast Guard plane sweeping ahead. Stay under " .. host.alt(45) .. " till it's gone!")
			return { left = 24 }
		end,
		tick = function(ev, dt)
			ev.left = ev.left - dt
			local high = J.T.air and J.T.agl > 60
			if high then J.heat = J.heat + dt * 0.05 end
			J.line = high and "Patrol overhead. Get lower!" or "Patrol overhead. Stay low (" .. math.max(0, math.ceil(ev.left)) .. ")"
			if ev.left > 0 then return false end
			if J.busted then return true end
			J.bonus("Slipped the patrol", J.heat < 0.5 and 220 or 80)
			J.say("Fixer", "They're turning home. Nice and quiet.")
			return true
		end,
	}
	-- The drop is burned: a new strip, or straight into it.
	EV.drop = {
		start = function()
			local leg = J.leg
			if not leg.low then return nil end
			local to, r = alt_for(leg)
			if not to then return nil end
			J.say("Fixer", "Cops are sniffing around " .. leg.name .. ". I can move the drop to " .. to.name .. ".")
			local ev = { left = 14 }
			J.ask("Move it to " .. to.name, function()
				ev.took = true
				send(leg, to, r)
				J.bonus("Moved the drop", 150)
			end, 14)
			return ev
		end,
		tick = function(ev, dt)
			return offer(ev, dt, function()
				J.heat = math.min(0.9, J.heat + 0.3)
				J.bonus("Kept your nerve", 200)
				J.say("Fixer", "Your funeral. Go in low and get out fast.")
			end)
		end,
	}
	-- Medevac, with the patient aboard.
	local function patient() return J.c.patient and J.leg_i >= #J.c.legs end
	EV.worse = {
		ready = patient,
		start = function()
			J.say("Medic", "He's crashing! Hold it steady so I can work on him!")
			return { good = 0, left = 55 }
		end,
		tick = steady({ bank = 16, secs = 12, label = "Medic working", line = "Hold it steady", shout = "Too rough. Steady!", who = "Medic", bonus = "Kept him with us", points = 260,
			won = "He's back! Heart's going. Now get us there.", lost = "I've got him, just about. Hurry!" }),
	}
	EV.full = {
		ready = patient,
		start = function()
			local leg = J.leg
			local to = R.nearest(D.hospitals, J.T.x, J.T.y, 1, function(h) return h.id ~= leg.place end)[1]
			if not to or leg.t ~= "land" then return nil end
			J.say("Dispatch", leg.name .. " is full. " .. to.name .. " will take him.")
			send(leg, to, 130)
			J.bonus("Rerouted in flight", 150)
			return {}
		end,
		tick = done,
	}
	-- Storm recon.
	EV.strike = {
		start = function()
			W.lightning()
			J.score.comfort = math.max(0, J.score.comfort - 2)
			J.blind = 9
			J.say("Co-pilot", "Lightning strike! Instruments are out. Fly by the window!")
			return { left = 9 }
		end,
		tick = function(ev, dt)
			ev.left = ev.left - dt
			J.blind = ev.left
			if ev.left > 0 then return false end
			J.blind = nil
			J.bonus("Flew it blind", 140)
			J.say("Co-pilot", "Screens are back. That'll make a story.")
			return true
		end,
		stop = function() J.blind = nil end,
	}
	EV.resample = {
		ready = function() return J.leg_i > 1 end,
		start = function()
			local prev = J.c.legs[J.leg_i - 1]
			if not prev or prev.t ~= "fly" or J.leg.t ~= "fly" then return nil end
			J.say("Dispatch", "That last reading makes no sense. Can you take it again?")
			local ev = { left = 12 }
			J.ask("Go back for it", function()
				ev.took = true
				R.overtime(J.c, 45)
				J.bonus("Second reading", 200)
				local leg = {}
				for k, v in pairs(prev) do leg[k] = v end
				leg.extra, leg.bonus = true, "Second reading"
				o.insert_leg(leg)
			end, 12)
			return ev
		end,
		tick = function(ev, dt) return offer(ev, dt, function() J.say("Dispatch", "Fine. We'll mark it as a guess.") end) end,
	}
end

return X
