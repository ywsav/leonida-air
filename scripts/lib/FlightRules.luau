--!nonstrict
-- Copyright (c) 2026 ywsav. All rights reserved. Not open source, do not reuse or re-upload: see LICENSE.txt.
-- Leonida Air: contracts, events, scoring and career. Pure logic: no game calls, so all of it is tested offline.
local D = require("FlightData")
local Guide = require("FlightGuide")
local Goods = require("FlightGoods")
local R = {}

local function clamp(v, lo, hi)
	if v ~= v then return lo end
	if v < lo then return lo end
	if v > hi then return hi end
	return v
end
R.clamp = clamp

function R.dist(ax, ay, bx, by)
	local dx, dy = ax - bx, ay - by
	return math.sqrt(dx * dx + dy * dy)
end

local function km(a, b) return R.dist(a.x, a.y, b.x, b.y) / 1000 end

function R.pick(list, rnd)
	if #list == 0 then return nil end
	return list[math.min(#list, math.floor(rnd() * #list) + 1)]
end

local function filter(list, fn)
	local out = {}
	for _, v in ipairs(list) do
		if fn(v) then table.insert(out, v) end
	end
	return out
end

-- The k places of a list closest to a point, nearest first.
function R.nearest(list, x, y, k, fn)
	local out = {}
	for _, v in ipairs(list) do
		if fn == nil or fn(v) then table.insert(out, { v = v, d = R.dist(v.x, v.y, x, y) }) end
	end
	table.sort(out, function(a, b) return a.d < b.d end)
	local r = {}
	for i = 1, math.min(k or #out, #out) do r[i] = out[i].v end
	return r
end

local function stop(place, kind, r, extra)
	local leg = { t = kind, name = place.name, x = place.x, y = place.y, z = place.z, r = r, place = place.id }
	for k, v in pairs(extra or {}) do leg[k] = v end
	return leg
end

local function weather_for(mode, rnd)
	if mode == "storm" then return rnd() < 0.35 and "hurricane" or "storm" end
	if mode == "sky" or mode == "strike" then return rnd() < 0.6 and "fair" or "cloudy" end
	local p = rnd()
	if p < 0.45 then return "fair" elseif p < 0.68 then return "cloudy" elseif p < 0.86 then return "rain"
	elseif p < 0.94 then return "fog" end
	return "storm"
end

-- Career rank from experience: 1 at 0, then a little more for each.
function R.rank(xp)
	local r = 1
	while r < 30 and xp >= 250 * r * (r + 1) do r = r + 1 end
	return r
end
R.TITLES = { { 1, "Student Pilot" }, { 3, "Private Pilot" }, { 6, "Commercial Pilot" }, { 10, "First Officer" }, { 15, "Captain" }, { 21, "Senior Captain" }, { 28, "Leonida Legend" } }
function R.title(rank)
	local t = R.TITLES[1][2]
	for _, v in ipairs(R.TITLES) do
		if rank >= v[1] then t = v[2] end
	end
	return t
end

-- Pay and events by mode. rate is dollars per expected minute, so long jobs pay more
-- and short hops can't be farmed.
local TERMS = {
	airline = { rate = 520, comfort = 1.0, events = { "chop", "medical", "birds", "gear", "hold", "unruly" }, n = 2 },
	vip = { rate = 480, comfort = 1.0, events = { "chop", "plans", "birds" }, n = 1 },
	charter = { rate = 480, comfort = 0.8, events = { "chop", "plans", "medical", "gear", "hold" }, n = 2 },
	escort = { rate = 565, comfort = 0, events = {}, n = 0 },
	sky = { rate = 600, comfort = 0, events = {}, n = 0 },
	strike = { rate = 580, comfort = 0, events = {}, n = 0 },
	cargo = { rate = 430, comfort = 0.2, events = { "chop", "birds" }, n = 1 },
	medevac = { rate = 540, comfort = 0.6, events = { "chop" }, n = 1 },
	storm = { rate = 500, comfort = 0, events = {}, n = 0 },
	tour = { rate = 400, comfort = 1.0, events = { "birds", "chop" }, n = 1 },
	passenger = { rate = 0, comfort = 0, events = {}, n = 0 },
}
R.TERMS = TERMS

local function length(start, legs)
	local total, at = 0, start
	for _, l in ipairs(legs) do
		total = total + km(at, l)
		at = l
		if l.dest then total = total + km(l, l.dest) at = l.dest end
	end
	return total
end

local function pick_events(mode, rnd, level)
	local t = TERMS[mode]
	local pool, out = {}, {}
	for _, e in ipairs(t.events) do table.insert(pool, e) end
	local want = 0
	if level == "calm" then want = 0
	elseif level == "busy" then want = t.n + 1
	else
		for _ = 1, t.n do if rnd() < 0.7 then want = want + 1 end end
	end
	while want > 0 and #pool > 0 do
		local i = math.min(#pool, math.floor(rnd() * #pool) + 1)
		table.insert(out, table.remove(pool, i))
		want = want - 1
	end
	return out
end

-- One contract for a mode, from where the player stands. nil when the map data has no fit.
function R.contract(mode, x, y, rnd, opts)
	opts = opts or {}
	local bad = opts.bad or {}
	local ok_field = function(f) return not bad[f.id] end
	local c = { mode = mode, pax = 0, crew = "tourist" }
	local near = R.nearest(D.fields, x, y, 3, function(f) return ok_field(f) and not f.military end)
	local field = near[1]
	-- fields where a plane that likes this much runway can still get off the ground
	local function starts(run)
		return R.nearest(D.fields, x, y, 3, function(f) return ok_field(f) and not f.military and Guide.longest(f) >= run * 0.55 end)
	end
	if mode == "airline" or mode == "passenger" then
		local big = filter(D.fields, function(f) return D.commercial[f.id] and ok_field(f) end)
		local from = R.nearest(big, x, y, 1)[1]
		local to = R.pick(filter(big, function(f) return f ~= from end), rnd)
		if not from or not to then return nil end
		c.start, c.start_kind = from, "field"
		c.aircraft = rnd() < 0.5 and { "jet", "jet2" } or { "jet2", "jet" }
		c.pax = 90 + math.floor(rnd() * 120)
		c.legs = { stop(to, "land", to.r, { act = "deboard" }) }
		c.title = "Flight " .. tostring(100 + math.floor(rnd() * 800)) .. " to " .. to.name
		if mode == "passenger" then c.ticket = 80 + math.floor(km(from, to) * 15) end
	elseif mode == "vip" then
		local roofs = filter(D.roofs, ok_field)
		local pool = R.nearest(roofs, x, y, 5)
		local from = R.pick(pool, rnd)
		if not from then return nil end
		local p = rnd()
		local to, r
		if p < 0.6 then to, r = R.pick(filter(roofs, function(f) return f ~= from and km(f, from) > 0.7 end), rnd), 45
		elseif p < 0.85 then to, r = R.pick(near, rnd), 500
		else to, r = R.pick(D.spots, rnd), 160 end
		if not to then return nil end
		c.start, c.start_kind = from, "roof"
		c.aircraft = { "volatus", "supervolito", "swift", "maverick" }
		c.pax, c.crew = 1 + math.floor(rnd() * 2), "vip"
		c.legs = { stop(to, "land", r, { act = "deboard" }) }
		c.title = "VIP to " .. to.name
	elseif mode == "charter" then
		local from = R.pick(starts(240), rnd)
		local to = R.pick(filter(D.fields, function(f) return f ~= from and not f.military and ok_field(f) and km(f, from or f) > 2 end), rnd)
		if not from or not to then return nil end
		c.start, c.start_kind = from, "field"
		c.aircraft = rnd() < 0.5 and { "shamal", "nimbus" } or { "nimbus", "shamal" }
		c.pax, c.crew = 1 + math.floor(rnd() * 3), "vip"
		c.legs = { stop(to, "land", to.r, { act = "deboard" }) }
		c.title = "Charter to " .. to.name
	elseif mode == "escort" then
		if not field then return nil end
		c.start, c.start_kind = field, "field"
		local p = opts.escort or (rnd() < 0.4 and "plane" or rnd() < 0.5 and "boat" or "convoy")
		c.escort = p
		if p == "plane" then
			field = starts(240)[1] or field
			c.start = field
			local to = R.pick(filter(D.fields, function(f) return f ~= field and ok_field(f) and km(f, field) > 5 end), rnd)
			c.aircraft = { "lazer", "buzzard", "annihilator" }
			c.legs = { { t = "escort", unit = "plane", name = "the cargo plane", x = field.x, y = field.y, z = field.z, r = 0, dest = to } }
			c.title = "Air cargo to " .. to.name
		else
			local route = R.pick(p == "boat" and D.lanes or D.convoys, rnd)
			c.aircraft = { "buzzard", "annihilator", "maverick" }
			c.legs = {
				stop(route.from, "fly", 420, { say = "Rendezvous ahead. Look for them below you." }),
				{ t = "escort", unit = p == "boat" and "boat" or "truck", name = p == "boat" and "the supply boat" or "the convoy",
					x = route.from.x, y = route.from.y, z = route.from.z, r = 0, dest = route.to },
			}
			c.title = (p == "boat" and "Boat to " or "Convoy to ") .. route.to.name
		end
		c.waves = 2 + math.floor(rnd() * 2)
	elseif mode == "sky" then
		field = starts(D.aircraft.lazer.run)[1]
		if not field then return nil end
		local s = opts.sky and D.find(D.sky, opts.sky) or R.pick(D.sky, rnd)
		-- over another airfield, a few minutes away. The base that gets attacked is the real one if it is in reach.
		local there = filter(D.fields, function(f) local k = km(f, field) return f ~= field and k > 2.6 and k < 7.5 end)
		if #there == 0 then there = R.nearest(D.fields, field.x, field.y, 3, function(f) return f ~= field end) end
		local at = R.pick(there, rnd)
		for _, f in ipairs(there) do if s.post and f.military then at = f end end
		if not at then return nil end
		c.start, c.start_kind = field, "field"
		c.sky, c.arena = s.id, { x = at.x, y = at.y, z = at.z, name = at.name }
		c.aircraft = { "lazer" }
		c.legs = {
			{ t = "fly", name = at.name, x = at.x, y = at.y, z = at.z, r = 1500, min_agl = 110, say = "Head for " .. at.name .. ". Stay above the trees." },
			{ t = "sky", name = s.name, x = at.x, y = at.y, z = at.z, r = 0 },
		}
		c.title = s.name .. (s.post and " at " or " near ") .. at.name
	elseif mode == "strike" then
		local p = rnd()
		-- one: a single target. route: two or three places, one after the other. area: one place full of targets.
		local shape = opts.strike or (p < 0.35 and "one" or p < 0.7 and "route" or "area")
		local jet = rnd() < 0.5
		if opts.jet ~= nil then jet = opts.jet end
		local from = jet and starts(D.aircraft.lazer.run)[1] or field
		if not from then return nil end
		c.start, c.start_kind = from, "field"
		c.aircraft = from == field and not jet and { "buzzard", "annihilator" } or { "lazer" }
		c.legs = {}
		local kind = D.strike.kinds[math.min(3, math.floor(rnd() * 3) + 1)]
		local used, px, py, targets, cars = {}, from.x, from.y, 0, 0
		for _ = 1, shape == "route" and (rnd() < 0.5 and 2 or 3) or 1 do
			local at = { x = px, y = py }
			local there = R.nearest(D.spots, px, py, 4, function(f) return not used[f.id] and km(f, at) > 1.6 end)
			local s = R.pick(there, rnd)
			if not s then break end
			used[s.id], px, py = true, s.x, s.y
			local groups = {}
			-- never the same size twice in a row by design: anything from one lone truck to a yard full of them
			for i = 1, shape == "area" and 4 + math.floor(rnd() * 3) or 1 do
				local n = shape == "one" and 1 + math.floor(rnd() * 5) or 1 + math.floor(rnd() * 3.6)
				if shape == "area" then n = math.min(n, 3) end
				groups[i] = { n = n, move = shape ~= "area" and rnd() < 0.4 or nil }
				if groups[i].move then groups[i].n = math.min(4, n) end
				targets, cars = targets + 1, cars + groups[i].n
			end
			table.insert(c.legs, { t = "strike", name = s.name, x = s.x, y = s.y, z = s.z, r = 0,
				spot = { kind = kind, groups = groups, r = shape == "area" and 170 or 90, aa = shape == "area" or shape == "one" and rnd() < 0.35 or nil } })
		end
		if #c.legs == 0 then return nil end
		local home = R.nearest(D.fields, px, py, 1, function(f) return Guide.longest(f) >= D.aircraft[c.aircraft[1]].run * 1.3 end)[1] or from
		table.insert(c.legs, stop(home, "land", home.r, { act = "debrief" }))
		c.strike = { shape = shape, kind = kind, targets = targets, cars = cars, aa = c.legs[1].spot.aa, secs = 35 * (#c.legs - 1) + 28 * targets, worth = shape == "area" and 1.6 or c.legs[1].spot.aa and 1.4 or shape == "route" and 1.3 or 1.15 }
		c.title = (shape == "area" and "Stronghold at " or shape == "route" and (#c.legs - 1) .. " targets from " or D.strike.name[kind] .. " at ") .. c.legs[1].name
	elseif mode == "cargo" then
		local from = R.pick(near, rnd)
		c.low = rnd() < 0.45
		if opts.low ~= nil then c.low = opts.low end
		local to = R.pick(filter(D.fields, function(f) return f ~= from and not f.military and ok_field(f) and km(f, from or f) > 2 end), rnd)
		if not from or not to then return nil end
		c.start, c.start_kind = from, "field"
		c.aircraft = c.low and { "dodo", "streamer", "mammatus" } or { "streamer", "mammatus" }
		c.legs = { stop(to, "land", to.r, { act = "unload", low = c.low }) }
		c.title = (c.low and "Low run to " or "Freight to ") .. to.name
	elseif mode == "medevac" then
		if not field then return nil end
		local scene = R.pick(R.nearest(D.spots, x, y, 5), rnd)
		-- a hospital next door would be no flight at all
		local hosp = R.nearest(D.hospitals, scene.x, scene.y, 1, function(h) return km(h, scene) > 1.2 end)[1]
		c.start, c.start_kind = field, "field"
		-- one hurt most of the time, sometimes two, and now and then more than the usual helicopter takes
		local n = opts.casualties or (rnd() < 0.6 and 1 or rnd() < 0.62 and 2 or 3)
		c.casualties = n
		c.aircraft = n >= 3 and { "cargobob", "polmav", "maverick" } or { "polmav", "cargobob", "maverick" }
		c.crew, c.patient = "tourist", true
		c.legs = {
			stop(scene, "land", 170, { act = "board", say = n == 1 and "Casualty is on the ground. Land close." or n .. " casualties on the ground. Land close." }),
			stop(hosp, "land", 130, { act = "deboard", say = (n == 1 and "Patient" or "Patients") .. " aboard. Nearest hospital is " .. hosp.name .. "." }),
		}
		c.title = (n == 1 and "Casualty at " or n .. " hurt at ") .. scene.name
		c.timed = true
	elseif mode == "storm" then
		if not field then return nil end
		c.start, c.start_kind = field, "field"
		c.aircraft = { "streamer", "mammatus", "nimbus" }
		c.legs = {}
		local px, py = field.x, field.y
		local a = rnd() * math.pi * 2
		for i = 1, 5 do
			local gx = clamp(px + math.cos(a) * 1100, -7800, 2400)
			local gy = clamp(py + math.sin(a) * 1100, -6800, 8000)
			table.insert(c.legs, { t = "fly", name = "Sensor point " .. i, x = gx, y = gy, z = 0, r = 170, min_agl = 90, max_agl = 420 })
			px, py = gx, gy
			a = a + 0.7 + rnd() * 0.7
		end
		table.insert(c.legs, stop(field, "land", field.r, { act = "data" }))
		c.title = "Storm front off " .. field.name
	elseif mode == "tour" then
		if not field then return nil end
		c.start, c.start_kind = field, "field"
		c.aircraft = { "maverick", "swift", "volatus" }
		c.pax = 2 + math.floor(rnd() * 2)
		c.legs = {}
		local used, px, py = {}, field.x, field.y
		for _ = 1, 3 do
			local s = R.pick(R.nearest(D.sights, px, py, 4, function(v) return not used[v.id] end), rnd)
			if s then
				used[s.id] = true
				table.insert(c.legs, stop(s, "orbit", 260, { secs = 22, max_agl = 260, say = "Folks, that's " .. s.name .. "." }))
				px, py = s.x, s.y
			end
		end
		table.insert(c.legs, stop(field, "land", field.r, { act = "deboard" }))
		c.title = "Sights near " .. field.name
	else
		return nil
	end
	c.km = length(c.start, c.legs)
	c.weather = weather_for(mode, rnd)
	c.events = pick_events(mode, rnd, opts.level)
	local t = TERMS[mode]
	local ac = D.aircraft[c.aircraft[1]]
	c.budget = math.floor(c.km * 1000 / (ac.speed * 0.62) + 90 * #c.legs + 60)
	local s = c.sky and D.find(D.sky, c.sky) or c.strike
	if s then c.budget = c.budget + s.secs end
	-- What is aboard sets the rest of the price: value and danger, never a jackpot.
	local worth = Goods.assign(c, rnd, opts.load)
	if c.load and c.load.rush then c.budget = math.floor(c.budget * c.load.rush) end
	c.extras = R.extras(c, rnd)
	local more = 0
	for _, e in ipairs(c.extras) do more = more + e[2] end
	local risk = (c.low and 1.2 or 1) * (s and s.worth or 1) * worth * (1 + math.min(R.EXTRA, more))
	c.pay = math.floor(t.rate * c.budget / 60 / (c.load and c.load.rush or 1) * risk / 10) * 10
	return c
end

-- How much the ride itself is worth on this contract: fragile freight counts for more.
function R.comfort(c) return math.max(TERMS[c.mode].comfort, c.load and c.load.care or 0) end

-- Time that was not in the plan is paid like the rest of the job, up to 60% on top.
function R.overtime(c, secs)
	c.base = c.base or { pay = c.pay, budget = c.budget }
	c.budget = c.budget + secs
	c.pay = math.min(math.floor(c.base.pay * 1.6), math.floor((c.pay + c.base.pay / c.base.budget * secs) / 10) * 10)
end

-- What else makes this one harder than the next, each with its share on top. Shown on the contract before you accept.
R.EXTRA = 0.6
local SKY = { rain = 0.05, fog = 0.1, storm = 0.2, hurricane = 0.35 }
function R.extras(c, rnd)
	local out = {}
	if c.ticket or c.mode == "passenger" then return out end
	if SKY[c.weather] then table.insert(out, { D.weather[c.weather].label, SKY[c.weather] }) end
	if c.casualties and c.casualties > 1 then table.insert(out, { c.casualties .. " casualties", 0.25 * (c.casualties - 1) }) end
	if c.km > 14 then table.insert(out, { "Long haul", 0.12 }) elseif c.km > 9 then table.insert(out, { "Long flight", 0.06 }) end
	local p = rnd()
	if p < 0.08 then table.insert(out, { "Nobody else wants it", 0.3 })
	elseif p < 0.28 then table.insert(out, { "Short notice", 0.15 }) end
	return out
end

function R.offers(mode, x, y, rnd, n, opts)
	local out, seen = {}, {}
	for _ = 1, n * 6 do
		if #out >= n then break end
		local c = R.contract(mode, x, y, rnd, opts)
		if c and not seen[c.title] then
			seen[c.title] = true
			table.insert(out, c)
		end
	end
	return out
end

-- Comfort lost this step (0..100 scale). roll, pitch in degrees; jolt = change of vertical speed in m/s per second.
function R.discomfort(roll, pitch, jolt, dt, chop)
	local loss = 0
	local r = math.abs(roll) - (chop and 25 or 32)
	if r > 0 then loss = loss + r * 0.07 * dt end
	local p = math.abs(pitch) - 20
	if p > 0 then loss = loss + p * 0.09 * dt end
	local j = math.abs(jolt) - 14
	if j > 0 then loss = loss + math.min(j, 40) * 0.10 * dt end
	return math.min(loss, 12 * dt)
end

-- vs: vertical speed at touchdown (negative down), m/s.
function R.touchdown(vs, heli)
	local v = math.abs(math.min(0, vs))
	local k = heli and 1.3 or 1
	if v < 1.2 * k then return "Butter", 0, 1.10 end
	if v < 2.6 * k then return "Smooth", 0, 1.05 end
	if v < 4.5 * k then return "Firm", 6, 1 end
	if v < 7 * k then return "Hard", 18, 0.85 end
	return "Slammed", 35, 0.65
end

-- The most and least that flying can turn a contract into, before rank.
R.BEST, R.WORST = 1.35, 0.25
-- The most that event bonuses add, as a share of the contract.
R.BONUS = 0.45
-- Pay lost for flying the same kind of job back to back. streak: how many came just before.
function R.repeat_cut(streak) return math.min(0.15, 0.05 * math.max(0, streak or 0)) end

-- Final pay. s: comfort 0-100, health 0-1, time, landing multiplier, bonuses, heat (cargo), hull (escort) 0-1.
-- mult is the Pay setting: 0.75 Low, 1 Normal, 1.25 High.
-- The way to the aircraft is long on this map, and it is work too: paid by the straight distance from where the job was
-- taken, at about 65 km/h on real roads. It pays less a minute than flying, so nobody is better off driving.
R.TRAVEL, R.TRAVEL_MAX = 300, 12 -- dollars a minute, and the most minutes
function R.travel(dist)
	if not dist or dist < 400 then return 0 end
	return math.floor(math.min(R.TRAVEL_MAX, dist * 1.4 / 18 / 60) * R.TRAVEL / 10) * 10
end
-- Stars, 1 to 5.
R.TOP, R.GOOD = 0.25, 0.1
function R.quality(c, s)
	local q = clamp((TERMS[c.mode].comfort > 0 and s.comfort / 100 or (s.hull or 1)) * 0.6 + (s.health or 1) * 0.2 + ((s.landing or 1) - 0.65) / 0.45 * 0.2, 0, 1)
	return math.min(5, 1 + math.floor(q * 4 + 0.35))
end
function R.settle(c, s, mult, rank, streak)
	local lines = { { "Contract", c.pay } }
	local pay = c.pay
	local function add(label, v)
		v = math.floor(v + 0.5)
		if v ~= 0 then
			table.insert(lines, { label, v })
			pay = pay + v
		end
	end
	local ride = R.comfort(c)
	if ride > 0 then add(c.mode == "cargo" and "Load condition" or "Comfort", c.pay * ride * 0.6 * (clamp(s.comfort, 0, 100) - 70) / 100) end
	if s.landing then add("Landing", c.pay * (s.landing - 1)) end
	if c.budget and s.time then
		local f = s.time / c.budget
		if f < 0.8 then add("Early", c.pay * 0.07)
		elseif f > 1.25 then add("Late", -c.pay * math.min(0.3, (f - 1.25) * 0.4)) end
	end
	if s.health and s.health < 0.95 then add("Repairs", -c.pay * 0.5 * (1 - s.health)) end
	if s.hull then add((c.sky or c.strike) and "Aircraft condition" or "Escort condition", c.pay * (s.hull - 0.6) * 0.5) end
	if s.heat and s.heat > 0.5 then add("Radar heat", -c.pay * (s.heat - 0.5) * 0.6) end
	local top, floor = math.floor(c.pay * R.BEST), math.floor(c.pay * R.WORST)
	if pay > top then add("Pay limit", top - pay) elseif pay < floor then add("Guaranteed pay", floor - pay) end
	-- Bonuses come on top of that limit, or a good flight would make them worth nothing.
	-- Points for what happened on the way: 1000 are a whole contract. Landings are plain dollars (flat).
	-- Extremely good work is worth extremely good money, and tougher enemies are worth more than easy ones.
	local stars = R.quality(c, s)
	if stars >= 5 then add("Outstanding work", c.pay * R.TOP) elseif stars == 4 then add("Great work", c.pay * R.GOOD) end
	if s.aces then add("Ace pilots", c.pay * 0.2) end
	local room = math.max(c.pay * R.BONUS, 900)
	for _, b in ipairs(s.bonus or {}) do
		if b.flat then add(b[1], b[2])
		else
			local v = math.min(room, math.max(c.pay * b[2] / 1000, b[2]))
			room = room - v
			add(b[1], v)
		end
	end
	add("Same job again", -pay * R.repeat_cut(streak))
	add("Rank", pay * math.min(29, (rank or 1) - 1) * 0.01)
	add("Travel to the aircraft", s.travel or 0)
	local before = pay
	pay = math.floor(pay * math.min(1.25, mult or 1) / 5) * 5
	if mult and mult ~= 1 then table.insert(lines, { mult > 1 and "High pay" or "Low pay", math.floor(pay - before + 0.5) }) end
	local xp = math.floor(60 + c.km * 18 + clamp(s.comfort, 0, 100) * 0.6 + #(s.bonus or {}) * 25)
	return { pay = pay, xp = xp, stars = stars, lines = lines }
end

-- When each event may fire: fractions of the leg, spread out.
function R.schedule(events, rnd)
	local out, n = {}, #events
	for i, e in ipairs(events) do
		local a, b = 0.18, 0.78
		local w = (b - a) / n
		table.insert(out, { id = e, at = a + w * (i - 1) + rnd() * w * 0.8 })
	end
	return out
end

return R
