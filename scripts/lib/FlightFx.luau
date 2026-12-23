--!nonstrict
-- Copyright (c) 2026 ywsav. All rights reserved. Not open source, do not reuse or re-upload: see LICENSE.txt.
-- What a fight looks like: missiles that really fly and trail smoke, gunfire, and damage you can see on every jet.
-- The effects are the game's own. They were picked from the ones Kerosene's notes list as safe in this build.
local W = require("FlightWorld")
local Fx = {}

local CORE = 0xC27BFEA1
local FX = { smoke = 0x4CBF724C, jet = 0x88855907, fire = 0xC0315FC4, sparks = 0xD32DFE0C, flare = 0x50D6A685, blast = 0xE0DA16EA, muzzle = 0x2EF70754 }
local JOLT = 0x08C64645
local live = {} -- every looped effect that runs, so that none is ever left behind
local shots, rounds, brief = {}, {}, {}
Fx.live, Fx.shots, Fx.rounds = live, shots, rounds

local asked = false
local function ready()
	if W.call("STREAMING::HAS_NAMED_PTFX_ASSET_LOADED", "u32->b", CORE) == true then return true end
	if not asked then
		asked = true
		W.call("STREAMING::REQUEST_NAMED_PTFX_ASSET", "u32->", CORE)
	end
	return false
end
local function keep(h)
	if type(h) ~= "number" or h <= 0 then return nil end
	live[h] = true
	return h
end
local function at(fx, x, y, z, scale)
	if not ready() then return nil end
	W.call("GRAPHICS::USE_PARTICLE_FX_ASSET", "u32->", CORE)
	return keep(W.call("GRAPHICS::_START_PTFX_LOOPED_AT_COORD", "u32,v3,v3,f32,b,b,b,b,i32->i32", FX[fx], x, y, z, 0, 0, 0, scale, false, false, false, false, 0))
end
-- On an aircraft: right, ahead, up from its middle.
local function on(fx, v, x, y, z, scale)
	if not W.valid(v) or not ready() then return nil end
	W.call("GRAPHICS::USE_PARTICLE_FX_ASSET", "u32->", CORE)
	return keep(W.call("GRAPHICS::_START_PTFX_LOOPED_ON_ENTITY", "u32,h,v3,v3,f32,b,b,b,b,i32->i32", FX[fx], v, x, y, z, 0, 0, 0, scale, false, false, false, false, 0))
end
local function once(fx, v, x, y, z, scale)
	if not W.valid(v) or not ready() then return end
	W.call("GRAPHICS::USE_PARTICLE_FX_ASSET", "u32->", CORE)
	W.call("GRAPHICS::_START_PARTICLE_FX_NON_LOOPED_ON_ENTITY", "u32,h,v3,v3,f32,b,b,b,b,i32->u64", FX[fx], v, x, y, z, 0, 0, 0, scale, false, false, false, false, 0)
end
-- fade: what is already in the air stays and thins out.
local function off(h, fade)
	if not h or not live[h] then return end
	live[h] = nil
	W.call("GRAPHICS::STOP_PARTICLE_FX_LOOPED", "i32,b->", h, false)
	if not fade then W.call("GRAPHICS::REMOVE_PARTICLE_FX", "i32,b->", h, false) end
end

-- Damage --------------------------------------------------------------------------
-- health 1 to 0. Smoke first, then fire. Keeps its effects in the table it is given.
function Fx.hurt(s, v, health)
	local want = health < 0.36 and 2 or health < 0.72 and 1 or 0
	if want == (s.stage or 0) then return end
	Fx.mend(s)
	s.stage = want
	if want >= 1 then s.a = on("smoke", v, 0, -4.5, 0.3, want == 2 and 2.6 or 1.7) end
	if want == 2 then s.b = on("fire", v, 0, -4, 0.2, 0.9) end
end
function Fx.mend(s)
	off(s.a, true)
	off(s.b, true)
	s.a, s.b, s.stage = nil, nil, 0
end
-- Rounds going in.
function Fx.hit(v, side)
	local h = on("sparks", v, (side or 1) * 1.6, -1, 0.4, 1.6)
	if h then table.insert(brief, { h = h, left = 0.35 }) end
end
-- Something big going off right at it. Looks only: the damage is worked out by whoever asks.
function Fx.blast(v) once("blast", v, 0, -2, 0, 1.6) end
function Fx.burning(v)
	local h = on("fire", v, 0, -3, 0, 1.6)
	if h then table.insert(brief, { h = h, left = 5 }) end
end
function Fx.jolt(k) W.call("CAMERA::SHAKE_GAMEPLAY_CAM", "i32,f32->", JOLT, k) end

-- Gunfire -------------------------------------------------------------------------
-- Somebody else's burst: flashes at the nose and glowing shells on their way, a little spread. dx, dy, dz: where it points.
-- Your own cannon needs none of this: the game fires and draws real shells for it.
function Fx.burst(v, x, y, z, dx, dy, dz, tx, ty, tz, miss, rnd)
	if v then once("muzzle", v, 0, 7.2, -0.4, 2.2) end
	for i = 1, 4 do
		if #rounds >= 28 then return end
		local ax, ay, az = tx + (rnd() - 0.5) * miss, ty + (rnd() - 0.5) * miss, tz + (rnd() - 0.5) * miss
		local ox, oy, oz = x + dx * 9, y + dy * 9, z + dz * 9 - 0.6
		local n = math.max(1, math.sqrt((ax - ox) ^ 2 + (ay - oy) ^ 2 + (az - oz) ^ 2))
		table.insert(rounds, { x = ox, y = oy, z = oz, vx = (ax - ox) / n * 900, vy = (ay - oy) / n * 900, vz = (az - oz) / n * 900, wait = (i - 1) * 0.1, left = math.min(1.1, n / 900 + 0.15) })
	end
end

-- Where shells fired along a line come down, or nil when that is nowhere near.
function Fx.lands(x, y, z, dx, dy, dz)
	if dz > -0.04 then return nil end
	for n = 120, 960, 105 do
		local gx, gy, gz = x + dx * n, y + dy * n, z + dz * n
		local g = W.ground(gx, gy, gz + 107 * -dz + 40) -- from above the last step, which was still in the air
		if g and gz <= g + 2 then
			-- back up to where the line meets the ground
			local over = (g - gz) / -dz
			return gx - dx * over, gy - dy * over, g
		end
	end
	return nil
end

-- Where a missile leaves: under one wing, then under the other.
local wing = 1
function Fx.rail(x, y, z, dx, dy, dz)
	wing = -wing
	local flat = math.max(0.05, math.sqrt(dx * dx + dy * dy))
	return x + dx * 3 + dy / flat * 3.4 * wing, y + dy * 3 - dx / flat * 3.4 * wing, z + dz * 3 - 1.4
end

-- Missiles --------------------------------------------------------------------------
-- o: x, y, z, dx, dy, dz, speed; aim() where the target is now, or nothing when it is gone; miss: it will be shaken off;
-- shaken(): asked at the last moment, true when the target got away; near(): about to arrive; done(hit).
function Fx.missile(o)
	-- it drops off its rail first, and the motor lights a moment later
	o.speed, o.t, o.turn, o.cold = (o.speed or 100) + 6, 0, 2.6, 0.22
	table.insert(shots, o)
	return o
end
local function finish(i, o, hit)
	table.remove(shots, i)
	off(o.smoke, true)
	off(o.glow)
	off(o.fire)
	if o.done and not o.told then o.done(hit) end
end
local function fly(i, o, dt)
	o.t = o.t + dt
	if o.cold then
		o.cold = o.cold - dt
		o.x, o.y, o.z = o.x + o.dx * o.speed * dt, o.y + o.dy * o.speed * dt, o.z + o.dz * o.speed * dt - 5 * dt
		if o.cold > 0 then return end
		o.cold, o.speed = nil, math.max(170, o.speed + 60)
		o.smoke, o.glow, o.fire = at("smoke", o.x, o.y, o.z, 1.7), at("flare", o.x, o.y, o.z, 1.6), at("fire", o.x, o.y, o.z, 0.5)
		return
	end
	o.speed = math.min(430, o.speed + 230 * dt)
	local tx, ty, tz
	if not o.lost then tx, ty, tz = o.aim() end
	if tx then
		local x, y, z = tx - o.x, ty - o.y, tz - o.z
		local n = math.max(0.1, math.sqrt(x * x + y * y + z * z))
		if not o.warned and n < o.speed * 0.95 then
			o.warned = true
			if o.near then o.near() end
		end
		if n < 75 and (o.miss or o.shaken and o.shaken()) then
			-- the target pulled away harder than a missile can follow: straight on, and past it
			o.lost, o.t = true, math.max(o.t, 6.8)
			if o.done then o.told = true o.done(false) end
		elseif n < o.speed * dt + 9 then
			o.x, o.y, o.z = tx, ty, tz
			finish(i, o, true)
			return
		else
			x, y, z = x / n, y / n, z / n
			-- comes around harder the longer it flies, so it never circles its target
			local ang = math.acos(math.max(-1, math.min(1, o.dx * x + o.dy * y + o.dz * z)))
			local k = ang < 1e-4 and 1 or math.min(1, (o.turn + o.t * 1.5) * dt / ang)
			local a, b, c = o.dx + (x - o.dx) * k, o.dy + (y - o.dy) * k, o.dz + (z - o.dz) * k
			local m = math.max(1e-3, math.sqrt(a * a + b * b + c * c))
			o.dx, o.dy, o.dz = a / m, b / m, c / m
		end
	elseif not o.lost then
		o.lost, o.t = true, math.max(o.t, 7)
		if o.done then o.told = true o.done(false) end
	end
	o.x, o.y, o.z = o.x + o.dx * o.speed * dt, o.y + o.dy * o.speed * dt, o.z + o.dz * o.speed * dt
	for _, h in ipairs({ o.smoke or false, o.glow or false, o.fire or false }) do
		if h then W.call("GRAPHICS::SET_PARTICLE_FX_LOOPED_OFFSETS", "i32,v3,v3->", h, o.x, o.y, o.z, 0, 0, 0) end
	end
	if o.t > 9 then finish(i, o, false) end
end

function Fx.frame(dt)
	for i = #shots, 1, -1 do if shots[i] then fly(i, shots[i], dt) end end
	for i = #rounds, 1, -1 do
		local r = rounds[i]
		if r.wait > 0 then r.wait = r.wait - dt
		else
			r.x, r.y, r.z, r.left = r.x + r.vx * dt, r.y + r.vy * dt, r.z + r.vz * dt, r.left - dt
			if r.left <= 0 then table.remove(rounds, i) end
		end
	end
	for i = #brief, 1, -1 do
		brief[i].left = brief[i].left - dt
		if brief[i].left <= 0 then off(table.remove(brief, i).h, true) end
	end
end

-- Drawn on top of the picture: a short streak for each shell, thinner and fainter the further off it is, like the tracers
-- of a real cannon. line(x1, y1, x2, y2, near) gets places on the screen from 0 to 1, and near from 1 (close) down to 0.
function Fx.draw(line, ex, ey, ez)
	for _, r in ipairs(rounds) do
		if r.wait <= 0 then
			local x1, y1 = W.on_screen(r.x, r.y, r.z)
			if x1 then
				local x2, y2 = W.on_screen(r.x - r.vx * 0.012, r.y - r.vy * 0.012, r.z - r.vz * 0.012)
				if x2 then
					local far = ex and math.sqrt((r.x - ex) ^ 2 + (r.y - ey) ^ 2 + (r.z - ez) ^ 2) or 300
					line(x1, y1, x2, y2, 1 / (1 + far / 180))
				end
			end
		end
	end
end

function Fx.clear()
	for i = #shots, 1, -1 do shots[i] = nil end
	for i = #rounds, 1, -1 do rounds[i] = nil end
	for i = #brief, 1, -1 do brief[i] = nil end
	local all = {}
	for h in pairs(live) do table.insert(all, h) end
	for _, h in ipairs(all) do off(h) end
	asked = false
end

return Fx
