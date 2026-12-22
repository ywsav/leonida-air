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

-- What landing this aircraft here is worth, in event points. nil when there is plenty of runway.
function G.short(field, def)
	if not field or not def or def.kind ~= "plane" then return nil end
	local len = G.longest(field)
	if len == 0 then return nil end
	if len <= def.run * 1.3 then return "Very short runway", 320 end
	if len <= def.run * 1.9 then return "Short runway", 170 end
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
		if math.abs(r.x - leg.x) < 5 and math.abs(r.y - leg.y) < 5 then return "Rooftop landing", 170, "Tight rooftop landing", 320 end
	end
	return nil
end

-- How to get lined up from here. T: x, y, fx, fy (nose), agl. keep: the way chosen last time.
-- turn: degrees, left positive. alt: a good height above the ground right now.
local FINAL = 1600
function G.approach(field, T, need, keep)
	local best, least = nil, nil
	local n = math.max(0.01, math.sqrt((T.fx or 0) ^ 2 + (T.fy or 1) ^ 2))
	local fx, fy = (T.fx or 0) / n, (T.fy or 1) / n
	for _, w in ipairs(ways(field)) do
		local along = (w.x - T.x) * w.ux + (w.y - T.y) * w.uy
		local off = (T.x - w.x) * w.uy - (T.y - w.y) * w.ux
		local facing = fx * w.ux + fy * w.uy
		local gx, gy = w.x - w.ux * FINAL - T.x, w.y - w.uy * FINAL - T.y
		local cost = math.sqrt(gx * gx + gy * gy) + 700 * (1 - facing)
		if along > 0 and math.abs(off) < along * 0.7 then cost = along * 0.7 + math.abs(off) + 700 * (1 - facing) end
		if w.len < need then cost = cost + 2500 end
		if keep == w.id then cost = cost - 900 end
		if not least or cost < least then best, least = { w = w, along = along, off = off, facing = facing }, cost end
	end
	if not best then return nil end
	local w, along, off = best.w, best.along, best.off
	local over = along <= 0 and along > -w.len and math.abs(off) < 45 and best.facing > 0.8
	local final = over or (along > 1300 and math.abs(off) < along * 0.6
		or along > 0 and best.facing > 0.4 and math.abs(off) < along * 0.4 + 35)
	local ax, ay
	if final then
		-- a point on the extended centreline, closer to the runway the better the line is
		local at = along - math.max(220, math.abs(off) * 1.1)
		ax, ay = w.x - w.ux * at, w.y - w.uy * at
	else
		ax, ay = w.x - w.ux * FINAL, w.y - w.uy * FINAL
	end
	local dx, dy = ax - T.x, ay - T.y
	local turn = math.deg(math.atan2(fx * dy - fy * dx, fx * dx + fy * dy))
	local skew = math.deg(math.atan2(fx * w.uy - fy * w.ux, best.facing))
	local compass = math.deg(math.atan2(w.ux, w.uy)) % 360
	local number = math.floor(compass / 10 + 0.5)
	if number == 0 then number = 36 end
	local go = final and math.max(0, along) or math.sqrt(dx * dx + dy * dy) + FINAL
	return { id = w.id, turn = turn, skew = skew, off = off, along = along, final = final, over = over, number = number, len = w.len, go = go,
		lined = final and math.abs(off) < 14 + math.max(0, along) * 0.04 and math.abs(skew) < 7,
		alt = over and 0 or clamp(go * 0.08, 0, 320), w = w }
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
			local a = G.approach(field, T, J.def.run * 0.9, J.guide_way)
			J.guide_way = a.id
			a.land = true
			a.agl = T.agl or 0
			a.high = a.agl > a.alt * 1.5 + 45
			a.low = not a.over and a.agl < a.alt * 0.5 - 8
			a.short = G.short(field, J.def)
			a.fx, a.fy, a.x, a.y = T.fx or 0, T.fy or 1, T.x, T.y
			return a
		end
	end
	J.guide_way = nil
	-- low jobs, sights and marked points say themselves how high to be; close to a landing it is over
	if leg.t == "escort" and J.c.escort ~= "plane" then return nil end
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
