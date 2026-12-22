--!nonstrict
-- Copyright (c) 2026 ywsav. All rights reserved. Not open source, do not reuse or re-upload: see LICENSE.txt.
-- Leonida Air: flying together. The other lead takes the front seat, wears the uniform and speaks the co-pilot's lines.
-- They belong to the story: this mod never owns, freezes, hands back or deletes them. It only seats, moves and dresses them.
local W = require("FlightWorld")
local NEAR = 40
local LINES = {
	"Belt's on. You fly, I'll complain.",
	"Try not to scratch this one.",
	"I got the radio. Eyes on the runway.",
	"Look at us. Almost respectable.",
	"All set over here. Let's go make some money.",
}

return function(host, J)
	local C = {}
	local set = host.settings
	local contract, after, told, spoke, chat = false, nil, false, false, 0

	-- The other lead, if they are here with you. Nil when flying together is off.
	function C.near(range)
		if not set.crew then return nil end
		local p = W.partner()
		if not p or W.ped_dead(p) then return nil end
		local x, y, z = W.pos(W.player())
		local px, py, pz = W.pos(p)
		if not x or not px or (x - px) ^ 2 + (y - py) ^ 2 + (z - pz) ^ 2 > (range or NEAR) ^ 2 then return nil end
		return p
	end
	function C.name(p) return W.male(p) and "Jason" or "Lucia" end
	-- Who says a line: the co-pilot's go to your partner when they are aboard.
	function C.voice(who)
		if who ~= "Co-pilot" or not set.crew or not J.ac then return who end
		local p = W.partner()
		if p and W.sitting(p, J.ac) then return C.name(p) end
		return who
	end

	local function free_seat(v)
		for i = 0, math.min(W.seats(v), 6) - 1 do if W.seat_free(v, i) then return i end end
		return nil
	end
	-- Takes their seat out of the free list before anyone else is given one.
	function C.reserve(d, v, seats)
		local p = C.near()
		if not p then return end
		if W.sitting(p, v) then d.mate = { ped = p } return end
		local seat = table.remove(seats, 1)
		if seat then d.mate = { ped = p, seat = seat }
		elseif not J.def.big and J.def.kind == "plane" and (J.c.sky or J.c.strike or J.c.escort == "plane") then
			-- one seat only: they take a jet of their own and join in the air
			J.wing_mate = C.name(p)
			host.say(C.name(p), "One seat? Fine. I'll take the other jet. See you up there.")
		elseif not told then
			told = true
			host.say(C.name(p), "No seat for me in that one. Come back in one piece.")
		end
	end
	-- One step of boarding. True when nobody has to wait for them.
	function C.board(d, v, force)
		local m = d.mate
		if not m then return true end
		local p = m.ped
		if not W.valid(p) or p == W.player() or W.ped_dead(p) then d.mate = nil return true end
		if W.sitting(p, v) then
			C.aboard = v
			if not spoke and not d.skip then
				spoke = true
				chat = chat % #LINES + 1
				host.say(C.name(p), LINES[chat])
			end
			return true
		end
		if force then
			if m.seat and W.seat_free(v, m.seat) then W.seat(p, v, m.seat) return false end
			return true
		end
		if not m.sent and m.seat and W.seat_free(v, m.seat) then
			m.sent = true
			C.aboard = v -- they may finish climbing in after a cancel
			W.enter(p, v, m.seat)
		end
		return false
	end
	-- Leaving now: nobody who came along is left on the apron.
	function C.last_call(v)
		local p = C.near()
		if not p then return end
		local seat = not W.sitting(p, v) and free_seat(v)
		if seat then W.seat(p, v, seat) end
		if seat or W.sitting(p, v) then C.aboard = v end
	end
	-- Up on the roof with you. spots: { x, y, z } around the aircraft.
	function C.lift(p, v, spot)
		if not p or not W.valid(p) or p == W.player() or W.ped_dead(p) or W.vehicle_of(p) then return end
		if spot then W.place(p, spot.x, spot.y, spot.z) return end
		local seat = free_seat(v)
		if seat then W.seat(p, v, seat) end
	end
	-- You swapped to the one beside you in the air: whoever holds the controls keeps it flying.
	function C.keep_flying(me)
		local v = J.ac
		if not v or not J.def or not W.valid(v) or not W.in_air(v) then return end
		local d = W.driver(v)
		if not d or d == me or d ~= W.partner() then return end
		local x, y, z = W.pos(v)
		if not x then return end
		if J.def.kind == "heli" then W.fly_heli(d, v, x, y, z + 20, 20)
		else
			local to = J.leg or { x = x, y = y }
			W.fly_plane(d, v, to.x, to.y, math.max(z, 300), J.def.speed)
		end
		vise.log("flight_deck: crew swapped seats in the air")
	end

	-- After the contract they get out when you do.
	function C.tick(dt)
		if J.busy() then
			if not contract then contract, after, told, spoke, C.aboard = true, nil, false, false, nil end
			return
		end
		if contract then
			contract = false
			local v = C.aboard
			C.aboard = nil
			if v then after = { v = v, wait = 1, out = 0, left = 600, grace = 15 } end
		end
		if not after then return end
		local a = after
		a.wait, a.left = a.wait - dt, a.left - dt
		if a.wait > 0 then return end
		a.wait, a.grace = 1, a.grace - 1
		local p = W.partner()
		if a.left <= 0 or not p or not W.valid(a.v) then after = nil return end
		if not W.sitting(p, a.v) then
			if a.grace <= 0 then after = nil end
			return
		end
		local me = W.player()
		if not me or W.vehicle_of(me) or W.in_air(a.v) or W.speed(a.v) > 1 then a.out = 0 return end
		a.out = a.out + 1
		if a.out >= 3 then
			after = nil
			W.leave(p, a.v)
		end
	end
	return C
end
