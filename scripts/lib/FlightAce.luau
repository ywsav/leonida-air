--!nonstrict
-- Copyright (c) 2026 ywsav. All rights reserved. Not open source, do not reuse or re-upload: see LICENSE.txt.
-- How a fighter pilot thinks and flies. Nothing here touches the game: positions go in, a direction and a bank come out.
-- An ace a: x, y, z (where the game says it is), dx, dy, dz (its nose), speed, roll, and skill 0 (new) to 1 (the best).
local A = {}

local function clamp(v, a, b) return math.max(a, math.min(b, v)) end
local function len(x, y, z) return math.sqrt(x * x + y * y + z * z) end
local function unit(x, y, z)
	local n = len(x, y, z)
	if n < 1e-6 then return 0, 1, 0 end
	return x / n, y / n, z / n
end

function A.new(o)
	local s = clamp(o.skill or 0.5, 0, 1)
	local a = { x = o.x, y = o.y, z = o.z, dx = -math.sin(o.h or 0), dy = math.cos(o.h or 0), dz = 0, roll = 0, turn = 0, skill = s,
		cruise = o.cruise or 84 + 18 * s, rate = o.rate or 0.36 + 0.22 * s, state = "fly", left = 0, luck = o.luck or 0.5, heavy = o.heavy }
	a.speed, a.tail, a.wob = a.cruise, 0, a.luck * 6.28
	a.gx, a.gy, a.gz = a.dx, a.dy, 0
	return a
end

-- From a to b: distance, and how far b is off a's nose, in radians.
function A.see(a, b)
	local x, y, z = b.x - a.x, b.y - a.y, b.z - a.z
	local n = math.max(1, len(x, y, z))
	return n, math.acos(clamp((x * a.dx + y * a.dy + z * a.dz) / n, -1, 1)), x / n, y / n, z / n
end

-- How good a shot a has at b right now, 0 to 1.
function A.shot(a, b)
	local n, off = A.see(a, b)
	if n < 45 or n > 620 or off > 0.14 then return 0 end
	return (1 - off / 0.14) * (1 - n / 700)
end

-- What to do next, a few times a second. t: whom to hunt, or nil. around: everybody else in the air.
-- foes: those who may be after a. w: floor(x, y) ground height or nil, top, x, y, r (the area), lead (formation to keep).
function A.think(a, t, foes, around, w, dt, rnd)
	a.left = a.left - dt
	local gx, gy, gz = a.dx, a.dy, 0
	local want = a.cruise
	-- somebody on the tail?
	local threat, close
	for _, f in ipairs(foes) do
		local n, off = A.see(f, a)
		if n < 480 and off < 0.4 and (not close or n < close) then
			local _, back = A.see(a, f)
			if back > 1.6 then threat, close = f, n end
		end
	end
	a.hunted = threat ~= nil
	if threat and a.state ~= "break" and a.state ~= "tired" and rnd() < (0.25 + 0.75 * a.skill) * dt * 2.2 then
		a.state, a.left = "break", 1.8 + rnd() * 1.8
		-- toward the side the hunter is on, so that it has to turn the hardest
		local side = (threat.x - a.x) * a.dy - (threat.y - a.y) * a.dx
		a.side = side > 0 and 1 or -1
		if rnd() < 0.25 then a.side = -a.side end
		a.climb = (rnd() - 0.45) * 0.9
	end
	if a.state == "break" then
		if a.left <= 0 then a.state, a.left = "tired", 1.5 + (1 - a.skill) * 3 else
			gx, gy, gz = a.dy * a.side, -a.dx * a.side, a.climb
			want = a.cruise * 0.92
		end
	elseif a.state == "extend" and a.left > 0 then
		-- flew past: out straight, a little up, then around again
		local v = a.veer or 0
		gx, gy, gz = a.dx + a.dy * v * 0.5, a.dy - a.dx * v * 0.5, 0.18
		want = a.cruise * 1.12
	else
		if a.left <= 0 then a.state = "fly" end
		if t then
			local n, off, ux, uy, uz = A.see(a, t)
			-- where it will be by the time the shells get there
			local lead = clamp(n / 620, 0, 1.4) * (0.4 + 0.6 * a.skill)
			local tx, ty, tz = t.x + t.dx * t.speed * lead, t.y + t.dy * t.speed * lead, t.z + t.dz * t.speed * lead
			local _, aspect = A.see(t, a)
			if n > 500 and aspect < 2 then
				-- come around behind it rather than head on
				tx, ty = t.x - t.dx * 160, t.y - t.dy * 160
			end
			gx, gy, gz = unit(tx - a.x, ty - a.y, tz - a.z)
			-- nobody holds the sight dead still, a new pilot least of all
			a.wob = a.wob + dt * 1.7
			local shake = (0.035 + 0.13 * (1 - a.skill)) * math.sin(a.wob) * clamp(n / 200, 0.4, 1)
			gx, gy, gz = gx + gy * shake, gy - gx * shake, gz + shake * 0.5 * math.cos(a.wob * 1.3)
			-- a few seconds of shooting, then off and around again: whoever is hunted gets a chance
			if A.shot(a, t) > 0 then a.tail = a.tail + dt else a.tail = math.max(0, a.tail - dt * 0.4) end
			if a.tail > 2 + 3.5 * a.skill then a.tail, a.state, a.left, a.veer = 0, "extend", 4.5 + rnd() * 3 - 2 * a.skill, rnd() < 0.5 and 1 or -1 end
			-- hold a gun's distance behind it
			want = n > 900 and a.cruise * 1.6 or n > 420 and a.cruise * 1.22 or clamp(t.speed + (n - 190) * 0.12, a.cruise * 0.72, a.cruise * 1.22)
			if a.state ~= "extend" and (n < 95 or off > 1.75 and n < 380) then a.state, a.left, a.veer = "extend", 1.8 + rnd() * 1.6 + (1 - a.skill) * 1.5, 0 end
			a.dist, a.off = n, off
		elseif w.lead then
			-- formation: a place beside and behind the leader
			local l = w.lead
			local bx, by = l.x - l.dx * a.back + l.dy * a.out, l.y - l.dy * a.back - l.dx * a.out
			local ahead = clamp(l.speed * 1.6, 60, 200)
			local ex, ey, ez = bx - a.x, by - a.y, l.z + (a.up or 6) - a.z
			local gap = len(ex, ey, ez)
			gx, gy, gz = unit(ex + l.dx * ahead, ey + l.dy * ahead, ez + l.dz * ahead * 0.6)
			local on = ex * l.dx + ey * l.dy + ez * l.dz
			local px, py, pz = ex - l.dx * on, ey - l.dy * on, ez - l.dz * on -- how far off to the side, and up or down
			if len(px, py, pz) < 170 and a.dx * l.dx + a.dy * l.dy > 0.6 then
				-- close to its place: fly as the leader does, and only lean toward the place, less the faster it closes in
				local v = math.max(30, a.speed)
				local sx, sy, sz = a.dx * a.speed - l.dx * l.speed, a.dy * a.speed - l.dy * l.speed, a.dz * a.speed - l.dz * l.speed
				local along = sx * l.dx + sy * l.dy + sz * l.dz
				sx, sy, sz = sx - l.dx * along, sy - l.dy * along, sz - l.dz * along
				local function lean(e, s) return clamp((e * 0.3 - s * 0.55) / v, -0.3, 0.3) end
				gx, gy, gz = unit(l.dx + lean(px, sx), l.dy + lean(py, sy), l.dz + lean(pz, sz))
			end
			local along = ex * l.dx + ey * l.dy
			want = clamp(l.speed + clamp(along * 0.25, -22, gap > 700 and 90 or 40), 42, 230)
			a.dist = gap
		else
			-- nobody about: a wide circle
			gx, gy, gz = a.dx + a.dy * 0.35, a.dy - a.dx * 0.35, 0
		end
	end
	-- the fight stays where it is
	if w.r and not w.lead then
		local ox, oy = w.x - a.x, w.y - a.y
		local out = math.sqrt(ox * ox + oy * oy)
		if out > w.r and not (t and a.dist and a.dist < 700) then
			local k = clamp((out - w.r) / 500, 0.3, 1)
			gx, gy = gx * (1 - k) + ox / out * k, gy * (1 - k) + oy / out * k
		end
	end
	-- keep clear of the others
	-- in formation the others are meant to be close, and pushing off from them would make it rock
	local wide = w.lead and not t and 26 or 65
	for _, o in ipairs(around) do
		if o ~= a then
			local rx, ry, rz = o.x - a.x, o.y - a.y, o.z - a.z
			local n = len(rx, ry, rz)
			if n < 420 then
				-- the closest it gets if both fly on
				local vx, vy, vz = o.dx * o.speed - a.dx * a.speed, o.dy * o.speed - a.dy * a.speed, o.dz * o.speed - a.dz * a.speed
				local vv = vx * vx + vy * vy + vz * vz
				local when = vv > 1 and clamp(-(rx * vx + ry * vy + rz * vz) / vv, 0, 2.6) or 0
				local cx, cy, cz = rx + vx * when, ry + vy * when, rz + vz * when
				local miss = len(cx, cy, cz)
				if miss < wide then
					local k = (1 - miss / wide) * 2.6
					local ux, uy, uz = unit(cx, cy, cz + (a.luck > 0.5 and 6 or -6))
					gx, gy, gz = gx - ux * k, gy - uy * k, gz - uz * k
				end
			end
		end
	end
	gx, gy, gz = unit(gx, gy, clamp(gz, -0.75, 0.75))
	-- the ground: looked at under it and ahead, further for a steeper dive
	local low = 1e9
	for _, s in ipairs({ 0, 1.6, 3.4 }) do
		local g = w.floor(a.x + a.dx * a.speed * s, a.y + a.dy * a.speed * s) or 0
		low = math.min(low, a.z + a.dz * a.speed * s * 0.8 - math.max(g, 0))
	end
	a.room = low
	if low < 150 then
		local k = clamp((150 - low) / 90, 0, 1)
		gz = math.max(gz, 0.05 + 0.65 * k)
		if low < 70 then gx, gy, gz = a.dx, a.dy, 0.75 end
	end
	if w.top and a.z > w.top then gz = math.min(gz, -0.15) end
	a.wx, a.wy, a.wz = unit(gx, gy, gz)
	a.want = math.min(want, 150)
end

-- A missile is about to arrive: as hard as it can to one side, and up or down.
function A.jink(a, rnd)
	a.state, a.left, a.dodge = "break", 2.4, 1.5
	a.side = rnd() < 0.5 and 1 or -1
	local room = (a.room or 400) > 260
	a.climb = (room and rnd() < 0.5) and -0.75 or 0.8
	a.wx, a.wy, a.wz = unit(a.dy * a.side * 0.9, -a.dx * a.side * 0.9, a.climb)
end

-- One frame of flying. Returns pitch, roll, heading (radians) and the velocity.
function A.fly(a, dt)
	-- what it wants comes a few times a second, how it flies changes smoothly in between
	if a.dodge then
		a.dodge = a.dodge - dt
		if a.dodge <= 0 then a.dodge = nil end
	end
	if a.wx then
		local k = math.min(1, dt * (a.dodge and 14 or 6))
		a.gx, a.gy, a.gz = unit(a.gx + (a.wx - a.gx) * k, a.gy + (a.wy - a.gy) * k, a.gz + (a.wz - a.gz) * k)
	end
	local c = clamp(a.dx * a.gx + a.dy * a.gy + a.dz * a.gz, -1, 1)
	local ang = math.acos(c)
	local most = a.rate * (a.dodge and 2.3 or 1) * (a.state == "break" and 1.2 or a.state == "tired" and 0.75 or 1)
	-- a turn builds up and eases out, like a stick that is pulled
	local wish = math.min(most, ang * 2.4)
	a.turn = a.turn + clamp(wish - a.turn, -most * 3 * dt, most * 2.2 * dt)
	local before = math.atan2(-a.dx, a.dy)
	if ang > 0.0015 then
		local ox, oy, oz = a.gx - a.dx * c, a.gy - a.dy * c, a.gz - a.dz * c
		if c < 0 and len(ox, oy, oz) < 0.02 then ox, oy, oz = a.dy, -a.dx, 0 end -- straight behind: any way round
		ox, oy, oz = unit(ox, oy, oz)
		local step = math.min(ang, a.turn * dt)
		local s, k = math.sin(step), math.cos(step)
		a.dx, a.dy, a.dz = unit(a.dx * k + ox * s, a.dy * k + oy * s, a.dz * k + oz * s)
		-- never straight up or down: the heading would jump
		if math.abs(a.dz) > 0.82 then
			local h = math.sqrt(math.max(1e-6, a.dx * a.dx + a.dy * a.dy))
			local f = math.sqrt(1 - 0.82 * 0.82) / h
			a.dx, a.dy, a.dz = a.dx * f, a.dy * f, a.dz > 0 and 0.82 or -0.82
		end
	end
	local heading = math.atan2(-a.dx, a.dy)
	local yaw = ((heading - before + math.pi) % (2 * math.pi) - math.pi) / math.max(dt, 0.001)
	-- banks into the turn. Left turns count up, and a bank to the left is negative.
	a.yaw = (a.yaw or 0) + (yaw - (a.yaw or 0)) * math.min(1, dt * 4)
	-- tiny corrections are flown flat, or the wings would rock all the time
	local calm = math.min(1, math.abs(a.yaw) / 0.07)
	local bank = -clamp(math.atan(a.yaw * a.speed / 9.8 * 0.6 * calm), -1.35, 1.35)
	a.roll = a.roll + clamp((bank - a.roll) * math.min(1, dt * 5), -3.2 * dt, 3.2 * dt)
	-- climbing costs speed, diving gives some
	local aim = (a.want or a.cruise) - a.dz * 14
	a.speed = a.speed + clamp(aim - a.speed, -20 * dt, 17 * dt)
	return math.asin(clamp(a.dz, -1, 1)), a.roll, heading, a.dx * a.speed, a.dy * a.speed, a.dz * a.speed
end

return A
