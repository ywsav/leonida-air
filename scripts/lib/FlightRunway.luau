--!nonstrict
-- The pilot identifies the paved centreline. Ground probes alone cannot distinguish grass.
local W = require("FlightWorld")
local R = require("FlightRules")
local Runway = {}
local OFFSET, HALF, STEP = 52, 40, 40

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

local function vacant(x, y, z, radius)
	local vehicles, complete = W.near(x, y, z, radius, 2)
	return complete and #vehicles == 0
end

-- Run at 5 Hz, one 40 m section per step. Never shorten, turn, or offset a failed line.
function Runway.scan(a, length)
	local scan = { progress = 0 }
	local d, previous, base, retries = -STEP, nil, nil, 0
	local function point(at, side)
		return a.x + a.dx * (OFFSET + at) + a.dy * side, a.y + a.dy * (OFFSET + at) - a.dx * side
	end
	local function wait_for_ground(x, y)
		if retries >= 3 then return true, "Runway not loaded. Try again." end
		W.load_ground(x, y, a.z)
		retries = retries + 1
		return false
	end
	local function confirm()
		if W.player() ~= a.me or W.vehicle_of(a.me) or W.ped_dead(a.me) then return false end
		local x, y, z = W.pos(a.me)
		if not x or R.dist(x,y,a.x,a.y) > 6 or math.abs(z-a.z) > 3 then return false end
		local sx, sy = point(0, 0)
		return vacant(sx, sy, base, 60)
	end
	function scan.step()
		local x, y = point(d, 0)
		local gz = W.ground(x, y, a.z + 24)
		if not gz then return wait_for_ground(x,y) end
		if math.abs(gz-a.z) > 5 or (previous and math.abs(gz-previous) > 1) then
			return true, "Uneven strip. Realign on pavement."
		end
		for _, side in ipairs({-HALF, -10, 0, 10, HALF}) do
			local px, py = point(d, side)
			local g = W.ground(px, py, gz + 24)
			if not g then return wait_for_ground(px,py) end
			local water = W.water(px, py, g + 1)
			if math.abs(g-gz) > (math.abs(side)==HALF and 2 or 0.8) or (water and water > g + 0.1) then
				return true, "Uneven or wet strip. Realign."
			end
		end
		if not vacant(x, y, gz, 48) then return true, "Runway traffic. Wait or realign." end
		local lx, ly = point(d, -HALF)
		local rx, ry = point(d, HALF)
		for _, height in ipairs({1.5, 6, 12}) do
			if not W.clear_line(lx,ly,gz+height,rx,ry,gz+height) then return true, "Wing clearance blocked. Realign." end
		end
		if previous then
			for _, side in ipairs({-40,-30,-20,-10,0,10,20,30,40}) do
				local ax, ay = point(d-STEP,side)
				local bx, by = point(d,side)
				local h = math.abs(side) <= 10 and 1.6 or 4
				if not W.clear_line(ax,ay,previous+h,bx,by,gz+h) then return true, "Obstacle ahead. Realign." end
			end
		end
		if d == 0 then base = gz end
		scan.progress = (d+STEP)/(length+STEP)
		if d >= length then
			if not base or not confirm() then return true, "Stand still on a clear runway." end
			local sx, sy = point(0,0)
			scan.best = { x=sx, y=sy, z=base, h=a.h, guard=confirm }
			return true
		end
		previous, d, retries = gz, d + STEP, 0
		return false
	end
	return scan
end
return Runway
