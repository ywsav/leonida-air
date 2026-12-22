--!nonstrict
-- Leonida Air: one contract from accept to payday.
-- idle > travel > stage > board > load > fly (legs) > service > done. Every step has a way out, and stop() puts the world back.
local D = require("FlightData")
local R = require("FlightRules")
local W = require("FlightWorld")
local Runway = require("FlightRunway")
local Escort = require("FlightEscort")
local Departure = require("FlightDeparture")

return function(host)
	-- host: say(who, text), note(text), objective(text), result(r), blip(key, x, y, z, style, gps), blip_entity(key, h, style),
	--       unblip(key), store (table), save(), rnd(), settings (table)
	local J = { phase = "idle", T = {}, black = 0, dark = 0 }
	local store, set, rnd = host.store, host.settings, host.rnd
	local LIFT = { [34] = 5.5, [18] = 2.6, [14] = 1.9, [13] = 1.9 }

	local function d2(ax, ay, bx, by) return math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2) end
	J.blip_entity, J.unblip = host.blip_entity, host.unblip
	J.crew = require("FlightCrew")(host, J)
	function J.say(who, text) host.say(J.crew.voice(who), text) end

	function J.bonus(label, v) table.insert(J.score.bonus, { label, v }) end
	function J.mark(x, y, z, label) J.marker = { x = x, y = y, z = z, label = label } end
	function J.ask(label, fn, secs) J.action = { label = label, fn = fn, left = secs, held = 0 } end
	local function no_ask() J.action = nil end

	-- Runs fn behind a black screen; fn calls J.show() when the player may see again.
	function J.cut(fn) J.dark, J.on_black = 1, fn end
	function J.show() J.dark = 0 end

	local function go(phase)
		J.phase, J.t = phase, 0
		no_ask()
	end
	-- One line per step in vise.log, written before the step runs: after a crash the last line says where it was.
	local traced = nil
	local function trace(step)
		if step ~= traced then
			traced = step
			vise.log("flight_deck: step " .. step)
		end
	end

	local function guests_out(delete)
		for _, g in ipairs(J.guests or {}) do
			if delete then W.delete(g.ped, "ped") else W.release(g.ped) end
		end
		J.guests = {}
	end

	function J.busy() return J.phase ~= "idle" end

	-- While the screen is black the player is held still and safe. home: where they go back to if anything goes wrong.
	local function hold_player(me, x, y, z)
		J.held = { x = x, y = y, z = z }
		W.invincible(me, true)
		W.freeze(me, true)
	end
	local function free_player(send_home)
		local held = J.held
		J.held = nil
		if not held then return end
		local me = W.player()
		if not me then return end
		if send_home and not W.ped_dead(me) then
			if W.vehicle_of(me) then W.call("PED::_WARP_PED_OUT_OF_VEHICLE", "h->", me) end
			W.place(me, held.x, held.y, held.z + 0.3)
		end
		W.freeze(me, false)
		W.invincible(me, false)
	end

	-- Puts everything back. keep: leave the aircraft to the player.
	local function wrap(keep)
		Departure.stop(J)
		J.aiming, J.runway = nil, nil
		if J.ride and J.ride.paid and not J.held then
			local me = W.player()
			if me and W.valid(J.ride.jet) and W.vehicle_of(me) == J.ride.jet then
				W.call("PED::_WARP_PED_OUT_OF_VEHICLE", "h->", me)
				local home = J.ride.home
				if not W.vehicle_of(me) then W.place(me, home.x, home.y, home.z + 0.3) end
			end
		end
		J.bar, J.leg_i, J.pickup, J.spawning, J.gone, J.read_lost = nil, nil, nil, false, 0, 0
		free_player(true)
		J.roof = nil
		for _, q in ipairs(J.pending or {}) do W.drop(q) end
		J.pending = {}
		Escort.stop(J)
		W.cancel_spawns()
		guests_out(false)
		if J.ac then
			if J.def.kind == "plane" and W.valid(J.ac) then W.chop(J.ac, 1) end
			if keep then W.release(J.ac) else W.delete(J.ac, "vehicle") end
		end
		for _, k in ipairs({ "goal", "ac", "target" }) do host.unblip(k) end
		for i = 1, 4 do for k = 1, 2 do host.unblip("foe" .. i .. "_" .. k) end end
		if J.ride then
			if J.ride.paid then
				J.ride.paid = false
				if not W.cash(J.c.ticket) then
					store.owed = (store.owed or 0) + J.c.ticket
					host.save()
					host.note("Ticket refund added to your next payout.")
				else host.note("Ticket refunded.") end
			end
			if W.valid(J.ride.jet) then W.freeze(J.ride.jet, false) end
			W.delete(J.ride.pilot, "ped")
			W.delete(J.ride.jet, "vehicle")
			J.ride = nil
		end
		if J.cleared then W.police_ignore(false) J.cleared = nil end
		W.weather_reset()
		J.ac, J.def, J.c, J.leg, J.search, J.marker, J.event, J.queue_events = nil, nil, nil, nil, nil, nil, nil, nil
		J.dark = 0
		J.on_black = nil
		J.T = {}
		go("idle")
	end

	-- technical: nothing the player did, so it is not counted against them.
	function J.fail(why, technical)
		if J.phase == "idle" then return end
		vise.log("flight_deck: contract ended: " .. why)
		if not technical then
			store.failed = (store.failed or 0) + 1
			host.save()
		end
		why = string.upper(string.sub(why, 1, 1)) .. string.sub(why, 2)
		host.result({ ok = false, title = technical and "Contract called off" or "Contract failed", why = why })
		wrap(true)
	end
	function J.cancel()
		if J.phase == "idle" or J.phase == "arrive" then return end
		if J.phase == "ride" and J.ride.flying then J.land_now() return end
		host.note("Contract cancelled.")
		wrap(true)
	end
	function J.shutdown()
		if J.phase ~= "idle" then wrap(true) end
		W.cleanup()
	end

	local function aircraft_def(model)
		for _, a in pairs(D.aircraft) do
			if a.hash == model then return a end
		end
		local kind = W.kind_of(model)
		if kind then return { hash = model, label = "Your aircraft", kind = kind, size = kind == "heli" and 8 or 14, run = 200, speed = kind == "heli" and 50 or 70 } end
		return nil
	end
	J.aircraft_def = aircraft_def

	local function goal(x, y, z, label, gps)
		host.blip("goal", x, y, z, "goal", gps)
		J.mark(x, y, (z or 0) + 6, label)
	end

	-- Legs ------------------------------------------------------------------------
	local function begin_leg(i)
		J.leg_i = i
		local leg = J.c.legs[i]
		J.leg = leg
		J.hold, J.still = 0, 0
		J.leg_total = math.max(1, d2(J.T.x or leg.x, J.T.y or leg.y, leg.x, leg.y))
		if leg.t == "escort" then
			host.unblip("goal")
			J.marker = nil
			Escort.begin(J, leg)
		else
			goal(leg.x, leg.y, leg.z, leg.name, false)
		end
		if leg.say then J.say("Dispatch", leg.say) end
		local text = "Fly to **" .. leg.name .. "**."
		if leg.t == "land" then text = "Land at **" .. leg.name .. "**."
		elseif leg.t == "orbit" then text = "Circle **" .. leg.name .. "**."
		elseif leg.t == "escort" then text = leg.unit == "plane" and "Take off. The cargo plane will join you." or "Protect **" .. leg.name .. "**." end
		host.objective(text)
	end
	local function insert_leg(leg) table.insert(J.c.legs, J.leg_i, leg) begin_leg(J.leg_i) end

	local function finish()
		local c, s = J.c, J.score
		s.time = J.clock
		s.health = J.ac and math.min(W.body_health(J.ac), 1) or 1
		if J.engine_out then J.bonus("Landed on a failing engine", 350) end
		local streak = store.last_mode == c.mode and (store.streak or 0) + 1 or 0
		local r = R.settle(c, s, set.pay, R.rank(store.xp or 0), streak)
		store.last_mode, store.streak = c.mode, streak
		local before = R.rank(store.xp or 0)
		store.xp = (store.xp or 0) + r.xp
		store.flights = (store.flights or 0) + 1
		store.km = (store.km or 0) + c.km
		store.modes = store.modes or {}
		store.modes[c.mode] = (store.modes[c.mode] or 0) + 1
		local due = r.pay + (store.owed or 0)
		if W.cash(due) then
			store.earned = (store.earned or 0) + due
			store.owed = 0
			r.paid = due
		else
			store.owed = due
			vise.log("flight_deck: the wallet did not take $" .. due .. "; owed on the next contract")
		end
		if r.pay > (store.best or 0) then store.best = r.pay end
		host.save()
		local after = R.rank(store.xp)
		r.ok, r.title, r.rank_up = true, c.title, after > before and R.title(after) .. " (rank " .. after .. ")" or nil
		r.landing = s.landing_name
		host.result(r)
		wrap(true)
	end

	local function next_leg()
		if J.leg_i >= #J.c.legs then finish() return end
		begin_leg(J.leg_i + 1)
		J.phase, J.t = "fly", 0
	end

	-- People ----------------------------------------------------------------------
	local SERVICE = { deboard = "Everyone off", unload = "Unloading freight", data = "Handing over the data", medical = "Paramedics aboard", load = "Loading up", debrief = "Debrief" }
	local function service(leg)
		J.phase, J.t = "service", 0
		no_ask()
		J.serve, J.service_elapsed = leg, 0
		if leg.act == "deboard" then
			for _, g in ipairs(J.guests or {}) do
				if W.valid(g.ped) and W.sitting(g.ped, J.ac) then W.leave(g.ped, J.ac) end
			end
		end
	end
	local function service_tick()
		if J.service_elapsed > 45 then J.fail("Ground service timed out.", true) return end
		if W.speed(J.ac) > 3 then J.t = 0 J.line = "Hold still." return end
		J.line = SERVICE[J.serve.act] or "On the ground"
		J.bar = { math.min(1, J.t / 4.5), J.line, nil }
		if J.t < 4.5 then return end
		J.bar = nil
		if J.serve.act == "deboard" then
			-- Released passengers are under the game AI once off the aircraft.
			guests_out(false)
		end
		next_leg()
	end

	-- Events in the air -----------------------------------------------------------
	local EV = {}
	EV.chop = {
		start = function()
			local ev = { left = 26 + rnd() * 12, comfort = J.score.comfort }
			if J.def.kind == "plane" then W.chop(J.ac, 1) end
			J.say("Co-pilot", "Rough air ahead. Ease off and keep the wings level.")
			return ev
		end,
		tick = function(ev, dt)
			ev.left = ev.left - dt
			J.rough = true
			if J.T.speed > J.def.speed * 0.8 then J.score.comfort = J.score.comfort - 0.22 * dt end
			if ev.left > 0 then return false end
			J.rough = false
			if J.def.kind == "plane" then W.chop(J.ac, D.weather[J.c.weather].chop) end
			if ev.comfort - J.score.comfort < 6 then J.bonus("Smooth through turbulence", 120) end
			J.say("Co-pilot", "That's the worst of it.")
			return true
		end,
	}
	EV.medical = {
		start = function()
			local best = R.nearest(D.fields, J.T.x, J.T.y, 1, function(f) return f.id ~= J.leg.place and (D.commercial[f.id] or not J.def.big) end)[1]
			if not best or J.leg.t ~= "land" then return nil end
			J.say("Cabin crew", "Captain, a passenger has collapsed. " .. best.name .. " is closest.")
			local ev = { left = 18 }
			J.ask("Divert to " .. best.name, function()
				ev.took = true
				J.bonus("Medical diversion", 400)
				J.c.budget = J.c.budget + 240
				insert_leg({ t = "land", name = best.name, x = best.x, y = best.y, z = best.z, r = best.r, place = best.id, act = "medical", extra = true })
			end, 18)
			return ev
		end,
		tick = function(ev, dt)
			if ev.took then return true end
			ev.left = ev.left - dt
			if ev.left > 0 then return false end
			J.score.comfort = J.score.comfort - 8
			J.say("Cabin crew", "We've got them stable. Pressing on.")
			return true
		end,
	}
	EV.engine = {
		start = function()
			J.engine_out = 0
			W.set_engine_health(J.ac, math.min(W.engine_health(J.ac), 0.45))
			local f = R.nearest(D.fields, J.T.x, J.T.y, 1, function(field) return not J.def.big or D.commercial[field.id] end)[1]
			J.say("Co-pilot", "Engine's failing. " .. f.name .. " is closest, or we nurse it all the way.")
			return {}
		end,
		tick = function() return true end,
	}
	EV.birds = {
		start = function()
			W.set_engine_health(J.ac, math.min(W.engine_health(J.ac), 0.7))
			J.score.comfort = J.score.comfort - 4
			J.say("Co-pilot", "Bird strike! Still flying. Watch the engine.")
			return {}
		end,
		tick = function() return true end,
	}
	EV.gear = {
		start = function()
			if J.def.kind ~= "plane" or J.leg.t ~= "land" then return nil end
			local l = J.leg
			J.say("Tower", "Your gear light looks unsafe. Fly past low so we can look.")
			J.bonus("Tower fly-by", 150)
			insert_leg({ t = "fly", name = "Tower fly-by", x = l.x, y = l.y, z = l.z, r = 520, max_agl = 150, extra = true, done = "Gear looks down from here. Cleared to land." })
			return {}
		end,
		tick = function() return true end,
	}
	EV.hold = {
		start = function()
			if J.leg.t ~= "land" then return nil end
			local l = J.leg
			J.say("Tower", "Runway's busy. Hold near the field, above 120 meters.")
			J.bonus("Held for traffic", 100)
			J.c.budget = J.c.budget + 60
			insert_leg({ t = "orbit", name = "Hold: " .. l.name, x = l.x, y = l.y, z = l.z, r = 1700, secs = 35, extra = true, min_agl = 110, done = "Runway's clear. Cleared to land." })
			return {}
		end,
		tick = function() return true end,
	}
	EV.unruly = {
		start = function()
			J.say("Cabin crew", "Someone's kicking off back here. Keep it steady while we sort it out.")
			return { good = 0, left = 70 }
		end,
		tick = function(ev, dt)
			ev.left = ev.left - dt
			J.score.comfort = J.score.comfort - 0.3 * dt
			if math.abs(J.T.roll or 0) < 12 and math.abs(J.T.pitch or 0) < 10 then ev.good = ev.good + dt end
			if ev.good >= 18 then
				J.bonus("Cabin calmed", 120)
				J.say("Cabin crew", "He's back in his seat. Thank you, Captain.")
				return true
			end
			return ev.left <= 0
		end,
	}
	EV.plans = {
		start = function()
			local l = J.leg
			if l.t ~= "land" then return nil end
			local to, r
			if J.c.start_kind == "roof" then
				to, r = R.pick(R.nearest(D.roofs, J.T.x, J.T.y, 5, function(f) return f.id ~= l.place and f.id ~= J.c.start.id and not (store.bad or {})[f.id] end), rnd), 45
			else
				to = R.pick(R.nearest(D.fields, J.T.x, J.T.y, 4, function(f) return f.id ~= l.place and not f.military end), rnd)
				r = to and to.r
			end
			if not to then return nil end
			J.bonus("Change of plans", 300)
			J.c.budget = J.c.budget + 90
			l.name, l.x, l.y, l.z, l.r, l.place = to.name, to.x, to.y, to.z, r, to.id
			begin_leg(J.leg_i)
			J.say("Client", "Change of plans. Take me to " .. to.name .. " instead.")
			return {}
		end,
		tick = function() return true end,
	}
	J.EV = EV

	local function events_tick(dt)
		if J.event then
			local e = J.event
			local ok, done = pcall(EV[e.id].tick, e.data, dt)
			if not ok or done then
				if not ok then vise.log("flight_deck: event " .. e.id .. ": " .. tostring(done)) end
				J.event = nil
				J.quiet = 14
				if J.action and J.action.left then no_ask() end
			end
			return
		end
		J.quiet = (J.quiet or 0) - dt
		local q = J.queue_events and J.queue_events[1]
		if not q or J.quiet > 0 or not J.T.air or J.T.agl < 60 or J.leg.t == "escort" or J.leg.extra then return end
		if J.progress < q.at then return end
		table.remove(J.queue_events, 1)
		local ok, data = pcall(EV[q.id].start)
		if ok and data then J.event = { id = q.id, data = data }
		elseif not ok then vise.log("flight_deck: event " .. q.id .. ": " .. tostring(data)) end
	end

	-- Flying ----------------------------------------------------------------------
	local function low_run(leg, dt)
		local s = J.c.start
		local out = d2(J.T.x, J.T.y, s.x, s.y) > (s.r or 600) * 1.2 and d2(J.T.x, J.T.y, leg.x, leg.y) > leg.r * 1.2
		if J.T.air and out and J.T.agl > 70 then J.heat = J.heat + dt * 0.045 else J.heat = math.max(0, J.heat - dt * 0.03) end
		J.score.heat = math.max(J.score.heat or 0, J.heat)
		if J.heat > 0.5 and not J.warned then J.warned = true J.say("Fixer", "You're showing up on radar. Get down on the deck!") end
		if J.heat >= 1 and not J.busted then
			J.busted = true
			if J.cleared then W.police_ignore(false) J.cleared = nil end
			W.wanted(3)
			J.say("Fixer", "They've made you. Lose them before you land.")
		end
	end

	local function touchdown_watch(dt)
		local T = J.T
		if T.air then
			J.airtime = (J.airtime or 0) + dt
			J.sink = math.min(T.vs, (J.sink or 0) + dt * 5)
		else
			if (J.airtime or 0) > 4 then
				local name, loss, mult = R.touchdown(J.sink or 0, J.def.kind == "heli")
				J.score.landing, J.score.landing_name = mult, name
				if R.TERMS[J.c.mode].comfort > 0 then J.score.comfort = J.score.comfort - loss end
				J.flash = { name .. " landing", 4 }
			end
			J.airtime, J.sink = 0, 0
		end
	end

	local function fly_tick(dt)
		local T, leg = J.T, J.leg
		J.clock = J.clock + dt
		touchdown_watch(dt)
		if R.TERMS[J.c.mode].comfort > 0 and T.air then
			J.score.comfort = math.max(0, J.score.comfort - R.discomfort(T.roll or 0, T.pitch or 0, T.jolt or 0, dt, J.rough) * set.strict)
		end
		if J.engine_out then
			J.engine_out = J.engine_out + dt
			if J.engine_out > 5 then
				J.engine_out = 0.001
				local h = W.engine_health(J.ac)
				if h > 0.22 then W.set_engine_health(J.ac, h - 0.012) end
			end
		end
		if leg.t == "escort" then
			J.line = J.escort and J.escort.state == "wait" and "Get airborne. The cargo plane joins above 60 meters." or "Protect " .. leg.name
			if Escort.tick(J, dt) == "done" then
				local e = J.escort
				J.score.hull = math.max(0, e.hull)
				host.unblip("target")
				J.say("Dispatch", "They made it. Bring her home.")
				Escort.stop(J)
				local f = R.nearest(D.fields, T.x, T.y, 1)[1]
				table.insert(J.c.legs, { t = "land", name = f.name, x = f.x, y = f.y, z = f.z, r = f.r, place = f.id, act = "debrief" })
				next_leg()
			end
			return
		end
		local dist = d2(T.x, T.y, leg.x, leg.y)
		J.dist = dist
		J.progress = R.clamp(1 - dist / J.leg_total, 0, 1)
		if leg.low then low_run(leg, dt) end
		if leg.t == "fly" then
			J.line = "Fly to " .. leg.name
			if dist < leg.r and T.air then
				if leg.max_agl and T.agl > leg.max_agl then J.line = "Lower. Under " .. host.alt(leg.max_agl)
				elseif leg.min_agl and T.agl < leg.min_agl then J.line = "Higher. Above " .. host.alt(leg.min_agl)
				else
					if leg.done then J.say("Tower", leg.done) end
					if J.c.mode == "storm" then W.lightning() J.flash = { "Reading taken", 3 } end
					next_leg()
					return
				end
			end
		elseif leg.t == "orbit" then
			J.line = "Circle " .. leg.name
			local inside = dist < leg.r and T.air
			if inside and leg.max_agl and T.agl > leg.max_agl then J.line = "Lower, so they can see. Under " .. host.alt(leg.max_agl)
			elseif inside and leg.min_agl and T.agl < leg.min_agl then J.line = "Higher. Above " .. host.alt(leg.min_agl)
			elseif inside then
				J.hold = J.hold + dt
				J.line = "Stay near " .. leg.name
			end
			J.bar = { math.min(1, J.hold / leg.secs), leg.name, nil }
			if J.hold >= leg.secs then
				J.bar = nil
				if leg.done then J.say("Tower", leg.done) end
				next_leg()
				return
			end
		else
			J.line = "Land at " .. leg.name
			local down = not T.air and T.speed < 1.6 and dist < leg.r
			if down and leg.place and J.c.start_kind == "roof" and leg.r < 60 and math.abs(T.z - leg.z) > 45 then
				down = false
				J.line = "Land on the roof, not the street"
			end
			if down then J.still = J.still + dt else J.still = 0 end
			if J.still > 1.2 then
				if leg.initial or leg.act == "board" then
					Departure.begin(J, next_leg, not leg.initial and J.c.patient)
				else
					service(leg)
				end
				return
			end
		end
		events_tick(dt)
	end

	-- Getting an aircraft ---------------------------------------------------------
	local function hashes(keys)
		local out = {}
		for _, k in ipairs(keys) do table.insert(out, D.aircraft[k].hash) end
		return out
	end

	local function start_flight()
		if not W.valid(J.ac) or not W.read(J.ac, J.T, 0) then J.fail("No aircraft position.", true) return end
		J.score = { comfort = 100, bonus = {} }
		J.clock, J.heat, J.progress, J.quiet = 0, 0, 0, 10
		J.queue_events = R.schedule(J.c.events, rnd)
		local w = D.weather[J.c.weather]
		if set.weather then W.weather(w, 25) end
		if J.def.kind == "plane" then W.chop(J.ac, w.chop) end
		host.unblip("ac")
		J.leg_i = 0
		next_leg()
	end
	local function got_aircraft(h, def)
		J.ac, J.def, J.spawning = h, def, false
		host.blip_entity("ac", h, "goal")
		host.unblip("goal")
		go("board")
		host.objective("Your **" .. def.label .. "** is ready. Get in.")
	end

	local function bring(spot, saved_key, after)
		J.spawning = true
		local first = D.aircraft[J.c.aircraft[1]]
		local lift = LIFT[first.size] or 1.5
		local c = J.c
		table.insert(J.pending, W.spawn("vehicle", hashes(J.c.aircraft), spot.x, spot.y, spot.z + lift, spot.h or 0, function(h, why)
			if J.c ~= c then W.delete(h, "vehicle") return end
			if not W.valid(h) then
				J.spawning = false
				J.fail("The game would not bring an aircraft (" .. tostring(why) .. ").", true)
				return
			end
			W.call("VEHICLE::SET_VEHICLE_ON_GROUND_PROPERLY", "h,b,i32,b->b", h, true, 0, false)
			if saved_key then
				store.stands = store.stands or {}
				store.stands[saved_key] = { x = spot.x, y = spot.y, z = spot.z, h = spot.h or 0 }
				host.save()
			end
			got_aircraft(h, aircraft_def(W.model(h)) or first)
			if after then after(h) end
		end, spot.guard))
	end

	local function stand_key(def) return J.c.start.id .. ":" .. def.kind end

	local function look_for_stand()
		local me = W.player()
		local x, y, z = W.pos(me)
		if not x then return end
		local def = D.aircraft[J.c.aircraft[1]]
		local s = (store.stands or {})[stand_key(def)]
		local open = false
		if s and d2(x, y, s.x, s.y) < 280 and W.flat(s.x, s.y, s.z + 60, def.size, 1.2) then
			local around, complete = W.near(s.x, s.y, s.z, def.size + 4, 2)
			open = complete and #around == 0 and d2(x, y, s.x, s.y) > def.size + 3
		end
		if open then
			J.search = nil
			bring(s, nil)
			return
		end
		J.search = W.find_stand({ x = x, y = y, z = W.ground(x, y, z + 2) or z, size = def.size, run = def.run, reach = 270, hint = J.c.start.hint,
			mine = W.vehicle_of(me), band = 14 })
		J.search_def = def
	end

	local ride_start
	local function realign(reason)
		J.bar, J.runway, J.marker = nil, nil, nil
		go("travel")
		if reason then
			host.note(reason)
			vise.log("flight_deck: runway " .. reason)
		end
	end

	local function check_runway()
		local me = W.player()
		local aim, why = Runway.aim(me, J.c.start)
		if not aim then return false, why end
		J.aiming, J.marker = nil, nil
		go("stage")
		J.runway = Runway.scan(aim, D.aircraft[J.c.aircraft[1]].run)
		J.line = "Checking runway clearance"
		J.ask("Realign", function() realign() end)
		return true
	end

	-- Uses the spot you stand on: you look down the runway, it appears ahead of you.
	function J.bring_here()
		if J.c and D.aircraft[J.c.aircraft[1]].big then
			if J.c.ticket then return false, "Confirm the fare at the runway." end
			if J.phase ~= "travel" then return false, "Runway check or flight in progress." end
			return check_runway()
		end
		if J.phase ~= "stage" or J.spawning then return false, "Accept a contract and go to its airfield first." end
		local me = W.player()
		local x, y, z = W.pos(me)
		if not x then return false, "Your position could not be read." end
		local def = D.aircraft[J.c.aircraft[1]]
		local h = W.heading(W.vehicle_of(me) or me)
		local off = def.size + 7
		local px, py = x - math.sin(h) * off, y + math.cos(h) * off
		local gz = W.flat(px, py, z + 60, def.size * 0.8, 1.6)
		local around, complete = W.near(px, py, gz or z, def.size + 4, 2)
		if not gz or not complete or #around > 0 then return false, "Not enough flat, open ground in front of you for a " .. def.label .. "." end
		J.search = nil
		bring({ x = px, y = py, z = gz, h = h }, stand_key(def))
		return true
	end

	local function stage_tick(dt)
		if J.spawning then J.line = "Your aircraft is on its way" return end
		if J.runway then
			local done, reason = J.runway.step()
			if not done then
				J.bar = { J.runway.progress, "Takeoff path" }
				return
			end
			local spot = J.runway.best
			realign(reason)
			if not spot then return end
			vise.log(string.format("flight_deck: runway %s x=%.1f y=%.1f z=%.1f heading=%.4f rad", J.c.start.id, spot.x, spot.y, spot.z, spot.h))
			if J.c.mode == "passenger" then ride_start(spot) return end
			go("stage")
			host.unblip("goal")
			bring(spot)
			return
		end
		local s = J.search
		if s then
			J.line = "Finding a clear spot on the field"
			if s.step(1) then
				J.search = nil
				local b, def = s.best, J.search_def
				if b and b.run >= def.run * 0.45 then
					bring(b, stand_key(def))
				else
					J.stage_hint = true
					host.objective("No clear strip close by. Move nearer the **runway**, then search again.")
				end
			end
			return
		end
		J.line = "Go to the runway and look along it"
		if not J.action then J.ask("Search again from here", function() J.stage_hint = nil look_for_stand() end) end
	end

	-- Rooftops --------------------------------------------------------------------
	local function roof_up()
		local me = W.player()
		local c = J.c
		local roof = c.start
		local ox, oy, oz = W.pos(me)
		if not ox then return end
		local mate = J.crew.near()
		go("roof")
		J.line = "Going up"
		J.cut(function()
			if W.player() ~= me then J.fail("Player changed.", true) return end
			hold_player(me, ox, oy, oz)
			W.place(me, roof.x, roof.y, roof.z + 3)
			local r = { t = 0 }
			J.roof = r
			local def = D.aircraft[c.aircraft[1]]
			local function out(ok)
				free_player(not ok)
				J.roof = nil
				J.show()
				if ok then return end
				store.bad = store.bad or {}
				store.bad[roof.id] = true
				host.save()
				J.fail("No safe pad on " .. roof.name .. ". It's off the list now.", true)
			end
			r.tick = function(dt)
				r.t = r.t + dt
				W.load_ground(roof.x, roof.y, roof.z)
				if J.spawning then return end
				if not r.find then
					if r.t < 1.5 then return end
					local saved = (store.stands or {})[roof.id .. ":heli"]
					local at = saved or roof
					r.find = W.find_stand({ x = at.x, y = at.y, z = at.z, size = def.size, run = 0, reach = 60, center = true, top = 60, band = 32, tol = 0.6,
						rings = { 15, 20, 26, 33, 41, 50 } })
				elseif r.find.step(1) then
					local b = r.find.best
					if not b then
						r.find = nil
						if r.t > 9 then out(false) end
						return
					end
					bring(b, roof.id .. ":heli", function(h)
						if W.player() ~= me then J.fail("Player changed.", true) return end
						local placed, second = false, nil
						for i = 0, 11 do
							local a = i * math.pi / 6
							local px, py = b.x + math.cos(a) * (def.size + 2), b.y + math.sin(a) * (def.size + 2)
							local gz = W.ground(px, py, b.z + 3)
							if gz and math.abs(gz - b.z) < 0.8 then
								if not placed then
									W.place(me, px, py, gz + 1.05)
									W.face(me, math.atan2(-(b.x - px), b.y - py))
									placed = true
									if not mate then break end
								else
									second = { x = px, y = py, z = gz + 1.05 }
									break
								end
							end
						end
						if not placed then W.seat(me, h, -1) end
						J.crew.lift(mate, h, second)
						out(true)
					end)
				end
			end
		end)
	end

	-- Riding as a passenger -------------------------------------------------------
	local function ride_end()
		local c = J.c
		J.phase = "arrive"
		no_ask()
		J.cut(function()
			local to = c.legs[1]
			local at = D.find(D.fields, to.place) or to
			local spot = at.door or at
			local me = W.player()
			if not me then J.fail("Player unavailable.", true) return end
			if W.vehicle_of(me) then W.call("PED::_WARP_PED_OUT_OF_VEHICLE", "h->", me) end
			hold_player(me, spot.x, spot.y, spot.z)
			W.place(me, spot.x, spot.y, spot.z + 1.2)
			local t = 0
			J.roof = { tick = function(dt)
				t = t + dt
				W.load_ground(spot.x, spot.y, spot.z)
				if t < 1.5 then return end
				if W.player() ~= me then J.fail("Player changed.", true) return end
				local gz = W.ground(spot.x, spot.y, spot.z + 3) or W.ground(spot.x, spot.y, spot.z + 60)
				if not gz and t < 9 then return end
				W.place(me, spot.x, spot.y, (gz or spot.z) + 1.05)
				free_player(false)
				J.roof = nil
				J.show()
				store.trips = (store.trips or 0) + 1
				host.save()
				host.result({ ok = true, title = "Welcome to " .. at.name, why = "Thank you for flying with us." })
				wrap(false)
			end }
		end)
	end

	J.land_now = function() ride_end() end

	-- Passenger tickets are held until the pilot and player are both seated.
	local function ride_launch()
		local ride, to = J.ride, J.c.legs[1]
		go("depart")
		J.cut(function()
			local me, v = W.player(), ride.jet
			if not me or not W.valid(v) or not W.valid(ride.pilot) or W.driver(v) ~= ride.pilot or not W.sitting(me, v) then
				J.fail("Boarding could not be confirmed.", true)
				return
			end
			local x, y, z = W.pos(v)
			if not x then J.fail("The runway is unavailable.", true) return end
			-- Skip the taxi/runway roll under cover. Never launch a jet at speed on the apron.
			local h = math.atan2(-(to.x - x), to.y - y)
			ride.alt = math.max(z, to.z, 0) + 520
			J.held = ride.home
			W.invincible(me, true)
			W.freeze(v, true)
			W.face(v, h)
			W.place(v, x, y, ride.alt)
			go("ride")
		end)
	end

	ride_start = function(spot)
		local c, me = J.c, W.player()
		if not me or W.vehicle_of(me) then return end
		local x, y, z = W.pos(me)
		if not x or d2(x, y, c.start.x, c.start.y) >= c.start.r then return end
		local bal = W.cash(0)
		if not bal or bal < c.ticket then host.note("You need $" .. c.ticket .. " in cash for this ticket.") return end
		if not W.cash(-c.ticket) then host.note("The payment did not go through.") return end
		go("depart")
		local ride = { home = { x = x, y = y, z = z }, paid = true }
		J.ride = ride
		J.line = "Preparing the aircraft"
		host.unblip("goal")
		J.marker = nil
		ride.spot = spot
		J.ask("Skip departure", function() ride.skip = true end)
	end

	local function ride_prepare()
		local r = J.ride
		if J.t > 50 then J.fail("Gate timed out.", true) return end
		local spot = r.spot
		if not spot then return end
		r.spot = nil
		local function spawn(keys, last)
			table.insert(J.pending, W.spawn("vehicle", hashes(keys), spot.x, spot.y, spot.z + (last and 2 or 5.5), spot.h, function(v)
				if J.ride ~= r then W.delete(v, "vehicle") return end
				if not W.valid(v) then J.fail("No aircraft at the gate.", true) return end
				r.jet = v
				if W.seats(v) < 1 then
					if last then J.fail("No cabin seats available.", true) return end
					W.delete(v, "vehicle")
					r.jet = nil
					spawn({ "nimbus", "shamal", "streamer" }, true)
					return
				end
				J.def = aircraft_def(W.model(v))
				if not J.def then J.fail("Unknown passenger aircraft.", true) return end
				W.call("VEHICLE::SET_VEHICLE_ON_GROUND_PROPERLY", "h,b,i32,b->b", v, true, 0, false)
				W.freeze(v, true)
				table.insert(J.pending, W.spawn("ped", D.people.pilot, spot.x + J.def.size * 0.65, spot.y, spot.z + 1, 0, function(p)
					if J.ride ~= r then W.delete(p, "ped") return end
					r.pilot = p
					if not W.seat(p, v, -1) then J.fail("The pilot could not board.", true) return end
					W.calm(p)
					Departure.begin(J, ride_launch)
					J.departure.skip = r.skip
				end))
			end, spot.guard))
		end
		spawn(J.c.aircraft, false)
	end

	local function ride_tick(dt, me)
		local r, to = J.ride, J.c.legs[1]
		local v = r.jet
		if not W.valid(v) or not W.valid(r.pilot) or W.dead(v) or W.driver(v) ~= r.pilot or not W.sitting(me, v) then
			if r.flying then ride_end() else J.fail("The flight could not leave.", true) end
			return
		end
		if not W.read(v, J.T, dt) then
			if J.t > 4 then J.fail("Lost aircraft position.", true) end
			return
		end
		if not r.flying then
			if J.T.z < r.alt - 30 then
				if J.t > 3 then J.fail("No safe climb path.", true) end
				return
			end
			W.freeze(v, false)
			W.engine(v, true)
			W.gear_up(v)
			W.shove(v, 85)
			W.fly_plane(r.pilot, v, to.x, to.y, r.alt, 85)
			W.keep(r.pilot)
			r.flying, r.paid = true, false
			J.show()
			goal(to.x, to.y, to.z, to.name, false)
			if set.weather then W.weather(D.weather[J.c.weather], 25) end
			J.say("Captain", "We're on our way to " .. to.name .. ". Enjoy your flight.")
			J.ask("Skip to arrival", function() ride_end() end)
		end
		J.line = "Enjoy the flight to " .. to.name
		J.dist = d2(J.T.x, J.T.y, to.x, to.y)
		if J.T.z < r.alt - 200 or J.dist < 1300 or J.t > math.max(120, J.c.budget * 1.5) then ride_end() end
	end


	-- Accepting -------------------------------------------------------------------
	function J.accept(c)
		if J.phase ~= "idle" then return false, "Finish or cancel your current contract first." end
		if c.mode == "airline" or c.mode == "passenger" then
			local to = c.legs[1] and c.legs[1].place
			if not D.commercial[c.start.id] or not D.commercial[to] or to == c.start.id then
				return false, "Choose a new flight between VCIA and Mile Zero."
			end
		end
		if W.in_story() or W.switching() then return false, "Finish the story mission first." end
		local me = W.player()
		if not me then return false, "Not ready yet." end
		vise.log("flight_deck: accept " .. c.mode .. (c.escort and " " .. c.escort or "") .. " from " .. c.start.id)
		J.c, J.pending, J.guests, J.T = c, {}, {}, {}
		J.lead = me
		J.pay, J.leg_i, J.slow, J.story_in, J.read_lost, J.absent = set.pay, nil, 0, 0, 0, 0
		J.line, J.dist, J.skip_lock = nil, nil, false
		J.warned, J.busted, J.engine_out, J.event, J.rough, J.flash, J.bar, J.heat, J.score = nil, nil, nil, nil, nil, nil, nil, 0, { comfort = 100, bonus = {} }
		J.spawning, J.airtime, J.gone = false, 0, 0
		-- already flying something that fits? then the first leg is to go and pick them up.
		local v = W.vehicle_of(me)
		if v and c.mode ~= "passenger" and W.driver(v) == me then
			local def = aircraft_def(W.model(v))
			local need = D.aircraft[c.aircraft[1]]
			if def and def.kind == need.kind and not def.big and not need.big then
				local s = c.start
				local x, y = W.pos(v)
				if not x then J.c = nil return false, "Cannot locate your aircraft." end
				J.ac, J.def = v, def
				W.read(v, J.T, 0)
				if W.in_air(v) or d2(x, y, s.x, s.y) > (s.r or 45) or c.start_kind == "roof" then
					table.insert(c.legs, 1, { t = "land", name = s.name, x = s.x, y = s.y, z = s.z, r = s.r or 45, place = s.id, initial = true, act = c.pax > 0 and "board" or "load" })
					start_flight()
				else
					Departure.begin(J, start_flight)
				end
				return true
			end
		end
		local s = c.start
		goal(s.x, s.y, s.z, s.name, true)
		go("travel")
		if D.aircraft[c.aircraft[1]].big then
			host.objective("At **" .. s.name .. "**, stand on the runway centerline at one end. Face down the runway.")
		else
			host.objective("Go to **" .. s.name .. "**.")
		end
		return true
	end

	local function travel_tick(me)
		local c, s = J.c, J.c.start
		local x, y = W.pos(me)
		if not x then return end
		J.dist = d2(x, y, s.x, s.y)
		J.line = "Go to " .. s.name
		if D.aircraft[c.aircraft[1]].big then
			J.aiming, J.marker = nil, nil
			if J.dist >= s.r then no_ask() return end
			if set.clearance and not J.cleared then W.police_ignore(true) J.cleared = true end
			local a, why = Runway.aim(me, s)
			J.dist = nil
			if not a then J.line = why no_ask() return end
			J.line = "At runway start, face down strip"
			J.aiming = true
			J.mark(a.x + a.dx*200, a.y + a.dy*200, a.z+2, "Takeoff direction")
			if not J.action then
				J.ask(c.ticket and ("Line up and board $" .. c.ticket) or "Line up jet", function()
					local ok, reason = check_runway()
					if not ok then host.note(reason) end
				end)
			end
			return
		end
		local near = J.dist < (c.start_kind == "roof" and 75 or s.meet)
		if not near then no_ask() return end
		if c.start_kind == "roof" then
			J.line = "Take the elevator to the roof"
			if W.vehicle_of(me) then J.line = "Get out and take the elevator" no_ask()
			elseif not J.action then J.ask("Elevator to the roof", roof_up) end
		else
			if set.clearance and not J.cleared then W.police_ignore(true) J.cleared = true end
			go("stage")
			host.unblip("goal")
			J.marker = nil
			look_for_stand()
		end
	end

	local function take_controls()
		local p = W.player()
		if not p or not W.valid(J.ac) or W.vehicle_of(p) or W.in_air(J.ac) or W.speed(J.ac) > 2.5 then return end
		local x, y = W.pos(p)
		local ax, ay = W.pos(J.ac)
		if x and ax and d2(x, y, ax, ay) < J.def.size + 14 then W.seat(p, J.ac, -1) end
	end

	local function board_tick(me)
		if not W.valid(J.ac) or not W.driveable(J.ac) then J.fail("Your aircraft was wrecked before take-off.") return end
		if W.vehicle_of(me) == J.ac and W.driver(J.ac) == me then
			no_ask()
			if set.clearance and not J.cleared then W.police_ignore(true) J.cleared = true end
			Departure.begin(J, start_flight)
			return
		end
		local x, y, z = W.pos(me)
		local ax, ay, az = W.pos(J.ac)
		if not x or not ax then return end
		J.dist = d2(x, y, ax, ay)
		J.mark(ax, ay, az + 4, J.def.label)
		J.line = "Get in the " .. J.def.label
		if J.dist < J.def.size + 14 and not W.vehicle_of(me) then
			if not J.action then J.ask("Take the controls", take_controls) end
		else
			no_ask()
		end
	end

	-- The tick --------------------------------------------------------------------
	-- held: the action button is down.
	function J.tick(dt, held)
		J.black = J.black + R.clamp(J.dark - J.black, -dt * 2.2, dt * 2.2)
		if J.on_black and J.black >= 0.999 then
			local f = J.on_black
			J.on_black = nil
			f()
		end
		W.pump(dt)
		if J.phase == "idle" then return end
		J.t = (J.t or 0) + dt
		trace(J.phase .. (J.phase == "fly" and J.leg and " leg " .. J.leg_i .. " " .. J.leg.t or ""))
		if not held then J.skip_lock = false end
		if J.phase == "board" and J.t > 180 then J.fail("Boarding gate closed.", true) return end
		if (J.phase == "roof" or J.phase == "stage") and J.t > 120 then J.fail("Aircraft preparation timed out.", true) return end
		if J.flash then
			J.flash[2] = J.flash[2] - dt
			if J.flash[2] <= 0 then J.flash = nil end
		end
		-- hold-to-confirm
		local a = J.action
		if a then
			if a.left then
				a.left = a.left - dt
				if a.left <= 0 then no_ask() a = nil end
			end
			if a then
				if held and not J.skip_lock then a.held = a.held + dt else a.held = 0 end
				if a.held >= 0.6 then
					no_ask()
					J.skip_lock = true
					a.fn()
					if J.phase == "idle" then return end
				end
			end
		end
		J.slow = (J.slow or 0) + dt
		local rate = (J.phase == "fly" or J.phase == "ride") and 0.1 or 0.2
		if J.slow < rate - 0.00001 then return end
		dt, J.slow = J.slow, 0
		local me = W.player()
		if not me then
			J.absent = J.absent + dt
			if J.absent > 5 then J.fail("Player unavailable.", true) end
			return
		end
		J.absent = 0
		if me ~= J.lead then
			J.crew.keep_flying(me)
			J.fail("You switched characters.", true)
			return
		end
		if W.ped_dead(me) then J.fail("You were taken out.") return end
		J.story_in = J.story_in - dt
		if J.story_in <= 0 then
			J.story_in = 0.5
			if W.in_story() or W.switching() then J.fail("Story mission or character switch.", true) return end
		end
		if J.roof and J.roof.tick then J.roof.tick(dt) return end
		local p = J.phase
		if p == "travel" then travel_tick(me) return
		elseif p == "stage" then stage_tick(dt) return
		elseif p == "board" then board_tick(me) return
		elseif p == "depart" then if not J.on_black then ride_prepare() end return
		elseif p == "ride" then ride_tick(dt, me) return
		elseif p == "load" then Departure.tick(J, dt, me) return
		elseif p ~= "fly" and p ~= "service" then return end
		if not W.valid(J.ac) then J.fail("Your aircraft is gone.") return end
		if not W.driveable(J.ac) or W.dead(J.ac) then J.fail("You wrecked the aircraft.") return end
		if not W.read(J.ac, J.T, dt) then
			J.read_lost = J.read_lost + dt
			if J.read_lost > 5 then J.fail("Lost aircraft position.", true) end
			return
		end
		J.read_lost = 0
		if W.vehicle_of(me) ~= J.ac then
			J.gone = J.gone + dt
			J.line = "Get back to the aircraft (" .. math.max(0, math.ceil(45 - J.gone)) .. ")"
			if J.gone > 45 then J.fail("You abandoned the aircraft.") return end
			if not J.T.air and not J.action then
				local x, y = W.pos(me)
				if x and d2(x, y, J.T.x, J.T.y) < J.def.size + 14 then J.ask("Take the controls", take_controls) end
			end
			return
		end
		if J.gone > 0 then J.gone = 0 no_ask() end
		if p == "service" then J.service_elapsed = J.service_elapsed + dt service_tick()
		else fly_tick(dt) end
	end

	-- What the HUD shows.
	function J.view()
		if J.phase == "idle" or not J.c then return nil end
		local c, v = J.c, {}
		v.title = c.title
		if J.departure and J.departure.step == "brief" then v.brief = J.departure.brief end
		v.line = J.flash and J.flash[1] or J.line
		v.dist = (J.phase == "fly" or J.phase == "travel" or J.phase == "ride" or J.phase == "board") and J.dist or nil
		v.fly = J.phase == "fly" or J.phase == "ride"
		v.leg = J.phase == "fly" and #c.legs > 1 and (J.leg_i .. "/" .. #c.legs) or nil
		if J.bar then v.bar = { J.bar[1], J.bar[2] }
		elseif J.phase == "fly" then
			if J.escort and J.escort.state == "run" then v.bar = { math.max(0, J.escort.hull), J.leg.name, warn = J.escort.hull < 0.4 }
			elseif J.leg.low then v.bar = { math.min(1, J.heat), "Radar", warn = J.heat > 0.5 }
			elseif R.TERMS[c.mode].comfort > 0 then v.bar = { J.score.comfort / 100, "Comfort", warn = J.score.comfort < 55 } end
		end
		return v
	end

	J.finish_for_test = finish
	return J
end
