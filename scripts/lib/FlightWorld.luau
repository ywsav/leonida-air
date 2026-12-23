--!nonstrict
-- Copyright (c) 2026 ywsav. All rights reserved. Not open source, do not reuse or re-upload: see LICENSE.txt.
-- Leonida Air: every call into the game goes through here. Call only on the script tick.
-- Handles and output buffers use the VISE 0.9.5 ABI for 1.0.2.1.
local W = {}
local N = vise.native
local NONE = string.rep("\0", 16)
W.NONE = NONE

-- Calls ---------------------------------------------------------------------------
-- W.call returns the native's results, or nothing when it failed. A native that keeps failing is switched off.
local faults = {}
W.faults = faults
local function settle(name, ok, ...)
	if ok then return ... end
	local n = (faults[name] or 0) + 1
	faults[name] = n
	if n == 1 or n == 4 then
		vise.log("flight_deck: " .. name .. (n == 4 and " switched off: " or " failed: ") .. tostring((...)))
	end
	return nil
end
function W.call(name, sig, ...)
	if (faults[name] or 0) >= 4 then return nil end
	return settle(name, pcall(N.call, name, sig, ...))
end
local call = W.call

function W.ready() return N.available() end

-- Entities ------------------------------------------------------------------------
function W.valid(h)
	return type(h) == "string" and #h == 16 and N.handle_valid(h) and call("ENTITY::DOES_ENTITY_EXIST", "h->b", h) == true
end
function W.player()
	local p = call("PLAYER::PLAYER_PED_ID", "->h")
	if W.valid(p) then return p end
	return nil
end
-- The other lead, while the game has them in the world.
function W.partner()
	local p = call("PLAYER::_GET_PARTNER_PED", "->h")
	if W.valid(p) and p ~= W.player() then return p end
	return nil
end
function W.male(ped) return call("PED::IS_PED_MALE", "h->b", ped) ~= false end
local function finite(x) return type(x) == "number" and math.abs(x) < 1e7 end
function W.pos(h)
	if not h then return nil end
	local x, y, z = call("ENTITY::GET_ENTITY_COORDS", "h,b->v3", h, true)
	if finite(x) and finite(y) and finite(z) then return x, y, z end
	return nil
end
function W.model(h)
	local m = call("ENTITY::GET_ENTITY_MODEL", "h->u64", h)
	if type(m) == "string" then return "0x" .. string.upper(string.sub(m, 3)) end
	return nil
end
function W.speed(h) return call("ENTITY::GET_ENTITY_SPEED", "h->f32", h) or 0 end
function W.heading(h) return call("ENTITY::GET_ENTITY_HEADING", "h->f32", h) or 0 end
function W.dead(h) return call("ENTITY::IS_ENTITY_DEAD", "h->b", h) == true end
function W.ped_dead(h) return call("PED::IS_PED_DEAD_OR_DYING", "h,b->b", h, true) == true end
function W.vehicle_of(ped)
	local v = call("PED::GET_VEHICLE_PED_IS_USING", "h,b->h", ped, false)
	if W.valid(v) then return v end
	return nil
end
function W.driver(v)
	local d = call("VEHICLE::GET_DRIVER_OF_VEHICLE", "h->h", v)
	if W.valid(d) then return d end
	return nil
end
function W.kind_of(model)
	if not model then return nil end
	if call("VEHICLE::IS_THIS_MODEL_A_PLANE", "u64->b", model) == true then return "plane" end
	-- The profile and model catalogue disagree on the helicopter predicate. Use known hashes only.
	return nil
end
function W.freeze(h, on) call("ENTITY::FREEZE_ENTITY_POSITION", "h,b->", h, on) end
local safe = {} -- people kept from harm, undone when they go back to the game
function W.invincible(h, on) call("ENTITY::SET_ENTITY_INVINCIBLE", "h,b->", h, on) end
function W.place(h, x, y, z) call("ENTITY::SET_ENTITY_COORDS_NO_OFFSET", "h,v3,b,b,b,f32->", h, x, y, z, false, false, false, 0) end
function W.face(h, rad) call("ENTITY::SET_ENTITY_HEADING", "h,f32->", h, rad) end
function W.engine(v, on) call("VEHICLE::SET_VEHICLE_ENGINE_ON", "h,b,b,b->", v, on, true, false) end
function W.seat(ped, v, i)
	if not W.valid(ped) or not W.valid(v) or i < -1 or (i >= 0 and i >= W.seats(v)) or not W.seat_free(v, i) then return false end
	call("PED::SET_PED_INTO_VEHICLE", "h,h,i32->", ped, v, i)
	return true
end
function W.sitting(ped, v) return call("PED::IS_PED_SITTING_IN_VEHICLE", "h,h->b", ped, v) == true end
-- Turns a plain Buzzard into the military one. kit: which of the military kits, any number.
function W.arm(v, armed, kit)
	if not W.valid(v) or W.model(v) ~= armed.model then return false end
	call("VEHICLE::_APPLY_VEHICLE_PRESET_BY_HASH", "h,u32->", v, armed.kits[(kit or 0) % #armed.kits + 1])
	return true
end
function W.preset(v, hash) call("VEHICLE::_APPLY_VEHICLE_PRESET_BY_HASH", "h,u32->", v, hash) end
function W.has_weapons(v) return call("VEHICLE::DOES_VEHICLE_HAVE_WEAPONS", "h->b", v) == true end
-- Puts somebody at the controls. The game shows a seat change a frame or more later, so never check it on the spot:
-- step this until it says true (in control) or false (it did not work).
function W.take_wheel(ped, v)
	local s = { t = 0, again = 0 }
	function s.step(dt)
		s.t = s.t + dt
		if not W.valid(ped) or not W.valid(v) then return false end
		if W.driver(v) == ped then return true end
		if s.t > 7 then return false end
		s.again = s.again - dt
		if s.again <= 0 then
			s.again = 1.2
			W.seat(ped, v, -1)
		end
		return nil
	end
	return s
end
function W.approach(ped, v, distance, pace)
	call("TASK::TASK_GO_TO_ENTITY", "h,h,i32,f32,f32->", ped, v, pace and 9000 or 6500, distance, pace or 1.2)
end
function W.shut(v) call("VEHICLE::SET_VEHICLE_DOORS_SHUT", "h,b->", v, false) end
function W.seat_free(v, i) return call("VEHICLE::IS_VEHICLE_SEAT_FREE", "h,i32->b", v, i) == true end
function W.seats(v) return call("VEHICLE::GET_VEHICLE_MAX_NUMBER_OF_PASSENGERS", "h->i32", v) or 0 end
function W.calm(ped) call("PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS", "h,b->", ped, true) end
-- Someone on the apron for a contract: keeps calm, and running engines can't hurt them or knock them over.
function W.guest(ped)
	W.calm(ped)
	call("ENTITY::SET_ENTITY_INVINCIBLE", "h,b->", ped, true)
	call("PED::SET_PED_CAN_RAGDOLL", "h,b->", ped, false)
	safe[ped] = true
end
function W.driveable(v) return call("VEHICLE::IS_VEHICLE_DRIVEABLE", "h,b,b->b", v, false, false) == true end
function W.engine_health(v) return call("VEHICLE::GET_VEHICLE_ENGINE_HEALTH", "h->f32", v) or 1 end
function W.engine_running(v) return call("VEHICLE::GET_IS_VEHICLE_ENGINE_RUNNING", "h->b", v) ~= false end
function W.set_engine_health(v, f) call("VEHICLE::SET_VEHICLE_ENGINE_HEALTH", "h,f32->", v, f) end
function W.body_health(v) return call("VEHICLE::GET_VEHICLE_BODY_HEALTH", "h->f32", v) or 1 end
function W.in_air(v) return call("ENTITY::IS_ENTITY_IN_AIR", "h->b", v) == true end
function W.in_water(v) return call("ENTITY::IS_ENTITY_IN_WATER", "h->b", v) == true end
-- Sets a fresh vehicle on its wheels at ground height gz. The game's own "on ground" call only settles one that is already
-- at the ground, and a new one can hang where it was made, so it is pressed down until it stops sinking, and lowered by
-- hand if it will not move. Step it a few times a second; true when it is down.
-- Do not measure the model with GET_MODEL_DIMENSIONS here: on a model that was just spawned it can crash the game.
local function on_wheels(v) call("VEHICLE::SET_VEHICLE_ON_GROUND_PROPERLY", "h,b,i32,b->b", v, false, 0, false) end
function W.set_down(v, gz)
	local s = { v = v, t = 0, calm = 0 }
	call("PHYSICS::ACTIVATE_PHYSICS", "h->", v)
	function s.step(dt)
		s.t = s.t + dt
		if not W.valid(v) then return true end
		local x, y, z = W.pos(v)
		if not x then return s.t > 8 end
		if s.z and s.z - z < 0.03 then s.calm = s.calm + 1 else s.calm = 0 end
		s.z = z
		if (s.calm >= 2 or s.lowered) and W.in_air(v) and z > gz + 0.8 and s.t < 8 then
			W.place(v, x, y, z - 0.25)
			s.lowered = (s.lowered or 0) + 0.25
			return false
		end
		if s.calm >= 2 or s.t > 8 then
			on_wheels(v)
			vise.log(string.format("flight_deck: set down %.2f m above the ground in %.1f s, lowered %.2f", z - gz, s.t, s.lowered or 0))
			return true
		end
		W.push(v, 0, 0, -2)
		return false
	end
	return s
end
function W.push(v, dx, dy, dz) call("ENTITY::SET_ENTITY_VELOCITY", "h,v3->", v, dx, dy, dz) end

local function handle_buf(h)
	local b = buffer.create(16)
	buffer.writestring(b, 0, h)
	return b
end
local owned = {}
W.owned = owned
function W.own(h) owned[h] = true call("ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", h, true, true) end
-- Hands something back to the game: it stays while you look and goes when you leave.
function W.release(h)
	if not h or not owned[h] then return end
	owned[h] = nil
	if W.valid(h) then
		if safe[h] then
			call("ENTITY::SET_ENTITY_INVINCIBLE", "h,b->", h, false)
			call("PED::SET_PED_CAN_RAGDOLL", "h,b->", h, true)
		end
		safe[h] = nil
		W.freeze(h, false)
		call("ENTITY::SET_ENTITY_AS_NO_LONGER_NEEDED", "buf->", handle_buf(h))
	end
end
function W.delete(h, kind)
	if not h or not owned[h] then return end
	safe[h] = nil
	owned[h] = nil
	if not W.valid(h) then return end
	-- never pull a vehicle out from under the player
	local me = kind == "vehicle" and W.player() or nil
	if kind == "vehicle" and (not me or W.vehicle_of(me) == h or
		call("PED::IS_PED_SITTING_IN_VEHICLE", "h,h->b", me, h) ~= false) then
		owned[h] = true
		W.release(h)
		return
	end
	-- or out from around the other lead: they go to the player first
	local mate = kind == "vehicle" and W.partner() or nil
	if mate and call("PED::IS_PED_SITTING_IN_VEHICLE", "h,h->b", mate, h) ~= false then
		local x, y, z = W.pos(me)
		if x then
			local a = W.heading(me)
			call("PED::_WARP_PED_OUT_OF_VEHICLE", "h->", mate)
			W.place(mate, x + math.cos(a) * 1.2, y + math.sin(a) * 1.2, z)
		end
		if not x or call("PED::IS_PED_SITTING_IN_VEHICLE", "h,h->b", mate, h) ~= false then
			owned[h] = true
			W.release(h)
			return
		end
	end
	call(kind == "vehicle" and "VEHICLE::DELETE_VEHICLE" or "PED::DELETE_PED", "buf->", handle_buf(h))
	if W.valid(h) then call("ENTITY::DELETE_ENTITY", "buf->", handle_buf(h)) end
end

-- Takes away parked vehicles that stand where an aircraft has to go. Never one with somebody in it, one of the mod's own,
-- or the one you or your partner sit in. Away from the helipads (all is not set) what you drove last stays too, and
-- so does anything the story or another mod looks after. Returns how many went.
function W.clear_parked(x, y, z, r, all, band)
	local me = W.player()
	if not me or W.in_story() then return 0 end
	local mate = W.partner()
	local mine, theirs = W.vehicle_of(me), mate and W.vehicle_of(mate)
	local last = not all and call("PLAYER::GET_PLAYERS_LAST_VEHICLE", "->h") or nil
	local gone = 0
	for _, v in ipairs((W.near(x, y, z, r, 2))) do
		local _, _, vz = W.pos(v)
		if vz and math.abs(vz - z) < (band or 12) and v ~= mine and v ~= theirs and v ~= last and not owned[v] and not W.driver(v)
			and call("VEHICLE::GET_VEHICLE_NUMBER_OF_PASSENGERS", "h->i32", v) == 0
			and (all or call("ENTITY::IS_ENTITY_A_MISSION_ENTITY", "h->b", v) == false) then
			W.own(v)
			W.delete(v, "vehicle")
			gone = gone + 1
		end
	end
	return gone
end

-- Everything of a kind near a point, by the game's own list. kind 2 is vehicles, 1 people.
function W.near(x, y, z, r, kind)
	local out = {}
	local set = call("ITEMSETS::CREATE_ITEMSET", "b->i32", true)
	if type(set) ~= "number" or set == 0 or set == -1 or call("ITEMSETS::IS_ITEMSET_VALID", "i32->b", set) ~= true then return out, false end
	local complete = false
	local found = call("ENTITY::_GET_ENTITIES_NEAR_POINT", "v3,f32,i32,i32->i32", x, y, z, r, set, kind)
	if found and found >= 0 then
		local n = call("ITEMSETS::GET_ITEMSET_SIZE", "i32->i32", set) or -1
		local most = kind == 2 and 12 or 24 -- a boarding crowd is more people than there are ever vehicles
		complete = n >= 0 and n <= most
		for i = 0, math.min(n, most) - 1 do
			local item = call("ITEMSETS::GET_INDEXED_ITEM_IN_ITEMSET", "i32,i32->i32", i, set)
			if item and item ~= 0 and item ~= -1 then
				local h = call(kind == 2 and "MISC::_GET_VEHICLE_FROM_INDEXED_ITEM" or "MISC::_GET_PED_FROM_INDEXED_ITEM", "i32->h", item)
				if W.valid(h) then table.insert(out, h) else complete = false end
			else complete = false end
		end
	end
	call("ITEMSETS::DESTROY_ITEMSET", "i32->", set)
	return out, complete
end

-- Spawning ------------------------------------------------------------------------
-- One request at a time: load the model, ask the game, then find the new entity by model and place.
local queue, active = {}, nil
local function unload(q)
	if q.requested then
		q.requested = false
		call("STREAMING::SET_MODEL_AS_NO_LONGER_NEEDED", "u64->", q.model)
	end
end
local reveal = {}
local function finish(q, h, why)
	active = nil
	if h and W.valid(h) then
		W.own(h)
		if q.kind == "ped" and not q.hidden and not q.dropped then
			q.was = call("ENTITY::IS_ENTITY_VISIBLE", "h->b", h)
			W.show(h)
			reveal[#reveal + 1] = { h = h, n = 0, wait = 0.3 }
			vise.log("flight_deck: person arrived " .. (q.was and "visible" or "hidden, shown"))
		end
	elseif h then h, why = nil, "lost during creation" end
	unload(q)
	if q.dropped then
		if h then W.delete(h, q.kind) end
		return
	end
	if not h then vise.log("flight_deck: no " .. q.kind .. " (" .. tostring(why) .. ") " .. q.model) end
	local ok, err = pcall(q.done, h, why)
	if not ok then W.delete(h, q.kind) error("spawn callback: " .. tostring(err)) end
end
-- People can arrive hidden in this build, and their clothes come a little after them. Show them, then make sure.
function W.show(h)
	call("ENTITY::SET_ENTITY_VISIBLE", "h,b->", h, true)
	call("ENTITY::SET_ENTITY_ALPHA", "h,i32,b->", h, 255, false)
end
function W.fade(h, alpha) call("ENTITY::SET_ENTITY_ALPHA", "h,i32,b->", h, alpha, false) end
function W.conceal(h) call("ENTITY::SET_ENTITY_VISIBLE", "h,b->", h, false) end
local function reveal_tick(dt)
	for i = #reveal, 1, -1 do
		local r = reveal[i]
		r.wait = r.wait - dt
		if r.wait <= 0 then
			if not owned[r.h] or not W.valid(r.h) then table.remove(reveal, i)
			else
				W.show(r.h)
				r.n = r.n + 1
				r.wait = r.n * 0.7
				if r.n >= 4 then table.remove(reveal, i) end
			end
		end
	end
end
-- models: tried in order until one loads. done(handle or nil, why)
function W.spawn(kind, models, x, y, z, h, done, guard)
	local q = { kind = kind, models = models, i = 1, model = models[1], x = x, y = y, z = z, h = h, done = done, guard = guard, t = 0, phase = "check" }
	table.insert(queue, q)
	return q
end
function W.drop(q) if q then q.dropped = true end end
function W.spawn_idle() return active == nil and #queue == 0 end
local function next_model(q, why)
	unload(q)
	q.i = q.i + 1
	if q.models[q.i] then
		q.model, q.phase, q.t = q.models[q.i], "check", 0
		return
	end
	finish(q, nil, why)
end
function W.pump(dt)
	if #reveal > 0 then reveal_tick(dt) end
	if not active and #queue == 0 then return end
	if not active then
		active = table.remove(queue, 1)
		if not active then return end
	end
	local q = active
	q.t = q.t + dt
	if q.dropped and q.phase ~= "find" then finish(q, nil, "dropped") return end
	if q.phase == "check" then
		if call("STREAMING::IS_MODEL_VALID", "u64->b", q.model) ~= true then next_model(q, "model not in this build") return end
		q.requested = true
		call("STREAMING::REQUEST_MODEL", "u64->", q.model)
		q.phase, q.t = "load", 0
	elseif q.phase == "load" then
		if call("STREAMING::HAS_MODEL_LOADED", "u64->b", q.model) ~= true then
			if q.t > 12 then next_model(q, "model did not load") end
			return
		end
		q.before = {}
		local nearby, complete = W.near(q.x, q.y, q.z, 16, q.kind == "vehicle" and 2 or 1)
		if not complete then
			if q.t > 16 then finish(q, nil, "incomplete area check") end
			return
		end
		for _, e in ipairs(nearby) do q.before[e] = true end
		q.phase, q.t, q.retry = "create", 0, nil
		vise.log("flight_deck: step spawn " .. q.kind .. " " .. q.model)
	elseif q.phase == "create" then
		if q.guard then
			if q.retry and q.t < q.retry then return end
			if not q.guard() then finish(q, nil, "runway no longer clear") return end
			q.retry = q.t + 0.2
		end
		local taken
		if q.kind == "vehicle" then
			taken = call("VISE::_CREATE_VEHICLE", "u64,v3,f32->i32", q.model, q.x, q.y, q.z, q.h)
		else
			taken = call("VISE::_CREATE_PED", "u64,v3,f32->i32", q.model, q.x, q.y, q.z, q.h)
		end
		if taken == 1 then q.phase, q.t, q.look = "find", 0, 0
		elseif taken == 0 and q.t < 6 then return
		else next_model(q, "refused " .. tostring(taken)) end
	elseif q.phase == "find" then
		q.look = q.look - dt
		if q.look > 0 then return end
		q.look = 0.22
		local best, bd = nil, q.kind == "ped" and 6 or 12
		local candidates, complete = W.near(q.x, q.y, q.z, 16, q.kind == "vehicle" and 2 or 1)
		if not complete then
			if q.t > 7 then finish(q, nil, "could not verify spawn") end
			return
		end
		for _, e in ipairs(candidates) do
			if not q.before[e] and not owned[e] and W.model(e) == q.model and e ~= W.player() then
				local x, y, z = W.pos(e)
				if x then
					local d = math.sqrt((x - q.x) ^ 2 + (y - q.y) ^ 2 + (z - q.z) ^ 2)
					if d < bd then best, bd = e, d end
				end
			end
		end
		if best then finish(q, best)
		elseif q.t > 7 then finish(q, nil, "made but not found") end
	end
end

-- Ground --------------------------------------------------------------------------
local out_z, out_n = buffer.create(16), buffer.create(16)
function W.ground(x, y, from)
	buffer.fill(out_z, 0, 0)
	if call("MISC::GET_GROUND_Z_AND_NORMAL_FOR_3D_COORD", "v3,buf,buf->b", x, y, from, out_z, out_n) == true then
		local z = buffer.readf32(out_z, 0)
		if z == z and z > -150 and z < 2500 then return z end
	end
	return nil
end
local water = buffer.create(16)
function W.water(x, y, z)
	buffer.fill(water, 0, 0)
	if call("WATER::GET_WATER_HEIGHT_NO_WAVES", "v3,buf->b", x, y, z, water) == true then
		return buffer.readf32(water, 0)
	end
	return nil
end
-- True when nothing solid stands between two points.
local hit, ea, eb, ec = buffer.create(16), buffer.create(16), buffer.create(16), buffer.create(16)
function W.clear_line(x1, y1, z1, x2, y2, z2, skip, flags)
	local id = call("SHAPETEST::START_EXPENSIVE_SYNCHRONOUS_SHAPE_TEST_LOS_PROBE", "v3,v3,i32,h,i32->i32", x1, y1, z1, x2, y2, z2, flags or 19, skip or NONE, 7)
	if type(id) ~= "number" or id <= 0 then return false end
	buffer.fill(hit, 0, 0)
	local state = call("SHAPETEST::GET_SHAPE_TEST_RESULT", "i32,buf,buf,buf,buf,b->u32", id, hit, ea, eb, ec, false)
	return state == 2 and buffer.readu8(hit, 0) == 0
end
-- Everything there is, signs and lamps included: 19 (map, vehicles, objects) goes straight through airport signs.
-- Used above knee height only, where grass doesn't count.
local ALL = -1
local function free_line(x1, y1, z1, x2, y2, z2)
	local me = W.player()
	return W.clear_line(x1, y1, z1, x2, y2, z2, me and W.vehicle_of(me) or me, ALL)
end
-- Things known to stand somewhere, whatever the checks say: { x, y }.
W.known = {}
function W.load_ground(x, y, z) call("STREAMING::REQUEST_COLLISION_AT_COORD", "v3->", x, y, z) end
local node, node_h = buffer.create(16), buffer.create(16)
function W.road(x, y, z)
	buffer.fill(node, 0, 0)
	if call("PATH::GET_CLOSEST_VEHICLE_NODE_WITH_HEADING", "v3,buf,buf,i32->b", x, y, z, node, node_h, 1) == true then
		local a, b, c = buffer.readf32(node, 0), buffer.readf32(node, 4), buffer.readf32(node, 8)
		if a ~= 0 or b ~= 0 then return a, b, c, buffer.readf32(node_h, 0) end
	end
	return nil
end

-- Flat round patch: every sample on the rim and halfway in is level with the middle, dry, with open sky over it.
function W.flat(x, y, top, size, tol)
	local z = W.ground(x, y, top)
	if not z then return nil end
	local lvl = W.water(x, y, z + 1)
	if lvl and lvl > z + 0.4 then return nil end
	for i = 0, 7 do
		local a = i * math.pi / 4
		local gz = W.ground(x + math.cos(a) * size, y + math.sin(a) * size, top)
		if not gz or math.abs(gz - z) > tol then return nil end
		if i % 2 == 0 then
			gz = W.ground(x + math.cos(a) * size * 0.5, y + math.sin(a) * size * 0.5, top)
			if not gz or math.abs(gz - z) > tol then return nil end
		end
	end
	return z
end

-- Nothing solid where the aircraft will stand: no walls, railings, machinery or vehicles beside it, and nothing on the
-- spot itself. The ground call sees through all of those, so this looks with real lines.
-- wide: how far the rotor or wings reach, when that is more than the patch it stands on.
function W.open_space(x, y, z, size, wide)
	local r = (wide or size) + 2
	for _, k in ipairs(W.known) do if (k.x - x) ^ 2 + (k.y - y) ^ 2 < (size + 3) ^ 2 then return false end end
	if not free_line(x, y, z + 25, x, y, z + 0.9) then return false end
	for i = 0, 7 do
		local a = i * math.pi / 4
		local c, s = math.cos(a), math.sin(a)
		if not free_line(x, y, z + 3.2, x + c * r, y + s * r, z + 3.2) then return false end
		if not free_line(x, y, z + 1.1, x + c * size * 0.8, y + s * size * 0.8, z + 1.1) then return false end
		if i % 2 == 0 and not free_line(x + c * size * 0.6, y + s * size * 0.6, z + 25, x + c * size * 0.6, y + s * size * 0.6, z + 0.9) then return false end
	end
	return true
end

-- How far an aircraft can roll from a point along a heading, up to max metres.
function W.run(x, y, z, h, max, half)
	local fx, fy = -math.sin(h), math.cos(h)
	local rx, ry = fy, -fx
	local last, got = z, 0
	local d = 20
	while d <= max do
		local gz = W.ground(x + fx * d, y + fy * d, last + 25)
		if not gz or math.abs(gz - last) > 1.3 then break end
		local lvl = W.water(x + fx * d, y + fy * d, gz + 1)
		if lvl and lvl > gz + 0.4 then break end
		last, got = gz, d
		d = d + 20
	end
	if got > 0 then
		for _, side in ipairs({ 0, half, -half }) do
			local sx, sy = x + rx * side, y + ry * side
			while got > 0 and not W.clear_line(sx, sy, z + 1.6, sx + fx * got, sy + fy * got, last + 1.6) do got = got - 40 end
		end
	end
	return math.max(0, got)
end

-- How far level ground goes on from a point along a heading, and whether it was the loaded map that ran out first.
local function reach(x, y, z, h)
	local fx, fy = -math.sin(h), math.cos(h)
	local last, seen = z, 0
	for d = 20, 900, 20 do
		local px, py = x + fx * d, y + fy * d
		local gz = W.ground(px, py, last + 25)
		if not gz then return d - 20, true end
		if math.abs(gz - last) > 1.3 then return d - 20, false end
		local lvl = W.water(px, py, gz + 1)
		if lvl and lvl > gz + 0.4 then return d - 20, false end
		if d % 60 == 0 then
			if not W.clear_line(x + fx * seen, y + fy * seen, last + 2, px, py, gz + 2) then return seen, false end
			seen = d
		end
		last = gz
	end
	return 900, true
end
-- Whether an aircraft on a strip should face the other way, because there is more runway behind it. mid: the middle of
-- the runway if it is known; only asked when the map isn't loaded far enough to tell.
-- Returns a function to call once a step, one direction at a time: a lot of ground to look at for a single frame.
function W.backwards(b, need, mid)
	-- a spot a degree or two off the runway's line runs off its side: look a little left and right as well
	local i, d, open = 0, { 0, 0 }, { false, false }
	return function()
		local way = i < 3 and 1 or 2
		local got, more = reach(b.x, b.y, b.z, b.h + (way == 2 and math.pi or 0) + ({ 0, 0.05, -0.05 })[i % 3 + 1])
		if got > d[way] then d[way], open[way] = got, more end
		i = i + 1
		if i < 6 then return false end
		local on, back = d[1], d[2]
		local turn
		if open[1] and open[2] then
			local n = mid and math.sqrt((mid.x - b.x) ^ 2 + (mid.y - b.y) ^ 2) or 0
			turn = n > 60 and (-(mid.x - b.x) * math.sin(b.h) + (mid.y - b.y) * math.cos(b.h)) / n < -0.7
		elseif open[2] then turn = true
		elseif open[1] then turn = false
		else turn = back > on + 60 end
		return true, turn and back >= need, on, back
	end
end

-- Signs, lamps and boxes stand lower than the other checks look. This sweeps the full width of the wings just above the
-- ground, from the tail to the end of the takeoff run, one 15 m strip a call. Returns true when it got to the end,
-- or false and how far ahead of the aircraft the first thing stands (below zero: beside or behind it).
function W.sweep(x, y, h, z, size, length)
	local fx, fy = -math.sin(h), math.cos(h)
	local rx, ry = fy, -fx
	local wing = size * 0.65
	local lanes = math.ceil(wing * 2 / 1.4)
	local s = { d = -size * 0.6, prev = nil }
	local function row(d)
		local out = {}
		for i = 0, lanes do
			local o = -wing + i * wing * 2 / lanes
			local px, py = x + fx * d + rx * o, y + fy * d + ry * o
			local gz = W.ground(px, py, (s.z or z) + 4)
			out[i] = gz and { px, py, gz + 0.9 } or false
		end
		local mid = out[math.floor(lanes / 2)]
		if mid then s.z = mid[3] end
		return out
	end
	function s.step()
		if not s.prev then s.prev = row(s.d) end
		local next = row(s.d + 15)
		for _, k in ipairs(W.known) do
			local ahead, side = (k.x - x) * fx + (k.y - y) * fy, (k.x - x) * rx + (k.y - y) * ry
			if ahead > s.d - 3 and ahead < s.d + 15 and math.abs(side) < wing + 3 then return false, s.d end
		end
		for i = 0, lanes do
			local a, b = s.prev[i], next[i]
			if not a or not b or not free_line(a[1], a[2], a[3], b[1], b[2], b[3]) then return false, s.d end
		end
		s.prev, s.d = next, s.d + 15
		if s.d >= length then return true, s.d end
		return nil
	end
	return s
end

-- The helipad on a roof: a raised, level slab about as wide as a helicopter needs. Measures the whole roof first, then
-- looks at every level area on it. step(budget) until it returns true, then read .best (nothing when there is no such slab).
-- o: x, y, top (probe from here down), floor (nothing below this counts), reach, avoid
function W.find_pad(o)
	local G = 2.5
	local n = math.floor(o.reach / G)
	local s = { best = nil, missing = 0, n = 0 }
	local hs, i, j = {}, -n, -n
	local function key(a, b) return (a + n) * 1000 + b + n end
	local function judge()
		local seen, score = {}, 0
		for a = -n, n do for b = -n, n do
			local k0 = key(a, b)
			if hs[k0] and not seen[k0] then
				-- everything level that hangs together
				local cells, at = { { a, b } }, 1
				seen[k0] = true
				local sx, sy, step, rim = 0, 0, 0, 0
				while cells[at] do
					local ca, cb = cells[at][1], cells[at][2]
					local z = hs[key(ca, cb)]
					sx, sy, at = sx + ca, sy + cb, at + 1
					for _, q in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
						local na, nb = ca + q[1], cb + q[2]
						if math.abs(na) <= n and math.abs(nb) <= n then
							local k = key(na, nb)
							local nz = hs[k]
							if nz and math.abs(nz - z) < 0.2 then
								if not seen[k] then seen[k] = true table.insert(cells, { na, nb }) end
							elseif nz then
								-- its edge: a small step down all around makes it a pad. The edge of the building says nothing.
								rim = rim + 1
								if z - nz >= 0.2 and z - nz < 2.4 then step = step + 1 end
							end
						end
					end
				end
				local count = #cells
				if count >= 18 and rim > 0 and step / rim >= 0.6 and step >= 8 then
					local mx, my, far = sx / count, sy / count, 0
					for _, c in ipairs(cells) do far = math.max(far, math.sqrt((c[1] - mx) ^ 2 + (c[2] - my) ^ 2)) end
					far = (far + 0.5) * G
					local full = count * G * G / (math.pi * far * far) -- a long wall or a walkway is far from round
					local x, y = o.x + mx * G, o.y + my * G
					local z = W.ground(x, y, o.top)
					local fine = far >= 6 and far <= 24 and full >= 0.4 and z and math.abs(z - hs[k0]) < 0.5
					for _, v in ipairs(o.avoid or {}) do if (v.x - x) ^ 2 + (v.y - y) ^ 2 < 25 then fine = false end end
					local worth = full * step / rim * math.min(far, 14)
					if fine and worth > score then score, s.best = worth, { x = x, y = y, z = z, h = 0, run = 0, wide = far } end
				end
			end
		end end
	end
	function s.step(budget)
		while budget > 0 do
			if i > n then judge() return true end
			if (i * i + j * j) * G * G <= o.reach * o.reach then
				local z = W.ground(o.x + i * G, o.y + j * G, o.top)
				s.n, budget = s.n + 1, budget - 1
				if not z then s.missing = s.missing + 1
				elseif z > o.floor then hs[key(i, j)] = z end
			end
			j = j + 1
			if j > n then i, j = i + 1, -n end
		end
		return false
	end
	return s
end

-- A search for a parking spot, a few probes a tick. step(budget) until it returns true, then read .best.
-- o: x, y, z, size, run, reach, hint {x,y}, look (heading the player faces), tol, mine (vehicle to ignore)
-- With a run, every open patch is tried in all directions, then the best direction is fine-tuned, so the aircraft ends up
-- pointing down the longest clear line it can find: on an airfield, that is the runway or a taxiway.
function W.find_stand(o)
	local s = { done = false, best = nil, i = 0, cands = {}, phase = "patch", unloaded = 0, progress = 0, why = { uneven = 0, height = 0, vehicle = 0, blocked = 0 } }
	-- grid: every so many metres instead of rings, nearest first. For roofs, where the pad is easy to step over.
	if o.grid then
		local n = math.floor(o.reach / o.grid)
		for i = -n, n do for j = -n, n do
			local dx, dy = i * o.grid, j * o.grid
			local r = math.sqrt(dx * dx + dy * dy)
			if r <= o.reach then table.insert(s.cands, { x = o.x + dx, y = o.y + dy, r = r }) end
		end end
		table.sort(s.cands, function(a, b) return a.r < b.r end)
	end
	local rings = o.grid and {} or o.rings or { 26, 45, 70, 100, 135, 175, 220, 260 }
	for _, r in ipairs(rings) do
		if r >= o.size + 6 and r <= (o.reach or 260) then
			for k = 0, 11 do
				local a = k * math.pi / 6 + r * 0.01
				local c = { x = o.x + math.cos(a) * r, y = o.y + math.sin(a) * r, r = r }
				-- close by and where the player is looking comes first; a known runway only tips the balance
				c.cost = r
				if o.look then c.cost = r * (1 - 0.4 * (-math.sin(o.look) * math.cos(a) + math.cos(o.look) * math.sin(a))) end
				if o.hint then c.cost = c.cost + 0.1 * math.sqrt((c.x - o.hint.x) ^ 2 + (c.y - o.hint.y) ^ 2) end
				if not o.inside or o.inside(c.x, c.y) then table.insert(s.cands, c) end
			end
		end
	end
	if o.places then s.cands = o.places
	elseif o.hint or o.look then table.sort(s.cands, function(a, b) return a.cost < b.cost end) end
	if o.center then table.insert(s.cands, 1, { x = o.x, y = o.y, r = 0 }) end
	local want = o.run * 1.5 -- further than needed tells a runway from a car park
	local half = math.min(o.size, 12)
	local FINE = { math.pi / 12, -math.pi / 12, math.pi / 24, -math.pi / 24, math.pi / 48, -math.pi / 48 }
	local tested, spots = 0, 0
	-- first: a spot that worked before. Only the sweep is left to do for it.
	if o.first then s.best, s.phase = { x = o.first.x, y = o.first.y, z = o.first.z, h = o.first.h, run = o.run }, "sweep" end
	s.swept = 0
	-- before all that: known places on the runway itself
	local after_line, line_i = s.phase, 0
	local first_best = s.best
	if o.lineup and #o.lineup > 0 then s.best, s.phase = nil, "lineup" end
	-- To the middle of the level area, so a helicopter stands on its pad and not on the edge of it.
	local function centered(c)
		for _ = 1, 2 do
			local function edge(dx, dy)
				local d = 0
				while d < 15 do
					local gz = W.ground(c.x + dx * (d + 1.5), c.y + dy * (d + 1.5), c.z + 3)
					if not gz or math.abs(gz - c.z) > 0.35 then break end
					d = d + 1.5
				end
				return d
			end
			local x = c.x + (edge(1, 0) - edge(-1, 0)) / 2
			local y = c.y + (edge(0, 1) - edge(0, -1)) / 2
			local z = W.ground(x, y, c.z + 3)
			if not z or math.abs(z - c.z) > 0.35 then break end
			c = { x = x, y = y, z = z }
		end
		return c
	end
	local function try(c, h, far)
		local got = W.run(c.x, c.y, c.z, h, far or want, half)
		if far and got >= s.best.run - 40 then table.insert(s.fan, h) end
		if not s.best or got > s.best.run then s.best = { x = c.x, y = c.y, z = c.z, h = h % (2 * math.pi), run = got } end
	end
	function s.step(budget)
		while budget > 0 and not s.done do
			if s.phase == "lineup" then
				line_i = line_i + 1
				local c = o.lineup[line_i]
				budget = budget - 3
				if not c then s.best, s.phase = first_best, after_line
				else
					local z = W.flat(c.x, c.y, o.z + 40, o.size, o.tol or 0.9)
					local ok = z and math.abs(z - o.z) < 20
					if ok then
						W.clear_parked(c.x, c.y, z, o.size + 4)
						local around, all = W.near(c.x, c.y, z, o.size + 4, 2)
						ok = all
						for _, v in ipairs(around) do if v ~= o.mine then ok = false end end
						for _, a in ipairs(o.avoid or {}) do if (a.x - c.x) ^ 2 + (a.y - c.y) ^ 2 < 144 then ok = false end end
					end
					if ok and W.open_space(c.x, c.y, z, o.size, o.size * 0.75) then
						local got = W.run(c.x, c.y, z, c.h, o.run, half)
						if got >= math.min(o.run, c.left) - 25 then
							s.best = { x = c.x, y = c.y, z = z, h = c.h, run = got, faced = true, on_runway = c.left }
							s.phase = "sweep"
						end
					end
				end
			elseif s.phase == "patch" then
				s.i = s.i + 1
				local c = s.cands[s.i]
				s.progress = math.min(1, s.i / #s.cands)
				if not c then
					if s.best and s.best.run > 0 and s.swept < 7 then s.phase, tested = "fine", 0
					else s.best, s.done = s.spare or s.swept == 0 and s.best or nil, true end
				else
					local top = o.z + (o.top or 60)
					budget = budget - 1
					if not W.ground(c.x, c.y, top) then s.unloaded = s.unloaded + 1
					else
						local z = W.flat(c.x, c.y, top, o.size, o.tol or 0.9)
						if not z then s.why.uneven = s.why.uneven + 1
						elseif not (z - o.z < (o.above or o.band or 30) and o.z - z < (o.band or 30)) then s.why.height = s.why.height + 1 end
						if z and z - o.z < (o.above or o.band or 30) and o.z - z < (o.band or 30) then
							local nearby, complete = W.near(c.x, c.y, z, o.size + 4, 2)
							local busy = not complete
							for _, v in ipairs(nearby) do
								if v ~= o.mine then busy = true end
							end
							if not busy then
								budget = budget - 1.5
								if o.avoid then for _, a in ipairs(o.avoid) do if (a.x - c.x) ^ 2 + (a.y - c.y) ^ 2 < 144 then busy = true end end end
								if not busy and o.wide ~= 0 and not W.open_space(c.x, c.y, z, o.size, o.wide) then
									busy = true
									s.why.blocked = s.why.blocked + 1
								end
							else s.why.vehicle = s.why.vehicle + 1 end
							if not busy then
								c.z = z
								if o.run == 0 then
									local m = o.grid and centered(c) or c
									if m ~= c then
										local around, all = W.near(m.x, m.y, m.z, o.size + 4, 2)
										local ok = all and #around == 0 and W.flat(m.x, m.y, m.z + 20, o.size, o.tol or 0.9) and (o.wide == 0 or W.open_space(m.x, m.y, m.z, o.size, o.wide))
										for _, a in ipairs(o.avoid or {}) do if (a.x - m.x) ^ 2 + (a.y - m.y) ^ 2 < 9 then ok = false end end
										if not ok then m = c end
									end
									s.best, s.done = { x = m.x, y = m.y, z = m.z, h = 0, run = 0 }, true
								else s.now, s.phase, tested, spots = c, "aim", 0, spots + 1 end
							end
						end
					end
				end
			elseif s.phase == "sweep" then
				if not s.best.faced then
					local b = s.best
					s.look = s.look or W.backwards(b, o.run, o.mid)
					local seen, turn, on, back = s.look()
					if not seen then break end
					s.look, b.faced = nil, true
					local h = (b.h + math.pi) % (2 * math.pi)
					local got = turn and W.run(b.x, b.y, b.z, h, o.run * 2.5, half) or 0
					if got >= o.run then
						vise.log(string.format("flight_deck: more runway behind (%.0f m) than ahead (%.0f m), turned around", back, on))
						b.other, b.other_run, b.h, b.run = b.h, b.run, h, got
					end
				end
				s.broom = s.broom or W.sweep(s.best.x, s.best.y, s.best.h, s.best.z, o.size, s.best.on_runway and math.min(o.run, s.best.on_runway - 10) or o.run)
				local ok, at = s.broom.step()
				budget = budget - 1.5
				if ok ~= nil then
					local b = s.best
					if not ok and b.other and (b.nudge or 0) < 4 then
						-- a few degrees to either side of straight around first
						b.nudge = (b.nudge or 0) + 1
						b.h, s.broom = (b.other + math.pi + ({ 0.05, -0.05, 0.1, -0.1 })[b.nudge]) % (2 * math.pi), nil
						break
					end
					if not ok and b.other then
						-- something in the way on that side after all: back to how it was
						b.h, b.run, b.other, s.broom = b.other, b.other_run, nil, nil
						break
					end
					if b.on_runway then
						s.broom = nil
						if ok then
							vise.log(string.format("flight_deck: on the runway, %.0f m ahead", b.on_runway))
							s.done = true
						else s.best, s.phase = nil, "lineup" end
						break
					end
					s.broom, s.swept = nil, s.swept + 1
					b.run = math.max(0, math.min(b.run, at))
					if ok then s.done = true break end
					vise.log(string.format("flight_deck: something stands %.0f m ahead of a spot, looking on", at))
					-- keep the one with the most room, in case nothing is perfect
					if at > 0 and (not s.spare or b.run > s.spare.run) then s.spare = b end
					s.best, spots, s.phase = nil, 0, "patch"
					if s.swept >= 7 or s.hurry then s.i = #s.cands end
				end
			elseif s.phase == "aim" then
				-- all the way round, or only along the strip where its direction is known
				try(s.now, o.heads and o.heads[tested + 1] or tested * math.pi / 6)
				tested, budget = tested + 1, budget - 1.5
				if tested >= (o.heads and #o.heads or 12) then
					-- long enough: settle here. Otherwise look on, but not forever.
					if s.best.run >= o.run or spots >= (o.heads and 25 or 10) and s.best.run >= o.run * 0.45 then s.phase, tested = "fine", 0
					else s.phase = "patch" end
				end
			else
				-- measured further out, so a few degrees off shows
				local far = o.run * 2.5
				if tested == 0 then s.best.run = W.run(s.best.x, s.best.y, s.best.z, s.best.h, far, half) s.fan = { s.best.h } end
				tested = tested + 1
				if not FINE[tested] then
					-- several directions as good as each other: the middle of them is the centerline
					local b, sum = s.best, 0
					for _, h in ipairs(s.fan) do sum = sum + (h - b.h + math.pi) % (2 * math.pi) - math.pi end
					local mid = b.h + sum / #s.fan
					if W.run(b.x, b.y, b.z, mid, far, half) >= b.run - 40 then b.h = mid % (2 * math.pi) end
					s.phase = "sweep"
					break
				end
				if tested % 2 == 1 then s.coarse = s.best.h end
				try(s.best, s.coarse + FINE[tested], far)
				budget = budget - 3
			end
		end
		return s.done
	end
	return s
end

-- People and pilots ---------------------------------------------------------------
function W.enter(ped, v, i, pace) call("TASK::TASK_ENTER_VEHICLE", "h,h,i32,i32,f32,i32->", ped, v, 25000, i, pace or 1.0, 0) end
-- The game's own injured walk, drunk walk and wounds.
function W.limp(ped, amount) call("PED::_FAKE_SET_PED_LOCO_INJURED", "h,b,f32->", ped, true, amount) end
function W.stagger(ped, amount) call("PED::_SET_PED_DRUNKNESS", "h,b,f32->", ped, true, amount) end
-- Where somebody sits in an aircraft: metres out from its middle, plus a little for facing sideways.
function W.outside(ped, v)
	local x, y = W.pos(ped)
	local vx, vy = W.pos(v)
	if not x or not vx then return nil end
	local h = W.heading(v)
	return math.abs((x - vx) * math.cos(h) + (y - vy) * math.sin(h)) + 0.3 * math.abs(math.sin(W.heading(ped) - h))
end
function W.bloody(ped) return call("PED::_IS_BLOODY", "h->b", ped) == true end
function W.wound(ped, pack, amount) call("PED::APPLY_PED_DAMAGE_PACK", "h,u32,f32,f32->", ped, pack, amount, 1.0) end
function W.leave(ped, v) call("TASK::TASK_LEAVE_VEHICLE", "h,h,i32,h,u64,i32->", ped, v, 0, NONE, 0, 0) end
function W.wander(ped) call("TASK::TASK_WANDER_STANDARD", "h,f32,i32->", ped, 10, 10) end
function W.keep(ped) call("PED::SET_PED_KEEP_TASK", "h,b->", ped, true) end
local GOTO, FLAGS = 4, 786468
function W.fly_plane(ped, v, x, y, z, speed)
	call("TASK::TASK_PLANE_MISSION", "h,h,h,h,v3,i32,f32,f32,f32,i32,v3,v3->", ped, v, NONE, NONE, x, y, z, GOTO, speed, 50, -1, 300, 0, 0, 0, 0, 0, 0)
end
function W.fly_heli(ped, v, x, y, z, speed)
	call("TASK::TASK_HELI_MISSION", "h,h,h,h,v3,i32,f32,f32,f32,i32,f32,i32,v3,v3->", ped, v, NONE, NONE, x, y, z, GOTO, speed, 20, -1, 150, 40, 0, 0, 0, 0, 0, 0, 0)
end
function W.chase(ped, target, dx, dy, dz) call("TASK::TASK_HELI_CHASE", "h,h,v3->", ped, target, dx, dy, dz) end
function W.fight(ped, target) call("TASK::TASK_COMBAT_PED", "h,h,u32,i32,i32,i32->", ped, target, 0, 16, 0, 0) end
-- A firearm for somebody in a boat: the set VISE's own library hands out.
function W.gun(ped) call("WEAPON::_GIVE_WEAPON_COLLECTION_TO_PED", "h,u32,u32->", ped, 0xADBC0C67, 0x066532DD) end
-- A shell going off: the game's own small explosion, with real damage to whatever is right there.
function W.shell(x, y, z, size) call("FIRE::ADD_EXPLOSION", "v3,i32,f32,b,b,f32->", x, y, z, 0, size, true, false, 0) end
function W.explode(v) call("VEHICLE::EXPLODE_VEHICLE", "h,b,b,h->", v, true, false, NONE) end
function W.sail(ped, v, x, y, z, speed)
	call("TASK::TASK_BOAT_MISSION", "h,h,h,h,v3,i32,f32,u32,f32,i32->", ped, v, NONE, NONE, x, y, z, GOTO, speed, FLAGS, 10, 0)
end
function W.drive(ped, v, x, y, z, speed)
	call("TASK::TASK_VEHICLE_DRIVE_TO_COORD", "h,h,v3,f32,i32,u64,i32,f32,f32->", ped, v, x, y, z, speed, 1, 0, FLAGS, 8, -1)
end
function W.shove(v, speed) call("VEHICLE::SET_VEHICLE_FORWARD_SPEED", "h,f32,b->", v, speed, false) end
-- Holds an aircraft at an attitude and a velocity, frame by frame. Setting the rotation stops it, so the velocity always
-- comes second. Radians: pitch up, bank to the right, heading.
function W.fly(v, pitch, roll, h, vx, vy, vz)
	call("ENTITY::SET_ENTITY_ROTATION", "h,v3,i32,b->", v, pitch, roll, h, 2, false)
	call("ENTITY::SET_ENTITY_VELOCITY", "h,v3->", v, vx, vy, vz)
	call("ENTITY::SET_ENTITY_ANGULAR_VELOCITY", "h,v3->", v, 0, 0, 0) -- or its own pilot's steering shakes it between two frames
end
function W.lockable(v) call("VEHICLE::SET_VEHICLE_ALLOW_HOMING_MISSLE_LOCKON", "h,b->", v, true) end
function W.is_heli(v) return call("VEHICLE::IS_THIS_MODEL_A_HELI", "u64->b", W.model(v)) == true end
-- Where a place in the world is on the screen, 0 to 1 each way. nil when it is behind you.
local sx, sy = buffer.create(16), buffer.create(16)
function W.on_screen(x, y, z)
	if call("GRAPHICS::GET_SCREEN_COORD_FROM_WORLD_COORD", "v3,buf,buf->b", x, y, z, sx, sy) ~= true then return nil end
	local a, b = buffer.readf32(sx, 0), buffer.readf32(sy, 0)
	if a ~= a or b ~= b or math.abs(a) > 3 or math.abs(b) > 3 then return nil end
	return a, b
end
-- How much time passed in the game itself: less than on the clock while the game runs in slow motion.
function W.game_time(dt)
	local t = call("MISC::GET_FRAME_TIME", "->f32")
	if type(t) ~= "number" or t ~= t or t < 0 or t > 0.25 then return dt end
	return math.min(t, 0.1)
end
-- Fuel, 0 to 1, or nil when the game doesn't say.
function W.fuel(v)
	buffer.fill(sx, 0, 0)
	buffer.fill(sy, 0, 0)
	call("VEHICLE::_GET_VEHICLE_PETROL_CAPACITY_AND_LEVEL", "h,buf,buf->", v, sx, sy)
	local cap, level = buffer.readf32(sx, 0), buffer.readf32(sy, 0)
	if cap ~= cap or level ~= level or cap <= 0 or level < 0 or level > cap * 1.01 then return nil end
	return level / cap
end
function W.refuel(v) call("VEHICLE::_SET_PETROL_LEVEL_FRACTION", "h,f32->", v, 1) end
-- The buttons that fire an aircraft's own weapons, whichever name this build uses for them.
local FIRE = { 0x1D71D7AA, 0x4D83147C, 0xF4330038, 0xF1C341BA }
local seen = false
function W.firing()
	for _, h in ipairs(FIRE) do
		if call("PAD::IS_CONTROL_PRESSED", "i32,u32->b", 0, h) == true then
			if not seen then seen = true vise.log(string.format("flight_deck: fire button reads as 0x%08X", h)) end
			return true
		end
	end
	return false
end
-- What the pilot has selected on the aircraft: "gun", "missile", or nil when the game doesn't say.
local ARMS = { [0x5AAE9333] = "gun", [0x750A50D2] = "missile", [0x4E585B87] = "missile", [0xCEA17E4B] = "missile", [0xB6579B91] = "missile", [0x153CA05F] = "missile" }
local held
function W.weapon(ped)
	if not ped then return nil end
	buffer.fill(sx, 0, 0)
	if call("WEAPON::GET_CURRENT_PED_VEHICLE_WEAPON", "h,buf->b", ped, sx) ~= true then return nil end
	local h = buffer.readu32(sx, 0)
	if h ~= held then
		held = h
		vise.log(string.format("flight_deck: aircraft weapon 0x%08X, %s", h, ARMS[h] or "not known"))
	end
	return ARMS[h]
end
-- While the mod waits for D-pad Right, the character wheel stays shut. For one frame.
local WHEEL = { 0x972F8D1E, 0x970EED9E, 0xF72F6DE8 }
function W.no_wheel() for _, h in ipairs(WHEEL) do call("PAD::DISABLE_CONTROL_ACTION", "i32,u32,b->", 0, h, false) end end
function W.rotors(v) call("VEHICLE::SET_HELI_BLADES_FULL_SPEED", "h->", v) end
function W.gear_up(v) call("VEHICLE::CONTROL_LANDING_GEAR", "h,i32->", v, 1) end
function W.chop(v, f) call("VEHICLE::SET_PLANE_TURBULENCE_MULTIPLIER", "h,f32,b->", v, f, false) end

-- Law, money, story ---------------------------------------------------------------
-- Clearance: no stars at all while it is on. Ignoring police alone does not stop the game handing them out.
-- The cap is global, so the old one is remembered and put back. A cap of 0 belongs to another mod: leave it.
local shielded, cap = nil, nil
function W.shield(on)
	local me = W.player()
	if on then
		if not me then return cap end
		if shielded ~= me then
			if not shielded then
				cap = call("PLAYER::GET_MAX_WANTED_LEVEL", "->i32")
				if cap and cap <= 0 then cap = nil end
			end
			shielded = me
			call("PLAYER::SET_POLICE_IGNORE_PLAYER", "h,b->", me, true)
		end
		if (call("PLAYER::GET_PLAYER_WANTED_LEVEL", "h->i32", me) or 0) > 0 then
			call("PLAYER::CLEAR_PLAYER_WANTED_LEVEL", "h->", me)
		end
		if cap and (call("PLAYER::GET_MAX_WANTED_LEVEL", "->i32") or 0) > 0 then
			call("PLAYER::SET_MAX_WANTED_LEVEL", "i32->", 0)
		end
		return cap
	end
	if not shielded then return end
	if W.valid(shielded) then call("PLAYER::SET_POLICE_IGNORE_PLAYER", "h,b->", shielded, false) end
	if cap then call("PLAYER::SET_MAX_WANTED_LEVEL", "i32->", cap) end
	shielded, cap = nil, nil
end
function W.shielded() return shielded ~= nil end
-- Guards and staff at an airfield take no notice of the player: no suspicion, no trespass, nobody raising the alarm.
local unseen = nil
function W.unseen(on)
	local me = on and W.player() or nil
	if unseen and unseen ~= me and W.valid(unseen) then
		call("PLAYER::SET_EVERYONE_IGNORE_PLAYER", "h,b->", unseen, false)
		call("LAW::_SUPPRESS_LAW_DETECTION_FOR_PED", "h,b->", unseen, false)
	end
	if me then
		-- said again every time: the game can drop these by itself, for instance at a base gate
		call("PLAYER::SET_EVERYONE_IGNORE_PLAYER", "h,b->", me, true)
		call("PLAYER::SET_POLICE_IGNORE_PLAYER", "h,b->", me, true)
	end
	unseen = me
end
-- The one that keeps a restricted area from raising the alarm only lasts a frame.
function W.stay_unseen()
	if unseen and W.valid(unseen) then call("LAW::_SUPPRESS_LAW_DETECTION_FOR_PED", "h,b->", unseen, true) end
end
-- Bystanders carry on as they were instead of running from an engine or a rotor. Lasts a frame.
function W.no_panic()
	call("EVENT::SUPPRESS_SHOCKING_EVENTS_NEXT_FRAME", "->")
	call("EVENT::SUPPRESS_AGITATION_EVENTS_NEXT_FRAME", "->")
	call("PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS_FOR_AMBIENT_PEDS_THIS_FRAME", "b->", true)
end
-- After a crash or reload in mid-contract: put back a cap that was never returned.
function W.restore_cap(old)
	if call("PLAYER::GET_MAX_WANTED_LEVEL", "->i32") == 0 then call("PLAYER::SET_MAX_WANTED_LEVEL", "i32->", old) end
end
function W.wanted(level)
	local me = W.player()
	if not me then return 0 end
	if level then call("PLAYER::SET_PLAYER_WANTED_LEVEL", "h,i32->", me, level) end
	return call("PLAYER::GET_PLAYER_WANTED_LEVEL", "h->i32", me) or 0
end
function W.in_story() return call("VISE::_IS_MISSION_ACTIVE", "->b") == true end
function W.switching() return call("STREAMING::IS_PLAYER_SWITCH_IN_PROGRESS", "->b") == true end
-- Adds to the wallet. Returns the new balance, or nil when the game did not take it.
function W.cash(delta)
	local b = call("VISE::_ADD_CASH", "u32,i64->i64", 0x96F2DE61, delta)
	if type(b) == "string" then b = tonumber(b) end
	if type(b) == "number" and b >= 0 then return b end
	return nil
end

-- Straight into the bank account, the way the game itself pays you. What doesn't fit there, or everything when the bank
-- can't be reached, goes to the wallet. Returns how much was paid, and how much of it went to the bank.
function W.pay(amount)
	amount = math.floor(amount)
	if amount <= 0 then return 0, 0 end
	local banked = tonumber(call("VISE::_BANK_CREDIT", "i64->i64", amount) or 0) or 0
	banked = math.max(0, math.min(amount, banked))
	local rest = amount - banked
	if rest > 0 and not W.cash(rest) then return banked, banked end
	return amount, banked
end
-- A notice on your phone, like the ones from the payment app. Nothing is saved. False when this VISE can't do it.
local function text_buf(s)
	local b = buffer.create(#s + 1)
	buffer.writestring(b, 0, s)
	return b
end
function W.phone(from, title, body)
	if type(N.resolve) == "function" then
		local ok, found = pcall(N.resolve, "VISE::_PHONE_NOTIFY")
		if not ok or not found then return false end
	end
	local id = call("VISE::_PHONE_NOTIFY", "u32,buf,buf,buf,u32,u64,u32->u32", vise.joaat("leonida_air_pay"), text_buf(from), text_buf(title), text_buf(body), 0, 0, 7000)
	return type(id) == "number" and id > 0
end

-- Weather -------------------------------------------------------------------------
local touched = false
local sky = nil
-- The game files some weathers under names of its own and gives those back when it is asked.
local ALIAS = { clear = "am_clear", rain = "am_rain", thunderstorm = "am_thunder_storm" }
local function is_ours(now) return now ~= nil and (now == sky.hash or ALIAS[sky.key] ~= nil and now == vise.joaat(ALIAS[sky.key])) end
function W.weather(w, secs)
	local hash = vise.joaat(w.key)
	-- asking again for the weather that is already there makes the sky start over
	if not touched or not sky or sky.hash ~= hash then
		if sky and sky.held then call("MISC::_SET_WEATHER_TYPE_FROZEN", "b->", false) end
		call("MISC::SET_WEATHER_TYPE", "u32,b,b,b,f32,b,b->", hash, false, true, true, secs or 20, false, false)
		sky = { hash = hash, key = w.key, wait = (secs or 20) + 6, fixes = 0 }
	end
	touched = true
	call("MISC::SET_WIND_SPEED", "f32->", w.wind)
end
-- Under the name the game itself gave back: held under any other, its own rotation still moved on every 40 seconds.
local function pin(now)
	call("MISC::SET_WEATHER_TYPE", "u32,b,b,b,f32,b,b->", now, true, true, false, 0, false, false)
	call("MISC::_SET_WEATHER_TYPE_FROZEN", "b->", true)
	sky.held = true
end
-- The game can move on to weather of its own on a long flight. Looks every few seconds and puts the contract's back.
function W.hold_weather(dt, z)
	if not touched or not sky then return end
	sky.wait = sky.wait - dt
	if sky.wait > 0 then return end
	sky.wait = 5
	local now = call("MISC::GET_NEXT_WEATHER_TYPE_HASH_NAME", "->u32")
	if sky.sure == nil then
		sky.sure = is_ours(now) -- only trust the reading when it knew the weather we asked for
		vise.log(string.format("flight_deck: weather %s, reads 0x%08X%s", sky.key, now or 0, sky.sure and "" or ", not what was asked"))
		-- it has arrived: now it stays, instead of being the next one in the game's own rotation
		if sky.sure then pin(now) end
	elseif sky.loose and is_ours(now) then
		sky.loose = nil
		pin(now)
	elseif sky.sure and now and not is_ours(now) and sky.fixes < 8 then
		sky.fixes, sky.wait, sky.loose = sky.fixes + 1, 16, true
		vise.log(string.format("flight_deck: weather became 0x%08X at %.0f m, %s put back", now, z or 0, sky.key))
		if sky.held then call("MISC::_SET_WEATHER_TYPE_FROZEN", "b->", false) sky.held = nil end
		call("MISC::SET_WEATHER_TYPE", "u32,b,b,b,f32,b,b->", sky.hash, false, true, true, 10, false, false)
	end
end
function W.weather_reset()
	if not touched then return end
	touched, sky = false, nil
	call("MISC::CLEAR_OVERRIDE_WEATHER", "->")
	call("MISC::CLEAR_WEATHER_TYPE_PERSIST", "->")
	call("MISC::_SET_WEATHER_TYPE_FROZEN", "b->", false)
	call("MISC::SET_WIND_SPEED", "f32->", -1)
end
function W.lightning() call("MISC::FORCE_LIGHTNING_FLASH", "->") end

-- Telemetry -----------------------------------------------------------------------
-- Height above whatever is below. The game's own reading can stick at the wheel height for a whole flight (seen on the
-- jumbo: "20 ft" at 1,900 ft), so in the air it is checked four times a second against the ground or water underneath.
-- The probe starts under the belly, and where the ground isn't loaded the last known height of it is used.
local function height(v, t, dt)
	local said = call("ENTITY::GET_ENTITY_HEIGHT_ABOVE_GROUND", "h,b->f32", v, false) or 0
	if not W.in_air(v) then
		t.floor, t.floor_x, t.floor_y, t.stuck = t.z - said, t.x, t.y, 0
		return said
	end
	t.look = (t.look or 0) - dt
	if t.look <= 0 then
		t.look = 0.25
		if not t.floor or t.z - t.floor > 20 or (t.x - t.floor_x) ^ 2 + (t.y - t.floor_y) ^ 2 > 90000 then
			local g, w = W.ground(t.x, t.y, t.z - 12), W.water(t.x, t.y, t.z)
			if g and w then g = math.max(g, w) end
			g = g or w
			if g and g <= t.z then t.floor, t.floor_x, t.floor_y = g, t.x, t.y end
		end
	end
	local real = t.floor and t.z - t.floor or said
	if real > said + 15 then t.stuck = (t.stuck or 0) + dt else t.stuck = 0 end
	if t.stuck < 0.7 then return said end
	if not t.told then
		t.told = true
		vise.log(string.format("flight_deck: height reading stuck at %.1f m, using %.0f m from the ground below", said, real))
	end
	return real
end
-- Fills t from a vehicle: position, speed, climb, height, attitude in degrees.
function W.read(v, t, dt)
	local x, y, z = W.pos(v)
	if not x then return false end
	local vs = t.z and dt > 0 and (z - t.z) / dt or 0
	if math.abs(vs) > 200 then vs = 0 end
	local k = math.min(1, dt * 8)
	local smooth = (t.vs or 0) + (vs - (t.vs or 0)) * k
	t.jolt = dt > 0 and (smooth - (t.vs or 0)) / dt or 0
	t.vs = smooth
	t.x, t.y, t.z = x, y, z
	t.speed = W.speed(v)
	t.agl = height(v, t, dt)
	local fx, fy, fz = call("ENTITY::GET_ENTITY_FORWARD_VECTOR", "h->v3", v)
	if fx then
		t.fx, t.fy = fx, fy
		t.pitch = math.deg(math.asin(math.max(-1, math.min(1, fz))))
	end
	local rx, _, rz = call("ENTITY::GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS", "h,v3->v3", v, 1, 0, 0)
	if rx then t.roll = math.deg(math.asin(math.max(-1, math.min(1, rz - z)))) end
	t.air = W.in_air(v) and t.agl > 1.5
	return true
end

-- Everything this mod made or changed goes back.
-- No background polls after cancellation. Accepted, unclaimed spawns remain game-managed.
function W.cancel_spawns()
	for _, q in ipairs(queue) do q.dropped = true end
	queue = {}
	if active then unload(active) active = nil end
end
function W.cleanup()
	W.cancel_spawns()
	local list = {}
	for h in pairs(owned) do table.insert(list, h) end
	for _, h in ipairs(list) do W.release(h) end
	W.weather_reset()
end

return W
