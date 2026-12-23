--!nonstrict
-- Copyright (c) 2026 ywsav. All rights reserved. Not open source, do not reuse or re-upload: see LICENSE.txt.
-- The pilot identifies the paved centreline. Ground probes alone cannot distinguish grass.
local W = require("FlightWorld")
local R = require("FlightRules")
local Runway = {}
-- The jet appears AHEAD metres in front of the pilot. If that patch is taken, try a little further along.
local AHEAD, STEP = { 52, 92, 132, 172 }, 40
-- Only vehicles inside this circle can touch the jet. The pilot and a car beside them stay outside it.
local PAD = 42
-- Seconds (at 5 Hz) to wait for ground to stream in, and for a plane to taxi off the patch.
local LOAD_PAD, LOAD_FAR, TRAFFIC = 25, 8, 100
local SOLID = 17 -- map and objects. Vehicles are counted separately, so a landed plane is not a wall.

function Runway.aim(me, field)
	local x, y, z = W.pos(me)
	if not x or R.dist(x, y, field.x, field.y) >= field.r or math.abs(z - field.z) > 10 then
		return nil, "Go to the runway start"
	end
	if W.vehicle_of(me) or W.in_air(me) then return nil, "Stand on the runway on foot" end
	local fx, fy = W.call("ENTITY::GET_ENTITY_FORWARD_VECTOR", "h->v3", me)
	if not fx or not fy or not (fx*fx + fy*fy > 0.5 and fx*fx + fy*fy < 1.1) then
		return nil, "Face down the runway"
	end
	local h = math.atan2(-fx, fy)
	return { x=x, y=y, z=z, h=h, dx=-math.sin(h), dy=math.cos(h), me=me }
end

local function occupied(x, y, z, radius)
	for _, v in ipairs((W.near(x, y, z, radius, 2))) do
		local vx, vy = W.pos(v)
		if vx and R.dist(vx, vy, x, y) <= radius then return true end
	end
	return false
end

-- Run at 5 Hz, one 40 m section per step.
-- The patch under the jet must be open. Further down the strip, traffic is only reported, ground that has not
-- streamed in is accepted, and anything else is left to the pilot (scan.fallback: the spot, if they insist).
function Runway.scan(a, length)
	local scan = { progress = 0 }
	local pad, base, d, previous, retries, waited, trouble = 1, nil, -STEP, nil, 0, 0, nil
	local function point(at, side)
		return a.x + a.dx * at + a.dy * side, a.y + a.dy * at - a.dx * side
	end
	local function spot(z)
		local x, y = point(AHEAD[pad], 0)
		local function guard()
			if W.player() ~= a.me or W.ped_dead(a.me) then return false end
			local px, py = W.pos(a.me)
			-- Not under the jet, and still at the runway.
			if not px or R.dist(px, py, x, y) < PAD - 4 or R.dist(px, py, a.x, a.y) > 80 then return false end
			return not occupied(x, y, z, PAD)
		end
		return { x = x, y = y, z = z, h = a.h, guard = guard }
	end
	local function accept()
		scan.best = spot(base)
		return true
	end
	local function refuse(reason, z)
		scan.fallback = spot(z)
		return true, reason
	end
	-- The patch: ground, water and wing room at its near edge, middle and far edge.
	local function pad_step()
		local cx, cy = point(AHEAD[pad], 0)
		local x, y = point(AHEAD[pad] + d, 0)
		local gz = W.ground(x, y, a.z + 24)
		if not gz then
			if retries < LOAD_PAD then
				W.load_ground(x, y, a.z)
				retries = retries + 1
				return false
			end
			scan.unloaded = AHEAD[pad] + d
			pad = 1
			return refuse("Runway not loaded.", base or a.z - 1)
		end
		local why
		if d == -STEP then W.clear_parked(cx, cy, gz, PAD) end
		if d == -STEP and occupied(cx, cy, gz, PAD) then why = "traffic"
		elseif math.abs(gz - a.z) > 5 or (previous and math.abs(gz - previous) > 1.5) then why = "uneven" end
		if not why then
			for _, side in ipairs({ -34, -12, 12, 34 }) do
				local px, py = point(AHEAD[pad] + d, side)
				local g = W.ground(px, py, gz + 24)
				if g then
					local water = W.water(px, py, g + 1)
					if water and water > g + 0.4 then why = "wet" break end
					if math.abs(g - gz) > (math.abs(side) > 12 and 3 or 1.2) then why = "uneven" break end
				end
			end
		end
		if not why then
			local lx, ly = point(AHEAD[pad] + d, -34)
			local rx, ry = point(AHEAD[pad] + d, 34)
			for _, height in ipairs({ 5, 12 }) do
				if not W.clear_line(lx, ly, gz + height, rx, ry, gz + height, nil, SOLID) then why = "wings" break end
			end
		end
		if why then
			if why == "traffic" then scan.busy = true elseif pad == 1 then trouble = why end
			previous, d, retries, base = nil, -STEP, 0, nil
			if AHEAD[pad + 1] then pad = pad + 1 return false end
			pad = 1
			if scan.busy and waited < TRAFFIC then return false end
			if scan.busy then return true, "A vehicle is parked here. Move along the runway." end
			return refuse(trouble == "wet" and "Water ahead." or trouble == "wings" and "Not enough wing room." or "Uneven ground.", a.z - 1)
		end
		if d == 0 then base = gz end
		previous, retries, d = gz, 0, d + STEP
		scan.progress = 0.1 * (d + STEP) / STEP
		if d > STEP then
			scan.set, scan.busy, d = true, nil, d + AHEAD[pad]
		end
		return false
	end
	-- The takeoff path. d counts from the pilot.
	local function path_step()
		local rolled = d - AHEAD[pad]
		if rolled > length then return accept() end
		local x, y = point(d, 0)
		local gz = W.ground(x, y, previous + 24)
		if not gz then
			if retries < LOAD_FAR then
				W.load_ground(x, y, previous)
				retries = retries + 1
				return false
			end
			scan.unloaded = d
			return accept()
		end
		local bad = math.abs(gz - previous) > 1.5
		for _, side in ipairs({ -10, 10 }) do
			local px, py = point(d, side)
			local g = W.ground(px, py, gz + 24)
			if g and math.abs(g - gz) > 1.2 then bad = true end
		end
		local water = W.water(x, y, gz + 1)
		if water and water > gz + 0.4 then bad = true end
		for _, side in ipairs({ -10, 0, 10 }) do
			local ax, ay = point(d - STEP, side)
			local bx, by = point(d, side)
			if not W.clear_line(ax, ay, previous + 3, bx, by, gz + 3, nil, SOLID) then bad = true end
		end
		if bad then
			scan.short = rolled
			if rolled >= length * 0.7 then return accept() end
			return refuse("Only " .. math.max(0, rolled - STEP) .. " m clear ahead.", base)
		end
		if not scan.traffic and occupied(x, y, gz, 45) then scan.traffic = rolled end
		previous, d, retries = gz, d + STEP, 0
		scan.progress = 0.3 + 0.7 * math.min(1, rolled / length)
		return false
	end
	function scan.step()
		waited = waited + 1
		if scan.set then return path_step() end
		return pad_step()
	end
	return scan
end
return Runway
