--!nonstrict
-- Leonida Air: the escort leg. A cargo plane, a boat or a truck goes from A to B while hostile helicopters come for it.
-- Two safeguards keep it playable whatever the game's own AI does: a plane or boat that stops making progress is steered
-- by hand, and holding your aircraft close to an attacker drives it off, so it can be won without weapons.
local W = require("FlightWorld")
local D = require("FlightData")
local E = {}

local SPEED = { plane = 55, boat = 15, truck = 17 }
local ARRIVE = { plane = 900, boat = 160, truck = 70 }

local function d2(ax, ay, bx, by) return math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2) end

function E.begin(J, leg)
	local e = { leg = leg, unit = leg.unit, state = "wait", t = 0, hull = 1, foes = {}, wave = 0, waves = J.c.waves or 2, away = 0, kills = 0, chased = 0,
		speed = SPEED[leg.unit], dest = { x = leg.dest.x, y = leg.dest.y, z = leg.dest.z } }
	J.escort = e
	return e
end

local function order(e)
	if not W.valid(e.pilot) or not W.valid(e.v) or W.driver(e.v) ~= e.pilot then return end
	local g = e.dest
	if e.unit == "plane" then W.fly_plane(e.pilot, e.v, g.x, g.y, e.alt, e.speed)
	elseif e.unit == "boat" then W.sail(e.pilot, e.v, g.x, g.y, g.z, e.speed)
	else W.drive(e.pilot, e.v, g.x, g.y, g.z, e.speed) end
	W.keep(e.pilot)
end

local function launch(J, e)
	if not W.seat(e.pilot, e.v, -1) or W.driver(e.v) ~= e.pilot then
		J.fail("Escort pilot could not take control.", true)
		return
	end
	W.calm(e.pilot)
	W.freeze(e.v, false)
	W.engine(e.v, true)
	if e.unit == "plane" then
		W.gear_up(e.v)
		W.shove(e.v, e.speed)
	end
	order(e)
	local x, y = W.pos(e.v)
	e.total = math.max(1, d2(x or e.dest.x, y or e.dest.y, e.dest.x, e.dest.y))
	e.left, e.mark, e.mark_t, e.stuck = e.total, e.total, 0, 0
	e.state = "run"
	J.blip_entity("target", e.v, "friend")
	J.say("Dispatch", "Escort is moving. Stay close to " .. e.leg.name .. ".")
end

local function spawn_unit(J, e, x, y, z, h)
	e.state = "spawning"
	local models = { D.aircraft.airmule.hash, D.aircraft.streamer.hash }
	if e.unit == "boat" then models = { D.units.boat.hash, D.units.boat2.hash }
	elseif e.unit == "truck" then models = { D.units.truck.hash } end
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
			launch(J, e)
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

local function send_wave(J, e)
	e.wave = e.wave + 1
	J.say("Dispatch", e.wave == 1 and "Hostile helicopters inbound. Get between them and " .. e.leg.name .. "." or "Another wave. Keep them off it.")
	local x, y, z = W.pos(e.v)
	if not x then return end
	for i = 1, 2 do
		local a = (i == 1 and 0.9 or -0.9) + e.wave
		local ex, ey = x + math.cos(a) * 520, y + math.sin(a) * 520
		local g = W.ground(ex, ey, z + 500)
		local ez = math.max(z + 50, (g or z) + 90)
		local f = { state = "coming", near = 0, press = 0, t = 0, i = i, key = "foe" .. e.wave .. "_" .. i }
		table.insert(e.foes, f)
		W.spawn("vehicle", { D.aircraft.buzzard.hash, D.aircraft.maverick.hash }, ex, ey, ez, math.atan2(-(x - ex), y - ey), function(v)
			if J.escort ~= e or not W.valid(v) then f.state = "gone" W.delete(v, "vehicle") return end
			f.v = v
			W.freeze(v, true)
			W.rotors(v)
			W.spawn("ped", D.people.hostile, ex, ey, ez + 4, 0, function(p)
				if J.escort ~= e or not W.valid(e.v) or not W.seat(p, v, -1) or W.driver(v) ~= p then f.state = "gone" W.delete(v, "vehicle") W.delete(p, "ped") return end
				f.p = p
				W.calm(p)
				W.freeze(v, false)
				W.engine(v, true)
				W.rotors(v)
				f.state = "in"
				local me = W.player()
				if i == 2 and me then W.fight(p, me) else W.chase(p, e.v, 18, -30, 14) end
				W.keep(p)
				J.blip_entity(f.key, v, "foe")
			end)
		end)
	end
end

local function foe_tick(J, e, f, dt)
	if f.state == "gone" or f.state == "coming" then return end
	f.t = f.t + dt
	if f.state == "flee" then
		if f.t > 14 then
			f.state = "gone"
			W.delete(f.p, "ped")
			W.delete(f.v, "vehicle")
		end
		return
	end
	if not W.valid(f.v) or not W.valid(f.p) or W.ped_dead(f.p) or not W.driveable(f.v) then
		f.state = "gone"
		e.kills = e.kills + 1
		J.unblip(f.key)
		J.bonus("Attacker down", 150)
		J.say("Dispatch", "Good hit. That one is out.")
		W.release(f.p)
		W.release(f.v)
		return
	end
	local x, y, z = W.pos(f.v)
	local tx, ty = W.pos(e.v)
	if not x or not tx then return end
	local close = d2(x, y, J.T.x, J.T.y) < 170 and math.abs(z - J.T.z) < 140
	if close then f.press = f.press + dt end
	if d2(x, y, tx, ty) < 380 then
		f.near = f.near + dt
		if f.near > 4 then e.hull = e.hull - dt * (close and 0.0035 or 0.014) end
	end
	if f.press > 9 then
		f.state, f.t = "flee", 0
		e.chased = e.chased + 1
		J.unblip(f.key)
		J.bonus("Attacker driven off", 100)
		J.say("Dispatch", "He's breaking off. Nice flying.")
		W.fly_heli(f.p, f.v, x + (x - tx) * 6, y + (y - ty) * 6, z + 120, 60)
	end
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
	if e.unit == "boat" then
		local lvl = W.water(x, y, z + 5)
		if lvl then vz = math.max(-3, math.min(3, lvl + 0.3 - z)) end
	end
	W.push(e.v, dx / n * e.speed, dy / n * e.speed, vz)
end

-- Returns "done" when the target arrived; failures go through J.fail.
function E.tick(J, dt)
	local e = J.escort
	if e.state == "wait" then try_spawn(J, e, dt) return nil end
	if e.state == "spawning" then
		e.waited = (e.waited or 0) + dt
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
	if e.rails then rails(e, dt) end
	-- is it getting there?
	e.mark_t = e.mark_t + dt
	local early_drop = e.unit == "plane" and not e.rails and z < e.alt - 170
	if e.mark_t > 5 or early_drop then
		if e.mark - e.left < e.speed * 0.8 or early_drop then e.stuck = e.stuck + 1 else e.stuck = 0 end
		e.mark, e.mark_t = e.left, 0
		if early_drop or e.stuck >= 2 then
			if e.unit ~= "truck" then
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
	if e.wave < e.waves and alive == 0 and 1 - e.left / e.total > e.wave / (e.waves + 0.6) + 0.08 then send_wave(J, e) end
	-- range
	if d2(x, y, J.T.x, J.T.y) > 1100 then
		e.away = e.away + dt
		if e.away > 25 then J.fail("You left " .. e.leg.name .. " on its own.") return nil end
	else
		e.away = 0
	end
	return nil
end

function E.stop(J)
	local e = J.escort
	if not e then return end
	J.escort = nil
	for _, f in ipairs(e.foes) do
		if f.state ~= "gone" then
			W.delete(f.p, "ped")
			W.delete(f.v, "vehicle")
		end
		f.state = "gone"
	end
	W.release(e.pilot)
	W.release(e.v)
end

return E
