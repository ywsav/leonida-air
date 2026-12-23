--!nonstrict
-- Copyright (c) 2026 ywsav. All rights reserved. Not open source, do not reuse or re-upload: see LICENSE.txt.
-- Sky Dominion: dogfights. Every jet is flown by FlightAce and only shown by the game, so nobody depends on how the
-- game's own pilots fly. Who hits whom is worked out here as well. Your guns and the game's own missiles count too.
local W = require("FlightWorld")
local D = require("FlightData")
local R = require("FlightRules")
local Ace = require("FlightAce")
local Fx = require("FlightFx")
local S = {}

local function d2(ax, ay, bx, by) return math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2) end
local function clamp(v, a, b) return math.max(a, math.min(b, v)) end

local MISSILES, RELOAD, LOCK = 6, 12, 1.2
local BINGO, LONG = 0.25, 540 -- fuel to go home with, and how long a fight goes on without a look at it
local AREA = 2300 -- how far from the middle the others stay
local LEVEL = { easy = { skill = -0.2, hit = 0.6, rounds = 2 }, normal = { skill = 0, hit = 1, rounds = 5 }, ace = { skill = 0.25, hit = 1.45, rounds = 10 } }
local CALL = { "Viper 2", "Viper 3", "Viper 4", "Viper 5" }

-- Setting up ----------------------------------------------------------------------
-- tail: only a partner on your wing, for the air cargo escort.
function S.begin(J, tail)
	local c = J.c
	local sky = D.find(D.sky, c.sky)
	local d = { sky = sky, tail = tail, t = 0, air = 0, state = "wait", jets = {}, hull = 1, missiles = MISSILES, lock = 0, reload = 0, kills = 0, lost = 0,
		wave = 0, sent = 0, guard = 1, hold = 0, away = 0, says = 0, level = LEVEL[J.enemy_level()] or LEVEL.normal, floor = {}, spin = 0, me_fx = {}, cool = 0, fought = 0, waves = sky and sky.waves }
	d.rounds = d.level.rounds -- missiles they have for you, all together
	local a = c.arena
	if a then d.x, d.y, d.base = a.x, a.y, math.max(0, a.z or 0) end
	J.dog = d
	return d
end

local function say(J, d, who, text, gap)
	if d.says > 0 and gap then return end
	d.says = gap or 4
	J.say(who, text)
end

-- Ground height, remembered on a coarse grid. Where the map isn't loaded it is taken to be as high as the airfield there.
local order
local function floor(d)
	return function(x, y)
		local k = math.floor(x / 60) * 100000 + math.floor(y / 60)
		local g = d.floor[k]
		if g == nil then
			if (d.probes or 0) <= 0 then return (d.base or 0) + 30 end
			d.probes = d.probes - 1
			g = W.ground(x, y, 1400) or false
			if g then d.floor[k] = g else return (d.base or 0) + 30 end
		end
		return g
	end
end

-- One more jet in the air. o: side ("foe", "friend", "guest"), key, models, x, y, z, h, skill, name, heavy.
local function send(J, d, o)
	local f = { side = o.side, key = o.key, name = o.name, state = "coming", hp = 1, fx = {}, path = 0, rack = 6 + J.rnd() * 10, t = 0, think = J.rnd() * 0.2, gun = J.rnd() * 0.5, look = J.rnd() * 0.3, real = 0 }
	table.insert(d.jets, f)
	W.spawn("vehicle", o.models, o.x, o.y, o.z, o.h, function(v)
		if J.dog ~= d or not W.valid(v) then f.state = "gone" W.delete(v, "vehicle") return end
		f.v = v
		W.freeze(v, true)
		W.spawn("ped", o.side == "foe" and D.people.hostile or o.side == "guest" and D.people.pilot or D.people.military, o.x, o.y, o.z + 5, o.h, function(p)
			if J.dog ~= d or not p or not W.valid(v) then f.state = "gone" W.delete(v, "vehicle") W.delete(p, "ped") return end
			f.p = p
			W.calm(p)
			f.wheel = W.take_wheel(p, v)
			f.state = "seating"
		end)
	end)
	f.make = function()
		local x, y, z = W.pos(f.v)
		f.a = Ace.new({ x = x or o.x, y = y or o.y, z = z or o.z, h = o.h, skill = clamp((o.skill or 0.5) + (o.side == "foe" and d.level.skill or 0), 0.05, 1), luck = J.rnd(),
			cruise = o.cruise, rate = o.rate, heavy = o.heavy })
		f.pace = not o.cruise
		f.a.out, f.a.back, f.a.up = o.out or 40, o.back or 45, o.up or 4
	end
	return f
end

local LAZER
local function lazer() LAZER = LAZER or { D.aircraft.lazer.hash } return LAZER end

local function place_foes(J, d, n, skill, heli)
	-- ahead of you, spread out, high enough, and coming your way
	local P = d.me
	local h = math.sqrt(P.dx ^ 2 + P.dy ^ 2)
	local fx, fy = P.dx / h, P.dy / h
	-- from the side of the fight's middle, so nobody starts out over your shoulder
	local mx, my = d.x - P.x, d.y - P.y
	local m = math.sqrt(mx * mx + my * my)
	if m > 700 then fx, fy = mx / m, my / m end
	for i = 1, n do
		d.sent = d.sent + 1
		local side = (i - (n + 1) / 2) * 240
		local ahead = 1500 + (i % 2) * 180
		local x, y = P.x + fx * ahead - fy * side, P.y + fy * ahead + fx * side
		d.probes = 4
		local g = floor(d)(x, y)
		local z = clamp(P.z + (J.rnd() - 0.3) * 160, g + (heli and 160 or 320), g + 900)
		local chopper = heli and i <= heli
		send(J, d, { side = "foe", key = "sky" .. d.sent, models = chopper and { D.aircraft.buzzard.hash, D.aircraft.maverick.hash } or lazer(), x = x, y = y, z = z,
			h = math.atan2(-(P.x - x), P.y - y), skill = skill + (i == 1 and d.wave == #d.waves and 0.15 or 0), cruise = chopper and 52 or nil, rate = chopper and 0.5 or nil })
	end
end

local function send_wings(J, d)
	local names = {}
	if J.wing_mate then table.insert(names, J.wing_mate) end
	local want = d.tail and 0 or d.sky.wings or 0
	for i = 1, want do if #names < math.max(want, J.wing_mate and 1 or 0) then table.insert(names, CALL[i]) end end
	local P = d.me
	for i, name in ipairs(names) do
		local sd = i % 2 == 1 and 1 or -1
		local back, out = 420 + i * 60, sd * (70 + i * 30)
		send(J, d, { side = "friend", key = "wing" .. i, name = name, models = lazer(), x = P.x - P.dx * back + P.dy * out, y = P.y - P.dy * back - P.dx * out, z = P.z + 25 + i * 8,
			h = math.atan2(-P.dx, P.dy), skill = name == J.wing_mate and 0.75 or 0.6, out = sd * (38 + math.floor((i - 1) / 2) * 34), back = 42 + math.floor((i - 1) / 2) * 34, up = 5 })
	end
	d.wings = #names
end

-- An airliner that somebody bothers, or that was taken.
local function send_guest(J, d)
	local g = floor(d)(d.x, d.y)
	send(J, d, { side = "guest", key = "guest", name = d.sky.guest, models = { D.aircraft.shamal.hash, D.aircraft.nimbus.hash }, x = d.x + 700, y = d.y, z = g + 480, h = 0, skill = 0.3,
		cruise = 62, rate = 0.075, heavy = true })
end

-- Each frame ------------------------------------------------------------------------
local function leave(f, state)
	f.state = state or "gone"
	Fx.mend(f.fx)
	W.release(f.p)
	W.release(f.v)
end
local function remove(f)
	f.state = "gone"
	Fx.mend(f.fx)
	W.delete(f.p, "ped")
	W.delete(f.v, "vehicle")
end

function S.frame(J, dt)
	local d = J.dog
	if not d or dt <= 0 then return end
	dt = W.game_time(math.min(dt, 0.1))
	if dt <= 0 then return end
	for _, f in ipairs(d.jets) do
		if (f.state == "in" or f.state == "off") and W.valid(f.v) then
			local x, y, z = W.pos(f.v)
			if x then
				local a = f.a
				if not f.carry then a.x, a.y, a.z = x, y, z end
				local pitch, roll, h, vx, vy, vz = Ace.fly(a, dt)
				f.path = f.path + a.speed * dt
				if f.carry then
					-- the game holds this one still: carried along instead
					a.x, a.y, a.z = a.x + vx * dt, a.y + vy * dt, a.z + vz * dt
					W.place(f.v, a.x, a.y, a.z)
				end
				W.fly(f.v, pitch, roll, h, vx, vy, vz)
			end
		end
	end
	-- the mark on screen moves with the jet, not ten times a second
	local f = d.nearest
	if f and f.state == "in" and J.marker and J.marker.dog then J.marker.x, J.marker.y, J.marker.z = f.a.x, f.a.y, f.a.z + 5 end
end

-- Fighting ----------------------------------------------------------------------------
local function alive(d, side)
	local n = 0
	for _, f in ipairs(d.jets) do
		if f.side == side and (f.state == "in" or f.state == "seating" or f.state == "coming") then n = n + 1 end
	end
	return n
end
S.alive = alive

local function down(J, d, f, by)
	if f.state ~= "in" then return end
	J.unblip(f.key)
	vise.log("flight_deck: " .. f.key .. " down, by " .. tostring(by))
	W.explode(f.v)
	Fx.burning(f.v)
	leave(f, "down")
	if f.side == "foe" then
		d.kills = d.kills + 1
		if by == "you" then
			J.bonus("Bandit down", 70)
			J.flash = { "Bandit down!", 2.5 }
			say(J, d, "Overlord", ({ "Splash one! Great kill.", "Good kill. That's one less.", "He's going down!" })[d.kills % 3 + 1])
		else
			J.bonus("Wingman's kill", 25)
			say(J, d, by, ({ "Got him!", "Splash one.", "That's a kill." })[d.kills % 3 + 1])
		end
	elseif f.side == "friend" then
		d.lost = d.lost + 1
		say(J, d, "Overlord", f.name .. " is hit. He's out, he's safe. Stay on it.")
	end
end

-- Damage the game itself saw, from your guns or its missiles.
local function real_damage(J, d, f)
	if W.dead(f.v) or not W.driveable(f.v) then return true end
	local hurt = 1 - math.min(W.engine_health(f.v), W.body_health(f.v))
	if hurt > f.real + 0.01 then
		f.hp = f.hp - (hurt - f.real) * 1.8
		f.real = hurt
		f.by = "you"
	end
	return f.hp <= 0
end

-- A missile from a to whoever t is ("me" or a jet). sure: how likely it is to get there.
local function launch(J, d, from, v, t, sure, done, shaken)
	local miss = J.rnd() > sure
	Fx.missile({ x = from.x + from.dx * 10, y = from.y + from.dy * 10, z = from.z + from.dz * 10 - 1.6, dx = from.dx, dy = from.dy, dz = from.dz, speed = from.speed, miss = miss,
		aim = function()
			if J.dog ~= d then return nil end
			if t == "me" then return W.pos(J.ac) end
			if t.state ~= "in" then return nil end
			return t.a.x, t.a.y, t.a.z
		end,
		near = function()
			-- you see it pull away, and whether that was enough
			if t ~= "me" and (miss or J.rnd() < 0.35) and not t.a.heavy then Ace.jink(t.a, J.rnd) if not miss then t.a.dodge = 0.35 end end
		end, done = done, shaken = shaken })
end

function S.fire(J, d)
	local f = d.target
	if not f or f.state ~= "in" or d.missiles <= 0 or d.cool > 0 then return end
	d.missiles, d.cool, d.shot = d.missiles - 1, 1.6, true
	J.flash = { "Missile away", 1.4 }
	local dodge = f.a.state == "break" and 0.2 + 0.3 * f.a.skill or 0.05 + 0.1 * f.a.skill
	launch(J, d, d.me, J.ac, f, 0.97 - dodge, function(hit)
		d.shot = false
		if J.dog ~= d then return end
		if hit and f.state == "in" then down(J, d, f, "you")
		elseif f.state == "in" then
			J.flash = { f.a.climb and f.a.climb < 0 and "It dodged, he dove under it" or "It dodged, he pulled away", 2.4 }
			say(J, d, "Overlord", "He slipped it. Get behind him and try again.", 6)
		end
	end)
end

local function lock(J, d, dt)
	local P = d.me
	d.cool = math.max(0, d.cool - dt)
	local best, off = nil, 0.27
	for _, f in ipairs(d.jets) do
		if f.side == "foe" and f.state == "in" then
			local n, o = Ace.see(P, f.a)
			f.n, f.o = n, o
			if f == d.target then o = o * 0.5 end -- it doesn't jump from one to the next
			if n > 90 and n < 1500 and o < off then best, off = f, o end
		end
	end
	if best ~= d.target then d.target, d.lock = best, 0 end
	if best then d.lock = math.min(1, d.lock + dt / LOCK) else d.lock = 0 end
	d.reload = d.missiles < MISSILES and d.reload + dt or 0
	if d.reload > RELOAD then d.missiles, d.reload = d.missiles + 1, 0 end
	J.arm(best ~= nil and d.lock >= 1 and d.missiles > 0 and d.cool <= 0, function() S.fire(J, d) end, best ~= nil and best.n < 450)
	-- Your own cannon: explosive shells you can see, and a little help. Close to the middle of your sight counts as on it.
	d.gun = (d.gun or 0) - dt
	if d.gun <= 0 and J.firing() then
		d.gun = 0.3
		local x, y, z = W.pos(J.ac)
		if x then
			local near = best and best.n < 900 and best.o < 0.2
			local a = near and best.a or nil
			Fx.burst(J.ac, x, y, z, P.dx, P.dy, P.dz, a and a.x + a.dx * a.speed * best.n / 900 or x + P.dx * 700, a and a.y + a.dy * a.speed * best.n / 900 or y + P.dy * 700,
				a and a.z + a.dz * a.speed * best.n / 900 or z + P.dz * 700, near and 9 or 14, J.rnd)
			if near and J.rnd() < 0.9 - best.o * 2.5 - best.n / 1800 then
				best.hp = best.hp - 0.24
				Fx.hit(best.v, J.rnd() < 0.5 and 1 or -1)
				if best.n > 60 then W.shell(a.x - a.dx * 4, a.y - a.dy * 4, a.z, 0.3) end
				if best.hp <= 0 then down(J, d, best, "you") end
			elseif not near then
				local gx, gy, gz = Fx.lands(x, y, z, P.dx, P.dy, P.dz)
				if gx and (gx - x) ^ 2 + (gy - y) ^ 2 > 3600 then W.shell(gx, gy, gz + 0.3, 0.5) end
			end
		end
	end
end

local function hurt_me(J, d, much, jolt)
	d.hull, d.hit = d.hull - much, 1.2
	Fx.hit(J.ac, J.rnd() < 0.5 and 1 or -1)
	Fx.jolt(jolt)
	Fx.hurt(d.me_fx, J.ac, d.hull)
end

local function guns(J, d, f, dt)
	f.gun = f.gun - dt
	f.rack = f.rack - dt
	if f.gun > 0 then return end
	f.gun = 0.5
	local t = f.at
	if not t or t == "post" then return end
	local b = t == "me" and d.me or t.a or t
	if not b or not b.dx then return end
	local a = f.a
	-- now and then a missile, with time to get out of its way
	if f.rack <= 0 and not t.ext and t.side ~= "guest" and (t ~= "me" or d.rounds > 0 and not d.inbound) then
		local n, off = Ace.see(a, b)
		if n > 260 and n < 1100 and off < 0.3 then
			f.rack = (18 + J.rnd() * 14) / (f.side == "foe" and d.level.hit or 1)
			if t == "me" then
				d.inbound, d.rounds = true, d.rounds - 1
				d.dodged = false
				say(J, d, "Overlord", "Missile on you! Break, turn hard!")
				launch(J, d, a, f.v, "me", 1, function(hit)
					d.inbound = nil
					if J.dog ~= d then return end
					if not hit then
						if not d.dodged then return end
						J.flash = { "It missed you", 2 }
						J.bonus("Dodged a missile", 20)
					else
						hurt_me(J, d, 0.26 * math.min(1.2, d.level.hit), 0.9)
						Fx.blast(J.ac)
						J.flash = { "You're hit!", 2 }
					end
				end, function() return d.dodged end)
			else
				launch(J, d, a, f.v, t, f.side == "foe" and 0.3 or 0.5, function(hit)
					if J.dog == d and hit and t.state == "in" then
						t.hp = t.hp - 0.7
						if t.hp <= 0 then down(J, d, t, f.name or "a bandit") else Fx.blast(t.v) end
					end
				end)
			end
			return
		end
	end
	local q = Ace.shot(a, b)
	if q <= 0 then return end
	Fx.burst(f.v, a.x, a.y, a.z, a.dx, a.dy, a.dz, b.x + b.dx * b.speed * 0.3, b.y + b.dy * b.speed * 0.3, b.z + b.dz * b.speed * 0.3, 6 + 16 * (1 - q), J.rnd)
	local p = q * (0.35 + 0.4 * a.skill)
	if t == "me" then
		-- a hard turn throws the aim off
		if J.rnd() < p * (1 - 0.65 * d.spin) * d.level.hit then
			hurt_me(J, d, 0.1, 0.22)
			say(J, d, "Overlord", "You're taking hits! Break off, turn hard!", 9)
		end
	elseif t.side == "guest" then
		if J.rnd() < p then d.guard = d.guard - 0.02 Fx.hit(t.v, 1) end
	elseif t.ext then
		if J.rnd() < p * 0.55 then t.hit(f.name) end
	elseif J.rnd() < p then
		t.hp = t.hp - (f.side == "foe" and 0.12 or 0.24)
		Fx.hit(t.v, J.rnd() < 0.5 and 1 or -1)
		if t.hp <= 0 and t.state == "in" then down(J, d, t, f.name or "a bandit") end
	end
end

-- Who goes for whom. Never more than two on you at once.
local function pick(J, d, f)
	local a = f.a
	local best, near
	local function look(t, b, extra)
		local n = Ace.see(a, b) + (extra or 0) - (f.at == t and 350 or 0)
		if not near or n < near then best, near = t, n end
	end
	if f.side == "foe" then
		local on_me = 0
		for _, o in ipairs(d.jets) do if o ~= f and o.state == "in" and o.at == "me" then on_me = on_me + 1 end end
		local guest
		for _, o in ipairs(d.jets) do
			if o.state == "in" then
				if o.side == "friend" then look(o, o.a, 150) elseif o.side == "guest" and not d.sky.taken then guest = o end
			end
		end
		if guest and on_me >= 1 then look(guest, guest.a, -400) elseif guest then look(guest, guest.a) end
		if d.sky.post and on_me >= 1 then return "post" end
		if on_me < 2 then look("me", d.me, f.at == "me" and 0 or 60) end
		return best or "me"
	end
	-- friends: whoever is behind you first, then the closest that nobody else has
	for _, o in ipairs(d.foes(d)) do
		local taken = 0
		for _, q in ipairs(d.jets) do if q ~= f and q.side == "friend" and q.at == o then taken = taken + 1 end end
		look(o, o.a or o, (taken > 0 and 700 or 0) - ((o.at == "me" and Ace.shot(o.a, d.me) > 0) and 900 or 0))
	end
	if near and near > 4200 then return nil end
	return best
end

local function my_foes(d)
	local out = {}
	for _, o in ipairs(d.jets) do if o.side == "foe" and o.state == "in" then table.insert(out, o) end end
	return out
end
-- The attackers of an air cargo escort, for a partner who came along in a jet.
local function escort_foes(J, hit)
	return function()
		local out = {}
		local e = J.escort
		for _, o in ipairs(e and e.foes or {}) do
			if o.state == "in" and W.valid(o.v) then
				local x, y, z = W.pos(o.v)
				if x then
					local h = W.heading(o.v) or 0
					o.view = o.view or { ext = true, side = "foe", hit = function(name) hit(J, e, o, name) end }
					local b = o.view
					b.x, b.y, b.z, b.dx, b.dy, b.dz, b.speed = x, y, z, -math.sin(h), math.cos(h), 0, 40
					table.insert(out, b)
				end
			end
		end
		return out
	end
end

local function mind(J, d, f, dt)
	f.think = f.think - dt
	if f.think > 0 then return end
	local step = 0.2
	f.think = step
	local a = f.a
	d.probes = 3
	-- as fast as you fly, a little less for the newer ones: nobody is left behind or can't be caught
	if f.pace and d.pace then a.cruise = clamp(d.pace * (0.84 + 0.12 * a.skill), 70, 175) end
	local w = { floor = floor(d), top = (d.base or 0) + 1300, x = d.x, y = d.y, r = d.x and AREA }
	local around = { d.me }
	for _, o in ipairs(d.jets) do if o ~= f and o.state == "in" then table.insert(around, o.a) end end
	if f.side == "guest" then Ace.think(a, nil, {}, around, w, step, J.rnd) return end
	local after, target = {}, nil
	if f.side == "foe" then
		table.insert(after, d.me)
		for _, o in ipairs(d.jets) do if o.state == "in" and o.side == "friend" then table.insert(after, o.a) end end
	else
		for _, o in ipairs(d.jets) do if o.state == "in" and o.side == "foe" then table.insert(after, o.a) end end
		w.lead = d.me
	end
	f.at = f.state == "in" and pick(J, d, f) or nil
	local t = f.at
	if t == "me" then target = d.me
	elseif t == "post" then
		-- low passes over the place they came for
		target = { x = d.x + math.cos(f.t * 0.4 + #f.key) * 160, y = d.y + math.sin(f.t * 0.4 + #f.key) * 160, z = d.base + 190, dx = a.dx, dy = a.dy, dz = 0, speed = 20 }
		if d2(a.x, a.y, d.x, d.y) < 650 then d.guard = d.guard - step * 0.0032 * d.level.hit end
	elseif t then target = t.a or t end
	Ace.think(a, target, after, around, w, step, J.rnd)
end

-- Far from you the game doesn't fly a jet by the speed it is given here: it moves it along at whatever speed its own pilot
-- was told, seen in the game at 95 and at 250 m/s. So the pilot is always told the same speed and direction.
order = function(f, dt)
	local a = f.a
	f.wait = (f.wait or 0) - dt
	if f.wait > 0 or not W.valid(f.p) then return end
	local t = f.told
	if t and f.wait > -4 and math.abs(t.speed - a.speed) < math.max(1.5, a.speed * 0.02) and t.x * a.dx + t.y * a.dy + t.z * a.dz > 0.97 then return end
	f.told, f.wait = { speed = a.speed, x = a.dx, y = a.dy, z = a.dz }, 0.3
	local go = f.heli and W.fly_heli or W.fly_plane
	go(f.p, f.v, a.x + a.dx * 4000, a.y + a.dy * 4000, math.max(a.z + a.dz * 4000, 60), a.speed)
end

local function jet_tick(J, d, f, dt)
	f.t = f.t + dt
	if f.state == "seating" then
		local ok = f.wheel.step(dt)
		if ok == nil then return end
		f.wheel = nil
		vise.log("flight_deck: " .. f.key .. (ok and " is in the air" or " had no pilot"))
		if not ok then remove(f) return end
		W.freeze(f.v, false)
		W.engine(f.v, true)
		W.gear_up(f.v)
		f.make()
		f.heli = W.is_heli(f.v)
		if f.heli then W.rotors(f.v) end
		order(f, 0)
		W.shove(f.v, f.a.speed)
		W.lockable(f.v)
		f.state, f.t = "in", 0
		J.blip_entity(f.key, f.v, f.side == "foe" and "foe" or "friend")
		if f.side == "friend" then say(J, d, f.name, f.name == J.wing_mate and "Right behind you. Let's go hunting." or f.name .. ", on your wing.", 3) end
		return
	end
	if f.state == "off" then
		-- done: up and away, and gone once out of sight
		if f.t > 14 or not W.valid(f.v) then remove(f) else order(f, dt) end
		return
	end
	if f.state ~= "in" then return end
	if not W.valid(f.v) then J.unblip(f.key) remove(f) if f.side == "foe" then d.kills = d.kills + 1 end return end
	f.look = f.look - dt
	if f.look <= 0 then
		f.look = 0.3
		if real_damage(J, d, f) then
			if f.side == "guest" then d.guard = 0 end
			down(J, d, f, f.side == "foe" and "you" or "a bandit")
			return
		end
		Fx.hurt(f.fx, f.v, f.side == "guest" and d.guard or f.hp)
	end
	-- For the log: does it really go where it is told? Once for each jet.
	if not f.seen and f.t > 1 then f.seen = { f.a.x, f.a.y, f.a.z, f.t, f.path }
	elseif f.seen and f.seen[5] then
		local s = f.seen
		if f.t > 4 then
			s[5] = f.path - s[5]
			local h = W.heading(f.v) or 0
			local went = math.sqrt((f.a.x - s[1]) ^ 2 + (f.a.y - s[2]) ^ 2 + (f.a.z - s[3]) ^ 2)
			if went < s[5] * 0.15 and s[5] > 60 then f.carry = true end
			vise.log(("flight_deck: %s moved %.0f m of %.0f, told %.0f m/s, does %.0f m/s, nose off %.0f, you %.0f m/s%s"):format(f.key, went, s[5], f.a.speed, W.speed(f.v) or -1,
				math.abs(math.deg((h - math.atan2(-f.a.dx, f.a.dy) + math.pi) % (2 * math.pi) - math.pi)), d.me.speed, f.carry and ", carried from now on" or ""))
			s[5] = nil
		end
	end
	mind(J, d, f, dt)
	order(f, dt)
	if f.side ~= "guest" then guns(J, d, f, dt) end
end

local function send_off(J, d)
	for _, f in ipairs(d.jets) do
		if f.state == "in" and f.side ~= "foe" then
			J.unblip(f.key)
			f.state, f.t, f.at = "off", 0, nil
			f.a.wx, f.a.wy, f.a.wz, f.a.want = f.a.dx * 0.94, f.a.dy * 0.94, 0.33, f.a.cruise * 1.3
		elseif f.state == "coming" or f.state == "seating" then remove(f) end
	end
	d.wings = 0
end

-- Called while flying, every tenth of a second. fight: the fight itself is on. Returns "done" when it is won.
function S.tick(J, dt, fight)
	local d, T = J.dog, J.T
	if not T.fx then return nil end
	d.t, d.says = d.t + dt, math.max(0, d.says - dt)
	local pitch = math.rad(T.pitch or 0)
	local c = math.cos(pitch)
	local n = math.max(0.01, math.sqrt(T.fx ^ 2 + T.fy ^ 2))
	local dx, dy, dz = T.fx / n * c, T.fy / n * c, math.sin(pitch)
	local old = d.me
	if old then
		local turned = math.acos(clamp(old.dx * dx + old.dy * dy + old.dz * dz, -1, 1)) / math.max(dt, 0.01)
		d.spin = d.spin + (clamp(turned / 0.38, 0, 1) - d.spin) * math.min(1, dt * 3)
	end
	if T.air and (T.speed or 0) > 40 then d.pace = (d.pace or T.speed) + (T.speed - (d.pace or T.speed)) * math.min(1, dt / 7) end
	d.me = { x = T.x, y = T.y, z = T.z, dx = dx, dy = dy, dz = dz, speed = math.max(20, T.speed or 60) }
	if not d.x then d.base = math.max(0, T.z - (T.agl or 0)) end
	d.foes = d.foes or d.tail and escort_foes(J, d.tail) or my_foes
	d.hit = math.max(0, (d.hit or 0) - dt)
	d.air = T.air and (T.agl or 0) > 70 and d.air + dt or 0
	if not d.wings and d.air > 4 then send_wings(J, d) end
	for _, f in ipairs(d.jets) do
		jet_tick(J, d, f, dt)
		if J.dog ~= d then return nil end
	end
	if d.wings and d.wings > 0 and J.leg.t == "land" and ((T.agl or 999) < 90 or not T.air) and d.air == 0 or d.wings and d.wings > 0 and J.leg.t == "land" and (J.dist or 1e9) < 1300 then
		say(J, d, "Overlord", "Your wing is breaking off. Good flying today.")
		send_off(J, d)
	end
	if d.tail or not fight then return nil end

	J.score.hull = clamp(d.hull, 0, 1)
	-- the next lot
	local foes = alive(d, "foe")
	local waves = d.waves
	if d.state == "wait" then
		d.state = "run"
		if d.sky.guest then send_guest(J, d) end
		d.quiet = 2.2
		say(J, d, "Overlord", d.sky.brief)
	end
	d.quiet = foes == 0 and (d.quiet or 0) + dt or 0
	if d.wave < #waves and d.quiet > 2 then
		d.wave = d.wave + 1
		d.quiet = 0
		local q = waves[d.wave]
		place_foes(J, d, q[1], q[2], q[3])
		if d.wave > 1 then say(J, d, "Overlord", "More of them inbound. " .. q[1] .. (q[1] == 1 and " bandit." or " bandits.")) end
		return nil
	end
	lock(J, d, dt)
	if d.inbound and d.spin > 0.5 then d.dodged = true end
	-- low on fuel, or up here for ages: everybody goes home, and those that are left will still be there
	d.fought = d.fought + dt
	d.look = (d.look or 0) - dt
	if d.look <= 0 then
		d.look = 2
		local fuel = J.uses_fuel() and W.fuel(J.ac) or nil
		d.fuel = fuel
		if J.uses_fuel() and (fuel and fuel < BINGO or d.fought > LONG) and foes > 0 and not d.inbound and d.hull > 0.01 then return S.break_off(J, d) end
	end
	-- who is behind you
	d.tailed = nil
	for _, f in ipairs(d.jets) do
		if f.side == "foe" and f.state == "in" and f.at == "me" and Ace.shot(f.a, d.me) > 0 then
			local m, off = Ace.see(d.me, f.a)
			if off > 1.6 and (not d.tailed or m < d.tailed.m) then
				local side = (f.a.x - d.me.x) * d.me.dy - (f.a.y - d.me.y) * d.me.dx
				d.tailed = { m = m, side = side > 0 and "right" or "left" }
			end
		end
	end
	d.chased = d.tailed and (d.chased or 0) + dt or 0
	d.called = math.max(0, (d.called or 0) - dt)
	if d.chased > 0.7 and d.called <= 0 and not d.inbound then
		d.called = 14
		say(J, d, "Overlord", "Bandit behind you! Break " .. d.tailed.side .. "!")
	end
	if d.hull < 0.01 then
		W.set_engine_health(J.ac, 0.55)
		J.fail("Your jet took too many hits. Get it down if you can.")
		return nil
	end
	if (d.sky.guest or d.sky.post) and d.guard < 0.01 then J.fail(d.sky.lost) return nil end
	-- stay in the fight
	if d2(T.x, T.y, d.x, d.y) > 5600 then
		d.away = d.away + dt
		J.line = "Get back to the fight (" .. math.max(0, math.ceil(30 - d.away)) .. ")"
		if d.away > 30 then J.fail("You left the fight.") end
		return nil
	end
	d.away = 0
	local target = d.target
	if not target then
		for _, f in ipairs(d.jets) do if f.side == "foe" and f.state == "in" and (not target or (f.n or 1e9) < (target.n or 1e9)) then target = f end end
	end
	d.nearest = target
	local more = 0
	for i = d.wave + 1, #waves do more = more + waves[i][1] end
	if foes > 0 then
		J.line = foes + more == 1 and "1 bandit left" or foes + more .. " bandits left"
		if d.sky.post or d.sky.guest and not d.sky.taken then J.line = J.line .. ", " .. (d.sky.post and "airfield " or "airliner ") .. math.ceil(d.guard * 100) .. "%" end
		if target then J.mark(target.a.x, target.a.y, target.a.z + 5, target == d.target and d.lock >= 1 and "LOCKED" or "Bandit") J.marker.dog = true end
		return nil
	end
	J.marker = nil
	if more > 0 then J.line = "Hold here, more coming" return nil end
	J.arm(false)
	-- The ones with the airliner are down: fly beside it until it gives up.
	if d.sky.taken then
		local g
		for _, f in ipairs(d.jets) do if f.side == "guest" and f.state == "in" then g = f end end
		if not g then J.fail(d.sky.lost) return nil end
		J.mark(g.a.x, g.a.y, g.a.z + 6, d.sky.guest)
		local near = Ace.see(d.me, g.a)
		if not d.told then d.told = true say(J, d, "Overlord", "Its escort is gone. Fly beside the airliner and show them who's in charge.") end
		if near < 330 then d.hold = d.hold + dt else d.hold = math.max(0, d.hold - dt * 0.5) end
		J.bar = { clamp(d.hold / 12, 0, 1), "Beside the airliner" }
		J.line = near < 330 and "Stay beside it" or "Fly up beside the airliner"
		if d.hold < 12 then return nil end
		J.bar = nil
		J.bonus("Hijackers gave up", 100)
	end
	J.score.hull = clamp(d.hull, 0, 1)
	if d.hull > 0.8 then J.bonus("Hardly a scratch", 60) end
	if d.lost == 0 and (d.sky.wings or 0) > 0 then J.bonus("Everybody comes home", 80) end
	vise.log(("flight_deck: %s won in %.0f s, jet %.0f%%, %d down, %d of yours lost, pace %.0f m/s"):format(d.sky.id, d.t, d.hull * 100, d.kills, d.lost, d.pace or 0))
	say(J, d, "Overlord", d.sky.won)
	J.marker = nil
	return "done"
end

-- For the small panel: everybody around you as dots, and what to do about them.
function S.radar(J)
	local d = J.dog
	if not d or not d.me or not J.T.air then return nil end
	local dots = {}
	for _, f in ipairs(d.jets) do
		if f.state == "in" then table.insert(dots, { x = f.a.x, y = f.a.y, side = f.side, mark = f == d.target }) end
	end
	for _, o in ipairs(d.tail and d.foes and d.foes(d) or {}) do table.insert(dots, { x = o.x, y = o.y, side = "foe" }) end
	if #dots == 0 then return nil end
	local mate
	for _, f in ipairs(d.jets) do
		if J.wing_mate and f.name == J.wing_mate then
			mate = f.state == "in" and f.name .. (f.at and " is in the fight" or " is with you") or (f.state == "coming" or f.state == "seating") and f.name .. " is on the way" or f.state == "down" and f.name .. " bailed out" or nil
		end
	end
	local g = { sky = true, dots = dots, me = d.me, lock = d.lock, missiles = d.missiles, target = d.target ~= nil, shot = d.shot == true, tailed = not d.inbound and d.tailed or nil, tail = d.tail, mate = mate, alert = d.inbound and "Missile! Turn hard" or d.fuel and d.fuel < BINGO + 0.08 and not d.tailed and "Fuel is getting low" or nil }
	local f = d.nearest
	if f and f.state == "in" then
		local n = Ace.see(d.me, f.a)
		local ahead = (f.a.x - d.me.x) * d.me.dx + (f.a.y - d.me.y) * d.me.dy
		local side = (f.a.x - d.me.x) * d.me.dy - (f.a.y - d.me.y) * d.me.dx
		local hour = math.floor(math.deg(math.atan2(side, ahead)) / 30 + 0.5) % 12
		g.clock, g.n, g.up = hour == 0 and 12 or hour, n, f.a.z - d.me.z
	end
	return g
end

-- Fuel is low. The bandits turn away as well; as many as are left come back when you do.
function S.break_off(J, d)
	local n, helis, skill = 0, 0, 0.45
	for _, f in ipairs(d.jets) do
		if f.side == "foe" and (f.state == "in" or f.state == "seating" or f.state == "coming") then
			n = n + 1
			if f.a then
				skill = f.a.skill - d.level.skill
				if f.a.cruise < 60 then helis = helis + 1 end
			end
		end
		if f.side ~= "friend" and f.state == "in" then
			J.unblip(f.key)
			f.state, f.t, f.at = "off", 0, nil
			local out = f.side == "foe" and 1 or 0.6
			f.a.wx, f.a.wy, f.a.wz, f.a.want = f.a.dx * 0.95, f.a.dy * 0.95, 0.3, f.a.cruise * (1 + 0.4 * out)
		elseif f.side ~= "friend" and (f.state == "coming" or f.state == "seating") then remove(f) end
	end
	local rest = { { n, clamp(skill, 0.2, 0.9), helis > 0 and helis or nil } }
	for i = d.wave + 1, #d.waves do table.insert(rest, d.waves[i]) end
	d.waves, d.state = rest, "home"
	J.arm(false)
	J.marker, J.bar = nil, nil
	vise.log(("flight_deck: %s broken off, fuel %s, %.0f s of fighting, %d down, %d left"):format(d.sky.id, d.fuel and math.floor(d.fuel * 100) .. "%" or "unknown", d.fought, d.kills, n))
	say(J, d, "Overlord", (d.fuel and d.fuel < BINGO and "You're low on fuel." or "You've been up there long enough.") .. " Everybody break off and land. We'll fill you up and send you back.")
	return "bingo"
end
-- How much of the job is done, 0 to 1.
function S.share(d)
	local left = 0
	for _, w in ipairs(d.waves) do left = left + w[1] end
	return d.kills / math.max(1, d.kills + left)
end
-- Fuel, missiles and a patched up jet: ready for the rest.
function S.rearm(J, d)
	d.hull, d.missiles, d.fought, d.reload, d.rounds, d.hold, d.away, d.quiet, d.told = 1, MISSILES, 0, 0, d.level.rounds, 0, 0, 0, nil
	d.state, d.wave, d.wings, d.air, d.target, d.inbound, d.fuel = "wait", 0, nil, 0, nil, nil, nil
	d.guard = math.max(d.guard, 0.6)
	for i = #d.jets, 1, -1 do if d.jets[i].state == "gone" or d.jets[i].state == "down" then table.remove(d.jets, i) end end
	Fx.mend(d.me_fx)
	W.refuel(J.ac)
	W.set_engine_health(J.ac, 1)
end

function S.stop(J)
	local d = J.dog
	if not d then return end
	J.dog, J.wing_mate = nil, nil
	Fx.mend(d.me_fx)
	Fx.clear()
	for _, f in ipairs(d.jets) do
		J.unblip(f.key)
		if f.state ~= "gone" and f.state ~= "down" then remove(f) end
	end
end

return S
