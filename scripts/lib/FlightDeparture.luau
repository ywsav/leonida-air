--!nonstrict
-- Copyright (c) 2026 ywsav. All rights reserved. Not open source, do not reuse or re-upload: see LICENSE.txt.
-- One clock and one manifest for every departure, including pickups.
local W = require("FlightWorld")
local D = require("FlightData")
local Boarding = require("FlightBoarding")
local Scenes = require("FlightScenes")
local Party = require("FlightParty")
local Situations = require("FlightSituations")
local Goods = require("FlightGoods")
local Crowd = require("FlightCrowd")
local A = {}

-- Role at the stand, loading time, checklist and clearance.
local plans = {
	airline = { "crew", 8, "Cabin secure. Doors to automatic.", "Cleared for takeoff. Safe flight." },
	vip = { "pad", 4, "Cabin secure. Rotor area clear.", "Pad clear. Lift when ready." },
	charter = { "ground", 4, "Client aboard. Baggage secured.", "Cleared for departure." },
	escort = { "military", 2, "Radio check. Escort frequency set.", "Scramble. Join your assigned unit." },
	strike = { "military", 2, "Weapons are hot. Overlord has the targets on your map.", "Cleared for takeoff. Make it count." },
	sky = { "military", 2, "Weapons are hot. Radio check, Overlord is listening.", "Cleared for takeoff. Good hunting." },
	cargo = { "ground", 6, "Load secured. Check trim.", "Freight cleared for departure." },
	low = { "ground", 2, "Hatch shut. Keep it quiet.", "Strip clear. Stay low." },
	medevac = { "emt", 1.4, "Kit secure. Rotor area clear.", "Priority departure. Lift now." },
	storm = { "ground", 3, "Instruments and sensors checked.", "Cleared out. Watch the storm front." },
	tour = { "pad", 4, "Belts fastened. Instruments checked.", "Tour cleared to lift." },
	passenger = { "crew", 6, "Cabin secure. Doors to automatic.", "Cleared for takeoff." },
}
local function stage(J, d, step, line)
	d.step, d.t, J.line, J.bar = step, 0, line, nil
	vise.log("flight_deck: step departure " .. J.c.mode .. " " .. step)
end

local function clear(d)
	for _, q in ipairs(d.requests) do W.drop(q) end
	d.requests = {}
end
function A.stop(J)
	Crowd.clear()
	local d = J.departure
	if not d then return end
	J.departure = nil
	clear(d)
	for _, g in ipairs(d.people) do if g.ped then W.delete(g.ped, "ped") end end
	J.bar = nil
end

-- A VIP never travels alone: a bodyguard takes a back seat, unless your partner is along to do that job.
local function bodyguard(J, d, seats)
	if J.c.mode ~= "vip" or d.pickup or d.mate or #seats == 0 then return end
	for _, g in ipairs(d.people) do if g.role == "guard" and g.rider then return end end
	d.todo, d.longest = d.todo or {}, math.max(d.longest or 0, 12)
	local g = { rider = true, role = "guard", dist = 6, pace = 1.4, delay = 0.8, side = 1, lane = -2.4, n = 8, t = 0, still = 0, tries = 0, seat = table.remove(seats) }
	table.insert(d.people, g)
	table.insert(d.todo, g)
	vise.log("flight_deck: bodyguard takes seat " .. g.seat)
end

local function manifest(J, d, me)
	local c, v = J.c, d.v
	local x, y, z = W.pos(v)
	if not x then return false end
	local h = W.heading(v)
	local rx, ry = math.cos(h), math.sin(h)
	local seats = {}
	for i = 0, math.min(W.seats(v), c.patient and 8 or 5) - 1 do
		if W.seat_free(v, i) then table.insert(seats, i) end
	end
	if J.ride then
		d.seat = table.remove(seats, 1)
		if not d.seat then return false end
		if not d.skip then W.approach(me, v, math.max(4, J.def.size * 0.4)) end
	end
	J.crew.reserve(d, v, seats)
	if not d.pickup and Party.board(J, d, seats) then bodyguard(J, d, seats) return true end
	if d.skip then return true end
	-- a late passenger needs a place of their own
	local limit = (J.ride or d.story and d.story.s.id == "late") and 3 or 4
	local job = c.low and "low" or c.mode
	J.last_scene = J.last_scene or {}
	local key = d.pickup and "pickup" or job
	local scene = Scenes.pick({ job = job, pickup = d.pickup, hurt = c.casualties, pax = c.pax, story = d.story and d.story.s.id, last = J.last_scene[key], family = c.client and c.client.family }, J.rnd)
	if scene then
		J.last_scene[key] = scene.id
		vise.log("flight_deck: scene " .. scene.id)
		Scenes.cast(J, d, scene, seats, limit)
	end
	bodyguard(J, d, seats)
	-- Escorts: one of the unit flies along, after your partner has a seat.
	if c.mode == "escort" and J.wingman(d.mate ~= nil) and #seats > 0 then
		d.todo, d.longest = d.todo or {}, math.max(d.longest or 0, 12)
		local g = { rider = true, wingman = true, role = "military", dist = 9, pace = 2, delay = 0, side = -1, lane = 2, n = 9, t = 0, still = 0, tries = 0, seat = table.remove(seats, 1) }
		table.insert(d.people, g)
		table.insert(d.todo, 1, g)
		vise.log("flight_deck: escort crew member takes seat " .. g.seat)
	end
	return true
end

function A.begin(J, after, pickup)
	local c = J.c
	local plan = plans[c.low and "low" or c.mode]
	local d = { v = J.ride and J.ride.jet or J.ac, plan = plan, people = {}, requests = {},
		after = after, pickup = pickup, elapsed = 0, fast = c.patient or c.low }
	J.departure, J.phase, J.t, J.marker, J.flash = d, "load", 0, nil, nil
	local dest = c.legs[(J.leg_i or 0) + 1] or c.legs[1]
	local load = c.load and not pickup and c.load.label or c.low and "Unmarked freight" or c.mode == "cargo" and "Freight" or
		c.patient and (pickup and (c.casualties == 1 and "One patient" or (c.casualties or 1) .. " patients") or "Medical response") or
		c.sky and "Sky Dominion" or c.strike and c.strike.targets .. (c.strike.targets == 1 and " target" or " targets") or c.escort and ("Escort / " .. c.escort) or c.mode == "storm" and "Sensor package" or (c.pax .. " passengers")
	d.brief = { "From  " .. (pickup and J.leg.name or c.start.name), "To  " .. (dest.dest or dest).name,
		D.weather[c.weather].label .. ", wind " .. math.floor(D.weather[c.weather].wind * 1.94 + 0.5) .. " kt",
		load .. (c.load and (c.mode == "cargo" or c.mode == "escort") and "   /   " .. Goods.RISK[c.load.risk] or ""),
		c.ticket and ("Ticket  $" .. c.ticket) or ("Base pay  $" .. math.floor(c.pay * J.pay + 0.5)) }
	stage(J, d, "brief", J.ride and "Boarding at the gate" or c.escort and "Mission briefing" or "Departure briefing")
	function d.offer_skip() J.ask("Skip departure", function() d.skip = true end) end
	if not J.ride and not pickup then Boarding.plan(d, c.mode, J.rnd, J.level(), J.last_story) end
	d.offer_skip()
	if c.load and c.load.line and not pickup then J.say(c.low and "Fixer" or c.mode == "escort" and "Command" or c.patient and "Dispatch" or "Loadmaster", c.load.line) end
	-- anything that isn't an ambulance has a reason to be here
	if c.patient and not pickup and J.def then
		local key
		for k, a in pairs(D.aircraft) do if a == J.def then key = k end end
		if key == "cargobob" then J.say("Dispatch", (c.casualties or 1) >= 3 and "Too many for one air ambulance, so the Guard is lending us something bigger." or "Both air ambulances are out. The Guard is lending us theirs.")
		elseif key ~= "polmav" then J.say("Dispatch", "Both air ambulances are out on calls. You're cleared to use this one. The medic brings the gear.") end
	end
end

local function seated(p, v, seat, force)
	if W.sitting(p, v) then return true end
	if force and W.seat(p, v, seat) then return W.sitting(p, v) end
	return false
end
local function board(J, d, me, force, dt)
	local ready = true
	if J.ride and not seated(me, d.v, d.seat, force) then
		if not d.entered and not force and W.seat_free(d.v, d.seat) then
			d.entered = true
			W.enter(me, d.v, d.seat)
		end
		ready = false
	end
	if not J.crew.board(d, d.v, force) then ready = false end
	if #(d.todo or {}) > 0 then ready = false end
	for _, g in ipairs(d.people) do
		if g.late then
			-- the runner from a boarding story looks after themselves
		elseif not Scenes.move(J, d, g, dt or 0, force) then ready = false end
	end
	return ready
end
local function checks(J, d)
	local c = J.c
	clear(d)
	for _, g in ipairs(d.people) do
		if g.ped then
			if g.seat and W.valid(g.ped) and W.sitting(g.ped, d.v) then
				-- Passengers stay ours until they get out. Handed back to the game, one can slide over and take the controls.
				if J.ride then W.release(g.ped)
				else
					W.show(g.ped)
					W.calm(g.ped)
					W.keep(g.ped)
					table.insert(J.guests, { ped = g.ped, seat = g.seat, hurt = g.hurt or g.dizzy, dizzy = g.dizzy, blood = g.blood })
				Scenes.still_hurt(g)
				if c.patient then vise.log(string.format("flight_deck: %s in seat %d%s", g.role, g.seat, g.blood and (W.bloody(g.ped) and ", bleeding" or ", no blood on them") or "")) end
				end
			elseif not g.rider and W.valid(g.ped) then
				W.wander(g.ped)
				W.release(g.ped)
			elseif W.valid(g.ped) then
				if g.seat and not d.skip then
					-- did not make it in time: they walk off instead of vanishing in front of you
					W.wander(g.ped)
					W.release(g.ped)
				else Scenes.stow(J, g) end
			end
			g.ped = nil
		end
	end
	W.shut(d.v)
	-- the big jets start up once everybody is clear of the engines
	d.cold = Crowd.busy()
	if not d.cold then W.engine(d.v, true) end
	stage(J, d, "checks", J.c.mode == "storm" and "Sensors and engine check" or "Doors and engine check")
	if not d.skip then
		J.say(J.ride and "Cabin crew" or "Ground", d.plan[3])
		Boarding.greet(J, d)
	end
end
local function launch(J, d)
	if d.cold and W.valid(d.v) then W.engine(d.v, true) end
	J.crew.last_call(d.v)
	J.action, J.departure, J.bar = nil, nil, nil
	for _, g in ipairs(d.people) do
		if g.extra and g.ped then
			if W.valid(g.ped) then W.wander(g.ped) end
			W.release(g.ped)
			g.ped = nil
		end
	end
	d.after()
	Boarding.apply(J, d)
	if not d.pickup and not J.ride then Situations.apply(J) end
end

-- Called on the slow job tick. The elapsed deadline never resets when the aircraft moves.
function A.tick(J, dt, me)
	local d, c = J.departure, J.c
	local v = d.v
	d.t, d.elapsed = d.t + dt, d.elapsed + dt
	if d.elapsed > 32 + (d.extra or 0) + math.max(0, math.min(d.longest or 0, 24) - 10) then J.fail("Departure timed out. Park before boarding.", true) return end
	if not W.valid(v) or not W.driveable(v) or W.dead(v) then
		vise.log(string.format("flight_deck: aircraft lost before take-off: there %s, wrecked %s, body %.2f", tostring(W.valid(v)), tostring(W.valid(v) and W.dead(v)), W.valid(v) and W.body_health(v) or -1))
		J.fail("Your aircraft was damaged before take-off.", true)
		return
	end
	if J.ride then
		if not W.valid(J.ride.pilot) or W.driver(v) ~= J.ride.pilot then J.fail("The pilot is unavailable.", true) return end
	elseif W.driver(v) ~= me then J.fail("You left the controls during boarding.", true) return end
	local boarded = d.step == "checks" or d.step == "clearance" or d.step == "takeoff"
	if J.ride and boarded and not W.sitting(me, v) then J.fail("You left your seat.", true) return end
	if W.speed(v) > 2.5 or W.in_air(v) then
		if not J.ride and (d.step == "clearance" or d.step == "takeoff") then launch(J, d) return end
		if d.delay and d.step == "checks" and W.in_air(v) and not J.ride then
			-- off without waiting for the answer
			table.insert(J.sit.bonus, { "Left without clearance", -100 })
			J.say("Tower", "You were not cleared for that!")
			launch(J, d)
			return
		end
		if not boarded then J.line = "Stop for boarding" return end
	end
	if d.todo and #d.todo > 0 and not d.skip then Scenes.arrive(J, d) end
	if d.step ~= "brief" and not boarded then Scenes.speak(J, d, dt) end
	if d.step == "brief" then
		if not Scenes.learn(J, d, dt) then return end
		if not d.skip and d.t < (d.fast and 1.2 or 3.5) then return end
		if not d.skip or J.ride or J.party then
			if not manifest(J, d, me) then J.fail("No safe boarding position.", true) return end
		end
		Crowd.start(J, d)
		stage(J, d, "walk", J.ride and "Walk to the aircraft" or c.escort and "Meet the ground crew" or "Crew approaching")
	end
	if d.step == "walk" then
		if not d.skip and d.t < (d.fast and 1 or 2.8) then return end
		stage(J, d, "boarding", c.low and "Load quietly" or c.mode == "cargo" and "Loading freight" or
			d.pickup and "Loading the casualty" or c.escort and "Scramble preparations" or
			c.patient and "Medical kit aboard" or c.mode == "storm" and "Fitting sensors" or "Boarding")
	end
	if d.step == "boarding" then
		local held = Boarding.tick(J, d, dt)
		if d.scene and d.scene.wait and not held then J.line = d.scene.wait end
		local force = d.skip or d.t >= math.max(d.fast and 6 or 13, math.min(d.longest or 0, 24))
		local ready = board(J, d, me, force, dt)
		local progress = math.min(ready and 1 or 0.95, d.t / math.max(d.plan[2], ready and 0 or (d.longest or 0)))
		J.bar = { progress, c.pax > 0 and (math.floor(c.pax * progress) .. " / " .. c.pax .. " aboard") or J.line }
		if held and not d.skip then return end
		-- Somebody put straight into a seat only counts as seated a moment later. Wait for it, or they are sent home.
		if force and not ready then
			d.forced = (d.forced or 0) + dt
			if d.forced < 0.7 then return end
		end
		if not force and (not ready or d.t < d.plan[2]) then return end
		-- a big airliner holds the door for whoever is on the way
		if not d.skip and Crowd.waiting(d.t) then
			if not d.held_door then d.held_door, d.extra = true, (d.extra or 0) + Crowd.PATIENCE + 14 end
			J.line = "Waiting for the last passengers"
			return
		end
		if J.ride and not W.sitting(me, v) then
			d.seatRetry = (d.seatRetry or 0) + 1
			if d.seatRetry > 4 then J.fail("Could not confirm your seat.", true) end
			return
		end
		checks(J, d)
	elseif d.step == "checks" and d.cold then
		J.line = "Waiting for people to clear the engines"
		if not Crowd.busy() or d.t > 5 then
			d.cold, d.t = nil, 0
			W.engine(d.v, true)
		end
	elseif d.step == "checks" and d.t >= (d.fast and 0.8 or 2.2) then
		if Situations.ground(J, d, dt) then return end
		stage(J, d, "clearance", c.low and "Strip clear" or "Departure clearance")
		J.say(c.low and "Fixer" or "Tower", d.plan[4])
	elseif d.step == "clearance" and d.t >= (d.fast and 0.8 or 2.1) then
		stage(J, d, "takeoff", J.def.kind == "heli" and "Cleared to lift" or "Cleared for takeoff")
		if J.ride then J.say("Captain", "Cabin crew, take your seats for takeoff.") end
	elseif d.step == "takeoff" and d.t >= (d.fast and 0.6 or 1.6) then
		launch(J, d)
		return
	end
	if d.skip then launch(J, d) end
end
return A
