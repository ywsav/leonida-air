--!nonstrict
-- Copyright (c) 2026 ywsav. All rights reserved. Not open source, do not reuse or re-upload: see LICENSE.txt.
-- The people waiting for you. They are at the aircraft before you are: standing beside it, or already in their seats.
-- Nobody is added on top of the four-person limit, and boarding takes over whoever is there.
local W = require("FlightWorld")
local Scenes = require("FlightScenes")
local P = {}

local function client_line(c, inside)
	local l = c.client
	if c.mode == "tour" then return { "Guest", "There's our pilot! Hi! We're so ready for this!" }, "Your guests are waiting" end
	return { l.label, l.hello }, inside and l.label .. " is aboard" or l.family and "The family is boarding" or l.label .. " is boarding"
end

function P.begin(J)
	local c = J.c
	if J.party or J.no_party or not J.ac or c.mode ~= "vip" and c.mode ~= "charter" and c.mode ~= "tour" then return end
	local r = J.rnd()
	local inside = c.mode == "vip" and r < 0.45 or c.mode == "charter" and not c.client.family and r < 0.25
	-- nobody can be sitting inside already when there is nowhere to sit
	if inside and W.seats(J.ac) - 1 < c.pax then inside = false end
	if not inside and r > 0.85 then return end -- now and then they are still on their way
	local say, wait = client_line(c, inside)
	local p = { v = J.ac, inside = inside, people = {}, todo = {}, requests = {}, scene = { id = inside and "aboard" or "waiting", say = say, wait = wait }, t = 0 }
	local riders = math.min(4, math.max(1, c.pax))
	for i = 1, riders do
		local role = c.mode == "tour" and "tourist" or c.client.family and "family" or i == 2 and c.client.guard and "guard" or "vip"
		table.insert(p.todo, { rider = true, role = role, n = i, dist = 4 + (i % 2), lane = (i - (riders + 1) / 2) * 1.6 })
	end
	-- somebody to see them off. Not when they are seated already: whoever is outside then looks forgotten.
	if riders < 4 and c.mode ~= "tour" and not inside then
		table.insert(p.todo, { role = c.mode == "vip" and "assistant" or "valet", n = riders + 1, dist = 7, lane = riders * 0.8 + 1.2 })
	end
	for _, g in ipairs(p.todo) do g.pace, g.delay, g.side, g.t, g.still, g.tries = g.role == "family" and g.n == 3 and 0.8 or 1, (g.n - 1) * 0.9, 1, 0, 0, 0 end
	J.party = p
	vise.log("flight_deck: clients " .. p.scene.id .. " (" .. (c.client and c.client.id or c.mode) .. ")")
end

-- True once everybody is where they should be.
function P.tick(J, dt)
	local p = J.party
	if not p then return true end
	if J.ac ~= p.v or not W.valid(p.v) then P.stop(J) return true end
	if J.settle then return false end -- the aircraft is still being set down
	p.t = p.t + dt
	local g = table.remove(p.todo, 1)
	if g then
		local side, door = Scenes.door(J.def, g.side)
		local x, y, z, h = Scenes.place(p.v, J.def.size, g.dist, side, g.lane + door, J.def.big)
		if not x and g.rider and W.seats(p.v) > 1 then
			-- nowhere to stand on this roof: they are already sitting inside
			x, y, z = W.pos(p.v)
			if x then z, h, g.aboard = z + 3, W.heading(p.v), true end
		end
		if x then
			table.insert(p.people, g)
			table.insert(p.requests, W.spawn("ped", Scenes.models(J, g), x, y, z + 1, h, function(ped)
				g.done = true
				if not ped then return end
				if J.party ~= p or not W.valid(p.v) then W.delete(ped, "ped") return end
				g.ped = ped
				W.guest(ped)
			end))
		end
		return false
	end
	p.wait = (p.wait or 0) - dt
	if p.wait > 0 then return p.ready == true end
	p.wait = 0.4
	local ready, used = true, {}
	local driver = W.driver(p.v)
	for _, q in ipairs(p.people) do
		if not q.done then ready = false
		elseif (p.inside or q.aboard) and q.rider and q.ped and W.valid(q.ped) then
			if not W.sitting(q.ped, p.v) or driver == q.ped then
				ready = false
				-- the back seats first: the front one is for your partner
				local n = math.min(W.seats(p.v), 5)
				local seat = nil
				for i = n > 1 and 1 or 0, n - 1 do
					if not seat and not used[i] and W.seat_free(p.v, i) then seat = i end
				end
				if seat then used[seat] = true q.seat = seat W.seat(q.ped, p.v, seat)
				else q.tries = q.tries + 1 end
				q.tries = q.tries + 1
				if q.tries > 6 then ready = true end
			end
		end
	end
	p.ready = ready
	return ready
end

-- Boarding takes them over. seats: the free ones, front first. True when there was somebody.
function P.board(J, d, seats)
	local p = J.party
	if not p then return false end
	if p.v ~= d.v then P.stop(J) return false end
	J.party = nil
	for _, q in ipairs(p.requests) do W.drop(q) end
	local n = 0
	d.scene, d.todo, d.longest = p.scene, {}, 0
	for _, g in ipairs(p.people) do
		if g.ped and W.valid(g.ped) then
			if g.rider then
				n = n + 1
				if W.sitting(g.ped, d.v) then g.delay = 0
				else
					g.seat = table.remove(seats, 1)
					d.longest = math.max(d.longest, g.delay + (g.dist + 4) / 1.2 + 6)
				end
			end
			table.insert(d.people, g)
		end
	end
	if n == 0 then
		-- nobody made it here: hand back what there is and let them walk up instead
		for _, g in ipairs(d.people) do W.delete(g.ped, "ped") end
		d.people, d.scene = {}, nil
		return false
	end
	return true
end

function P.stop(J)
	local p = J.party
	if not p then return end
	J.party = nil
	for _, q in ipairs(p.requests) do W.drop(q) end
	for _, g in ipairs(p.people) do
		if g.ped and W.valid(g.ped) then
			if W.sitting(g.ped, p.v) then W.leave(g.ped, p.v) else W.wander(g.ped) end
		end
		W.release(g.ped)
	end
end

return P
