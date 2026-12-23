--!nonstrict
-- Copyright (c) 2026 ywsav. All rights reserved. Not open source, do not reuse or re-upload: see LICENSE.txt.
-- Leonida Air: one contract from accept to payday.
-- idle > travel > stage > board > load > fly (legs) > service > done. Every step has a way out, and stop() puts the world back.
local D = require("FlightData")
local R = require("FlightRules")
local W = require("FlightWorld")
local Runway = require("FlightRunway")
local Guide = require("FlightGuide")
local Dog = require("FlightDogfight")
local Fx = require("FlightFx")
local Strike = require("FlightStrike")
local Escort = require("FlightEscort")
local Departure = require("FlightDeparture")
local Crowd = require("FlightCrowd")
local Boarding = require("FlightBoarding")
local Scenes = require("FlightScenes")
local Party = require("FlightParty")
local Goods = require("FlightGoods")
local Situations = require("FlightSituations")

return function(host)
	-- host: say(who, text), note(text), objective(text), result(r), blip(key, x, y, z, style, gps), blip_entity(key, h, style),
	--       unblip(key), store (table), save(), rnd(), settings (table)
	local J = { phase = "idle", T = {}, black = 0, dark = 0 }
	local store, set, rnd = host.store, host.settings, host.rnd
	J.host = host
	W.known = D.obstacles
	local LIFT = { [34] = 5.5, [14] = 1.9, [13] = 1.9 }

	local function d2(ax, ay, bx, by) return math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2) end
	J.blip_entity, J.unblip = host.blip_entity, host.unblip
	J.crew = require("FlightCrew")(host, J)
	function J.say(who, text) host.say(J.crew.voice(who), text) end

	J.rnd = rnd
	function J.level() return set.events end
	function J.crowds() return set.crowds end
	-- partner: whether Jason or Lucia is flying along
	function J.wingman(partner) return set.wingman == "always" or set.wingman == "alone" and not partner end
	function J.set_weather(secs)
		if set.weather and J.c then W.weather(D.weather[J.c.weather], secs) end
	end
	function J.situations() return set.situations end
	function J.height(m) return host.alt(m) end
	function J.enemy_level() return set.enemies end
	-- flat: dollars instead of points
	function J.bonus(label, v, flat) table.insert(J.score.bonus, { label, v, flat = flat }) end
	function J.mark(x, y, z, label) J.marker = { x = x, y = y, z = z, label = label } end
	function J.ask(label, fn, secs) J.action = { label = label, fn = fn, left = secs, held = 0 } end
	local function no_ask() J.action = nil end
	-- A missile that is ready to go. It has buttons of its own, or goes off by itself if the pilot likes it that way.
	-- Fills up whatever you fly or sit in. Works anywhere, in the air too.
	function J.refuel()
		local me = W.player()
		local v = me and W.vehicle_of(me) or J.ac
		if not W.valid(v) then return false, "Get in your aircraft first." end
		if J.aircraft_def(W.model(v)) == nil and v ~= J.ac then return false, "This only fills up aircraft." end
		W.refuel(v)
		if J.dog then J.dog.fuel = nil end
		vise.log("flight_deck: filled up")
		return true
	end
	function J.uses_fuel() return set.fuel ~= false end
	function J.firing() return host.firing ~= nil and host.firing() end
	-- near: close enough for the cannon, so the fire button is left to that.
	function J.arm(ready, fn, near)
		local a = J.action
		if not ready then
			if a and a.own then no_ask() end
			J.steady = 0
			return
		end
		if set.missiles == "auto" and not (near and J.weapon == "gun") then
			J.steady = (J.steady or 0) + 0.1
			if J.steady > 0.45 then J.steady = 0 fn() end
			return
		end
		if not a then
			J.ask("Fire missile", fn)
			J.action.own = true
		end
		if J.action and J.action.own then J.action.near = near end
	end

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

	-- The law ---------------------------------------------------------------------
	-- On a contract there are no stars at airfields, in the air or around your aircraft. On the ground elsewhere the
	-- law works as usual. It holds a little after the contract, so you can leave the field in peace.
	function J.law_off()
		W.unseen(false)
		if W.shielded() then W.shield(false) end
		if store.cap then store.cap = nil host.save() end
	end
	local function near_field(x, y)
		for _, f in ipairs(D.fields) do
			if d2(x, y, f.x, f.y) < f.r + 700 then return true end
		end
		return false
	end
	local function flying(me)
		local v = W.vehicle_of(me)
		return v ~= nil and W.in_air(v) and J.aircraft_def(W.model(v)) ~= nil
	end
	local function covered(me)
		if not set.clearance or J.busted or W.in_story() or W.switching() then return false end
		if J.phase == "idle" and (J.law_left or 0) <= 0 then return false end
		if J.phase ~= "idle" and J.phase ~= "travel" then return true end
		local x, y = W.pos(me)
		return x ~= nil and (near_field(x, y) or flying(me))
	end
	function J.law(dt)
		if J.phase == "idle" then
			if not W.shielded() then return end
			-- three minutes to get away, and longer while you are still at the airfield
			J.law_left = (J.law_left or 0) - dt * (J.at_field and 0.3 or 1)
		end
		W.stay_unseen()
		-- a waiting, loading or low aircraft doesn't send bystanders running
		local p = J.phase
		if W.shielded() and (p == "stage" or p == "board" or p == "roof" or p == "load" or p == "service"
			or p == "fly" and J.c and J.c.mode ~= "escort" and not J.c.sky and not J.c.strike and (J.T.agl or 99) < 30) then W.no_panic() end
		J.law_wait = (J.law_wait or 0) - dt
		if J.law_wait > 0 then return end
		J.law_wait = 0.5
		local me = W.player()
		if not me then return end
		if covered(me) then
			local cap = W.shield(true)
			if cap and store.cap ~= cap then store.cap = cap host.save() end
			-- Only on the ground at an airfield. In the air an escort's attackers must still see you.
			local x, y = W.pos(me)
			J.at_field = x ~= nil and near_field(x, y)
			W.unseen(J.at_field and not (J.T.air or flying(me)))
		else J.law_off() end
	end

	-- Puts everything back. keep: leave the aircraft to the player.
	local function wrap(keep)
		Departure.stop(J)
		Party.stop(J)
		J.cabin = nil
		J.sit, J.deadline, J.blind, J.callsign = nil, nil, nil, nil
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
		Dog.stop(J)
		Strike.stop(J)
		Fx.clear()
		W.cancel_spawns()
		guests_out(false)
		if J.ac then
			if J.def.kind == "plane" and W.valid(J.ac) then W.chop(J.ac, 1) end
			if keep then
				if J.ac == J.made and J.def.kind == "plane" then J.spent = J.spent or {} table.insert(J.spent, J.ac) end
				W.release(J.ac)
			else W.delete(J.ac, "vehicle") end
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
		J.law_left, J.law_wait, J.force, J.settle = 180, 0, nil, nil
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
		J.law_off()
		W.cleanup()
	end

	local function aircraft_def(model)
		for _, a in pairs(D.aircraft) do
			if a.hash == model then return a end
		end
		for _, a in ipairs(D.other_helis) do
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
		J.flown = false -- a landing only counts after flying to it
		J.leg_total = math.max(1, d2(J.T.x or leg.x, J.T.y or leg.y, leg.x, leg.y))
		if leg.t == "escort" then
			host.unblip("goal")
			J.marker = nil
			Escort.begin(J, leg)
		elseif leg.t == "sky" then
			if J.dog then J.dog.hull = 1 end -- back with a new jet
			host.unblip("goal")
			J.marker = nil
		else
			goal(leg.x, leg.y, leg.z, leg.name, false)
		end
		if leg.t == "strike" then Strike.begin(J, leg) end
		if leg.say then J.say("Dispatch", leg.say) end
		local text = leg.how or "Fly to **" .. leg.name .. "**."
		if leg.t == "land" then text = "Land at **" .. leg.name .. "**."
		elseif leg.t == "orbit" then text = leg.hold and "Fly circles around **" .. leg.name .. "** until the bar fills. Don't land yet." or "Circle **" .. leg.name .. "**."
		elseif leg.t == "strike" then text = "Destroy the targets at **" .. leg.name .. "**. Point at one, wait for the lock, then press **" .. (host.fire_key and host.fire_key() or "fire") .. "**."
		elseif leg.t == "sky" then text = "Take down the bandits. Get one in front of you, wait for the lock, then press **" .. (host.fire_key and host.fire_key() or "fire") .. "**."
		elseif leg.t == "escort" then text = leg.unit == "plane" and "Take off. The cargo plane will join you." or "Protect **" .. leg.name .. "**." end
		host.objective(text)
	end
	local function insert_leg(leg) table.insert(J.c.legs, J.leg_i, leg) begin_leg(J.leg_i) end
	local function lose_bonus(name)
		for k = #J.score.bonus, 1, -1 do
			if J.score.bonus[k][1] == name then table.remove(J.score.bonus, k) return end
		end
	end
	-- Takes the inserted leg you are on out again, and what it would have earned.
	local function drop_leg()
		if not J.leg.extra or not J.c.legs[J.leg_i + 1] then return end
		if J.leg.bonus then lose_bonus(J.leg.bonus) end
		table.remove(J.c.legs, J.leg_i)
		J.leg, J.bar = J.c.legs[J.leg_i], nil
	end

	local function finish()
		local c, s = J.c, J.score
		s.time = J.clock
		s.health = J.ac and math.min(W.body_health(J.ac), 1) or 1
		Boarding.settle(J)
		local dl = J.deadline
		if dl and J.clock <= (dl.at or c.budget * dl.f) then J.bonus(dl.label, dl.points) end
		s.aces = c.sky and J.enemy_level() == "ace" or nil
		local streak = store.last_mode == c.mode and (store.streak or 0) + 1 or 0
		s.travel = J.from and c.mode ~= "passenger" and R.travel(d2(J.from.x, J.from.y, c.start.x, c.start.y)) or 0
		local r = R.settle(c, s, set.pay, R.rank(store.xp or 0), streak)
		store.last_mode, store.streak = c.mode, streak
		local before = R.rank(store.xp or 0)
		store.xp = (store.xp or 0) + r.xp
		store.flights = (store.flights or 0) + 1
		store.km = (store.km or 0) + c.km
		store.modes = store.modes or {}
		store.modes[c.mode] = (store.modes[c.mode] or 0) + 1
		local due = r.pay + (store.owed or 0)
		local paid, banked = W.pay(due)
		store.owed = due - paid
		if paid > 0 then
			store.earned = (store.earned or 0) + paid
			r.paid, r.banked = paid, banked == paid
			local told = W.phone("BuckMe", "BuckMe", "Leonida Air sent you " .. host.money(paid))
			vise.log(string.format("flight_deck: paid $%d, $%d of it to the bank, phone %s", paid, banked, told and "yes" or "no"))
		end
		if store.owed > 0 then vise.log("flight_deck: $" .. store.owed .. " could not be paid; owed on the next contract") end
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
	local SERVICE = { deboard = "Everyone off", unload = "Unloading freight", data = "Handing over the data", fuel = "Refueling", medical = "Paramedics aboard", load = "Loading up", debrief = "Debrief", rearm = "Fuel, missiles and repairs" }
	local function service(leg)
		J.phase, J.t = "service", 0
		no_ask()
		J.serve, J.service_elapsed, J.met = leg, 0, nil
		if leg.act == "rearm" and J.dog then
			-- back up again, or home with what you have earned so far
			local share = 0.35 + 0.65 * Dog.share(J.dog)
			J.say("Overlord", "Fuel and missiles are coming. Go back up, or call it a day and take " .. math.floor(share * 100 + 0.5) .. "% of the pay.")
			J.ask("Finish here, take " .. math.floor(share * 100 + 0.5) .. "%", function()
				for i = #J.c.legs, J.leg_i + 1, -1 do table.remove(J.c.legs, i) end
				J.c.pay = math.floor(J.c.pay * share / 10) * 10
				J.flash = { "Calling it a day", 2 }
			end)
		end
		if leg.act == "deboard" then
			for _, g in ipairs(J.guests or {}) do
				if W.valid(g.ped) and W.sitting(g.ped, J.ac) then W.leave(g.ped, J.ac) end
			end
		end
		-- a big jet on a small strip is worth something, unless it was slammed down
		if leg.t == "land" and not leg.initial and J.flown and (J.score.landing or 1) >= 1 then
			local label, points = Guide.short(Guide.field(leg), J.def)
			if label then J.bonus(label, points, true) end
			local roof, some, tight, more = Guide.roof(leg, J.def)
			if roof and not leg.street then
				local x, y, z = W.pos(J.ac)
				local room = x and W.flat(x, y, z + 2, J.def.size + 2, 0.9)
				J.bonus(room and roof or tight, room and some or more, true)
			end
		end
		local aboard = #J.guests + #(J.cabin or {})
		if leg.act == "deboard" and J.cabin then
			local c = J.c
			for _, q in ipairs(Scenes.step_out(J, function(p, who)
				if not p then return end
				if J.c ~= c or J.phase ~= "service" then W.delete(p, "ped") return end
				W.guest(p)
				table.insert(J.guests, { ped = p, seat = 0, hurt = who.hurt or who.dizzy })
				J.met = nil
			end)) do table.insert(J.pending, q) end
		end
		if leg.act == "deboard" then for _, g in ipairs(J.guests) do Scenes.still_hurt(g) end end
		-- The hospital sends somebody out to meet the patient.
		J.nurse = nil
		local client = J.c.client
		local role = leg.act == "deboard" and (J.c.patient and "emt" or client and aboard > 0 and aboard < 4 and (J.c.mode == "vip" and "assistant" or "valet")) or leg.act == "fuel" and #J.guests < 4 and "ground"
		J.meet_line = leg.act == "deboard" and client and aboard > 0 and { client.label, client.bye } or nil
		if role then
			local side, door = Scenes.door(J.def, 1)
			local x, y, z, h = Scenes.place(J.ac, J.def.size, role == "emt" and 14 or 10, side, door, false)
			if x then
				local c = J.c
				table.insert(J.pending, W.spawn("ped", D.people[role], x, y, z + 1, h, function(p)
					if not p then return end
					if J.c ~= c or J.phase ~= "service" then W.delete(p, "ped") return end
					W.guest(p)
					J.nurse = p
					table.insert(J.guests, { ped = p })
					if role == "emt" then J.say("Paramedic", (J.c.casualties or 1) > 1 and "We've got them from here. Good flying." or "We've got him from here. Good flying.")
					elseif role == "ground" then W.approach(p, J.ac, math.max(2.5, J.def.size * 0.4), 1.4) end
				end))
			end
		end
	end
	local function meet_tick()
		if J.c.client and not J.nurse and not J.met and J.service_elapsed > 4 then
			-- nobody to meet them: they head off on their own
			J.met = true
			for _, g in ipairs(J.guests) do if W.valid(g.ped) and not W.sitting(g.ped, J.ac) then W.wander(g.ped) end end
		end
		if J.meet_line and J.service_elapsed > 3 then
			J.say(J.meet_line[1], J.meet_line[2])
			J.meet_line = nil
		end
		if J.nurse and not J.met and J.service_elapsed > 2.4 then
			J.met = true
			for _, g in ipairs(J.guests) do
				if (g.hurt or J.c.client and g.seat) and W.valid(g.ped) and W.valid(J.nurse) then
					W.approach(J.nurse, g.ped, 1.5, 2)
					if not W.sitting(g.ped, J.ac) then W.approach(g.ped, J.nurse, 1.2, 1) end
				end
			end
		end
	end
	local function service_tick()
		if J.service_elapsed > 45 then J.fail("Ground service timed out.", true) return end
		if W.speed(J.ac) > 3 then J.t = 0 J.line = "Hold still." return end
		J.line = SERVICE[J.serve.act] or "On the ground"
		local long = J.serve.act == "deboard" and (J.c.patient or J.c.client and #J.guests > 0) and 8 or J.serve.act == "fuel" and 7.5 or J.serve.act == "rearm" and 11 or 4.5
		J.bar = { math.min(1, J.t / long), J.line, nil }
		if J.serve.act == "deboard" then meet_tick() end
		if J.t < long then return end
		J.bar = nil
		if J.serve.act == "rearm" then
			no_ask()
			if J.dog then Dog.rearm(J, J.dog) end
		elseif J.serve.act == "fuel" then
			-- the fueller goes back to work, the passengers stay
			for i = #J.guests, 1, -1 do
				if J.guests[i].ped == J.nurse then table.remove(J.guests, i) end
			end
			if J.nurse then
				if W.valid(J.nurse) then W.wander(J.nurse) end
				W.release(J.nurse)
				J.nurse = nil
			end
		elseif J.serve.act == "deboard" then
			if J.c.client then
				for _, g in ipairs(J.guests) do if W.valid(g.ped) and not W.sitting(g.ped, J.ac) then W.wander(g.ped) end end
			end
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
	EV.birds = {
		start = function()
			J.score.comfort = J.score.comfort - 4
			J.say("Co-pilot", "Bird strike! She's still flying. That'll be a mess to clean.")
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
			insert_leg({ t = "fly", name = "Tower fly-by", x = l.x, y = l.y, z = l.z, r = 520, max_agl = 150, extra = true, bonus = "Tower fly-by",
				how = "**Tower fly-by:** fly past the marker below **" .. host.alt(150) .. "** so they can see your wheels. Don't land yet.", done = "Gear looks down from here. Cleared to land." })
			return {}
		end,
		tick = function() return true end,
	}
	EV.hold = {
		start = function()
			if J.leg.t ~= "land" then return nil end
			local l = J.leg
			J.say("Tower", "Runway's busy. Circle the airfield above " .. host.alt(120) .. " and wait for clearance.")
			J.bonus("Held for traffic", 100)
			J.c.budget = J.c.budget + 60
			insert_leg({ t = "orbit", name = l.name, hold = l.name, x = l.x, y = l.y, z = l.z, r = 1700, secs = 35, extra = true, min_agl = 110, bonus = "Held for traffic", done = "Runway's clear. Cleared to land." })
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
	Situations.install(J, EV, host, { insert_leg = insert_leg, drop_leg = drop_leg, begin_leg = begin_leg })
	J.EV = EV
	-- What a low run has to deal with while it is down low. Everything else needs some height.
	local DOWN_LOW = { patrol = true, drop = true, shift = true }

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
		if not J.queue_events or J.quiet > 0 or not J.T.air or J.leg.t == "sky" or J.leg.t == "strike" or J.leg.t == "escort" or J.leg.extra or J.leg.initial then return end
		local q, at
		for i, w in ipairs(J.queue_events) do
			if not EV[w.id].ready or EV[w.id].ready() then q, at = w, i break end
		end
		if not q or J.progress < q.at or J.T.agl < (J.leg.low and DOWN_LOW[q.id] and 10 or 60) then return end
		table.remove(J.queue_events, at)
		if q.situation then J.last_air = q.id end
		vise.log("flight_deck: " .. (q.situation and "situation " or "event ") .. q.id)
		local ok, data = pcall(EV[q.id].start)
		if ok and data then J.event = { id = q.id, data = data }
		elseif not ok then vise.log("flight_deck: event " .. q.id .. ": " .. tostring(data)) end
	end

	-- Flying ----------------------------------------------------------------------
	local function low_run(leg, dt)
		local s = J.c.start
		local out = d2(J.T.x, J.T.y, s.x, s.y) > (s.r or 600) * 1.2 and d2(J.T.x, J.T.y, leg.x, leg.y) > leg.r * 1.2
		if J.T.air and out and J.T.agl > 70 then J.heat = J.heat + dt * 0.045 * (Goods.radar(J.c)) else J.heat = math.max(0, J.heat - dt * 0.03) end
		J.score.heat = math.max(J.score.heat or 0, J.heat)
		if J.heat > 0.5 and not J.warned then J.warned = true J.say("Fixer", "You're showing up on radar. Get down on the deck!") end
		if J.heat >= 1 and not J.busted then
			J.busted = true
			J.law_off()
			local _, stars = Goods.radar(J.c)
			W.wanted(stars)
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
				vise.log(string.format("flight_deck: touched down at %.0f m/s, sinking %.1f m/s, %s", T.speed or 0, J.sink or 0, name))
				if R.TERMS[J.c.mode].comfort > 0 then J.score.comfort = J.score.comfort - loss end
				J.flash = { name .. " landing", 4 }
			end
			J.airtime, J.sink = 0, 0
		end
	end

	-- An engine that stops in the air gets restarted, whatever stopped it. True while the aircraft has no power.
	local function restart(dt)
		J.engine_look = (J.engine_look or 0) - dt
		if J.engine_look > 0 then return J.no_power end
		J.engine_look = 1
		local dead = W.in_air(J.ac) and (not W.engine_running(J.ac) or not W.driveable(J.ac))
		if dead then
			J.flameouts = (J.flameouts or 0) + 1
			if not J.no_power then
				vise.log(string.format("flight_deck: engine stopped in the air, engine %.2f body %.2f", W.engine_health(J.ac), W.body_health(J.ac)))
				J.say("Co-pilot", "Engine's out! Nose down, keep your speed. Restarting!")
			end
			if J.flameouts <= 25 then
				if W.engine_health(J.ac) < 0.95 then W.set_engine_health(J.ac, 1) end
				W.engine(J.ac, true)
			end
		elseif J.no_power then
			vise.log("flight_deck: engine running again")
			if W.in_air(J.ac) then J.say("Co-pilot", "She's back! Nice and easy now.") end
		end
		J.no_power = dead
		return dead
	end

	-- How far from a tower a client will still walk.
	local STREET = 180
	local function fly_tick(dt)
		local T, leg = J.T, J.leg
		J.clock = J.clock + dt
		touchdown_watch(dt)
		if R.TERMS[J.c.mode].comfort > 0 and T.air then
			J.score.comfort = math.max(0, J.score.comfort - R.discomfort(T.roll or 0, T.pitch or 0, T.jolt or 0, dt, J.rough) * set.strict)
		end
		-- Fighters. A partner without a seat also comes along on an air cargo escort.
		if not J.dog and (J.c.sky or J.wing_mate and (J.c.escort == "plane" or J.c.strike)) then Dog.begin(J, not J.c.sky and Escort.hit or nil) end
		if J.dog then
			local won = Dog.tick(J, dt, leg.t == "sky")
			if J.phase ~= "fly" then return end
			if leg.t == "sky" then
				if won == "bingo" then
					local f = R.nearest(D.fields, T.x, T.y, 1, function(f) return Guide.longest(f) >= J.def.run * 1.3 end)[1] or R.nearest(D.fields, T.x, T.y, 1)[1]
					local a = J.c.arena
					table.insert(J.c.legs, { t = "land", name = f.name, x = f.x, y = f.y, z = f.z, r = f.r, place = f.id, act = "rearm" })
					table.insert(J.c.legs, { t = "fly", name = a.name, x = a.x, y = a.y, z = a.z, r = 1500, min_agl = 110, say = "They're still up there. Finish it." })
					table.insert(J.c.legs, { t = "sky", name = leg.name, x = leg.x, y = leg.y, z = leg.z, r = 0 })
					R.overtime(J.c, 150)
					next_leg()
				elseif won == "done" then
					local f = R.nearest(D.fields, T.x, T.y, 1, function(f) return Guide.longest(f) >= J.def.run * 1.3 end)[1] or R.nearest(D.fields, T.x, T.y, 1)[1]
					table.insert(J.c.legs, { t = "land", name = f.name, x = f.x, y = f.y, z = f.z, r = f.r, place = f.id, act = "debrief" })
					next_leg()
				end
				return
			end
		end
		if leg.t == "strike" then
			if Strike.tick(J, dt) == "done" and J.phase == "fly" then next_leg() end
			return
		end
		if leg.t == "escort" then
			J.line = J.escort and J.escort.state == "wait" and J.c.escort == "plane" and "Climb above " .. host.alt(61) .. ". The plane joins you there." or "Protect " .. leg.name
			local who, near = Escort.status(J)
			if who then J.line = who .. (near and ", nearest " .. host.dist(near) or " inbound") end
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
		-- Landed at the field instead of flying the extra bit first: that part is over, and so is its bonus.
		local after_it = leg.extra and leg.t ~= "land" and J.c.legs[J.leg_i + 1]
		if after_it and after_it.t == "land" and not T.air and T.speed < 1.6 and d2(T.x, T.y, after_it.x, after_it.y) < after_it.r then
			if leg.bonus then lose_bonus(leg.bonus) end
			J.bar = nil
			J.say("Tower", "You're down already. Carry on.")
			next_leg()
			J.flown = true
			return
		end
		J.progress = R.clamp(1 - dist / J.leg_total, 0, 1)
		if leg.low then low_run(leg, dt) end
		if leg.t == "fly" then
			J.line = "Fly to " .. leg.name
			if dist < leg.r and T.air then
				if leg.max_agl and T.agl > leg.max_agl then J.line = "Lower. Under " .. host.alt(leg.max_agl)
				elseif leg.min_agl and T.agl < leg.min_agl then J.line = "Higher. Above " .. host.alt(leg.min_agl)
				else
					if leg.done then J.say(leg.from or "Tower", leg.done) end
					if J.c.mode == "storm" then W.lightning() J.flash = { "Reading taken", 3 } end
					next_leg()
					return
				end
			end
		elseif leg.t == "orbit" then
			local place = leg.hold or leg.name
			J.line = "Fly to " .. place .. " and circle it"
			local inside = dist < leg.r and T.air
			if inside and leg.max_agl and T.agl > leg.max_agl then J.line = "Lower, so they can see. Under " .. host.alt(leg.max_agl)
			elseif inside and leg.min_agl and T.agl < leg.min_agl then J.line = "Climb above " .. host.alt(leg.min_agl)
			elseif inside then
				J.hold = J.hold + dt
				J.line = "Circling. " .. math.max(0, math.ceil(leg.secs - J.hold)) .. " seconds left"
			end
			J.bar = { math.min(1, J.hold / leg.secs), "Circle " .. place, nil }
			if J.hold >= leg.secs then
				J.bar = nil
				if leg.done then J.say("Tower", leg.done) end
				next_leg()
				return
			end
		else
			J.line = (leg.low and "Stay low to " or "Land at ") .. leg.name
			if T.air then J.flown = true end
			-- A roof is hard: any open ground close by does as well, only without the rooftop bonus.
			local roof = Guide.roof(leg, J.def)
			local below = roof and (dist >= leg.r or math.abs(T.z - leg.z) > 45)
			-- the pad you are heading for is empty by the time you get there
			if dist < 420 and dist > 80 and leg.place and (leg.swept or 0) < 6 and J.clock > (leg.sweep_at or 0) then
				local top = D.find(D.roofs, leg.place)
				if top or D.find(D.hospitals, leg.place) then
					leg.swept, leg.sweep_at = (leg.swept or 0) + 1, J.clock + 2.5
					local pad = top and ((store.stands or {})[leg.place .. ":heli"] or top.pad) or leg
					local n = W.clear_parked(pad.x, pad.y, pad.z, top and 30 or 14, top ~= nil, top and 18 or 6)
					if n > 0 then vise.log("flight_deck: " .. n .. " parked out of the way at " .. leg.place) end
				end
			end
			if roof and dist < 260 then J.line = "Land on the roof, or nearby" end
			local down = not T.air and T.speed < 1.6 and (dist < leg.r or roof and dist < STREET)
			if down and not J.flown and not leg.initial then
				down = false
				J.line = "Take off for " .. leg.name
			end
			if roof and down then leg.street = below end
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
	-- The game says how many seats an aircraft has only once it is there, so that is remembered. One with room for
	-- everybody goes first, then ones never tried.
	local function hashes(keys)
		local out = {}
		local need = J.c.pax > 0 and J.c.pax < 9 and J.c.pax + (set.crew and 1 or 0) or J.c.patient and (J.c.casualties or 1) + 1 + (set.crew and 1 or 0) or 0
		if need > 0 then
			local rank, order = {}, {}
			for i, k in ipairs(keys) do
				local n = (store.seats or {})[k]
				rank[k] = (not n and 100 or n >= need and 0 or 200 - n) + i * 0.01
				table.insert(order, k)
			end
			table.sort(order, function(a, b) return rank[a] < rank[b] end)
			keys = order
		end
		for _, k in ipairs(keys) do table.insert(out, D.aircraft[k].hash) end
		return out
	end

	local function start_flight()
		if not W.valid(J.ac) or not W.read(J.ac, J.T, 0) then J.fail("No aircraft position.", true) return end
		J.score = { comfort = 100, bonus = {} }
		J.clock, J.heat, J.progress, J.quiet = 0, 0, 0, 10
		local list, ours = {}, {}
		for _, id in ipairs(J.c.events) do table.insert(list, id) end
		for _, id in ipairs(J.sit and J.sit.air or {}) do ours[id] = true table.insert(list, math.floor(rnd() * (#list + 1)) + 1, id) end
		J.queue_events = R.schedule(list, rnd)
		for _, q in ipairs(J.queue_events) do
			q.situation = ours[q.id]
			q.at = EV[q.id].at or q.at
		end
		table.sort(J.queue_events, function(a, b) return a.at < b.at end)
		local client = J.c.client
		if client and client.wants == "fast" then J.deadline = { f = 0.9, label = client.label .. " on time", points = 160 }
		elseif client then J.promise = { (client.family and "Family" or client.label) .. "'s tip", 160, 88 } end
		local w = D.weather[J.c.weather]
		if set.weather then W.weather(w, 25) end
		if J.def.kind == "plane" then W.chop(J.ac, w.chop) end
		host.unblip("ac")
		J.leg_i = 0
		next_leg()
	end
	-- You brought or found an aircraft of the right kind: fly the contract with it. True when it is taken on.
	-- Carrying on in another aircraft: same leg, same score, a little less pay. People from the old one come along.
	local function resume_flight()
		local r = J.resume
		J.resume, J.moved = nil, nil
		no_ask()
		J.search, J.marker, J.stage_hint, J.bar = nil, nil, nil, nil
		host.unblip("ac")
		W.read(J.ac, J.T, 0)
		if J.def.kind == "plane" then W.chop(J.ac, D.weather[J.c.weather].chop) end
		J.bonus("Replacement aircraft", -150)
		J.phase, J.t, J.gone, J.airtime, J.sink, J.settle = "fly", 0, 0, 0, 0, nil
		if J.escort then J.leg_i, J.leg = r, J.c.legs[r] else begin_leg(r) end
		vise.log("flight_deck: carrying on with leg " .. r)
		J.flown = true
		J.say("Dispatch", "New aircraft, same job. Carry on.")
	end
	-- Leaves the old aircraft and brings one to where you are. In flight you pick up where you left off.
	local look_for_stand
	local function replace_aircraft()
		local old, resume = J.ac, J.phase ~= "board" and J.leg_i or J.resume
		vise.log("flight_deck: another aircraft asked for")
		Party.stop(J)
		if resume then
			for _, g in ipairs(J.guests or {}) do
				local m = g.seat and W.valid(g.ped) and W.model(g.ped)
				if m then
					J.cabin = J.cabin or {}
					table.insert(J.cabin, { model = m, hurt = g.hurt and 0.6 or nil })
				end
			end
			guests_out(true)
		end
		host.unblip("ac")
		if old then W.delete(old, "vehicle") end
		J.resume, J.moved = resume, true
		J.ac, J.def, J.settle, J.marker, J.gone, J.bar = nil, nil, nil, nil, 0, nil
		if D.aircraft[J.c.aircraft[1]].big then
			-- a jumbo needs its runway: start again from the lineup
			J.resume, J.cabin = nil, nil
			go("travel")
			local s = J.c.start
			goal(s.x, s.y, s.z, s.name, true)
			return
		end
		go("stage")
		look_for_stand()
	end
	-- From the menu: this spot is no good. Remembered, and the aircraft comes back somewhere else.
	function J.move_aircraft()
		if J.phase ~= "board" or not J.ac or not J.def or J.roof or J.on_black then return false, "Do this while your aircraft is waiting for you." end
		if J.def.big then return false, "Cancel, then line the jet up again." end
		local x, y, z = W.pos(J.ac)
		if not x then return false, "Your aircraft's position could not be read." end
		store.avoid = store.avoid or {}
		table.insert(store.avoid, { x = x, y = y, z = z })
		while #store.avoid > 60 do table.remove(store.avoid, 1) end
		if store.stands then
			store.stands[J.c.start.id .. ":" .. J.def.kind] = nil
		end
		host.save()
		vise.log(string.format("flight_deck: pilot refused the spot at %.1f, %.1f, %.1f", x, y, z))
		if J.c.start_kind == "roof" and not J.resume then
			-- on a roof the elevator does the searching
			Party.stop(J)
			host.unblip("ac")
			W.delete(J.ac, "vehicle")
			J.ac, J.def, J.settle, J.marker = nil, nil, nil, nil
			J.roof_up()
			return true
		end
		local moved, resume = J.moved, J.resume
		replace_aircraft()
		J.moved, J.resume = moved, resume
		return true
	end
	local function own_ride(me)
		local c, s = J.c, J.c.start
		local v = W.vehicle_of(me)
		if not v or v == J.ac or c.mode == "passenger" or W.driver(v) ~= me then return false end
		local def, need = aircraft_def(W.model(v)), D.aircraft[c.aircraft[1]]
		if not def or def.kind ~= need.kind or def.big or need.big then return false end
		-- a dogfight in a crop duster is a short one
		if (c.sky or c.strike) and need == D.aircraft.lazer and def ~= need then return false end
		local x, y, z = W.pos(v)
		if not x then return false end
		if J.ac then
			host.unblip("ac")
			W.release(J.ac)
		end
		no_ask()
		J.search, J.marker, J.stage_hint = nil, nil, nil
		J.ac, J.def = v, def
		if J.resume then resume_flight() return true end
		W.read(v, J.T, 0)
		local there = not W.in_air(v) and d2(x, y, s.x, s.y) <= (s.r or 45) and (c.start_kind ~= "roof" or math.abs(z - s.z) < 15)
		if there then
			host.unblip("goal")
			Departure.begin(J, start_flight)
		elseif (c.sky or c.strike) and W.in_air(v) then
			-- up already, and there is nothing to pick up: straight to it
			host.unblip("goal")
			start_flight()
		else
			-- the first leg is to go and pick them up
			table.insert(c.legs, 1, { t = "land", name = s.name, x = s.x, y = s.y, z = s.z, r = s.r or 45, place = s.id, initial = true, act = c.pax > 0 and "board" or "load" })
			start_flight()
		end
		vise.log("flight_deck: using the pilot's own " .. def.label)
		return true
	end
	-- What it is called on screen: an ambulance while it works as one.
	local function called(def)
		if J.c and J.c.patient then for k, name in pairs(D.rescue) do if D.aircraft[k] == def then return name end end end
		return def.label
	end
	-- The next of the looks the game has for the helicopter you sit in. The one you leave on stays for medevac.
	function J.next_look()
		local me = W.player()
		local v = me and W.vehicle_of(me)
		if not W.valid(v) or W.model(v) ~= D.aircraft.polmav.hash then return false, "Sit in an air ambulance or a Police Maverick first." end
		local looks = D.looks_of.polmav
		J.look_i = (J.look_i or 0) % #looks + 1
		W.preset(v, looks[J.look_i])
		store.medlook = looks[J.look_i]
		host.save()
		vise.log(string.format("flight_deck: helicopter look %d, 0x%08X", J.look_i, looks[J.look_i]))
		return true, "Look " .. J.look_i .. " of " .. #looks .. ". The one you stop at stays for medevac."
	end
	local function got_aircraft(h, def)
		J.ac, J.def, J.spawning = h, def, false
		for k, a in pairs(D.aircraft) do
			if a == def and not def.big then
				local n = W.seats(h)
				store.seats = store.seats or {}
				if store.seats[k] ~= n then
					store.seats[k] = n
					vise.log("flight_deck: " .. def.label .. " has " .. n .. " passenger seats")
				end
			end
		end
		host.blip_entity("ac", h, "goal")
		host.unblip("goal")
		go("board")
		host.objective("Your **" .. called(def) .. "** is ready. Get in.")
		if not (J.roof and J.roof.trying) and not J.moved then Party.begin(J) end
	end

	local realign
	local function bring(spot, saved_key, after)
		J.spawning = true
		local first = D.aircraft[J.c.aircraft[1]]
		local lift = first.lift or LIFT[first.size] or 1.5
		local c = J.c
		table.insert(J.pending, W.spawn("vehicle", hashes(J.c.aircraft), spot.x, spot.y, spot.z + lift, spot.h or 0, function(h, why)
			if J.c ~= c then W.delete(h, "vehicle") return end
			if not W.valid(h) then
				J.spawning = false
				if why == "runway no longer clear" then
					realign("Something moved into the spot. Line up again.")
					goal(c.start.x, c.start.y, c.start.z, c.start.name, true)
					return
				end
				J.fail("The game would not bring an aircraft (" .. tostring(why) .. ").", true)
				return
			end
			if c.patient and store.medlook and W.model(h) == D.aircraft.polmav.hash then W.preset(h, store.medlook) end
			J.settle = { down = W.set_down(h, spot.z), armed = (c.mode == "escort" or c.mode == "strike") and W.arm(h, D.armed, math.floor(rnd() * 7)) }
			if saved_key then
				store.stands = store.stands or {}
				store.stands[saved_key] = { x = spot.x, y = spot.y, z = spot.z, h = spot.h or 0, aimed = true }
				host.save()
			end
			J.made = h
			got_aircraft(h, aircraft_def(W.model(h)) or first)
			if after then after(h) end
		end, spot.guard))
	end

	local function stand_key(def) return J.c.start.id .. ":" .. def.kind end

	-- pass 2 is less fussy about the ground. again: how often the field was still loading.
	look_for_stand = function(pass, again)
		local me = W.player()
		local x, y, z = W.pos(me)
		if not x then return end
		local def = D.aircraft[J.c.aircraft[1]]
		-- the airfield you are at. A new aircraft in the middle of a job can come anywhere.
		local field = J.c.start_kind == "field" and J.c.start or {}
		if J.resume or J.moved then
			field = {}
			for _, f in ipairs(D.fields) do if Guide.inside(f, x, y, 150) then field = f break end end
		end
		local s = (store.stands or {})[stand_key(def)]
		local open = false
		-- one saved by an older version, off the airfield
		if s and not Guide.inside(field, s.x, s.y, Guide.margin(field)) then s = nil end
		-- the one you came in with is in the way of the next: it goes, unless somebody sits in it
		for _, h in ipairs(J.spent or {}) do
			local vx, vy = W.pos(h)
			if vx and d2(vx, vy, x, y) < 450 and h ~= W.vehicle_of(me) and not W.driver(h) then
				vise.log("flight_deck: clearing away the last aircraft")
				W.own(h)
				W.delete(h, "vehicle")
			end
		end
		J.spent = nil
		-- spots from before 0.8.1 were not lined up with anything: those are looked for again
		for _, a in ipairs(store.avoid or {}) do if s and d2(a.x, a.y, s.x, s.y) < 12 then s = nil end end
		if s and s.aimed and d2(x, y, s.x, s.y) < 110 and W.flat(s.x, s.y, s.z + 60, def.size, 1.2) then
			W.clear_parked(s.x, s.y, s.z, def.size + 4)
			local around, complete = W.near(s.x, s.y, s.z, def.size + 4, 2)
			open = complete and #around == 0 and W.open_space(s.x, s.y, s.z, def.size) and d2(x, y, s.x, s.y) > def.size + 3
				and (def.run == 0 or W.run(s.x, s.y, s.z, s.h, def.run, math.min(def.size, 12)) >= def.run * 0.45)
		end
		if open and def.run == 0 then
			J.search = nil
			bring(s, nil)
			return
		end
		J.search = W.find_stand({ x = x, y = y, z = W.ground(x, y, z + 2) or z, size = def.size, run = def.run, reach = 270, hint = field.hint,
			mid = Guide.mid(field), heads = pass ~= 2 and Guide.heads(field, def) or nil, lineup = Guide.lineup(field, x, y, def, rnd), places = Guide.places(field, x, y, def),
			inside = field.runways and function(px, py) return Guide.inside(field, px, py, Guide.margin(field)) end or nil, look = W.heading(W.vehicle_of(me) or me), mine = W.vehicle_of(me), band = 14, tol = pass == 2 and 1.5 or nil, first = open and s or nil, avoid = store.avoid })
		J.search_time = (pass or again) and J.search_time or 0
		J.search_def, J.search_pass, J.search_again, J.search_at = def, pass or 1, again or 0, { x = x, y = y }
	end

	local ride_start
	realign = function(reason)
		J.bar, J.runway, J.marker = nil, nil, nil
		go("travel")
		if reason then
			host.note(reason)
			vise.log("flight_deck: runway " .. reason)
		end
	end

	local function use_spot(spot)
		J.force, J.aiming, J.marker = nil, nil, nil
		vise.log(string.format("flight_deck: runway %s x=%.1f y=%.1f z=%.1f heading=%.4f rad", J.c.start.id, spot.x, spot.y, spot.z, spot.h))
		if J.c.mode == "passenger" then ride_start(spot) return end
		go("stage")
		host.unblip("goal")
		bring(spot)
	end
	-- A spot the check did not like can still be used, from the same place and facing the same way.
	local function insisting(aim)
		local f = J.force
		if f and d2(aim.x, aim.y, f.x, f.y) < 8 and math.cos(aim.h - f.h) > 0.98 then return f.spot end
		return nil
	end

	local function check_runway()
		local me = W.player()
		local aim, why = Runway.aim(me, J.c.start)
		if not aim then return false, why end
		local anyway = insisting(aim)
		if anyway then
			if not anyway.guard() then J.force = nil return false, "A vehicle is in the way. Move along the runway." end
			vise.log("flight_deck: runway used at the pilot's request")
			use_spot(anyway)
			return true
		end
		J.force, J.aimed = nil, { x = aim.x, y = aim.y, h = aim.h }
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
		W.clear_parked(px, py, gz or z, def.size + 4)
		local around, complete = W.near(px, py, gz or z, def.size + 4, 2)
		if not gz or not complete or #around > 0 or not W.open_space(px, py, gz, def.size) then return false, "Not enough flat, open ground in front of you for a " .. def.label .. "." end
		J.search = nil
		bring({ x = px, y = py, z = gz, h = h }, stand_key(def))
		return true
	end

	local function stage_tick(dt)
		if J.spawning then J.line = "Your aircraft is on its way" return end
		if not J.runway and own_ride(W.player()) then return end
		if J.runway then
			local done, reason = J.runway.step()
			if not done then
				J.bar = { J.runway.progress, "Takeoff path" }
				J.line = J.runway.busy and "Waiting for traffic to move" or "Checking runway clearance"
				return
			end
			local scan = J.runway
			local spot, aimed = scan.best, J.aimed
			if scan.unloaded then vise.log(string.format("flight_deck: runway ground not loaded past %d m, %s", scan.unloaded, spot and "accepted" or "refused")) end
			if scan.fallback then reason = reason .. " Realign, or hold again to use it anyway." end
			realign(reason)
			if spot then
				if scan.traffic then host.note("Aircraft ahead. Let it clear before you roll.")
				elseif scan.short then host.note("Short strip: about " .. scan.short .. " m. Use full power.") end
				use_spot(spot)
			elseif scan.fallback then
				J.force = { x = aimed.x, y = aimed.y, h = aimed.h, spot = scan.fallback }
			end
			return
		end
		local s = J.search
		if s then
			J.line = "Finding a clear spot on the field"
			if J.search_wait then
				-- the airfield is still coming in, for instance after a fast arrival
				J.search_wait = J.search_wait - dt
				J.line = "Waiting for the airfield to load"
				W.load_ground(J.search_at.x, J.search_at.y, J.c.start.z)
				if J.search_wait > 0 then return end
				J.search_wait = nil
				look_for_stand(J.search_pass, J.search_again)
				return
			end
			J.bar = { s.progress, "Checking the field" }
			-- long enough: the best one so far will do
			if J.search_time > 15 and s.spare then
				s.hurry = true
				if s.phase == "patch" then s.i = #s.cands end
			end
			if s.done then
				J.search, J.bar = nil, nil
				local b, def = s.best, J.search_def
				local tight = b and not b.on_runway and b.run < def.run * 0.45
				if b and b.on_runway and b.on_runway < def.run * 0.7 then host.note("Short strip: about " .. host.dist(b.on_runway) .. ". Use full power and all of it.") end
				if b and (not tight or J.search_pass == 2 and s.swept > 0 and b.run >= 20) then
					if tight then host.note("Tight spot. Taxi to the runway before you take off.") end
					vise.log(string.format("flight_deck: spot found in %.1f s, %.0f m clear, pass %d, %d swept", J.search_time, b.run, J.search_pass, s.swept))
					bring(b, not J.moved and stand_key(def) or nil)
				elseif s.unloaded > #s.cands * 0.4 and J.search_again < 3 then
					J.search, J.search_wait, J.search_again = s, 2, J.search_again + 1
				elseif J.search_pass == 1 then look_for_stand(2, J.search_again)
				else
					J.stage_hint = true
					host.objective("No clear strip close by. Move nearer the **runway**, then search again.")
				end
			end
			return
		end
		J.line = D.aircraft[J.c.aircraft[1]].kind == "heli" and "Go to open ground, away from walls" or "Go to the runway and look along it"
		-- moved on: try again without being asked
		local mx, my = W.pos(W.player())
		if mx and J.search_at and d2(mx, my, J.search_at.x, J.search_at.y) > 45 and W.speed(W.vehicle_of(W.player()) or W.player()) < 3 then
			no_ask()
			J.stage_hint = nil
			look_for_stand()
			return
		end
		if not J.action then J.ask("Search again from here", function() J.stage_hint = nil look_for_stand() end) end
	end

	-- Rooftops --------------------------------------------------------------------
	-- A helicopter already standing on the roof, with nobody at the controls.
	local function parked_heli(roof)
		local best, def, bd = nil, nil, 1e9
		for _, v in ipairs((W.near(roof.x, roof.y, roof.z, 45, 2))) do
			local x, y, z = W.pos(v)
			local a = x and math.abs(z - roof.z) < 15 and aircraft_def(W.model(v)) or nil
			-- only the kind this contract is flown in: anything else makes room for it
			local wanted = false
			for _, k in ipairs(J.c.aircraft) do if D.aircraft[k] == a then wanted = true end end
			if a and wanted and not W.driver(v) and W.driveable(v) and W.body_health(v) > 0.9 then
				local d = d2(x, y, roof.x, roof.y)
				if d < bd then best, def, bd = v, a, d end
			end
		end
		return best, def
	end
	-- The roof is no use: carry on from the nearest other one instead of ending the contract.
	local function other_roof()
		local c, old = J.c, J.c.start
		local last = c.legs[#c.legs].place
		J.moves = (J.moves or 0) + 1
		local new = J.moves <= 2 and R.nearest(D.roofs, old.x, old.y, 1, function(f)
			return f.id ~= old.id and f.id ~= last and not (store.bad or {})[f.id]
		end)[1]
		if not new then J.fail("No room for a helicopter on " .. old.name .. ". Fly one there yourself, or pick another job.", true) return end
		c.start = new
		c.title = new.name .. " to " .. c.legs[#c.legs].name
		vise.log("flight_deck: no room on " .. old.id .. ", moved to " .. new.id)
		goal(new.x, new.y, new.z, new.name, true)
		go("travel")
		host.note("No room on that roof. Pickup moved to " .. new.name .. ".")
	end
	-- Search passes: a proper pad first, then smaller and rougher ones. { patch size, tolerance, clear space around }
	-- The last one doesn't look for obstacles at all: whatever is picked is tried out behind the black screen anyway.
	local PASSES = { { nil, 0.6, nil }, { 6, 1.0, nil }, { 4, 1.5, 7 }, { 4, 1.5, 0 } }
	local ROOF_BAND = 14 -- metres below the surveyed height: further down is a ledge, not the roof
	-- Already up there, however they got there. The surveyed height can be a floor or ten off the pad itself, so it is
	-- anything in the upper half of the building.
	local function on_roof(x, y, z, roof)
		if not x or not z or d2(x, y, roof.x, roof.y) > 75 then return false end
		if math.abs(z - roof.z) < 15 then return true end
		local _, _, street = W.road(roof.x, roof.y, 5)
		if not street or street > roof.z - 15 then street = 5 end
		return z > street + (roof.z - street) * 0.5
	end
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
			-- well above it: a helicopter made where somebody is standing would land on them
			W.place(me, roof.x, roof.y, roof.z + 28)
			-- Where to look, in order: where you were standing if that was up here, the spot that worked last time, the roof.
			local r = { t = 0, avoid = {}, bad = 0, tries = {}, at = 0 }
			for _, a in ipairs(store.avoid or {}) do if d2(a.x, a.y, roof.x, roof.y) < 90 then table.insert(r.avoid, a) end end
			local saved = (store.stands or {})[roof.id .. ":heli"]
			if saved and roof.z - saved.z > ROOF_BAND then saved = nil end
			-- Easy going comes last everywhere: a real pad across the roof beats a ledge right beside you.
			local up = on_roof(ox, oy, oz, roof)
			if roof.pad then table.insert(r.tries, { from = roof.pad, p = PASSES[2], reach = 8, grid = 4, band = 4, above = 4 }) end
			if saved then table.insert(r.tries, { from = saved, p = PASSES[2], reach = 8, grid = 4, band = 4, above = 4 }) end
			for n, p in ipairs(PASSES) do
				if up then table.insert(r.tries, { from = { x = ox, y = oy, z = oz }, p = p, reach = n == 4 and 4 or 24, grid = 4, band = 5, above = 5 }) end
				table.insert(r.tries, { from = roof, p = p, reach = 52, grid = n > 2 and 4 or 5, band = ROOF_BAND, above = 32 })
			end
			J.roof = r
			local def = D.aircraft[c.aircraft[1]]
			local function out(ok)
				free_player(not ok)
				J.roof = nil
				if ok then
					-- the clients are up there before the lights come on
					local t = 0
					J.roof = { tick = function(dt)
						t = t + dt
						if not Party.tick(J, dt) and t < 3.5 then return end
						J.roof = nil
						-- something else (another mod's teleport) may have taken you away meanwhile
						local x, y, z = W.pos(me)
						if r.stand and x and W.player() == me and not W.vehicle_of(me) and (d2(x, y, r.stand.x, r.stand.y) > 12 or math.abs(z - r.stand.z) > 6) then
							vise.log("flight_deck: you were moved off the roof, back up")
							W.place(me, r.stand.x, r.stand.y, r.stand.z)
						end
						J.show()
					end }
					return
				end
				J.show()
				store.bad = store.bad or {}
				store.bad[roof.id] = true
				host.save()
				other_roof()
			end
			-- Stand the pilot, and the partner, next to the helicopter.
			local function beside(h, b, size)
				if W.player() ~= me then J.fail("Player changed.", true) return end
				local placed, second = false, nil
				for i = 0, 11 do
					local a = i * math.pi / 6
					local px, py = b.x + math.cos(a) * (size + 2), b.y + math.sin(a) * (size + 2)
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
				-- a small pad: right beside the doors
				for _, sd in ipairs({ 4, -4 }) do
					local a = W.heading(h)
					local px, py = b.x + math.cos(a) * sd, b.y + math.sin(a) * sd
					local gz = W.ground(px, py, b.z + 3)
					if gz and math.abs(gz - b.z) < 0.8 then
						if not placed then
							W.place(me, px, py, gz + 1.05)
							W.face(me, math.atan2(-(b.x - px), b.y - py))
							placed = true
						elseif mate and not second then second = { x = px, y = py, z = gz + 1.05 } end
					end
				end
				if not placed then W.seat(me, h, -1)
				else
					local x, y, z = W.pos(me)
					if x then r.stand = { x = x, y = y, z = z } end
				end
				J.crew.lift(mate, h, second)
				out(true)
			end
			r.tick = function(dt)
				r.t = r.t + dt
				W.load_ground(roof.x, roof.y, roof.z)
				local hx, hy, hz = W.pos(me)
				if hx and W.player() == me and (d2(hx, hy, roof.x, roof.y) > 8 or math.abs(hz - roof.z - 28) > 8) then
					W.place(me, roof.x, roof.y, roof.z + 28)
					W.freeze(me, true)
				end
				-- A helicopter was brought in: only show it once it stands well and stays in one piece.
				local n = r.trying
				if n then
					if J.spawning or not J.ac then return end
					n.t = n.t + dt
					local bad = not W.valid(J.ac) or W.dead(J.ac) or not W.driveable(J.ac)
					if not bad and J.settle then return end
					if not bad then
						n.still = (n.still or 0) + dt
						local x, y, z = W.pos(J.ac)
						if not x or z - n.b.z > 2.7 or z < n.b.z - 1 or d2(x, y, n.b.x, n.b.y) > 4 or W.body_health(J.ac) < 0.9 then bad = true
						elseif n.still < 1.5 then return end
					end
					r.trying = nil
					if not bad then
						store.stands = store.stands or {}
						store.stands[roof.id .. ":heli"] = { x = n.b.x, y = n.b.y, z = n.b.z, h = 0, aimed = true }
						host.save()
						Party.begin(J)
						beside(J.ac, n.b, def.size)
						return
					end
					local _, _, z = W.pos(J.ac)
					vise.log(string.format("flight_deck: bad spot on %s, %.1f m above it, trying another", roof.id, z and z - n.b.z or -99))
					table.insert(r.avoid, n.b)
					if n.pad then r.at = r.at + 1 end -- it took no search, so there is none to do again
					r.bad = r.bad + 1
					J.settle = nil
					host.unblip("ac")
					W.delete(J.ac, "vehicle")
					J.ac, J.def = nil, nil
					r.lost = true
				end
				if r.lost then
					-- the same search again, without the spots that went wrong
					r.lost, r.find, r.at = nil, nil, math.max(0, r.at - 1)
					go("roof")
					J.line = "Going up"
					if r.bad >= 5 then out(false) end
					return
				end
				if J.spawning or r.t < 1.5 then return end
				if not r.looked then
					r.looked = true
					local v, d = parked_heli(roof)
					if v then
						local x, y, z = W.pos(v)
						vise.log("flight_deck: using the " .. d.label .. " already on " .. roof.id)
						W.own(v)
						got_aircraft(v, d)
						beside(v, { x = x, y = y, z = W.ground(x, y, z + 1) or z - 1 }, d.size)
						return
					end
				end
				-- Whatever is parked up here makes room, before the search and again when it still ran into something.
				if r.busy ~= false and (r.sweeps or 0) < 4 then
					r.busy, r.sweeps = false, (r.sweeps or 0) + 1
					local n = W.clear_parked(roof.x, roof.y, roof.z, 60, true, 18)
					if n > 0 then
						vise.log("flight_deck: " .. n .. " parked out of the way on " .. roof.id)
						r.rest = 0.3
					end
				end
				if r.rest then
					r.rest = r.rest - dt
					if r.rest > 0 then return end
					r.rest = nil
				end
				-- The real pad, wherever it is on the roof, before anything that is only level.
				if not r.padded then
					local _, _, street = W.road(roof.x, roof.y, 5)
					if not street or street > roof.z - 15 then street = 5 end
					r.slab = r.slab or W.find_pad({ x = roof.x, y = roof.y, top = roof.z + 60, floor = street + (roof.z - street) * 0.5, reach = 50, avoid = r.avoid })
					if not r.slab.step(150) then return end
					local b, missing, all = r.slab.best, r.slab.missing, r.slab.n
					r.slab = nil
					if not b and missing > all * 0.3 and (r.waits or 0) < 4 then
						r.waits, r.rest = (r.waits or 0) + 1, 0.6 -- the roof is still loading
						return
					end
					r.padded = true
					if b then
						vise.log(string.format("flight_deck: the pad on %s is at %.1f, %.1f, %.1f, %.0f m wide, %.1f s", roof.id, b.x, b.y, b.z, b.wide * 2, r.t))
						W.clear_parked(b.x, b.y, b.z, b.wide + 12, true)
						r.trying = { b = b, t = 0, pad = true }
						bring(b, nil)
					else vise.log(string.format("flight_deck: no raised pad on %s, %d of %d not loaded", roof.id, missing, all)) end
					return
				end
				if not r.find then
					r.at = r.at + 1
					local n = r.tries[r.at]
					if not n then out(false) return end
					r.find = W.find_stand({ x = n.from.x, y = n.from.y, z = n.from.z, size = n.p[1] or def.size, run = 0, reach = n.reach, grid = n.grid, top = 60,
						band = n.band, above = n.above, tol = n.p[2], wide = n.p[3] or def.size, avoid = r.avoid })
				elseif r.find.step(40) then
					local f, b = r.find, r.find.best
					r.find = nil
					if not b then
						vise.log(string.format("flight_deck: roof search %d on %s: %d uneven, %d wrong height, %d vehicle, %d blocked, %d not loaded",
							r.at, roof.id, f.why.uneven, f.why.height, f.why.vehicle, f.why.blocked, f.unloaded))
						if f.why.vehicle > 0 and r.sweeps < 4 then
							r.busy = true
							if W.clear_parked(roof.x, roof.y, roof.z, 60, true, 18) > 0 then r.at, r.rest = r.at - 1, 0.3 end
						end
						return
					end
					vise.log("flight_deck: roof search " .. r.at .. " on " .. roof.id .. string.format(" found a spot at %.1f, %.1f, %.1f in %.1f s", b.x, b.y, b.z, r.t))
					W.clear_parked(b.x, b.y, b.z, def.size + 10, true)
					r.trying = { b = b, t = 0 }
					bring(b, nil)
				end
			end
		end)
	end

	J.roof_up = roof_up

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

	local function ride_prepare(dt)
		local r = J.ride
		if r.wheel then
			local ok = r.wheel.step(dt)
			if ok then
				r.wheel = nil
				Departure.begin(J, ride_launch)
				J.departure.skip = r.skip
			elseif ok == false then J.fail("The pilot could not board.", true) end
			return
		end
		if J.t > 50 then J.fail("Gate timed out.", true) return end
		local spot = r.spot
		if not spot then return end
		r.spot = nil
		local function spawn(keys, last)
			table.insert(J.pending, W.spawn("vehicle", hashes(keys), spot.x, spot.y, spot.z + (last and 2 or D.aircraft[keys[1]].lift or 5.5), spot.h, function(v)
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
				J.settle = { down = W.set_down(v, spot.z), hold = true }
				table.insert(J.pending, W.spawn("ped", D.people.pilot, spot.x + J.def.size * 0.65, spot.y, spot.z + 1, 0, function(p)
					if J.ride ~= r then W.delete(p, "ped") return end
					r.pilot = p
					if not W.valid(p) then J.fail("The pilot could not board.", true) return end
					W.calm(p)
					r.wheel = W.take_wheel(p, v)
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
		if D.aircraft[c.aircraft[1]].big and set.jumbo ~= "any" then
			c.aircraft = set.jumbo == "small" and { "jet2", "jet" } or { "jet", "jet2" }
		end
		vise.log("flight_deck: accept " .. c.mode .. (c.escort and " " .. c.escort or "") .. " from " .. c.start.id)
		J.c, J.pending, J.guests, J.T = c, {}, {}, {}
		J.lead = me
		do -- where the drive began
			local fx, fy = W.pos(W.vehicle_of(me) or me)
			J.from = fx and { x = fx, y = fy } or nil
		end
		J.pay, J.leg_i, J.slow, J.story_in, J.read_lost, J.absent = set.pay, nil, 0, 0, 0, 0
		J.line, J.dist, J.skip_lock = nil, nil, false
		J.law_wait, J.force, J.moves, J.promise, J.back = 0, nil, 0, nil, nil
		J.search, J.search_wait, J.search_at, J.redo, J.resume, J.moved = nil, nil, nil, 0, nil, nil
		J.no_power, J.flameouts, J.engine_look, J.broken = nil, 0, 0, 0
		J.warned, J.busted, J.event, J.rough, J.flash, J.bar, J.heat, J.score = nil, nil, nil, nil, nil, nil, 0, { comfort = 100, bonus = {} }
		J.spawning, J.airtime, J.gone = false, 0, 0
		Situations.plan(J, set.situations, rnd)
		if own_ride(me) then return true end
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
		if own_ride(me) then return end
		local c, s = J.c, J.c.start
		local x, y = W.pos(me)
		if not x then return end
		J.dist = d2(x, y, s.x, s.y)
		J.line = "Go to " .. s.name
		if D.aircraft[c.aircraft[1]].big then
			J.aiming, J.marker = nil, nil
			if J.dist >= s.r then no_ask() return end
			local a, why = Runway.aim(me, s)
			J.dist = nil
			if not a then J.line = why no_ask() return end
			J.line = "At runway start, face down strip"
			J.aiming = true
			J.mark(a.x + a.dx*200, a.y + a.dy*200, a.z+2, "Takeoff direction")
			local label = insisting(a) and "Use this spot anyway" or c.ticket and ("Line up and board $" .. c.ticket) or "Line up jet"
			if not J.action or J.action.label ~= label then
				J.ask(label, function()
					local ok, reason = check_runway()
					if not ok then host.note(reason) end
				end)
			end
			return
		end
		local near = J.dist < (c.start_kind == "roof" and 75 or s.meet)
		if not near then no_ask() return end
		if c.start_kind == "roof" then
			-- looked at a few times a second, not every frame
			if not J.up_at or J.t - J.up_at > 0.4 or J.t < J.up_at then
				local _, _, z = W.pos(me)
				J.up_at, J.up = J.t, on_roof(x, y, z, s)
			end
			local up = J.up
			J.line = up and "Get in a helicopter, or call one" or "Take the elevator to the roof"
			local label = up and "Call a helicopter" or "Elevator to the roof"
			if W.vehicle_of(me) then J.line = "Get out and take the elevator" no_ask()
			elseif not J.action or J.action.label ~= label then J.ask(label, roof_up) end
		else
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

	-- Across the apron without the walk.
	local function ride_over()
		local me, v = W.player(), J.ac
		local ox, oy, oz = W.pos(me)
		if not ox or not W.valid(v) then return end
		local mate = J.crew.near()
		J.cut(function()
			if W.player() ~= me or J.ac ~= v or not W.valid(v) then J.show() return end
			local x, y, z, h = Scenes.place(v, J.def.size, 3, -1, 0, J.def.big)
			if not x then
				local ax, ay, az = W.pos(v)
				local a = W.heading(v)
				local off = J.def.size * 0.6 + 3
				x, y, h = ax - math.cos(a) * off, ay - math.sin(a) * off, a - math.pi / 2
				z = W.ground(x, y, az + 3) or az - 1
			end
			hold_player(me, ox, oy, oz)
			W.place(me, x, y, z + 1.05)
			W.face(me, h)
			J.crew.lift(mate, v, { x = x + 1.4, y = y + 1.4, z = z + 1.05 })
			local t = 0
			J.roof = { tick = function(dt)
				t = t + dt
				W.load_ground(x, y, z)
				if t < 0.8 then return end
				free_player(false)
				J.roof = nil
				J.show()
			end }
		end)
	end
	local function board_tick(me, dt)
		if own_ride(me) then return end
		Party.tick(J, dt)
		if not W.valid(J.ac) or not W.driveable(J.ac) then
			-- Broken before you ever touched it: that is the mod's problem, not yours. Another one, somewhere else.
			if J.t < 15 and (J.redo or 0) < 2 and not J.def.big then
				J.redo = (J.redo or 0) + 1
				vise.log("flight_deck: aircraft lost while waiting, bringing another")
				if store.stands then store.stands[stand_key(J.def)] = nil end
				Party.stop(J)
				host.unblip("ac")
				W.release(J.ac)
				J.ac, J.def, J.settle, J.marker = nil, nil, nil, nil
				if J.c.start_kind == "roof" then other_roof()
				else
					go("stage")
					host.note("That aircraft was damaged. Another one is coming.")
					look_for_stand()
				end
				return
			end
			J.fail("Your aircraft was wrecked before take-off.")
			return
		end
		if W.vehicle_of(me) == J.ac and W.driver(J.ac) == me then
			no_ask()
			if J.resume then resume_flight() return end
			if J.moved then
				-- brought to you somewhere else: the pickup comes first
				J.moved = nil
				local s = J.c.start
				local px, py, pz = W.pos(J.ac)
				if px and (d2(px, py, s.x, s.y) > (s.r or 45) or J.c.start_kind == "roof" and math.abs(pz - s.z) > 15) then
					table.insert(J.c.legs, 1, { t = "land", name = s.name, x = s.x, y = s.y, z = s.z, r = s.r or 45, place = s.id, initial = true, act = J.c.pax > 0 and "board" or "load" })
					start_flight()
					return
				end
			end
			Departure.begin(J, start_flight)
			return
		end
		local x, y, z = W.pos(me)
		local ax, ay, az = W.pos(J.ac)
		if not x or not ax then return end
		J.dist = d2(x, y, ax, ay)
		J.mark(ax, ay, az + 4, called(J.def))
		J.line = "Get in the " .. called(J.def)
		if J.settle then
			J.line = "Your " .. called(J.def) .. " is being set down"
			no_ask()
			return
		end
		if J.dist < J.def.size + 14 and not W.vehicle_of(me) then
			if not J.action or J.action.label ~= "Take the controls" then J.ask("Take the controls", take_controls) end
		elseif J.dist > 45 and not W.vehicle_of(me) then
			local far = J.dist > 700
			local label = far and "Bring one here instead" or "Get a ride to it"
			if not J.action or J.action.label ~= label then J.ask(label, far and replace_aircraft or ride_over) end
		else
			no_ask()
		end
	end

	-- A passenger at the controls: back to a seat with them, and you get yours. True while it is being sorted out.
	local function win_back(me, dt)
		local thief = W.driver(J.ac)
		local b = J.back
		local guest = false
		for _, g in ipairs(J.guests or {}) do if g.ped == thief then guest = true end end
		if not b then
			if not guest then return false end
			b = { t = 0, wait = 0 }
			J.back = b
			vise.log("flight_deck: a passenger took the controls, putting you back")
			J.say("Dispatch", "Hey! Hands off the controls!")
		end
		b.t, b.wait = b.t + dt, b.wait - dt
		J.line = "Taking the controls back"
		if b.t > 6 or thief and not guest then J.back = nil return false end
		if b.wait > 0 then return true end
		b.wait = 0.3
		if thief then
			local seat
			for i = 0, W.seats(J.ac) - 1 do if W.seat_free(J.ac, i) then seat = i break end end
			if seat then W.seat(thief, J.ac, seat)
			else
				for i = #J.guests, 1, -1 do if J.guests[i].ped == thief then table.remove(J.guests, i) end end
				W.delete(thief, "ped")
			end
		else W.seat(me, J.ac, -1) end
		return true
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
		Crowd.tick(J, dt)
		if J.dog and J.phase == "fly" then Dog.frame(J, dt) end
		if J.dog or J.strike then
			Fx.frame(W.game_time(dt))
			-- what the pilot has selected decides what the fire button does
			J.weapon_look = (J.weapon_look or 0) - dt
			if J.weapon_look <= 0 then J.weapon_look, J.weapon = 0.15, W.weapon(W.player()) end
		end
		if J.action and (J.phase == "fly" or J.phase == "ride" or J.phase == "service") then W.no_wheel() end
		if J.phase == "fly" or J.phase == "ride" then W.hold_weather(dt, J.T.z) end
		if J.phase == "idle" then return end
		J.t = (J.t or 0) + dt
		trace(J.phase .. (J.phase == "fly" and J.leg and " leg " .. J.leg_i .. " " .. J.leg.t or ""))
		if not held then J.skip_lock = false end
		if J.phase == "board" and J.t > 180 then J.fail("Boarding gate closed.", true) return end
		if (J.phase == "roof" or J.phase == "stage") and J.t > (J.resume and 420 or 120) then J.fail("Aircraft preparation timed out.", true) return end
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
				if a.own and host.trigger and host.trigger(a.near) then a.held = 1
				elseif held and not J.skip_lock then a.held = a.held + dt else a.held = 0 end
				if a.held >= (a.own and 0.25 or 0.6) then
					no_ask()
					J.skip_lock = true
					a.fn()
					if J.phase == "idle" then return end
				end
			end
		end
		-- fuel switched off: the tank of your job's aircraft is topped up now and then
		if set.fuel == false and J.ac and (J.phase == "fly" or J.phase == "load" or J.phase == "service") then
			J.top_up = (J.top_up or 0) - dt
			if J.top_up <= 0 then
				J.top_up = 5
				if W.valid(J.ac) then W.refuel(J.ac) end
			end
		end
		-- looking for a place to park goes on every frame, or it takes ages on a field with a lot standing around
		if J.phase == "stage" and J.search and not J.search_wait and not J.runway and not J.spawning then
			J.search_time = J.search_time + dt
			if not J.search.done then J.search.step(3) end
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
			local story = W.in_story()
			if story or W.switching() then
				J.fail(story and "A story mission started." or "Character switch.", true)
				return
			end
		end
		if J.settle then
			local s = J.settle
			-- once the pilot has the controls it is theirs, unless it is a jet they ride in
			if J.phase == "fly" or J.phase == "ride" or (s.down.t > 1 and not s.hold and W.driver(s.down.v) == me) then J.settle = nil
			elseif s.down.step(dt) then
				J.settle = nil
				if s.hold and W.valid(s.down.v) then W.freeze(s.down.v, true) end
				if s.armed and W.valid(s.down.v) then vise.log("flight_deck: military kit fitted, weapons " .. (W.has_weapons(s.down.v) and "yes" or "no")) end
			end
		end
		if J.roof and J.roof.tick then J.roof.tick(dt) return end
		local p = J.phase
		if p == "travel" then travel_tick(me) return
		elseif p == "stage" then stage_tick(dt) return
		elseif p == "board" then board_tick(me, dt) return
		elseif p == "depart" then if not J.on_black then ride_prepare(dt) end return
		elseif p == "ride" then ride_tick(dt, me) return
		elseif p == "load" then Departure.tick(J, dt, me) return
		elseif p ~= "fly" and p ~= "service" then return end
		if not W.valid(J.ac) then J.fail("Your aircraft is gone.") return end
		if W.dead(J.ac) then J.fail("You wrecked the aircraft.") return end
		local powerless = p == "fly" and restart(dt)
		if not W.driveable(J.ac) and not W.in_air(J.ac) then
			-- down, and it will not start again
			J.broken = (J.broken or 0) + dt
			if J.broken > 2 then J.fail("You wrecked the aircraft.") return end
		else J.broken = 0 end
		if not W.read(J.ac, J.T, dt) then
			J.read_lost = J.read_lost + dt
			if J.read_lost > 5 then J.fail("Lost aircraft position.", true) end
			return
		end
		J.read_lost = 0
		if W.driver(J.ac) ~= me and win_back(me, dt) then return end
		if W.vehicle_of(me) ~= J.ac then
			-- Up and about in the cabin while it flies is not leaving it.
			local mx, my, mz = W.pos(me)
			if J.T.air and mx and d2(mx, my, J.T.x, J.T.y) < J.def.size + 4 and math.abs(mz - J.T.z) < 9 then
				J.line = W.driver(J.ac) and "You're in the cabin" or "Nobody is flying. Take the controls!"
				return
			end
			J.gone = J.gone + dt
			J.line = "Get back to the aircraft (" .. math.max(0, math.ceil(45 - J.gone)) .. ")"
			if J.gone > 45 then J.fail("You abandoned the aircraft.") return end
			if not J.T.air and not J.action then
				local x, y = W.pos(me)
				if x and d2(x, y, J.T.x, J.T.y) < J.def.size + 14 then J.ask("Take the controls", take_controls) end
			end
			-- too far to walk back to: no need to sit out the countdown
			local fx, fy = W.pos(me)
			local away = fx and d2(fx, fy, J.T.x, J.T.y) or 0
			if away > J.def.size + 40 and p == "fly" then
				local label = J.def.big and "Start again with a new jet" or "Bring me a new aircraft"
				if not J.action or J.action.label ~= label then J.ask(label, replace_aircraft) end
			elseif J.action and J.action.label ~= "Take the controls" then no_ask()
			end
			return
		end
		J.back = nil
		if J.gone > 0 then J.gone = 0 no_ask() end
		if p == "service" then J.service_elapsed = J.service_elapsed + dt service_tick()
		else
			fly_tick(dt)
			if powerless and J.phase == "fly" then J.line = "Engine out. Nose down, restarting" end
		end
	end

	-- What the HUD shows.
	function J.view()
		if J.phase == "idle" or not J.c then return nil end
		local c, v = J.c, {}
		local yard = J.strike and J.phase == "fly" and J.leg.t == "strike"
		if yard and Strike.radar(J) then v.guide = Strike.radar(J)
		elseif set.guide or J.dog and not yard then v.guide = not yard and J.dog and J.leg and J.leg.t ~= "land" and Dog.radar(J) or set.guide and Guide.view(J) or nil end
		v.title = c.title
		if J.departure and J.departure.step == "brief" then v.brief = J.departure.brief end
		v.line = J.flash and J.flash[1] or J.line
		v.dist = (J.phase == "fly" or J.phase == "travel" or J.phase == "ride" or J.phase == "board") and J.dist or nil
		v.fly = J.phase == "fly" or J.phase == "ride"
		if J.dog and J.leg and J.leg.t == "sky" then v.dist = nil end
		if J.blind and v.fly then v.fly, v.dist = false, nil end
		v.leg = J.phase == "fly" and #c.legs > 1 and (J.leg_i .. "/" .. #c.legs) or nil
		if J.bar then v.bar = { J.bar[1], J.bar[2] }
		elseif J.phase == "fly" then
			if yard then v.bar = { math.max(0, J.strike.hull), "Aircraft", warn = J.strike.hull < 0.4 or J.strike.hit > 0 or J.strike.sam ~= nil }
			elseif J.dog and J.leg.t == "sky" then v.bar = { math.max(0, J.dog.hull), "Jet", warn = J.dog.hull < 0.4 or J.dog.hit > 0 }
			elseif J.escort and J.escort.state == "run" then v.bar = { math.max(0, J.escort.hull), J.leg.name, warn = J.escort.hull < 0.4 }
			elseif J.leg.low then v.bar = { math.min(1, J.heat), "Radar", warn = J.heat > 0.5 }
			elseif R.comfort(c) > 0 then v.bar = { J.score.comfort / 100, c.mode == "cargo" and "Load condition" or "Comfort", warn = J.score.comfort < 55 } end
		end
		return v
	end

	J.finish_for_test = finish
	return J
end
