--!nonstrict
-- Copyright (c) 2026 ywsav. All rights reserved. Not open source, do not reuse or re-upload: see LICENSE.txt.
-- Leonida Air: the escort leg. A cargo plane, a boat or a truck goes from A to B while hostile helicopters come for it,
-- and gun boats too when it is a boat. They really shoot at it, but only the hull figure below decides how it is doing.
-- Two safeguards keep it playable whatever the game's own AI does: a plane or boat that stops making progress is steered
-- by hand, and holding your aircraft close to an attacker drives it off, so it can be won without weapons.
local W = require("FlightWorld")
local D = require("FlightData")
local R = require("FlightRules")
local E = {}

local SPEED = { plane = 55, boat = 15, truck = 17 }
local ARRIVE = { plane = 900, boat = 160, truck = 70 }

local function d2(ax, ay, bx, by) return math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2) end

function E.begin(J, leg)
	local e = { leg = leg, unit = leg.unit, state = "wait", t = 0, hull = 1, foes = {}, wave = 0, waves = J.c.waves or 2, away = 0, kills = 0, chased = 0,
		speed = SPEED[leg.unit], dest = { x = leg.dest.x, y = leg.dest.y, z = leg.dest.z } }
	local level = J.situations()
	e.twist = J.rnd() < (level == "often" and 0.85 or level == "some" and 0.4 or 0)
	J.escort = e
	return e
end

-- Boats ---------------------------------------------------------------------------
-- The game's own boat pilot wanders off toward the coast on long trips, so it is only ever sent a little way ahead along
-- the lane. Something in the way is steered around, and a boat that is off the lane or not moving is guided by hand.
-- A point on the lane, so many metres past the place level with x, y. Also how far off the lane that place is.
local function lane(e, x, y, ahead)
	local dx, dy = e.dest.x - e.a.x, e.dest.y - e.a.y
	local n = math.max(1, math.sqrt(dx * dx + dy * dy))
	dx, dy = dx / n, dy / n
	local t = (x - e.a.x) * dx + (y - e.a.y) * dy
	local off = math.abs((x - e.a.x) * dy - (y - e.a.y) * dx)
	t = math.max(0, math.min(n, t + ahead))
	return e.a.x + dx * t, e.a.y + dy * t, off
end
local function open_water(e, x, y, z, bearing, reach)
	local fx, fy = -math.sin(bearing), math.cos(bearing)
	local lvl = W.water(x, y, z + 5) or z
	for _, d in ipairs({ 30, 70, 110 }) do
		if d <= reach then
			local px, py = x + fx * d, y + fy * d
			local w = W.water(px, py, lvl + 5)
			if not w then return false end
			local g = W.ground(px, py, w + 12)
			if g and g > w - 1 then return false end
		end
	end
	-- as wide as the boat and some room to spare
	for _, o in ipairs({ 0, 12, -12 }) do
		local ox, oy = fy * o, -fx * o
		if not W.clear_line(x + ox, y + oy, lvl + 1.7, x + fx * reach + ox, y + fy * reach + oy, lvl + 1.7, e.v, 31) then return false end
	end
	return true
end
local function glide(e, dt, x, y, z, gx, gy)
	local h = W.heading(e.v)
	local turn = (math.atan2(-(gx - x), gy - y) - h + math.pi) % (2 * math.pi) - math.pi
	h = h + math.max(-0.45 * dt, math.min(0.45 * dt, turn))
	-- slower in a tight turn, and up to speed gently
	local want = e.speed * (math.abs(turn) > 0.8 and 0.45 or 1)
	e.pace = math.max(0, math.min(want, (e.pace or 0) + 4 * dt))
	local vz = e.last_z and math.max(-2, math.min(2, (z - e.last_z) / math.max(dt, 0.02))) or 0
	W.face(e.v, h)
	W.push(e.v, -math.sin(h) * e.pace, math.cos(h) * e.pace, vz)
end
local function boat(e, dt, x, y, z)
	e.look = (e.look or 0) - dt
	e.again = (e.again or 0) - dt
	if e.aim then
		e.aim.left = e.aim.left - dt
		if e.aim.left <= 0 or d2(x, y, e.aim.x, e.aim.y) < 25 then e.aim, e.look, e.again = nil, 0, 0 end
	end
	local gx, gy, off = lane(e, x, y, 200)
	if e.look <= 0 then
		e.look = 1
		local to = math.atan2(-(gx - x), gy - y)
		local reach = math.min(110, math.max(35, d2(x, y, e.dest.x, e.dest.y)))
		if not open_water(e, x, y, z, to, reach) then
			local best
			-- round it on the open-sea side (every lane runs off the east coast), and stay with that side
			local sea = e.side or (-math.sin(to + 0.5) > -math.sin(to - 0.5) and 1 or -1)
			for _, sd in ipairs({ sea, -sea }) do
				for _, a in ipairs({ 0.45, 0.8, 1.15, 1.5, 1.9 }) do
					if not best and open_water(e, x, y, z, to + a * sd, 110) then best = a * sd end
				end
			end
			if best then
				if not e.side then vise.log("flight_deck: boat steering around something") end
				e.side = best > 0 and 1 or -1
				e.aim = { x = x - math.sin(to + best) * 110, y = y + math.cos(to + best) * 110, left = 4 }
			end
		elseif not e.aim and off > 60 then e.aim = { x = gx, y = gy, left = 4 }
		elseif e.aim and off < 40 then e.aim, e.side, e.again = nil, nil, 0 end
	end
	-- The boat's own pilot is always sent to the same point it is guided to, or the two pull against each other.
	local tx, ty = e.aim and e.aim.x or gx, e.aim and e.aim.y or gy
	if e.again <= 0 or e.aim and e.sent ~= e.aim then
		e.again, e.sent = e.aim and 2 or 6, e.aim
		W.sail(e.pilot, e.v, tx, ty, e.dest.z, e.speed)
		W.keep(e.pilot)
	end
	if e.aim then glide(e, dt, x, y, z, e.aim.x, e.aim.y)
	elseif e.hand then glide(e, dt, x, y, z, gx, gy)
	else
		e.pace = e.last_x and math.min(e.speed, d2(x, y, e.last_x, e.last_y) / math.max(dt, 0.02)) or 0
	end
	e.last_x, e.last_y, e.last_z = x, y, z
end

local function order(e)
	if not W.valid(e.pilot) or not W.valid(e.v) or W.driver(e.v) ~= e.pilot then return end
	local g = e.dest
	if e.unit == "plane" then W.fly_plane(e.pilot, e.v, g.x, g.y, e.alt, e.speed)
	elseif e.unit == "boat" then e.again = 0 -- sent along the lane, step by step
	else W.drive(e.pilot, e.v, g.x, g.y, g.z, e.speed) end
	W.keep(e.pilot)
end

local function launch(J, e)
	W.calm(e.pilot)
	W.freeze(e.v, false)
	W.engine(e.v, true)
	if e.unit == "plane" then
		W.gear_up(e.v)
		W.shove(e.v, e.speed)
	end
	local x, y = W.pos(e.v)
	e.a = { x = x or e.leg.x, y = y or e.leg.y }
	-- Only the attackers wear it down. A bump against a dock or a kerb doesn't.
	W.invincible(e.v, true)
	W.guest(e.pilot)
	order(e)
	e.total = math.max(1, d2(x or e.dest.x, y or e.dest.y, e.dest.x, e.dest.y))
	e.left, e.mark, e.mark_t, e.stuck = e.total, e.total, 0, 0
	e.state = "run"
	J.blip_entity("target", e.v, "friend")
	J.say("Dispatch", "Escort is moving. Stay close to " .. e.leg.name .. ".")
end

local function spawn_unit(J, e, x, y, z, h)
	e.state = "spawning"
	local models = { D.aircraft.streamer.hash, D.aircraft.nimbus.hash, D.aircraft.mammatus.hash }
	if e.unit == "boat" then models = { D.units.boat.hash, D.units.boat2.hash, D.units.boat3.hash }
	elseif e.unit == "truck" then models = { D.units.truck.hash } end
	-- after a crew that would not sit, try another model
	for _ = 1, (e.tries or 0) % #models do table.insert(models, table.remove(models, 1)) end
	W.spawn("vehicle", models, x, y, z, h, function(v, why)
		if J.escort ~= e then W.delete(v, "vehicle") return end
		if not W.valid(v) then J.fail("The escort never showed up (" .. tostring(why) .. ").", true) return end
		e.v = v
		W.freeze(v, true)
		local px, py, pz = W.pos(v)
		if not px then J.fail("Escort position unavailable.", true) return end
		W.spawn("ped", e.unit == "plane" and D.people.pilot or D.people.military, px, py, pz + (e.unit == "plane" and 5 or 3), h, function(p, why2)
			if J.escort ~= e then W.delete(p, "ped") return end
			if not p then J.fail("The escort has no crew (" .. tostring(why2) .. ").", true) return end
			e.pilot = p
			W.calm(p)
			e.wheel = W.take_wheel(p, v)
		end)
	end)
end

local function try_spawn(J, e, dt)
	local T, leg = J.T, e.leg
	if e.unit == "plane" then
		if T.air and T.agl > 60 and T.speed > 15 then e.t = e.t + dt else e.t = 0 end
		if e.t < 3 or not T.fx then return end
		local n = math.max(0.01, math.sqrt(T.fx ^ 2 + T.fy ^ 2))
		local fx, fy = T.fx / n, T.fy / n
		local x, y = T.x + fx * 420, T.y + fy * 420
		local g = W.ground(x, y, T.z + 400) or (T.z - T.agl)
		local z = math.max(T.z + 40, g + 260)
		e.alt = math.max(z, e.dest.z + 260)
		spawn_unit(J, e, x, y, z, math.atan2(-(e.dest.x - x), e.dest.y - y))
		return
	end
	if d2(T.x, T.y, leg.x, leg.y) > 430 then return end
	local h = math.atan2(-(e.dest.x - leg.x), e.dest.y - leg.y)
	if e.unit == "boat" then
		local lvl = W.water(leg.x, leg.y, 20)
		if not lvl then J.fail("No open water at the rendezvous.", true) return end
		e.dest.z = lvl
		spawn_unit(J, e, leg.x, leg.y, lvl + 0.8, h)
	else
		local x, y, z, rh = W.road(leg.x, leg.y, leg.z)
		if not x then J.fail("No road at the rendezvous.", true) return end
		local a, b, c = W.road(e.dest.x, e.dest.y, e.dest.z)
		if a then e.dest = { x = a, y = b, z = c } end
		spawn_unit(J, e, x, y, z + 0.8, rh or h)
	end
end

-- Who comes in each wave. Helicopters everywhere, and boats where there is water for them.
local AIR = { "heli", "heli" }
local SEA = { { "heli", "dinghy" }, { "dinghy", "ski", "heli" }, { "heli", "heli", "ski" } }

-- Room for a small boat: water, and nothing just under it.
local function afloat(x, y, z)
	local lvl = W.water(x, y, z + 5)
	if not lvl then return nil end
	local g = W.ground(x, y, lvl + 12)
	if g and g > lvl - 1.5 then return nil end
	return lvl
end
local function drop(f)
	W.delete(f.g, "ped")
	W.delete(f.p, "ped")
	W.delete(f.v, "vehicle")
end
-- Gun boats come up from behind or from ahead, on the open side if they can.
local function send_boat(J, e, f, kind, x, y, z, dx, dy)
	local sx, sy, lvl
	for _, along in ipairs({ -130, 170, -200 }) do
		for _, side in ipairs({ f.side * 130, -f.side * 130, f.side * 80, -f.side * 80 }) do
			if not sx then
				local px, py = x + dx * along - dy * side, y + dy * along + dx * side
				lvl = afloat(px, py, z)
				if lvl and afloat(px + dx * 25, py + dy * 25, z) then sx, sy, f.side = px, py, side > 0 and 1 or -1 end
			end
		end
	end
	if not sx then return false end
	f.boat = kind
	local h = math.atan2(-dx, dy)
	local models = kind == "ski" and { D.units.ski.hash, D.units.dinghy.hash } or { D.units.dinghy.hash, D.units.ski.hash }
	W.spawn("vehicle", models, sx, sy, lvl + 0.8, h, function(v)
		if J.escort ~= e or not W.valid(v) then f.state = "gone" W.delete(v, "vehicle") return end
		f.v = v
		W.freeze(v, true)
		W.spawn("ped", D.people.hostile, sx, sy, lvl + 3, h, function(p)
			if J.escort ~= e or not p or not W.valid(e.v) or not W.valid(v) then f.state = "gone" W.delete(v, "vehicle") W.delete(p, "ped") return end
			f.p = p
			W.calm(p)
			f.wheel = W.take_wheel(p, v)
			f.state = "seating"
			if W.seats(v) < 1 then return end
			W.spawn("ped", D.people.hostile, sx, sy, lvl + 4, h, function(g)
				if J.escort ~= e or f.state == "gone" or not W.valid(v) then W.delete(g, "ped") return end
				if not g then return end
				f.g = g
				W.calm(g)
				W.gun(g)
				W.seat(g, v, 0)
			end)
		end)
	end)
	return true
end

local function send_wave(J, e)
	e.wave = e.wave + 1
	local who = e.unit == "boat" and SEA[(e.wave - 1) % #SEA + 1] or AIR
	J.say("Dispatch", e.wave > 1 and "Another wave. Keep them off it."
		or (e.unit == "boat" and "Hostiles inbound, in the air and on the water. Get between them and " or "Hostile helicopters inbound. Get between them and ") .. e.leg.name .. ".")
	local x, y, z = W.pos(e.v)
	if not x then return end
	-- They come from ahead, one on each side: from behind they would hardly ever catch a plane.
	local dx, dy = e.dest.x - x, e.dest.y - y
	local n = math.max(1, math.sqrt(dx * dx + dy * dy))
	dx, dy = dx / n, dy / n
	local ahead = e.unit == "plane" and 620 or 420
	for i, kind in ipairs(who) do
		local side = i % 2 == 1 and 150 or -150
		local ex, ey = x + dx * ahead - dy * side, y + dy * ahead + dx * side
		local g = W.ground(ex, ey, z + 500)
		local ez = math.max(z + 30, (g or z) + 90)
		local f = { state = "coming", near = 0, press = 0, t = 0, i = i, hits = 0, side = i % 2 == 1 and 1 or -1, key = "foe" .. e.wave .. "_" .. i }
		table.insert(e.foes, f)
		if kind == "heli" or not send_boat(J, e, f, kind, x, y, z, dx, dy) then W.spawn("vehicle", { D.aircraft.buzzard.hash, D.aircraft.maverick.hash }, ex, ey, ez, math.atan2(-(x - ex), y - ey), function(v)
			if J.escort ~= e or not W.valid(v) then f.state = "gone" W.delete(v, "vehicle") return end
			f.v = v
			W.arm(v, D.armed, e.wave * 2 + i)
			W.freeze(v, true)
			W.rotors(v)
			W.spawn("ped", D.people.hostile, ex, ey, ez + 4, 0, function(p)
				if J.escort ~= e or not p or not W.valid(e.v) or not W.valid(v) then f.state = "gone" W.delete(v, "vehicle") W.delete(p, "ped") return end
				f.p = p
				W.calm(p)
				f.wheel = W.take_wheel(p, v)
				f.state = "seating"
			end)
		end) end
	end
end

-- Helicopters and gunners shoot at whoever they hunt: the escort's crew, or you when you are in their face.
local function aim_at(e, f, dt)
	f.look = (f.look or 0) - dt
	if f.look > 0 then return end
	f.look = 3
	local shooter = f.boat and f.g or f.p
	if not W.valid(shooter) then return end
	if f.boat and not W.sitting(shooter, f.v) then
		-- fell or jumped off: nobody is left swimming about
		f.lost = (f.lost or 0) + 1
		if f.lost > 1 then
			W.delete(f.g, "ped")
			f.g = nil
		end
		return
	end
	f.lost = 0
	local me = W.player()
	local you = me and (f.i == 2 or f.boat) and (f.dist or 999) < (f.boat and 140 or 260)
	f.since = (f.since or 0) + 3
	if f.you ~= you or f.since >= 15 then
		f.you, f.since = you, 0
		W.fight(shooter, you and me or e.pilot)
		W.keep(shooter)
	end
end
-- A gun boat is held beside the escort by hand, weaving a little. Where the water ends it drops into the wake.
local function alongside(e, f, dt, x, y, z, tx, ty)
	local h = W.heading(e.v) or 0
	local fx, fy = -math.sin(h), math.cos(h)
	local pace = e.pause and 0 or e.pace or e.speed
	f.check = (f.check or 0) - dt
	if f.check <= 0 then
		f.check = 1
		local a = math.max(20, pace * 2)
		local clear = true
		for _, q in ipairs({ { x + fx * a, y + fy * a }, { tx + fy * 28 * f.side + fx * a, ty - fx * 28 * f.side + fy * a } }) do
			if not afloat(q[1], q[2], z) then clear = false end
		end
		f.wake = not clear and 6 or math.max(0, (f.wake or 0) - 1)
	end
	local out, along = 26 * f.side, math.sin(f.t * 0.45 + f.i * 2) * 13
	if (f.wake or 0) > 0 then out, along = 0, -45 - f.i * 12 end
	local gx, gy = tx + fy * out + fx * along - x, ty - fx * out + fy * along - y
	local n = math.max(0.01, math.sqrt(gx * gx + gy * gy))
	local s = math.min(13, n * 0.5)
	local vx, vy = fx * pace + gx / n * s, fy * pace + gy / n * s
	local v = math.sqrt(vx * vx + vy * vy)
	f.vx, f.vy = (f.vx or vx) + (vx - (f.vx or vx)) * math.min(1, dt * 2), (f.vy or vy) + (vy - (f.vy or vy)) * math.min(1, dt * 2)
	local vz = f.last_z and math.max(-2, math.min(2, (z - f.last_z) / math.max(dt, 0.02))) or 0
	f.last_z = z
	if v > 2 then W.face(f.v, math.atan2(-f.vx, f.vy)) end
	W.push(f.v, f.vx, f.vy, vz)
end
local function run_off(f)
	local x, y, z = W.pos(f.v)
	if not x then return end
	local s = math.max(0.1, math.sqrt((f.ax or 1) ^ 2 + (f.ay or 0) ^ 2))
	local dx, dy = (f.ax or 1) / s, (f.ay or 0) / s
	if not afloat(x + dx * 30, y + dy * 30, z) then f.t = 99 return end -- nowhere to go: out of sight
	W.face(f.v, math.atan2(-dx, dy))
	W.push(f.v, dx * 20, dy * 20, 0)
end
local function foe_tick(J, e, f, dt)
	if f.state == "gone" or f.state == "coming" then return end
	if f.state == "seating" then
		local ok = f.wheel.step(dt)
		if ok == nil then return end
		f.wheel = nil
		vise.log("flight_deck: attacker " .. f.key .. (ok and (f.boat and " is on the water" or " is in the air") or " had no pilot") .. (f.boat and ", " .. f.boat or W.valid(f.v) and W.has_weapons(f.v) and ", armed" or ", unarmed"))
		if not ok then
			f.state = "gone"
			drop(f)
			return
		end
		W.freeze(f.v, false)
		W.engine(f.v, true)
		if not f.boat then W.rotors(f.v) end
		f.state = "in"
		J.blip_entity(f.key, f.v, "foe")
		return
	end
	f.t = f.t + dt
	if f.state == "flee" then
		if f.boat then run_off(f) end
		if f.t > 14 then
			f.state = "gone"
			drop(f)
		end
		return
	end
	if not W.valid(f.v) or not W.valid(f.p) or W.ped_dead(f.p) or not W.driveable(f.v) or f.blown then
		f.state = "gone"
		e.kills = e.kills + 1
		J.unblip(f.key)
		J.bonus("Attacker down", 150)
		if f.by then J.say(f.by, "Got him! That's one less.") else J.say("Dispatch", "Good hit. That one is out.") end
		W.release(f.g)
		W.release(f.p)
		W.release(f.v)
		return
	end
	local x, y, z = W.pos(f.v)
	local tx, ty, tz = W.pos(e.v)
	if not x or not tx then return end
	f.dist = d2(x, y, J.T.x, J.T.y)
	local gap = d2(x, y, tx, ty)
	f.best = math.min(f.best or gap, gap)
	-- Left behind for good: nobody waits for it, and the next wave may come.
	if f.t > 25 and gap > 1500 then
		f.state = "gone"
		J.unblip(f.key)
		drop(f)
		return
	end
	f.height = z - J.T.z
	aim_at(e, f, dt)
	if f.boat then alongside(e, f, dt, x, y, z, tx, ty) end
	-- A helicopter is no faster than the plane it hunts, so it gets a push until it is on it.
	if not f.boat and gap > (e.unit == "plane" and 230 or 420) then
		local v = e.speed + 28
		W.face(f.v, math.atan2(-(tx - x), ty - y))
		W.push(f.v, (tx - x) / gap * v, (ty - y) / gap * v, math.max(-14, math.min(14, (tz + 22 - z) * 0.4)))
	end
	local close = d2(x, y, J.T.x, J.T.y) < 170 and math.abs(z - J.T.z) < 140
	if close then f.press = f.press + dt end
	if gap < (f.boat and 90 or 380) then
		f.near = f.near + dt
		-- a gun boat does half of what a helicopter does
		if f.near > 4 then e.hull = e.hull - dt * (close and 0.0035 or 0.014) * (f.boat and 0.5 or 1) end
	end
	if f.press > 9 then
		f.state, f.t = "flee", 0
		f.ax, f.ay = x - tx, y - ty
		e.chased = e.chased + 1
		J.unblip(f.key)
		J.bonus("Attacker driven off", 100)
		J.say("Dispatch", "He's breaking off. Nice flying.")
		if not f.boat then W.fly_heli(f.p, f.v, x + (x - tx) * 6, y + (y - ty) * 6, z + 120, 60) end
	end
end

-- Whoever flies along shoots too. Hold an attacker close and in view and they wear it down: three hits and it's gone.
-- This is worked out here rather than left to the game's own aim, so having someone aboard always counts.
local RANGE, HITS = 220, 3
local function cover(J, e, dt)
	e.gun = (e.gun or 0) - dt
	e.brag = (e.brag or 0) - dt
	if e.gun > 0 then return end
	e.gun = 1
	local who = {}
	local p = J.crew.near()
	if p and W.sitting(p, J.ac) then table.insert(who, J.crew.name(p)) end
	for _, g in ipairs(J.guests or {}) do
		if W.valid(g.ped) and W.sitting(g.ped, J.ac) then table.insert(who, "Crew chief") end
	end
	if #who == 0 then return end
	local T, best = J.T, nil
	for _, f in ipairs(e.foes) do
		if f.state == "in" and f.dist and f.dist < RANGE and math.abs(f.height or 0) < 130 and (not best or f.dist < best.dist) then best = f end
	end
	if not best then return end
	local x, y, z = W.pos(best.v)
	if not x then return end
	local dx, dy, dz = x - T.x, y - T.y, z - T.z
	local n = math.max(1, math.sqrt(dx * dx + dy * dy + dz * dz))
	-- not through the tail, and not through a building
	if T.fx and (dx * T.fx + dy * T.fy) / n < -0.35 then return end
	local k = math.max(0, 1 - 14 / n)
	if not W.clear_line(T.x, T.y, T.z, T.x + dx * k, T.y + dy * k, T.z + dz * k, J.ac, 17) then return end
	if J.rnd() > (#who > 1 and 0.85 or 0.65) * (1 - n / 600) then return end
	if best.hits == HITS - 1 and n < 28 then return end -- too close to blow it up beside you
	best.hits = best.hits + 1
	best.by = who[math.min(#who, math.floor(J.rnd() * #who) + 1)]
	if best.hits >= HITS then
		vise.log("flight_deck: " .. best.key .. " shot down by " .. best.by)
		W.explode(best.v)
		best.blown = true
	else
		W.set_engine_health(best.v, best.hits == 1 and 0.6 or 0.35)
		if e.brag <= 0 then
			e.brag = 18
			J.say(best.by, "I'm hitting him! Hold it steady.")
		end
	end
end

-- A partner in a jet of their own scored a hit.
function E.hit(J, e, f, who)
	if J.escort ~= e or f.state ~= "in" or f.blown then return end
	f.hits, f.by = f.hits + 1, who
	if f.hits >= HITS then
		vise.log("flight_deck: " .. f.key .. " shot down by " .. who)
		W.explode(f.v)
		f.blown = true
	else W.set_engine_health(f.v, f.hits == 1 and 0.6 or 0.35) end
end

-- Steers a plane or boat along a straight line when its pilot does not.
local function rails(e, dt)
	local x, y, z = W.pos(e.v)
	if not x then return end
	local dx, dy = e.dest.x - x, e.dest.y - y
	local n = math.max(1, math.sqrt(dx * dx + dy * dy))
	local vz = 0
	if e.unit == "plane" then vz = math.max(-8, math.min(8, (e.alt - z) * 0.3)) end
	W.face(e.v, math.atan2(-dx, dy))
	W.push(e.v, dx / n * e.speed, dy / n * e.speed, vz)
end

-- Half way, plans change: the plane is sent to another field, a boat or convoy has to stop and fix something.
local STOP = 16
local function twist(J, e, x, y)
	e.twist = false
	local gone = 1 - e.left / e.total
	if e.unit == "plane" then
		local new
		for _, f in ipairs(R.nearest(D.fields, x, y, 10, function(f) return f.id ~= e.leg.dest.id and f.id ~= J.c.start.id end)) do
			local d = d2(x, y, f.x, f.y)
			if not new and d > 2600 and d < e.left * 1.5 + 1500 then new = f end
		end
		if not new then return end
		local left = d2(x, y, new.x, new.y)
		R.overtime(J.c, math.max(15, (left - e.left) / e.speed))
		e.dest, e.left = { x = new.x, y = new.y, z = new.z }, left
		e.total = left / math.max(0.1, 1 - gone)
		e.alt = math.max(e.alt, new.z + 260)
		e.mark, e.mark_t = left, 0
		order(e)
		J.bonus("Rerouted escort", 120)
		J.say("Dispatch", "The field is compromised. They're turning for " .. new.name .. ". Stay with them.")
	else
		e.pause = STOP
		W.push(e.v, 0, 0, 0)
		W.freeze(e.v, true)
		R.overtime(J.c, STOP)
		J.bonus("Covered the breakdown", 120)
		J.say("Dispatch", (e.unit == "boat" and "The boat has fouled its propeller. " or "The convoy has a flat. ") .. "Cover them while they fix it.")
	end
	vise.log("flight_deck: situation escort " .. e.unit)
end

-- Returns "done" when the target arrived; failures go through J.fail.
function E.tick(J, dt)
	local e = J.escort
	if e.state == "wait" then try_spawn(J, e, dt) return nil end
	if e.state == "spawning" then
		e.waited = (e.waited or 0) + dt
		if e.wheel then
			local ok = e.wheel.step(dt)
			if ok then
				e.wheel = nil
				launch(J, e)
			elseif ok == false then
				e.tries = (e.tries or 0) + 1
				if e.tries > 2 then J.fail("The escort's pilot could not take the controls.", true) return nil end
				-- start over with a fresh one
				vise.log("flight_deck: escort pilot did not take the seat, trying again")
				W.delete(e.pilot, "ped")
				W.delete(e.v, "vehicle")
				e.pilot, e.v, e.wheel, e.t, e.waited, e.state = nil, nil, nil, 0, 0, "wait"
			end
			return nil
		end
		if e.waited > 45 or (e.v and not W.valid(e.v)) then J.fail("Escort launch interrupted.", true) end
		return nil
	end
	if e.state ~= "run" then return nil end
	if not W.valid(e.v) or not W.valid(e.pilot) or W.dead(e.v) or not W.driveable(e.v) then J.fail("You lost " .. e.leg.name .. ".") return nil end
	if W.body_health(e.v) < 0.25 then e.hull = math.min(e.hull, 0.2) end
	if e.hull <= 0 then J.fail(e.leg.name .. " took too much damage.") return nil end
	local x, y, z = W.pos(e.v)
	if not x then
		e.lost = (e.lost or 0) + dt
		if e.lost > 5 then J.fail("Escort position unavailable.", true) end
		return nil
	end
	e.lost = 0
	e.left = d2(x, y, e.dest.x, e.dest.y)
	J.mark(x, y, z + 6, e.leg.name)
	if e.twist and (e.unit ~= "plane" or (e.alive or 0) == 0) and 1 - e.left / e.total > 0.42 then twist(J, e, x, y) end
	if e.pause then
		e.pause = e.pause - dt
		e.mark, e.mark_t, e.stuck = e.left, 0, 0
		J.bar = { math.max(0, math.min(1, 1 - e.pause / STOP)), "Repairs under way" }
		if e.pause <= 0 then
			e.pause, J.bar = nil, nil
			W.freeze(e.v, false)
			W.engine(e.v, true)
			order(e)
			J.say("Dispatch", "They're moving again. Good cover.")
		end
	elseif e.unit == "boat" then boat(e, dt, x, y, z)
	elseif e.rails then rails(e, dt) end
	-- is it getting there?
	e.mark_t = e.mark_t + dt
	local early_drop = e.unit == "plane" and not e.rails and z < e.alt - 170
	if e.mark_t > 5 or early_drop then
		if e.mark - e.left < e.speed * 0.8 or early_drop then e.stuck = e.stuck + 1 else e.stuck = 0 end
		e.mark, e.mark_t = e.left, 0
		if early_drop or e.stuck >= 2 then
			if e.unit == "boat" then
				if not e.hand then vise.log("flight_deck: escort steered by hand (boat)") end
				e.hand = true
				if e.stuck >= 5 then
					-- wedged for half a minute: set it back on the lane, a little further on
					local gx, gy = lane(e, x, y, 60)
					local lvl = W.water(gx, gy, z + 5)
					if lvl then
						vise.log("flight_deck: boat was stuck, back on its lane")
						W.place(e.v, gx, gy, lvl + 0.8)
						e.aim, e.side, e.pace, e.stuck, e.last_z = nil, nil, 0, 0, nil
					end
				end
			elseif e.unit ~= "truck" then
				if not e.rails then vise.log("flight_deck: escort steered by hand (" .. e.unit .. ")") end
				e.rails = true
			elseif e.stuck == 3 or e.stuck == 6 then order(e)
			elseif e.stuck > 9 then
				J.say("Dispatch", "The convoy is holding here. Ground units have it from this point.")
				return "done"
			end
		end
	end
	if e.left < ARRIVE[e.unit] then return "done" end
	-- waves come at even points of the trip, once the last one is dealt with
	local alive = 0
	for _, f in ipairs(e.foes) do
		foe_tick(J, e, f, dt)
		if f.state ~= "gone" then alive = alive + 1 end
	end
	if J.escort ~= e then return nil end
	cover(J, e, dt)
	e.alive = alive
	e.quiet = alive == 0 and (e.quiet or 0) + dt or 0
	if e.wave < e.waves and e.quiet > 3 and 1 - e.left / e.total > e.wave / (e.waves + 0.8) + 0.05 then send_wave(J, e) end
	-- range
	if d2(x, y, J.T.x, J.T.y) > 1100 then
		e.away = e.away + dt
		if e.away > 25 then J.fail("You left " .. e.leg.name .. " on its own.") return nil end
	else
		e.away = 0
	end
	return nil
end

-- What the strip says while attackers are about.
function E.status(J)
	local e = J.escort
	if not e or (e.alive or 0) == 0 then return nil end
	local near
	for _, f in ipairs(e.foes) do
		if f.state == "in" and f.dist and (not near or f.dist < near) then near = f.dist end
	end
	return e.alive == 1 and "1 attacker" or e.alive .. " attackers", near
end

function E.stop(J)
	local e = J.escort
	if not e then return end
	for _, f in ipairs(e.foes) do
		if f.best then vise.log(string.format("flight_deck: attacker %s got within %.0f m, %s", f.key, f.best, f.state)) end
	end
	J.escort, J.bar = nil, nil
	if W.valid(e.v) then
		if e.pause then W.freeze(e.v, false) end
		W.invincible(e.v, false)
	end
	if W.valid(e.pilot) then W.invincible(e.pilot, false) end
	for _, f in ipairs(e.foes) do
		if f.state ~= "gone" then drop(f) end
		f.state = "gone"
	end
	W.release(e.pilot)
	W.release(e.v)
end

return E
