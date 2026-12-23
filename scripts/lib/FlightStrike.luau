--!nonstrict
-- Copyright (c) 2026 ywsav. All rights reserved. Not open source, do not reuse or re-upload: see LICENSE.txt.
-- Seek and Destroy: targets on the ground, from the air. A target is a tight group of vehicles, so one good missile can
-- set off the rest. The vehicles are the objective, never single people. Everything stands on ground the game has
-- loaded, so a target is only set up once you are near it.
local W = require("FlightWorld")
local D = require("FlightData")
local Fx = require("FlightFx")
local S = {}

local function d2(ax, ay, bx, by) return math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2) end
local function clamp(v, a, b) return math.max(a, math.min(b, v)) end
local function wrap(a) return (a + math.pi) % (2 * math.pi) - math.pi end

local MISSILES, RELOAD, LOCK = 6, 9, 1.1
local NEAR = 1700 -- from here on it looks for room
local BLAST, REACH = 13, 27 -- always sets off its neighbour, and hardly ever

-- One leg, one place. Your missiles and the state of your aircraft carry over from the last.
function S.begin(J, leg)
	local old = J.strike
	if old and old.leg == leg then old.hull = 1 Fx.mend(old.me_fx) return old end -- back with a new aircraft
	if old then S.clear(J, old) end
	local d = { leg = leg, spot = leg.spot, state = "wait", groups = {}, cars = {}, bang = {}, t = 0, load = 0, blind = 0, spin = 0, says = 0,
		hull = old and old.hull or 1, missiles = old and old.missiles or MISSILES, reload = 0, lock = 0, warn = 12 + J.rnd() * 6, hit = 0, n = old and old.n or 0, cool = 0, me_fx = old and old.me_fx or {} }
	for i, g in ipairs(leg.spot.groups) do d.groups[i] = { n = g.n, move = g.move, state = "look", tries = 0, cars = {}, key = "hit" .. (d.n + i) } end
	d.n = d.n + #d.groups
	J.strike = d
	return d
end

local function say(J, d, text, gap)
	if d.says > 0 and gap then return end
	d.says = gap or 3
	J.say("Overlord", text)
end

-- Putting it there -------------------------------------------------------------------
local function free(d, g, x, y)
	for _, o in ipairs(d.groups) do if o ~= g and o.x and d2(o.x, o.y, x, y) < 40 then return false end end
	return true
end
-- One try. Returns x, y, z and a heading.
local function look(J, d, g)
	local leg, s = d.leg, d.spot
	g.tries = g.tries + 1
	local a, r = J.rnd() * 6.283, math.sqrt(J.rnd()) * s.r * (g.tries > 12 and 1.5 or 1)
	local x, y = leg.x + math.cos(a) * r, leg.y + math.sin(a) * r
	if g.move or g.tries > 14 then
		local rx, ry, rz, h = W.road(x, y, leg.z)
		if rx and d2(rx, ry, leg.x, leg.y) < s.r * 2 + 250 and free(d, g, rx, ry) then
			local gz = W.ground(rx, ry, rz + 6)
			if gz and not W.water(rx, ry, gz + 1.5) or gz and (W.water(rx, ry, gz + 1.5) or -99) < gz then return rx, ry, gz, h end
		end
		if g.tries > 26 then g.move = nil end
		if g.move then return nil end
	end
	if not free(d, g, x, y) then return nil end
	local z = W.flat(x, y, leg.z + 70, 9, g.tries > 20 and 2.2 or 1.3)
	if z then return x, y, z, J.rnd() * 6.283 end
	return nil
end

local function send(J, d, g, i, x, y, z, h)
	local car = { g = g, state = "coming", x = x, y = y, z = z, h = h, armed = d.spot.aa and g == d.groups[1] and i == 1 }
	table.insert(g.cars, car)
	table.insert(d.cars, car)
	local kinds = D.strike.cars[d.spot.kind]
	local models = car.armed and { D.units.truck.hash } or { D.units[kinds[(i - 1) % #kinds + 1]].hash, D.units[kinds[1]].hash }
	W.spawn("vehicle", models, x, y, z + 0.8, h, function(v)
		if J.strike ~= d or not W.valid(v) then car.state = "gone" W.delete(v, "vehicle") return end
		car.v = v
		car.down = W.set_down(v, z)
		car.state = "down"
		if not g.move then return end
		W.spawn("ped", D.people.hostile, x, y, z + 3, h, function(p)
			if J.strike ~= d or not p or not W.valid(v) or car.state ~= "down" and car.state ~= "in" then W.delete(p, "ped") return end
			car.p = p
			W.calm(p)
			car.wheel = W.take_wheel(p, v)
		end)
	end)
end

local function set_up(J, d, g, x, y, z, h)
	g.x, g.y, g.z, g.state = x, y, z, "in"
	vise.log(("flight_deck: target %s, %d vehicles, %s, try %d"):format(g.key, g.n, g.move and "on the road" or "parked", g.tries))
	if g.move then
		-- a column along the road, the first one in front
		local fx, fy = -math.sin(h), math.cos(h)
		for i = 1, g.n do
			local px, py = x - fx * 12 * (i - 1), y - fy * 12 * (i - 1)
			local gz = W.ground(px, py, z + 5)
			if gz and math.abs(gz - z) < 3 then send(J, d, g, i, px, py, gz, h) end
		end
		return
	end
	-- parked close together around the biggest one
	local turn = J.rnd() * 6.283
	for i = 1, g.n do
		local px, py, gz = x, y, z
		if i > 1 then
			local a = turn + (i - 2) * 6.283 / math.max(3, g.n - 1)
			px, py = x + math.cos(a) * 8, y + math.sin(a) * 8
			gz = W.ground(px, py, z + 5)
		end
		if gz and math.abs(gz - z) < 2.5 then send(J, d, g, i, px, py, gz, J.rnd() * 6.283) end
	end
end

local function build(J, d, dt)
	local T, leg = J.T, d.leg
	d.load = d.load - dt
	if d.load <= 0 then
		d.load = 1
		W.load_ground(leg.x, leg.y, leg.z)
	end
	local seen = W.ground(leg.x, leg.y, leg.z + 70)
	if not seen then
		-- right on top of it and still nothing: that will not change
		if d2(T.x, T.y, leg.x, leg.y) < 500 then d.blind = d.blind + dt end
		if d.blind < 20 then return end
	end
	for _, g in ipairs(d.groups) do
		if g.state == "look" then
			local x, y, z, h = look(J, d, g)
			if x then set_up(J, d, g, x, y, z, h)
			elseif g.tries > 60 then g.state = "none" vise.log("flight_deck: no room for " .. g.key) end
			return -- one try at a time
		end
	end
	-- all of it stands there before the first shot, so nothing appears next to an explosion
	d.settle = (d.settle or 0) + dt
	if d.settle < 25 then for _, car in ipairs(d.cars) do if car.state == "coming" or car.state == "down" then return end end end
	d.state = "run"
	for _, g in ipairs(d.groups) do if g.state == "in" then d.any = true end end
	if d.any then
		say(J, d, #d.groups > 1 and "Eyes on. " .. #d.groups .. " targets in the area. Come around as often as you need." or "Eyes on the target. Hit one and the rest may go with it.")
	end
end

-- Blowing it up ----------------------------------------------------------------------
local function live(car) return car.state == "in" or car.state == "down" or car.state == "coming" end

local function blow(J, d, car, blast)
	if car.state == "burnt" or car.state == "gone" then return end
	car.state = "burnt"
	if car.v then
		W.freeze(car.v, false)
		W.explode(car.v)
		W.release(car.p)
		W.release(car.v)
	end
	blast.n = blast.n + 1
	-- fuel, ammunition: the closer the next one stands, the surer it goes too
	for _, o in ipairs(d.cars) do
		if o ~= car and (o.state == "in" or o.state == "down") and not o.fuse then
			local n = math.sqrt((o.x - car.x) ^ 2 + (o.y - car.y) ^ 2 + (o.z - car.z) ^ 2)
			if n < REACH and J.rnd() < clamp(1 - (n - BLAST) / (REACH - BLAST), 0, 1) then
				o.fuse = true
				blast.left = blast.left + 1
				table.insert(d.bang, { car = o, t = 0.25 + n * 0.02 + J.rnd() * 0.35, blast = blast })
			end
		end
	end
end

local function new_blast(J, d, car)
	local b = { n = 0, left = 0 }
	d.blast = b
	blow(J, d, car, b)
	b.check = true
end

local function burn(J, d, dt)
	for i = #d.bang, 1, -1 do
		local b = d.bang[i]
		b.t = b.t - dt
		if b.t <= 0 then
			table.remove(d.bang, i)
			b.blast.left = b.blast.left - 1
			blow(J, d, b.car, b.blast)
		end
	end
	local b = d.blast
	if b and b.left <= 0 then
		d.blast = nil
		if b.n >= 3 then
			J.bonus("Chain reaction", 12 * b.n)
			J.flash = { "Chain reaction, " .. b.n .. " at once!", 2.5 }
			say(J, d, "Beautiful. One shot, " .. b.n .. " of them.")
		end
	end
end

-- Hunting ------------------------------------------------------------------------------
-- How far off the nose something on the ground is. Down counts for less than sideways: you look down at all of it.
local function aim(P, car, heli)
	local x, y, z = car.x - P.x, car.y - P.y, car.z + 1 - P.z
	local flat = math.max(1, math.sqrt(x * x + y * y))
	local n = math.sqrt(flat * flat + z * z)
	local side = math.abs(wrap(math.atan2(-x, y) - math.atan2(-P.dx, P.dy)))
	local down = math.abs(math.atan2(z, flat) - math.asin(clamp(P.dz, -1, 1)))
	return n, math.sqrt((side / (heli and 0.32 or 0.2)) ^ 2 + (down / (heli and 0.85 or 0.42)) ^ 2)
end

local function lock(J, d, dt)
	local P, heli = d.me, J.def.kind == "heli"
	local best, off = nil, 1
	for _, c in ipairs(d.cars) do
		if c.state == "in" and not c.fuse then
			local n, o = aim(P, c, heli)
			c.n = n
			if c == d.target then o = o * 0.55 end
			if n > (heli and 45 or 90) and n < 1500 and o < off then best, off = c, o end
		end
	end
	if best ~= d.target then
		-- on to the next one in the same group: still locked
		if not (best and d.target and best.g == d.target.g and d.target.state == "in") then d.lock = 0 end
		d.target = best
	end
	d.lock = best and math.min(1, d.lock + dt / LOCK) or 0
	d.reload = d.missiles < MISSILES and d.reload + dt or 0
	if d.reload > RELOAD then d.missiles, d.reload = d.missiles + 1, 0 end
	d.cool = math.max(0, d.cool - dt)
	J.arm(best ~= nil and d.lock >= 1 and d.missiles > 0 and d.cool <= 0, function() S.fire(J, d) end, J.weapon == "gun" or J.weapon == nil and best ~= nil and best.n < 400)
	-- your own cannon: explosive shells you can see, with a little help
	d.gun = (d.gun or 0) - dt
	if d.gun <= 0 and J.weapon ~= "missile" and J.firing() then
		d.gun = 0.3
		local x, y, z = W.pos(J.ac)
		if x then
			local c = best and best.n < 800 and best or nil
			Fx.burst(J.ac, x, y, z, P.dx, P.dy, P.dz, c and c.x or x + P.dx * 700, c and c.y or y + P.dy * 700, c and c.z + 1 or z + P.dz * 700, c and 6 or 14, J.rnd)
			local gx, gy, gz
			if c then
				-- all around it, and now and then right on it
				local r = J.rnd() < 0.7 and 1.5 or 7
				gx, gy, gz = c.x + (J.rnd() - 0.5) * r, c.y + (J.rnd() - 0.5) * r, c.z
				if r < 2 then
					c.hp = (c.hp or 1) - 0.36
					Fx.hit(c.v, 1)
				end
			else gx, gy, gz = Fx.lands(x, y, z, P.dx, P.dy, P.dz) end
			if gx and (gx - x) ^ 2 + (gy - y) ^ 2 + (gz - z) ^ 2 > 2500 then W.shell(gx, gy, gz + 0.3, 0.5) end
			if c and c.hp and c.hp <= 0 then new_blast(J, d, c) end
		end
	end
end

function S.fire(J, d)
	local c, P = d.target, d.me
	if not c or c.state ~= "in" or d.missiles <= 0 or d.cool > 0 then return end
	d.missiles, d.fired, d.cool, d.shot = d.missiles - 1, (d.fired or 0) + 1, 1.3, true
	J.flash = { "Missile away", 1.2 }
	Fx.missile({ x = P.x + P.dx * 10, y = P.y + P.dy * 10, z = P.z + P.dz * 10 - 1.6, dx = P.dx, dy = P.dy, dz = P.dz, speed = J.T.speed,
		aim = function()
			if J.strike ~= d or c.state ~= "in" then return nil end
			return c.x, c.y, c.z + 0.8
		end,
		done = function(hit)
			d.shot = false
			if J.strike == d and hit and c.state == "in" and not c.fuse then new_blast(J, d, c) end
		end })
end

-- The one danger is the target as a whole: a truck with missiles. It gives you time to get out of the way.
local function defence(J, d, dt)
	local gun
	for _, c in ipairs(d.cars) do if c.armed and c.state == "in" then gun = c end end
	local m = d.sam
	if m then
		if d.spin > 0.5 then m.turned = true end
		if (J.T.agl or 99) < 45 then m.low = true end
		J.line = "Missile! Turn hard or get low"
		m.t = m.t + dt
		if m.t > 14 then d.sam = nil end
		return true
	end
	if not gun then return false end
	if d2(gun.x, gun.y, d.me.x, d.me.y) > 1300 or (J.T.agl or 0) < 45 then return false end
	d.warn = d.warn - dt
	if d.warn > 0 then return false end
	d.warn = 15 + J.rnd() * 9
	local shot = { t = 0 }
	d.sam = shot
	-- up first, then after you
	Fx.missile({ x = gun.x, y = gun.y, z = gun.z + 4, dx = 0, dy = 0, dz = 1, speed = 20,
		aim = function() if J.strike == d then return W.pos(J.ac) end return nil end,
		shaken = function() return shot.turned or shot.low end,
		done = function(hit)
			if J.strike ~= d or d.sam ~= shot then return end
			d.sam = nil
			if not hit then
				if shot.turned or shot.low then
					J.flash = { "It missed you", 2 }
					J.bonus("Dodged a missile", 15)
				end
				return
			end
			d.hull, d.hit = d.hull - 0.34, 1.5
			Fx.blast(J.ac)
			Fx.jolt(0.9)
			Fx.hurt(d.me_fx, J.ac, d.hull)
			J.flash = { "You're hit!", 2 }
			say(J, d, "You're hit! Get that launcher before it fires again.")
		end })
	say(J, d, "Missile launch! Turn hard or get below " .. J.height(45) .. "!")
	return true
end

local function car_tick(J, d, car, dt)
	if car.state == "down" then
		if not W.valid(car.v) then car.state = "gone" return end
		if car.down and car.down.step(dt) then
			car.down = nil
			if not car.g.move then W.freeze(car.v, true) end -- it can still be hit, but not fall through ground that unloads
			car.state = "in"
		end
		return
	end
	if car.state ~= "in" then return end
	if car.wheel then
		local ok = car.wheel.step(dt)
		if ok ~= nil then
			car.wheel = nil
			if ok then
				W.engine(car.v, true)
				local fx, fy = -math.sin(car.h), math.cos(car.h)
				local x, y, z = W.road(car.x + fx * 1300, car.y + fy * 1300, car.z)
				W.drive(car.p, car.v, x or car.x + fx * 1300, y or car.y + fy * 1300, z or car.z, 11)
				W.keep(car.p)
			else W.delete(car.p, "ped") car.p = nil end
		end
	end
	car.look = (car.look or J.rnd() * 0.4) - dt
	if car.look > 0 then return end
	car.look = 0.4
	if not W.valid(car.v) then car.state = "gone" W.delete(car.p, "ped") return end
	local x, y, z = W.pos(car.v)
	if x then car.x, car.y, car.z = x, y, z end
	-- your own guns, the game's missiles, or a neighbour's explosion
	if not car.fuse and (W.dead(car.v) or not W.driveable(car.v) or math.min(W.engine_health(car.v), W.body_health(car.v)) < 0.45) then
		if d.blast then blow(J, d, car, d.blast) else new_blast(J, d, car) end
	end
end

function S.tick(J, dt)
	local d, T = J.strike, J.T
	if not d or not T.fx then return nil end
	d.t, d.says, d.hit = d.t + dt, math.max(0, d.says - dt), math.max(0, d.hit - dt)
	local pitch = math.rad(T.pitch or 0)
	local c = math.cos(pitch)
	local n = math.max(0.01, math.sqrt(T.fx ^ 2 + T.fy ^ 2))
	local dx, dy, dz = T.fx / n * c, T.fy / n * c, math.sin(pitch)
	if d.me then
		local turned = math.acos(clamp(d.me.dx * dx + d.me.dy * dy + d.me.dz * dz, -1, 1)) / math.max(dt, 0.01)
		d.spin = d.spin + (clamp(turned / 0.38, 0, 1) - d.spin) * math.min(1, dt * 3)
	end
	d.me = { x = T.x, y = T.y, z = T.z, dx = dx, dy = dy, dz = dz }
	local away = d2(T.x, T.y, d.leg.x, d.leg.y)
	J.score.hull = clamp(d.hull, 0, 1)
	J.dist = away
	if d.state == "wait" then
		J.line = "Fly to " .. d.leg.name
		if away > NEAR then return nil end
		d.state = "build"
	end
	for _, car in ipairs(d.cars) do car_tick(J, d, car, dt) end
	if d.state == "build" then
		J.line = "Almost there. Look for them on the ground"
		build(J, d, dt)
		if d.state ~= "run" then return nil end
	end
	burn(J, d, dt)
	lock(J, d, dt)
	-- what is left
	local groups, cars, nearest = 0, 0, nil
	for _, g in ipairs(d.groups) do
		if g.state == "in" then
			local left, first = 0, nil
			for _, car in ipairs(g.cars) do
				if live(car) then
					left = left + 1
					if car.state == "in" then
						first = first or car
						car.n = car.n or 1e9
						if not nearest or car.n < nearest.n then nearest = car end
					end
				end
			end
			if left == 0 then
				g.state = "done"
				J.unblip(g.key)
				d.done = (d.done or 0) + 1
				J.bonus("Targets destroyed", 25)
			else
				groups, cars = groups + 1, cars + left
				if first and g.on ~= first then g.on = first J.blip_entity(g.key, first.v, "foe") end
			end
		end
	end
	if d.hull < 0.01 then
		W.set_engine_health(J.ac, 0.55)
		J.fail("Your aircraft took too many hits. Get it down if you can.")
		return nil
	end
	if groups == 0 and #d.bang == 0 and not d.blast then
		J.marker = nil
		J.arm(false)
		vise.log(("flight_deck: %s clear in %.0f s, %d missiles, aircraft %.0f%%"):format(d.leg.name, d.t, d.fired or 0, d.hull * 100))
		if not d.any then say(J, d, "They cleared out before we got here. Moving on.")
		else say(J, d, "Nothing left down there. Good work.") end
		return "done"
	end
	local warned = defence(J, d, dt)
	local m = d.target or nearest
	d.nearest = m
	if m then J.mark(m.x, m.y, m.z + 3, m == d.target and d.lock >= 1 and "LOCKED" or m.armed and "Launcher" or "Target") else J.marker = nil end
	if not warned then
		J.line = (groups == 1 and "1 target left, " or groups .. " targets left, ") .. (cars == 1 and "1 vehicle" or cars .. " vehicles")
	end
	return nil
end

-- The same small radar as in a dogfight.
function S.radar(J)
	local d = J.strike
	if not d or d.state ~= "run" or not d.me then return nil end
	local dots = {}
	for _, c in ipairs(d.cars) do if c.state == "in" then table.insert(dots, { x = c.x, y = c.y, side = c.armed and "guest" or "foe", mark = c == d.target }) end end
	if #dots == 0 then return nil end
	local g = { sky = true, word = "Target", dots = dots, me = d.me, lock = d.lock, missiles = d.missiles, weapon = J.weapon, target = d.target ~= nil, shot = d.shot == true, alert = d.sam and "Missile! Turn or get low" or nil }
	local c = d.nearest
	if c then
		local ahead = (c.x - d.me.x) * d.me.dx + (c.y - d.me.y) * d.me.dy
		local side = (c.x - d.me.x) * d.me.dy - (c.y - d.me.y) * d.me.dx
		local hour = math.floor(math.deg(math.atan2(side, ahead)) / 30 + 0.5) % 12
		g.clock, g.n = hour == 0 and 12 or hour, c.n
	end
	return g
end

function S.clear(J, d)
	for _, g in ipairs(d.groups) do J.unblip(g.key) end
	for _, c in ipairs(d.cars) do
		if live(c) then
			W.delete(c.p, "ped")
			W.delete(c.v, "vehicle")
			c.state = "gone"
		end
	end
end
function S.stop(J)
	local d = J.strike
	if not d then return end
	J.strike = nil
	Fx.mend(d.me_fx)
	Fx.clear()
	S.clear(J, d)
end

return S
