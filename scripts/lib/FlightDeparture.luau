--!nonstrict
-- One clock and one manifest for every departure, including pickups.
local W = require("FlightWorld")
local D = require("FlightData")
local A = {}

-- Role at the stand, loading time, checklist and clearance.
local plans = {
	airline = { "crew", 8, "Cabin secure. Doors to automatic.", "Cleared for takeoff. Safe flight." },
	vip = { "pad", 4, "Cabin secure. Rotor area clear.", "Pad clear. Lift when ready." },
	charter = { "ground", 4, "Client aboard. Baggage secured.", "Cleared for departure." },
	escort = { "military", 2, "Radio check. Escort frequency set.", "Scramble. Join your assigned unit." },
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
	local d = J.departure
	if not d then return end
	J.departure = nil
	clear(d)
	for _, g in ipairs(d.people) do if g.ped then W.delete(g.ped, "ped") end end
	J.bar = nil
end

local function manifest(J, d, me)
	local c, v = J.c, d.v
	local x, y, z = W.pos(v)
	if not x then return false end
	local h = W.heading(v)
	local rx, ry = math.cos(h), math.sin(h)
	local seats = {}
	for i = 0, math.min(W.seats(v), 5) - 1 do
		if W.seat_free(v, i) then table.insert(seats, i) end
	end
	if J.ride then
		d.seat = table.remove(seats, 1)
		if not d.seat then return false end
		if not d.skip then W.approach(me, v, math.max(4, J.def.size * 0.4)) end
	end
	J.crew.reserve(d, v, seats)
	if d.skip then return true end
	local limit = J.ride and 3 or 4
	local function add(role, rider)
		if #d.people >= limit then return end
		local seat = rider and table.remove(seats, 1) or nil
		local i = #d.people + 1
		local off, side = J.def.size * 0.65 + 4 + i, (i - 2.5) * 1.6
		local px, py = x + rx * off - ry * side, y + ry * off + rx * side
		local gz = W.ground(px, py, z + 5)
		if not gz or math.abs(gz - z) > (J.def.big and 10 or 4) then return end
		local g = { seat = seat, rider = rider, delay = i <= 2 and 0 or 1.2 }
		table.insert(d.people, g)
		local pool = D.people[role]
		local first = (i - 1) % #pool + 1
		local models = {pool[first]}
		for k, model in ipairs(pool) do if k ~= first then table.insert(models, model) end end
		local q = W.spawn("ped", models, px, py, gz + 1, h + math.pi / 2, function(p)
			g.done = true
			if not p then return end
			if J.departure ~= d or not W.valid(v) or not W.valid(p) then W.delete(p, "ped") return end
			g.ped = p
			W.calm(p)
			if not rider then W.approach(p, v, math.max(3, J.def.size * 0.5)) end
		end)
		table.insert(d.requests, q)
	end
	local m = c.mode
	if d.pickup then
		add("tourist", true)
		add("emt", false)
	elseif m == "vip" or m == "charter" then
		add("vip", true)
		add("guard", c.pax >= 2)
		if c.pax > 2 then add("vip", true) end
		add(d.plan[1], false)
	else
		add(d.plan[1], false)
		for i = 1, math.min(3, c.pax) do add("tourist", true) end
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
	local load = c.low and "Unmarked freight" or c.mode == "cargo" and "Freight" or
		c.patient and (pickup and "One patient" or "Medical response") or
		c.escort and ("Escort / " .. c.escort) or c.mode == "storm" and "Sensor package" or (c.pax .. " passengers")
	d.brief = { "From  " .. (pickup and J.leg.name or c.start.name), "To  " .. (dest.dest or dest).name,
		D.weather[c.weather].label .. "   /   " .. load,
		c.ticket and ("Ticket  $" .. c.ticket) or ("Base pay  $" .. math.floor(c.pay * J.pay + 0.5)) }
	stage(J, d, "brief", J.ride and "Boarding at the gate" or c.escort and "Mission briefing" or "Departure briefing")
	J.ask("Skip departure", function() d.skip = true end)
end

local function seated(p, v, seat, force)
	if W.sitting(p, v) then return true end
	if force and W.seat(p, v, seat) then return W.sitting(p, v) end
	return false
end
local function board(J, d, me, force)
	local ready = true
	if J.ride and not seated(me, d.v, d.seat, force) then
		if not d.entered and not force and W.seat_free(d.v, d.seat) then
			d.entered = true
			W.enter(me, d.v, d.seat)
		end
		ready = false
	end
	if not J.crew.board(d, d.v, force) then ready = false end
	for _, g in ipairs(d.people) do
		if g.rider and not g.seat and not g.sent and d.t >= g.delay and W.valid(g.ped) then
			-- Some large aircraft expose no usable cabin. Walk each group to the aircraft.
			g.sent = true
			W.approach(g.ped, d.v, math.max(3, J.def.size * 0.3))
		end
		if g.seat then
			if not g.done then ready = false
			elseif g.ped and W.valid(g.ped) and not W.ped_dead(g.ped) then
				if not seated(g.ped, d.v, g.seat, force) then
					ready = false
					if not force and not g.sent and d.t >= g.delay and W.seat_free(d.v, g.seat) then
						g.sent = true
						W.enter(g.ped, d.v, g.seat)
					end
				end
			end
		end
	end
	return ready
end
local function checks(J, d)
	clear(d)
	for _, g in ipairs(d.people) do
		if g.ped then
			if g.seat and W.valid(g.ped) and W.sitting(g.ped, d.v) then
				-- Hand seated cabin passengers back to the game. Keep a weak handle for deboarding.
				if not J.ride then table.insert(J.guests, {ped = g.ped, seat = g.seat}) end
				W.release(g.ped)
			elseif not g.rider and W.valid(g.ped) then
				W.wander(g.ped)
				W.release(g.ped)
			else
				W.delete(g.ped, "ped")
			end
			g.ped = nil
		end
	end
	W.shut(d.v)
	W.engine(d.v, true)
	stage(J, d, "checks", J.c.mode == "storm" and "Sensors and engine check" or "Doors and engine check")
	if not d.skip then J.say(J.ride and "Cabin crew" or "Ground", d.plan[3]) end
end
local function launch(J, d)
	J.crew.last_call(d.v)
	J.action, J.departure, J.bar = nil, nil, nil
	d.after()
end

-- Called on the slow job tick. The elapsed deadline never resets when the aircraft moves.
function A.tick(J, dt, me)
	local d, c = J.departure, J.c
	local v = d.v
	d.t, d.elapsed = d.t + dt, d.elapsed + dt
	if d.elapsed > 32 then J.fail("Departure timed out. Park before boarding.", true) return end
	if not W.valid(v) or not W.driveable(v) or W.dead(v) then J.fail("Aircraft unavailable.", true) return end
	if J.ride then
		if not W.valid(J.ride.pilot) or W.driver(v) ~= J.ride.pilot then J.fail("The pilot is unavailable.", true) return end
	elseif W.driver(v) ~= me then J.fail("You left the controls during boarding.", true) return end
	local boarded = d.step == "checks" or d.step == "clearance" or d.step == "takeoff"
	if J.ride and boarded and not W.sitting(me, v) then J.fail("You left your seat.", true) return end
	if W.speed(v) > 2.5 or W.in_air(v) then
		if not J.ride and (d.step == "clearance" or d.step == "takeoff") then launch(J, d) return end
		if not boarded then J.line = "Stop for boarding" return end
	end
	if d.step == "brief" then
		if not d.skip and d.t < (d.fast and 1.2 or 3.5) then return end
		if not d.skip or J.ride then
			if not manifest(J, d, me) then J.fail("No safe boarding position.", true) return end
		end
		stage(J, d, "walk", J.ride and "Walk to the aircraft" or c.escort and "Meet the ground crew" or "Crew approaching")
	end
	if d.step == "walk" then
		if not d.skip and d.t < (d.fast and 1 or 2.8) then return end
		stage(J, d, "boarding", c.low and "Load quietly" or c.mode == "cargo" and "Loading freight" or
			d.pickup and "Loading the casualty" or c.escort and "Scramble preparations" or
			c.patient and "Medical kit aboard" or c.mode == "storm" and "Fitting sensors" or "Boarding")
	end
	if d.step == "boarding" then
		local force = d.skip or d.t >= 13
		local ready = board(J, d, me, force)
		local progress = math.min(ready and 1 or 0.95, d.t / d.plan[2])
		J.bar = { progress, c.pax > 0 and (math.floor(c.pax * progress) .. " / " .. c.pax .. " aboard") or J.line }
		if not force and (not ready or d.t < d.plan[2]) then return end
		if J.ride and not W.sitting(me, v) then
			if d.t >= 14 or d.seatRetry then J.fail("Could not confirm your seat.", true)
			else d.seatRetry = true end
			return
		end
		checks(J, d)
	elseif d.step == "checks" and d.t >= (d.fast and 0.8 or 2.2) then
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
