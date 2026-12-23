--!nonstrict
-- Copyright (c) 2026 ywsav. All rights reserved. Not open source, do not reuse or re-upload: see LICENSE.txt.
-- The rest of the queue at a big airliner: extra passengers and ground crew who are only there to be seen.
-- None of them takes a seat. They come up one at a time after the people who matter, walk to the aircraft and go inside.
-- The doors stay open a little for those on their way. Whoever is still out after that walks off.
local W = require("FlightWorld")
local D = require("FlightData")
local Scenes = require("FlightScenes")
local C = {}

local PASSENGERS = 14
local LAST_CALL = 13 -- seconds into boarding: nobody new after that
local PATIENCE = 14 -- and how much longer the doors wait for the ones on their way
local LINGER = 3.5 -- seconds they may still be about once boarding is over
local now = nil

-- Everybody out at once: cancelled, failed, or a new departure.
function C.clear()
	local s = now
	now = nil
	if not s then return end
	s.d.host = nil
	W.drop(s.request)
	for _, g in ipairs(s.people) do W.delete(g.ped, "ped") end
end

function C.start(J, d)
	C.clear()
	local mode = J.c.mode
	if d.skip or d.pickup or not J.def or not J.def.big or mode ~= "airline" and mode ~= "passenger" then return end
	-- Somebody stands at the front door, ahead of the wings, and everybody walks to them: never past the engines.
	local ax, ay, az = W.pos(d.v)
	local hd = W.heading(d.v)
	local gx, gy = ax - math.cos(hd) * 7 - math.sin(hd) * Scenes.DOOR, ay - math.sin(hd) * 7 + math.cos(hd) * Scenes.DOOR
	local gz = W.ground(gx, gy, az + 5)
	local lots = J.crowds()
	local s = { d = d, v = d.v, size = J.def.size, todo = {}, people = {}, t = 0, lots = lots, turn = 0 }
	-- everyone looks different until the faces run out
	local faces = {}
	for _, role in ipairs({ "tourist", "family", "assistant" }) do
		for _, m in ipairs(D.people[role]) do table.insert(faces, m) end
	end
	for i = #faces, 2, -1 do
		local k = math.random(i)
		faces[i], faces[k] = faces[k], faces[i]
	end
	if lots then table.insert(s.todo, { models = D.people.ground, dist = 6, side = 1, lane = Scenes.DOOR, staff = true }) end
	for i = 1, lots and PASSENGERS or 0 do
		table.insert(s.todo, { models = { faces[(i - 1) % #faces + 1], D.people.tourist[1] }, dist = 2 + (i * 5) % 9 + math.random() * 2,
			side = -1, lane = Scenes.DOOR + ((i * 3) % 7 - 3) * 2.4, pace = 1.45 + math.random() * 0.45 })
	end
	now = s
	if gz and math.abs(gz - az) <= 12 then
		s.request = W.spawn("ped", D.people.ground, gx, gy, gz + 1, hd + math.pi / 2, function(p)
			s.request = nil
			if not p then return end
			if now ~= s or s.over or not W.valid(s.v) then W.delete(p, "ped") return end
			W.guest(p)
			d.host = p
			table.insert(s.people, { ped = p, staff = true, seen = 0 })
		end)
	end
end

local function walk(s, g)
	g.sent = s.t
	W.approach(g.ped, Scenes.toward(s.d), 1.5, g.pace)
end
local function bring(s)
	local g = table.remove(s.todo, 1)
	local x, y, z, h = Scenes.place(s.v, s.size, g.dist, g.side, g.lane, true)
	if not x then return end
	s.request = W.spawn("ped", g.models, x, y, z + 1, h, function(p)
		s.request = nil
		if not p then s.todo = {} return end -- the game won't make more people here: leave it at that
		if now ~= s or s.over or not W.valid(s.v) then W.delete(p, "ped") return end
		g.ped, g.still, g.seen, g.born = p, 0, s.t, s.t
		W.guest(p)
		table.insert(s.people, g)
		if not g.staff then walk(s, g) end
	end)
end

-- One person at a time, so a full apron costs no more than an empty one.
local function look(s, g)
	if g.fade then return end
	if not W.valid(g.ped) or not W.valid(s.v) then g.lost = true return end
	local x, y = W.pos(g.ped)
	local aim = Scenes.toward(s.d)
	local vx, vy = W.pos(aim)
	if not x or not vx or W.ped_dead(g.ped) then g.lost = true return end
	local far = math.sqrt((x - vx) ^ 2 + (y - vy) ^ 2)
	if g.staff or g.off then return end
	local dt = s.t - g.seen
	if g.x and dt > 0 and math.sqrt((x - g.x) ^ 2 + (y - g.y) ^ 2) / dt < 0.2 then g.still = g.still + dt else g.still = 0 end
	g.x, g.y, g.seen = x, y, s.t
	local near = aim == s.v and s.size * 0.7 or 9
	if far < (aim == s.v and 7 or 3) or g.still > 1.5 and far < near or g.still > 5 then
		g.fade = 255
		if far < near then s.inside = (s.inside or 0) + 1 else s.stuck = (s.stuck or 0) + 1 end
	elseif s.over and far > near then
		g.off = true
		W.wander(g.ped)
	elseif not g.late and s.t - g.born > 9 then
		-- running late: they pick up the pace
		g.late, g.pace = true, 2.2
		walk(s, g)
	elseif s.t - g.sent > 6 then walk(s, g) end
end

-- Passengers on their way to the door. t: how long boarding has been going on. True while the doors should wait for them.
function C.waiting(t)
	local s = now
	if not s or s.over then return false end
	if t > LAST_CALL then s.todo = {} end
	s.since = s.since or t
	if t > math.max(LAST_CALL, s.since) + PATIENCE then return false end
	if #s.todo > 0 or s.request then return true end
	for _, g in ipairs(s.people) do if not g.staff and not g.fade and not g.lost then return true end end
	return false
end
C.PATIENCE = PATIENCE
-- People still about: the engines wait for them.
function C.busy() return now ~= nil and #now.people > 0 end

function C.tick(J, dt)
	local s = now
	if not s then return end
	s.t = s.t + dt
	local d = J.departure
	if not s.over and (d ~= s.d or d.skip or d.step ~= "brief" and d.step ~= "walk" and d.step ~= "boarding" or not W.valid(s.v) or W.speed(s.v) > 2.5) then
		s.over, s.todo = s.t, {}
		s.d.host = nil
		W.drop(s.request)
		for _, g in ipairs(s.people) do
			if g.staff and W.valid(g.ped) then W.wander(g.ped) end
		end
	end
	if not s.over and #s.todo > 0 and not s.request and #(d.todo or {}) == 0 and W.spawn_idle() then bring(s) end
	if #s.people > 0 then
		s.turn = s.turn % #s.people + 1
		look(s, s.people[s.turn])
	end
	-- never anybody near the wheels or the engines of a moving aircraft
	local hurry = s.over and (d ~= s.d or d.skip or s.t - s.over > LINGER or not W.valid(s.v) or W.speed(s.v) > 1.2)
	for i = #s.people, 1, -1 do
		local g = s.people[i]
		if hurry and not g.fade and not g.lost then
			-- clear of the aircraft they just walk on. Only somebody close to the engines or the wheels has to go.
			local x, y = W.pos(g.ped)
			local vx, vy = W.pos(s.v)
			if x and vx and d == s.d and not d.skip and (x - vx) ^ 2 + (y - vy) ^ 2 > (s.size * 1.05) ^ 2 then
				if not g.off then W.wander(g.ped) end
				g.lost = true
			else g.fade = 255 end
		end
		if g.lost then
			W.release(g.ped)
			table.remove(s.people, i)
		elseif g.fade then
			g.fade = g.fade - dt * 420
			if g.fade > 0 and W.valid(g.ped) then W.fade(g.ped, math.floor(g.fade))
			else
				W.delete(g.ped, "ped")
				table.remove(s.people, i)
			end
		end
	end
	if s.over and not s.told then
		s.told = true
		local out = 0
		for _, g in ipairs(s.people) do if not g.staff and not g.fade and not g.lost then out = out + 1 end end
		vise.log(string.format("flight_deck: boarding crowd: %d went in, %d gave up, %d still outside, %.0f s", s.inside or 0, s.stuck or 0, out, s.over))
	end
	if s.over and #s.people == 0 then now = nil end
end

return C
