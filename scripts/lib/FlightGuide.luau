--!nonstrict
-- Copyright (c) 2026 ywsav. All rights reserved. Not open source, do not reuse or re-upload: see LICENSE.txt.
-- Runways: where to line up, how high to be, how short they are, and where a small plane should stand on them.
local D = require("FlightData")
local G = {}

local function clamp(v, a, b) return math.max(a, math.min(b, v)) end

-- The field a stop is at, if it is one.
function G.field(leg)
	if not leg or not leg.x then return nil end
	for _, f in ipairs(D.fields) do
		if math.abs(f.x - leg.x) < 40 and math.abs(f.y - leg.y) < 40 then return f end
	end
	return nil
end

-- Both ways to use every runway of a field: start x, y, unit direction, length.
local function ways(field)
	local out = {}
	for i, r in ipairs(field and field.runways or {}) do
		local dx, dy = r[3] - r[1], r[4] - r[2]
		local n = math.sqrt(dx * dx + dy * dy)
		dx, dy = dx / n, dy / n
		table.insert(out, { x = r[1], y = r[2], ux = dx, uy = dy, len = n, id = i })
		table.insert(out, { x = r[3], y = r[4], ux = -dx, uy = -dy, len = n, id = -i })
	end
	return out
end
G.ways = ways

function G.longest(field)
	local best = 0
	for _, w in ipairs(ways(field)) do best = math.max(best, w.len) end
	return best
end

-- The middle of the main runway, or the hint.
function G.mid(field)
	local r = field.runways and field.runways[1]
	if r then return { x = (r[1] + r[3]) / 2, y = (r[2] + r[4]) / 2 } end
	return field.hint
end

-- What landing this aircraft here is worth, in dollars. nil when there is plenty of runway.
function G.short(field, def)
	if not field or not def or def.kind ~= "plane" then return nil end
	local len = G.longest(field)
	if len == 0 then return nil end
	if len <= def.run * 1.3 then return "Very short runway", 2400 end
	if len <= def.run * 1.9 then return "Short runway", 1200 end
	return nil
end

-- Places on the runway for a small plane, best first: close to the pilot with the long way ahead.
-- Now and then the other way round, for variety, if that is still plenty.
function G.lineup(field, x, y, def, rnd)
	if not field or not field.runways or field.big or def.big or def.kind ~= "plane" then return nil end
	local long, other = {}, {}
	for _, w in ipairs(ways(field)) do
		local t = def.size + 4
		-- a strip shorter than the plane would like: then all of it
		local need = math.min(def.run * 0.9, (w.len - t) * 0.9)
		while w.len - t >= need do
			local left = w.len - t
			local px, py = w.x + w.ux * t, w.y + w.uy * t
			local r = math.sqrt((px - x) ^ 2 + (py - y) ^ 2)
			if r > def.size + 12 and r < 330 then
				local c = { x = px, y = py, h = math.atan2(-w.ux, w.uy) % (2 * math.pi), left = left, r = r, id = w.id }
				if left >= w.len * 0.55 or w.len < def.run * 1.6 then table.insert(long, c)
				elseif left >= def.run * 1.1 then table.insert(other, c) end
			end
			t = t + 35
		end
	end
	local function near(a, b) return a.r < b.r end
	table.sort(long, near)
	table.sort(other, near)
	if other[1] and (#long == 0 or rnd() < 0.15) then table.insert(long, 1, other[1]) end
	while #long > 5 do table.remove(long) end
	return #long > 0 and long or nil
end

-- Whether a point is on the airfield's strips or right beside them, and not somewhere in the woods around it.
function G.inside(field, x, y, margin)
	if not field.runways then return true end
	for i, w in ipairs(ways(field)) do
		if i % 2 == 1 then
			local dx, dy = x - w.x, y - w.y
			local along, off = dx * w.ux + dy * w.uy, dx * w.uy - dy * w.ux
			if math.abs(off) <= margin and along >= -margin and along <= w.len + margin then return true end
		end
	end
	return false
end
-- Which ways the strips of a small airfield run, for a plane that wants to stand along one. nil: not known.
function G.heads(field, def)
	if not field.runways or field.big or def.big or def.kind ~= "plane" then return nil end
	local out = {}
	for _, w in ipairs(ways(field)) do table.insert(out, math.atan2(-w.ux, w.uy) % (2 * math.pi)) end
	return #out > 0 and out or nil
end
function G.margin(field) return field.big and 260 or 40 end

-- Every place to look at on a small airfield: the strip and its edges, nearest first. nil for the big ones.
function G.places(field, x, y, def)
	if not field.runways or field.big or def.big then return nil end
	local out = {}
	local sides = def.kind == "heli" and { 0, 13, -13, 26, -26, 38, -38 } or { 0, 12, -12, 24, -24 }
	for i, w in ipairs(ways(field)) do
		if i % 2 == 1 then
			for t = 5, w.len - 5, 15 do
				for _, o in ipairs(sides) do
					local px, py = w.x + w.ux * t + w.uy * o, w.y + w.uy * t - w.ux * o
					local r = math.sqrt((px - x) ^ 2 + (py - y) ^ 2)
					if r > def.size + 6 and r < 330 then table.insert(out, { x = px, y = py, r = r, cost = r + math.abs(o) * 0.5 }) end
				end
			end
		end
	end
	table.sort(out, function(a, b) return a.cost < b.cost end)
	while #out > 84 do table.remove(out) end
	return out
end

-- What a roof landing is worth. tight: there is hardly more room than the helicopter needs.
function G.roof(leg, def)
	if def.kind ~= "heli" or leg.t ~= "land" or (leg.r or 0) >= 60 then return nil end
	for _, r in ipairs(D.roofs) do
		if math.abs(r.x - leg.x) < 5 and math.abs(r.y - leg.y) < 5 then return "Rooftop landing", 750, "Tight rooftop landing", 1500 end
	end
	return nil
end

-- The shortest way from one place and direction to another for something that can only turn so tightly (a Dubins path):
-- a turn, a straight, a turn. h: radians, 0 east, counted to the left. Returns length, first turn, straight, last turn
-- (radians, left positive).
local TAU = 2 * math.pi
local function shortest(x0, y0, h0, x1, y1, h1, r)
	local dx, dy = x1 - x0, y1 - y0
	local d, phi = math.sqrt(dx * dx + dy * dy) / r, math.atan2(dy, dx)
	local a, b = h0 - phi, h1 - phi
	local sa, ca, sb, cb, cab = math.sin(a), math.cos(a), math.sin(b), math.cos(b), math.cos(a - b)
	local best, t1, st, t2 = 1e9, 0, 0, 0
	local function try(p2, turn, q, sign1, sign2)
		if p2 < 0 then return end
		local p = math.sqrt(p2)
		local t, e = turn(p) % TAU, q(p) % TAU
		-- all but a full circle is a hair the other way
		if t > TAU - 0.1 then t = 0 end
		if e > TAU - 0.1 then e = 0 end
		if t + p + e < best then best, t1, st, t2 = t + p + e, t * sign1, p, e * sign2 end
	end
	local l = math.atan2(cb - ca, d + sa - sb)
	try(2 + d * d - 2 * cab + 2 * d * (sa - sb), function() return l - a end, function() return b - l end, 1, 1)
	local k = math.atan2(ca - cb, d - sa + sb)
	try(2 + d * d - 2 * cab + 2 * d * (sb - sa), function() return a - k end, function() return k - b end, -1, -1)
	local m = math.atan2(-ca - cb, d + sa + sb)
	try(-2 + d * d + 2 * cab + 2 * d * (sa + sb), function(p) return m - math.atan2(-2, p) - a end, function(p) return m - math.atan2(-2, p) - b end, 1, -1)
	local n = math.atan2(ca + cb, d - sa - sb)
	try(-2 + d * d + 2 * cab - 2 * d * (sa + sb), function(p) return a - n + math.atan2(2, p) end, function(p) return b - n + math.atan2(2, p) end, -1, 1)
	return best * r, t1, st * r, t2
end

-- How wide it turns at a bank passengers don't mind (about 28 degrees), in metres. Faster is a lot wider.
function G.radius(speed) return clamp(speed * speed / 5.2, 220, 1250) end
-- The straight part before the runway: room to slow down to landing speed, to come down, and to settle after the turn.
function G.straight(speed, land, agl)
	local brake = math.max(0, speed * speed - land * land) / (2 * 1.6)
	return clamp(math.max(brake + 250, math.min((agl or 0) * 5, 1500), speed * 9), 600, 1800)
end

-- How to get lined up with one way in (w, from ways) from here. T: x, y, fx, fy (nose), agl, speed.
-- turn: degrees to turn now, left positive. after: the turn that comes next. alt: a good height above the ground now.
local LEAD_IN = 1.2
-- T.land: landing speed.
function G.approach(T, w)
	local n = math.max(0.01, math.sqrt((T.fx or 0) ^ 2 + (T.fy or 1) ^ 2))
	local fx, fy = (T.fx or 0) / n, (T.fy or 1) / n
	local along = (w.x - T.x) * w.ux + (w.y - T.y) * w.uy
	local off = (T.x - w.x) * w.uy - (T.y - w.y) * w.ux
	local facing = fx * w.ux + fy * w.uy
	-- you slow down on the way in, so the turns get tighter than they would be at this speed
	local land = T.land or 40
	local r = G.radius(math.min(T.speed or 60, ((T.speed or 60) + land) / 2 + 4))
	local lead = G.straight(((T.speed or 60) + land) / 2, land, T.agl)
	local over = along <= 0 and along > -w.len and math.abs(off) < 45 and facing > 0.8
	local final = over or along > 0 and along < lead * 1.5 and facing > 0.88 and math.abs(off) < along * 0.2 + 25
	local turn, after, go = 0, 0, 0
	local a1, straight, a2
	if final then
		-- a point on the centreline ahead, never closer than a gentle correction needs
		local at = along - math.max(240, math.abs(off) * 2.5)
		local dx, dy = w.x - w.ux * at - T.x, w.y - w.uy * at - T.y
		turn = math.deg(math.atan2(fx * dy - fy * dx, fx * dx + fy * dy))
		go = math.max(0, along)
	else
		local len
		len, a1, straight, a2 = shortest(T.x, T.y, math.atan2(fy, fx), w.x - w.ux * lead, w.y - w.uy * lead, math.atan2(w.uy, w.ux), r)
		turn, after, go = math.deg(a1), math.deg(a2), len + lead
		-- call the last turn a moment early: nobody banks the instant it is written
		if math.abs(turn) < 14 and straight < (T.speed or 60) * LEAD_IN then turn, after = after + turn, 0 end
	end
	local compass = math.deg(math.atan2(w.ux, w.uy)) % 360
	local number = math.floor(compass / 10 + 0.5)
	if number == 0 then number = 36 end
	local skew = math.deg(math.atan2(fx * w.uy - fy * w.ux, facing))
	return { id = w.id, turn = turn, after = after, skew = skew, off = off, along = along, final = final, over = over, number = number, len = w.len, go = go,
		lined = (final or along > 0 and math.abs(turn) < 5) and math.abs(off) < 14 + math.max(0, along) * 0.04 and math.abs(skew) < 7,
		alt = over and 0 or clamp(go * 0.08, 0, 320), w = w, a1 = a1, straight = straight, a2 = a2, r = r, lead = lead }
end

-- The way there as points to draw, curves included.
function G.path(T, a)
	local w = a.w
	local pts = { { x = T.x, y = T.y } }
	if a.a1 then
		local x, y, h = T.x, T.y, math.atan2(T.fy or 1, T.fx or 0)
		local function arc(t)
			local n = math.ceil(math.abs(t) / 0.35)
			for _ = 1, n do
				local d = t / n
				local chord = 2 * a.r * math.sin(math.abs(d) / 2)
				x, y = x + math.cos(h + d / 2) * chord, y + math.sin(h + d / 2) * chord
				h = h + d
				table.insert(pts, { x = x, y = y })
			end
		end
		arc(a.a1)
		x, y = x + math.cos(h) * a.straight, y + math.sin(h) * a.straight
		table.insert(pts, { x = x, y = y })
		arc(a.a2)
	end
	-- the last piece is the straight one
	table.insert(pts, { x = w.x, y = w.y })
	return pts
end
-- The end of the runway that is quickest to reach properly from here. keep: the one chosen before, which it stays with
-- unless the other is clearly better.
function G.best(field, T, need, keep)
	local best, least = nil, nil
	for _, w in ipairs(ways(field)) do
		local a = G.approach(T, w)
		local far = a.go + (w.len < need and 4000 or 0)
		if w.id == keep then far = far * 0.65 - 800 end
		if not least or far < least then best, least = a, far end
	end
	return best
end

-- A good speed on the way in, m/s: slower the closer the runway is.
function G.speed(def, go)
	return clamp(def.speed * 0.55, 32, 60) * (1 + 0.8 * clamp((go - 250) / 3500, 0, 1))
end
-- What to do with the throttle right now. The third value: 1 good, 2 do something, 3 now.
function G.throttle(a, speed)
	if a.over and a.agl < 14 then return "Gas off, nose up a little", 1 end
	if a.agl < 60 and a.vs < -5.5 then return "Sinking fast, nose up gently", 3 end
	local k = a.speed / a.want
	if k > 1.35 then return "Gas off, slow to " .. speed(a.want), 3 end
	if k > 1.12 then return "Quarter gas, slow to " .. speed(a.want), 2 end
	if k < 0.82 then return "More gas, up to " .. speed(a.want), 2 end
	return "Half gas, speed is good", 1
end

-- Where to cruise ------------------------------------------------------------------
-- A recommendation, never a rule: lo and hi in metres above the ground, and why.
local BAD = { rain = true, storm = true, hurricane = true }
function G.cruise(c)
	local kind = D.aircraft[c.aircraft[1]].kind
	local bad, fog = BAD[c.weather], c.weather == "fog"
	if c.low then return 25, 60, "Under the radar" end
	if c.mode == "storm" then return 120, 380, "Inside the storm" end
	if c.mode == "escort" then
		if c.escort == "plane" then return 260, 500, "Level with the plane" end
		return 60, 180, "Low, close to them"
	end
	if c.sky then return 350, 900, "Height is your friend" end
	if c.strike then
		if kind == "heli" then return 90, 220, "Low, to see them" end
		return 200, 450, "Low, to see them"
	end
	if c.mode == "tour" then return 120, 250, "Low, for the view" end
	if kind == "heli" then
		if fog then return 250, 420, "Above the fog" end
		if bad then return 90, 200, "Under the weather" end
		return 150, 350, "Below the clouds"
	end
	-- longest stretch between two stops: a short hop never gets that high
	local px, py, far = c.start.x, c.start.y, 0
	for _, l in ipairs(c.legs) do
		far = math.max(far, math.sqrt((l.x - px) ^ 2 + (l.y - py) ^ 2))
		px, py = l.x, l.y
	end
	local lo, hi, why = 700, 950, "Below the clouds"
	if c.mode == "airline" or c.mode == "passenger" then lo, hi, why = 1150, 1500, bad and "Above the weather" or "Above the clouds"
	elseif bad then lo, hi, why = 1100, 1450, "Above the weather"
	elseif c.mode ~= "cargo" and c.weather == "cloudy" then lo, hi, why = 1050, 1400, "Above the clouds" end
	local cap = math.max(300, far * 0.12)
	if hi > cap then
		lo, hi = cap * 0.7, cap
		if lo < 1000 then why = bad and "Short hop, under the weather" or fog and "Short hop, above the fog" or "Short hop, below the clouds" end
	elseif fog and why == "Below the clouds" then why = "Above the fog" end
	return lo, hi, why
end

-- What the small panel above the flight card shows, or nil.
function G.view(J)
	local T, leg = J.T, J.leg
	if J.phase ~= "fly" or J.blind or not leg or not T or not T.x or not J.def then return nil end
	local field = J.def.kind == "plane" and leg.t == "land" and G.field(leg)
	if field and field.runways then
		local dist = math.sqrt((T.x - leg.x) ^ 2 + (T.y - leg.y) ^ 2)
		if dist < (J.def.big and 6500 or 4500) and (T.air or J.flown) then
			if not T.air then return nil end
			T.land = clamp(J.def.speed * 0.55, 32, 60)
			local b = J.guide_plan
			local a = G.best(field, T, J.def.run * 0.9, b and b.leg == leg and b.id or nil)
			J.guide_plan = { leg = leg, id = a.id }
			a.path = G.path(T, a)
			a.land = true
			a.agl = T.agl or 0
			a.high = a.agl > a.alt * 1.5 + 45
			a.low = not a.over and a.agl < a.alt * 0.5 - 8
			-- on a low run the radar decides how high to be, until the field is close
			if leg.low and dist > (leg.r or 600) * 1.2 then
				local top = J.sit and J.sit.patrol and 45 or 70
				a.alt, a.radar, a.high, a.low = math.min(a.alt, top - 15), top, a.agl > top, false
			end
			a.speed = T.speed or 0
			a.want = G.speed(J.def, a.go)
			a.vs = T.vs or 0
			a.short = G.short(field, J.def)
			a.fx, a.fy, a.x, a.y = T.fx or 0, T.fy or 1, T.x, T.y
			return a
		end
	end
	J.guide_plan = nil
	-- low jobs, sights and marked points say themselves how high to be; close to a landing it is over
	if leg.t == "sky" or leg.t == "escort" and J.c.escort ~= "plane" then return nil end
	if leg.max_agl or leg.min_agl or leg.initial then return nil end
	if (J.dist or 1e9) < (J.def.kind == "heli" and 900 or 1500) then return nil end
	if J.guide_for ~= J.c then
		J.guide_for = J.c
		J.guide_band = { G.cruise(J.c) }
	end
	local lo, hi, why = J.guide_band[1], J.guide_band[2], J.guide_band[3]
	return { lo = lo, hi = hi, why = why, agl = T.agl or 0 }
end

return G
