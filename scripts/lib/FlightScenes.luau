--!nonstrict
-- Copyright (c) 2026 ywsav. All rights reserved. Not open source, do not reuse or re-upload: see LICENSE.txt.
-- Who comes to the aircraft, and how. One scene is picked for every boarding, never the same twice in a row.
-- Everything is the game's own behaviour: walking, running, the injured walk, the drunk walk, wounds, getting in.
-- At most four people, brought in one a step, and nobody can hold up a departure: whoever gets stuck is helped into their seat.
local W = require("FlightWorld")
local D = require("FlightData")
local S = {}

-- A person: role, rider (takes a seat), dist (metres out from the aircraft), pace (1 walk, 2 run), delay (seconds),
-- join (comes only when that many seats are left, so the patient still gets one), after (waits for that person), with (walks beside that person), hurt / dizzy (0 to 1), blood, side (1 or -1).
-- A scene: jobs it suits, pax it needs, say { who, line }, mate (what your partner says if they are aboard), wait (strip text).
local SCENES = {
	-- picking up a casualty
	{ id = "limp", pickup = true, wait = "He's limping over. Hold still", say = { "Medic", "Easy. He can walk, but only just. Give us a moment." }, mate = "Come on, man. Nearly there. I got you.",
		{ role = "tourist", rider = true, dist = 8, hurt = 1, blood = 1 }, { role = "emt", with = 1, dist = 9 } },
	{ id = "hurry", pickup = true, wait = "Medic coming, patient behind", say = { "Medic", "Keep it running! He's losing blood!" }, mate = "He looks bad. We gotta move.",
		{ role = "emt", dist = 15, pace = 2.2 }, { role = "tourist", rider = true, dist = 9, hurt = 0.8, blood = 1, delay = 0.6 } },
	{ id = "dazed", pickup = true, wait = "He's dazed. Give him room", say = { "Medic", "He hit his head. Don't let him wander off." }, mate = "Hey. Hey! This way, buddy.",
		{ role = "tourist", rider = true, dist = 8, dizzy = 0.6, blood = 2 }, { role = "emt", with = 1, dist = 10 } },
	{ id = "friend", pickup = true, wait = "A friend is helping him over", say = { "Bystander", "That's my brother. Please, get him to a doctor!" }, mate = "We'll take care of him. Back up from the rotors.",
		{ role = "tourist", rider = true, dist = 9, hurt = 0.9, blood = 3 }, { role = "tourist", with = 1, dist = 10 } },
	{ id = "proud", pickup = true, wait = "He insists on walking", say = { "Patient", "I'm fine, I can walk. ...Okay. Maybe not that fine." }, mate = "Tough guy. Sit down before you fall down.",
		{ role = "tourist", rider = true, dist = 12, hurt = 0.55, blood = 2 }, { role = "emt", dist = 17, pace = 2, delay = 2 } },
	-- more than one of them
	{ id = "pair", pickup = true, hurt = 2, wait = "Two coming over. Hold still", say = { "Medic", "Two of them! This one can walk, watch the other." }, mate = "We got room. Get them both in.",
		{ role = "tourist", rider = true, dist = 7, hurt = 0.7, blood = 1 }, { role = "emt", with = 1, dist = 8 }, { role = "tourist", rider = true, dist = 10, dizzy = 0.5, blood = 2, delay = 0.8 } },
	{ id = "couple_hurt", pickup = true, hurt = 2, wait = "They won't leave each other", say = { "Patient", "Take her first! Please, take her first!" }, mate = "Nobody's staying behind. Both of you, in.",
		{ role = "tourist", rider = true, dist = 8, hurt = 0.9, blood = 1 }, { role = "tourist", rider = true, with = 1, dist = 9, hurt = 0.4, blood = 3 }, { role = "emt", dist = 13, pace = 2 } },
	{ id = "triage", pickup = true, hurt = 3, wait = "Three to load. Worst one first", say = { "Medic", "Three of them! Worst one first, then the walkers!" }, mate = "Okay, okay. Make room back there.",
		{ role = "tourist", rider = true, dist = 7, hurt = 1, blood = 1 }, { role = "emt", with = 1, dist = 8, pace = 1.2 }, { role = "tourist", rider = true, dist = 9, hurt = 0.5, blood = 2, delay = 0.7 }, { role = "tourist", rider = true, dist = 11, dizzy = 0.4, blood = 3, delay = 1.4 } },
	-- the medical team going out
	{ id = "scramble", jobs = { medevac = true }, wait = "Medic running to you", say = { "Medic", "Go, go! I'm right behind you!" },
		{ role = "emt", rider = true, dist = 13, pace = 2.4 } },
	{ id = "handover", jobs = { medevac = true }, wait = "Medic boarding", say = { "Medic", "Kit's packed. Get us there and I'll do the rest." },
		{ role = "emt", rider = true, dist = 9, pace = 1.6 }, { role = "emt", rider = true, join = 2, dist = 11, pace = 1.6, delay = 0.6 } },
	-- VIPs and charters
	{ id = "sweep", jobs = { vip = true, charter = true }, pax = 2, wait = "Security is checking first", say = { "Security", "Hold there. Let me check the aircraft. ...Clear." }, mate = "Fancy. Do we get one of those?",
		{ role = "guard", rider = true, dist = 9, pace = 1.4 }, { role = "vip", rider = true, dist = 17, after = 1 } },
	{ id = "late", jobs = { vip = true, charter = true }, wait = "Client running late", say = { "Client", "Wait! Wait for me! Sorry, lunch ran long." }, mate = "Must be nice, being late to your own flight.",
		{ role = "vip", rider = true, dist = 22, pace = 2.2, delay = 1.2 } },
	{ id = "stroll", jobs = { vip = true, charter = true }, wait = "Client on the way", say = { "Client", "No rush. They can't start without me." },
		{ role = "vip", rider = true, dist = 13 }, { role = "crew", dist = 8, delay = 0.5 } },
	{ id = "tipsy", jobs = { vip = true, charter = true }, wait = "Client is a little unsteady", say = { "Client", "Lovely party. Which one of these is mine?" }, mate = "If they throw up, you're cleaning it.",
		{ role = "vip", rider = true, dist = 11, dizzy = 0.45 }, { role = "guard", rider = true, pax = 2, with = 1, dist = 12, side = 1 } },
	{ id = "entourage", jobs = { charter = true, vip = true }, pax = 2, wait = "Clients boarding", say = { "Client", "Phones off, everybody. This one's a holiday." },
		{ role = "vip", rider = true, dist = 11, pace = 1.2 }, { role = "vip", rider = true, dist = 14, delay = 1.4 }, { role = "guard", rider = true, pax = 3, dist = 17, delay = 2.4, pace = 1.4 } },
	{ id = "outing", family = true, jobs = { charter = true }, pax = 4, wait = "The family is boarding", say = { "Client", "Everybody wave at the house! Grandpa, that's not our house." }, mate = "Man, I want a grandpa like that.",
		{ role = "family", rider = true, dist = 8 }, { role = "family", rider = true, with = 1, dist = 9 }, { role = "family", rider = true, dist = 10, delay = 1, pace = 0.8 }, { role = "family", rider = true, dist = 11, delay = 2.6, pace = 0.9 } },
	{ id = "straggler", family = true, jobs = { charter = true }, pax = 4, wait = "One of them forgot the camera", say = { "Client", "Go on without Dad, he'll catch up. He always catches up." }, mate = "There he goes. Run, old man!",
		{ role = "family", rider = true, dist = 18, delay = 2, pace = 2.2 }, { role = "family", rider = true, dist = 8 }, { role = "family", rider = true, dist = 9, delay = 0.8, pace = 0.8 }, { role = "family", rider = true, dist = 10, delay = 1.6, pace = 0.8 } },
	-- airline cabins
	{ id = "queue", jobs = { airline = true, passenger = true }, wait = "Passengers boarding", say = { "Cabin crew", "Good day. Straight to your seats, please." },
		{ role = "crew", dist = 5 }, { role = "tourist", rider = true, dist = 6 }, { role = "tourist", rider = true, dist = 8, delay = 1.2 }, { role = "tourist", rider = true, dist = 10, delay = 2.2 } },
	{ id = "dash", jobs = { airline = true, passenger = true }, wait = "Last ones are running", say = { "Gate", "Two more coming! They ran the whole terminal!" },
		{ role = "crew", dist = 5 }, { role = "tourist", rider = true, dist = 6 }, { role = "tourist", rider = true, dist = 13, delay = 1.8, pace = 2.3 }, { role = "tourist", rider = true, dist = 15, delay = 2.4, pace = 2 } },
	{ id = "sprain", jobs = { airline = true }, wait = "Helping a passenger aboard", say = { "Cabin crew", "This gentleman turned his ankle. We'll walk him up." },
		{ role = "tourist", rider = true, dist = 6, hurt = 0.5 }, { role = "crew", with = 1, dist = 7 }, { role = "tourist", rider = true, dist = 9, delay = 1.5 } },
	{ id = "rowdy", jobs = { airline = true }, story = "drunk", wait = "Boarding", say = { "Cabin crew", "Watch the one on the end, Captain." },
		{ role = "crew", dist = 5 }, { role = "tourist", rider = true, dist = 6 }, { role = "tourist", rider = true, dist = 9, delay = 1.2, dizzy = 0.7 } },
	-- sightseeing
	{ id = "eager", jobs = { tour = true }, pax = 2, wait = "Your guests are excited", say = { "Guest", "Front seat! I called it! I called it!" }, mate = "Front seat's taken, kid.",
		{ role = "tourist", rider = true, dist = 14, pace = 2.2 }, { role = "tourist", rider = true, dist = 11, delay = 1 }, { role = "pad", dist = 7 } },
	{ id = "couple", jobs = { tour = true }, pax = 2, wait = "Guests boarding", say = { "Guest", "It's our anniversary. Make it a pretty one." }, mate = "Aw. Okay, that's kinda sweet.",
		{ role = "tourist", rider = true, dist = 11 }, { role = "tourist", rider = true, with = 1, dist = 12 }, { role = "pad", dist = 7, delay = 1 } },
	{ id = "nerves", jobs = { tour = true }, pax = 2, wait = "One of them needs a minute", say = { "Guest", "You go first. No, you go first." },
		{ role = "tourist", rider = true, dist = 9 }, { role = "tourist", rider = true, dist = 14, after = 1 }, { role = "pad", dist = 7 } },
	-- work crews
	{ id = "loaders", jobs = { cargo = true }, wait = "Ground crew loading", say = { "Loadmaster", "Straps on, weight's good. Don't bounce it." },
		{ role = "ground", dist = 8, pace = 1.4 }, { role = "ground", dist = 11, delay = 0.8 } },
	{ id = "signoff", jobs = { cargo = true, storm = true }, wait = "Ground crew signing off", say = { "Ground crew", "Walked it twice. She's ready when you are." },
		{ role = "ground", dist = 10 } },
	{ id = "quiet", jobs = { low = true }, wait = "Loading, quick and quiet", say = { "Fixer", "No names, no lights. Two minutes and we were never here." },
		{ role = "ground", dist = 12, pace = 2 }, { role = "ground", dist = 14, pace = 2, delay = 0.7, side = -1 } },
	{ id = "sensors", jobs = { storm = true }, wait = "Technician fitting sensors", say = { "Technician", "Sensors are live. You're really flying into that?" }, mate = "That's what I said.",
		{ role = "ground", dist = 13, pace = 2 } },
	{ id = "alert", jobs = { escort = true, sky = true, strike = true }, wait = "Crew running out", say = { "Crew chief", "Move, move! Your unit's already rolling!" },
		{ role = "military", dist = 15, pace = 2.4 }, { role = "military", dist = 17, pace = 2.2, delay = 0.6, side = -1 } },
	{ id = "briefing", jobs = { escort = true, sky = true, strike = true }, wait = "Crew chief on the way", say = { "Crew chief", "Weapons are hot. Bring everybody home." },
		{ role = "military", dist = 10, pace = 1.3 } },
}
S.SCENES = SCENES

-- o: job, pickup, pax, story, last, family
function S.pick(o, rnd)
	local pool, spare = {}, nil
	for _, s in ipairs(SCENES) do
		local fits = o.pickup and s.pickup or not o.pickup and s.jobs and s.jobs[o.job]
		if fits and o.pickup and (s.hurt or 1) ~= (o.hurt or 1) then fits = false end
		if fits and (s.family or false) == (o.family or false) and (s.pax or 0) <= (o.pax or 0) then
			if s.story then
				if s.story == o.story then return s end
			elseif s.id == o.last then spare = s
			else table.insert(pool, s) end
		end
	end
	if #pool == 0 then return spare end
	return pool[math.min(#pool, math.floor(rnd() * #pool) + 1)]
end

local function d2(ax, ay, bx, by) return math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2) end

-- The front door of a big jet is this far ahead of its middle, clear of the wings and engines.
S.DOOR = 24
-- Planes are boarded on the left, ahead of the wing. Helicopters from either side, level with the middle.
-- Returns the side (1 right, -1 left) and how far forward the door is.
function S.door(def, side)
	if def.big then return -1, S.DOOR end
	if def.kind == "plane" then return -1, def.size * 0.5 end
	return side or 1, 0
end
-- What people walk to: whoever stands at the door, or the aircraft itself when nobody does.
function S.toward(d) return d.host and W.valid(d.host) and d.host or d.v end

-- Somewhere level, dry and open to stand, about that far out. Closer in, or on the other side, when there is not.
function S.place(v, size, dist, side, lane, big)
	local x, y, z = W.pos(v)
	if not x then return nil end
	local h = W.heading(v)
	local rx, ry, fx, fy = math.cos(h), math.sin(h), -math.sin(h), math.cos(h)
	-- closer in on the asked side before going round to the other: nobody should have to walk around the aircraft
	for _, sd in ipairs({ side, -side }) do
		for _, k in ipairs({ 1, 0.6, 0.3 }) do
			local off = size * 0.6 + math.max(3, dist * k)
			local px, py = x + rx * off * sd + fx * lane, y + ry * off * sd + fy * lane
			local gz = W.ground(px, py, z + 5)
			if gz and math.abs(gz - z) <= (big and 12 or 4) then
				local water = W.water(px, py, gz + 1)
				if not (water and water > gz + 0.4) and W.clear_line(px, py, gz + 1.2, x + rx * size * 0.6 * sd + fx * lane, y + ry * size * 0.6 * sd + fy * lane, gz + 1.2, v, 17) then
					return px, py, gz, math.atan2(-(x - px), y - py)
				end
			end
		end
	end
	-- a small pad: right up against the aircraft, wherever there is floor
	if not big then
		for _, k in ipairs({ 0.75, 0.5 }) do
			for i = 0, 7 do
				local a = h + (side == 1 and 0 or math.pi) + ({ 0, 1, -1, 2, -2, 3, -3, 4 })[i + 1] * math.pi / 4
				local px, py = x + math.cos(a) * size * k, y + math.sin(a) * size * k
				local gz = W.ground(px, py, z + 2)
				if gz and math.abs(gz - z) <= 2.2 then return px, py, gz, math.atan2(-(x - px), y - py) end
			end
		end
	end
	return nil
end

-- The five the game counts as blood, and one of mud. Worn on top of each other, so the worst cases look it.
local BLOOD, MUD = { 0x34299488, 0xECDB5427, 0xD7D636E5, 0x2222B503, 0xFA2CAD42 }, 0xBD2F3424
function S.layers(g)
	local bad = math.max(g.hurt or 0, g.dizzy or 0)
	return bad >= 0.8 and 5 or bad >= 0.5 and 4 or 3
end
local function bleed(g)
	for i = 0, S.layers(g) - 1 do W.wound(g.ped, BLOOD[(g.blood - 1 + i) % #BLOOD + 1], 1) end
	if g.blood ~= 3 then W.wound(g.ped, MUD, 1) end
end
-- Rain and time wash blood off, so anyone who lost it on the way gets it back.
function S.still_hurt(g)
	if g.blood and W.valid(g.ped) and not W.bloody(g.ped) then bleed(g) end
end
local function effects(g)
	if g.hurt then W.limp(g.ped, g.hurt) end
	if g.dizzy then W.stagger(g.ped, g.dizzy) end
	if g.blood then bleed(g) end
end

-- Which seats of a rescue helicopter are the open ones on the edge? The game doesn't say, and the same helicopter comes
-- in versions with 5 and 7 seats. So the first time each version is used, somebody unseen tries every seat while the
-- briefing is on screen, and how far out they end up is remembered.
local function layout(def, v)
	for k, a in pairs(D.aircraft) do if a == def then return k .. ":" .. W.seats(v), k end end
end
local function known(J, v)
	local key = layout(J.def, v)
	local t = J.host.store.edges
	return key and t and t[key]
end
function S.learn(J, d, dt)
	local v, L = d.v, d.learn
	if not L then
		if not J.c.patient or J.ride or d.skip or J.def.kind ~= "heli" or known(J, v) then return true end
		local x, y, z = W.pos(v)
		if not x then return true end
		L = { key = layout(J.def, v), t = 0, wait = 0, seats = {}, got = {} }
		d.learn = L
		for i = W.seats(v) - 1, 0, -1 do if W.seat_free(v, i) then table.insert(L.seats, i) end end
		local q = W.spawn("ped", D.people.emt, x, y, z + 1, W.heading(v), function(p)
			if not p then L.over = true return end
			if J.departure ~= d or L.over then W.delete(p, "ped") return end
			W.guest(p)
			W.conceal(p)
			L.ped = p
		end)
		q.hidden = true
		table.insert(d.requests, q)
	end
	if L.over then return true end
	L.t = L.t + dt
	local function stop()
		L.over = true
		if L.ped then W.delete(L.ped, "ped") L.ped = nil end
		return true
	end
	if d.skip or L.t > 7 then return stop() end
	if not L.ped then return false end
	if not W.valid(L.ped) then L.ped = nil return stop() end
	L.wait = L.wait - dt
	if L.wait > 0 then return false end
	if L.seat and W.sitting(L.ped, v) then L.got["s" .. L.seat] = W.outside(L.ped, v) end
	L.seat = table.remove(L.seats)
	if L.seat then
		W.seat(L.ped, v, L.seat)
		L.wait = 0.2
		return false
	end
	local low, high, text = 99, 0, ""
	for i = 0, W.seats(v) - 1 do
		local far = L.got["s" .. i]
		if far then
			low, high = math.min(low, far), math.max(high, far)
			text = text .. string.format(" %d:%.2f", i, far)
		end
	end
	vise.log("flight_deck: seats of " .. L.key .. ", metres from the middle:" .. text)
	-- all the same means the game gives the aircraft's own position for them, which says nothing
	if high - low > 0.15 then
		J.host.store.edges = J.host.store.edges or {}
		J.host.store.edges[L.key] = L.got
		J.host.save()
	end
	return stop()
end
-- Takes a seat off the list for somebody. The medic rides at the open door, whoever is hurt goes inside, and nobody
-- hurt sits up front while there is another seat in the cabin.
function S.choose(J, d, medic, seats)
	if not J.c.patient or J.def.kind ~= "heli" then return table.remove(seats, 1) end
	local got, _, key = known(J, d.v), layout(J.def, d.v)
	local n = W.seats(d.v)
	local best, score
	for at, i in ipairs(seats) do
		local far = got and got["s" .. i] or key == "polmav" and i >= math.max(1, n - 2) and 1.1 or 0.4 + i * 0.01
		local s = i == 0 and (medic and -1 or far + 0.45) or medic and far or far
		if not best or medic and s > score or not medic and s < score then best, score = at, s end
	end
	return best and table.remove(seats, best)
end

-- d.people gets everyone who is coming; they appear one a step.
function S.cast(J, d, scene, seats, limit)
	d.scene, d.todo, d.longest = scene, {}, 0
	local taken = 0
	for i, p in ipairs(scene) do
		if #d.people < limit and (p.pax or 0) <= (J.c.pax or 0) and #seats >= (p.join and p.join + (J.c.casualties or 1) - 1 or 0) then
			local g = { rider = p.rider, role = p.role, dist = J.def.big and math.min(p.dist, 9) or p.dist, pace = p.pace or 1, delay = p.delay or 0,
				after = p.after, beside = p.with, hurt = p.hurt, dizzy = p.dizzy, blood = p.blood, side = p.side or 1, lane = (i - 2) * 1.7, n = i, t = 0, still = 0, tries = 0 }
			if p.rider then
				g.seat = S.choose(J, d, p.role == "emt", seats)
				taken = taken + 1
				-- how long they may take before everyone still outside is helped in
				local speed = (g.hurt or g.dizzy) and 0.9 or g.pace >= 2 and 3 or 1.3
				local lead = g.after and 7 or 0
				d.longest = math.max(d.longest, g.delay + lead + (g.dist + 4) / speed + 6)
			end
			table.insert(d.people, g)
			table.insert(d.todo, g)
		end
	end
	return taken
end

local function find(d, n)
	for _, g in ipairs(d.people) do if g.n == n then return g end end
	return nil
end

-- Who plays a role. The client looks like their part, and whoever comes along is somebody else.
function S.models(J, g)
	local client = J.c.client
	local pool = D.people[g.role]
	local first
	if g.role == "vip" and client and client.models then
		pool = client.models
		J.c.face = J.c.face or math.floor(J.rnd() * #pool)
		first = (J.c.face + g.n - 1) % #pool + 1
	elseif g.role == "family" then first = (g.n - 1) % #pool + 1
	else first = math.floor(J.rnd() * #pool) + 1 end
	local models = { pool[first] or pool[1] }
	for _, m in ipairs(pool) do if m ~= models[1] then table.insert(models, m) end end
	return models
end

function S.arrive(J, d)
	local g = table.remove(d.todo, 1)
	if not g then return end
	local side, door = S.door(J.def, g.side)
	local px, py, gz, h = S.place(d.v, J.def.size, g.dist, side, g.lane + door, J.def.big)
	-- no floor for them at all: they are already in their seat
	local aboard = not px and g.rider and g.seat and W.seats(d.v) > 1
	if aboard then
		px, py, gz = W.pos(d.v)
		if px then gz, h = gz + 3, W.heading(d.v) end
	end
	if not px then vise.log("flight_deck: no room for a " .. tostring(g.role)) g.done = true return end
	table.insert(d.requests, W.spawn("ped", S.models(J, g), px, py, gz + 1, h, function(p)
		g.done = true
		if not p then return end
		if J.departure ~= d or not W.valid(d.v) then W.delete(p, "ped") return end
		g.ped = p
		W.guest(p)
		effects(g)
		if aboard then W.seat(p, d.v, g.seat) end
	end))
end

-- The first words of the scene, then your partner's, if they are sitting next to you.
function S.speak(J, d, dt)
	local s = d.scene
	if not s or d.skip then return end
	d.talk = (d.talk or 0) + dt
	if not d.said and d.talk > 0.4 then
		d.said = true
		if s.say then J.say(s.say[1] == "Client" and J.c.client and not J.c.client.family and J.c.client.label or s.say[1], s.say[2]) end
	elseif d.said and not d.answered and d.talk > 4.6 then
		d.answered = true
		local who = J.crew.voice("Co-pilot")
		if s.mate and who ~= "Co-pilot" and not d.story then J.say(who, s.mate) end
	end
end

-- Some aircraft have no cabin seats the game can use. Then they walk up to it and go inside, and J.cabin remembers who.
-- True once they are in.
local function walk_in(J, d, g, dt, force)
	if g.gone then return true end
	if not g.fade then
		if not g.sent then
			g.sent = true
			W.approach(g.ped, S.toward(d), 1.5, g.pace)
		end
		local x, y = W.pos(g.ped)
		local aim = S.toward(d)
		local near = aim == d.v and J.def.size * 0.75 or 9
		local vx, vy = W.pos(aim)
		if x and vx then
			local far = d2(x, y, vx, vy)
			if g.x and d2(x, y, g.x, g.y) < 0.12 then g.still = g.still + dt else g.still = 0 end
			g.x, g.y = x, y
			if J.def.kind == "plane" and aim == d.v then
				-- at the fuselage, not out by a wingtip
				local vh = W.heading(d.v) or 0
				if math.abs((x - vx) * math.cos(vh) + (y - vy) * math.sin(vh)) < 3 and far < J.def.size * 0.75 then g.still = 9 end
			end
			if g.still > 3 and far > near and g.tries < 1 then
				g.tries, g.still = 1, 0
				W.approach(g.ped, S.toward(d), 1.5, g.pace)
			end
			if far < 3.4 or g.still > 1 and far < near or g.still > 4 then g.fade = 255 end
		end
		if force or not x then g.fade = 255 end
		if not g.fade then return false end
	end
	g.fade = g.fade - (force and 255 or dt * 420)
	if g.fade > 0 then W.fade(g.ped, math.floor(g.fade)) return false end
	S.stow(J, g)
	return true
end
-- Inside: off the apron, and on the list of who gets out again.
function S.stow(J, g)
	if not J.ride then
		J.cabin = J.cabin or {}
		table.insert(J.cabin, { model = W.model(g.ped), hurt = g.hurt, dizzy = g.dizzy, blood = g.blood })
	end
	W.delete(g.ped, "ped")
	g.ped, g.gone = nil, true
end
-- They step out next to the aircraft. done(ped) for each one.
function S.step_out(J, done)
	local list = J.cabin or {}
	J.cabin = nil
	local out = {}
	local x, y, z = W.pos(J.ac)
	if not x then return out end
	local h = W.heading(J.ac)
	for i, who in ipairs(list) do
		local sd, door = S.door(J.def, 1)
		local side, fwd = (J.def.big and 7 or 3.4) * sd, door + (i - 1) * 1.3
		local px, py = x + math.cos(h) * side - math.sin(h) * fwd, y + math.sin(h) * side + math.cos(h) * fwd
		local gz = W.ground(px, py, z + 1)
		if gz and who.model and math.abs(gz - z) < 5 then
			table.insert(out, W.spawn("ped", { who.model }, px, py, gz + 1, h - math.pi / 2 * sd, function(p)
				if p then who.ped = p effects(who) end
				done(p, who)
			end))
		end
	end
	return out
end

-- One person, one step. True when nobody has to wait for them.
function S.move(J, d, g, dt, force)
	if not g.done then return not g.rider end
	if g.gone then return true end
	if not g.ped or not W.valid(g.ped) or W.ped_dead(g.ped) then return true end
	local v = d.v
	g.t = g.t + dt
	if g.rider and g.seat and W.sitting(g.ped, v) then g.seated = true return true end
	if g.t < g.delay and not force then return not g.rider end
	if g.after and not force then
		local o = find(d, g.after)
		if o and o.ped and not o.near and not o.seated and g.t < 9 then
			local x, y = W.pos(o.ped)
			local vx, vy = W.pos(v)
			if x and vx and d2(x, y, vx, vy) > J.def.size * 0.6 + 3 then return false end
			o.near = true
		end
	end
	-- beside somebody: keep pace with them until they are in
	if g.beside and not g.rider then
		local o = find(d, g.beside)
		if o and o.ped and W.valid(o.ped) and not o.seated then
			g.again = (g.again or 0) - dt
			if g.again <= 0 then
				g.again = 3
				W.approach(g.ped, o.ped, 1.4, math.max(1, g.pace))
			end
		end
		return true
	end
	if g.rider and not g.seat then return walk_in(J, d, g, dt, force) end
	if not g.rider then
		if not g.sent then
			g.sent = true
			local aim = S.toward(d)
			W.approach(g.ped, aim, aim ~= v and 4 or math.max(3, J.def.size * (J.def.big and 0.8 or 0.5)), g.pace)
		end
		return true
	end
	if force then
		if not g.helped then
			g.helped = true
			vise.log("flight_deck: helped a " .. g.role .. " into seat " .. g.seat)
		end
		W.seat(g.ped, v, g.seat)
		return false
	end
	if not g.sent then
		if W.seat_free(v, g.seat) then
			g.sent = true
			W.enter(g.ped, v, g.seat, g.pace)
		end
		return false
	end
	-- not getting anywhere: ask again, then help them in
	local x, y = W.pos(g.ped)
	if x and g.x and d2(x, y, g.x, g.y) < 0.12 then g.still = g.still + dt else g.still = 0 end
	g.x, g.y = x, y
	if g.still > 3.5 then
		g.still = 0
		g.tries = g.tries + 1
		if g.tries <= 1 then W.enter(g.ped, v, g.seat, g.pace)
		else
			if not g.helped then
				g.helped = true
				vise.log("flight_deck: a " .. g.role .. " was stuck, helped into seat " .. g.seat)
			end
			W.seat(g.ped, v, g.seat)
		end
	end
	return false
end

return S
