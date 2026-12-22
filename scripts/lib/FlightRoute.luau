--!nonstrict
-- Copyright (c) 2026 ywsav. All rights reserved. Not open source, do not reuse or re-upload: see LICENSE.txt.
-- An ordinary map waypoint for every stop of a contract. Set once per stop: take it off or place your own and it stays
-- that way until the next stop. A waypoint you had before the contract comes back afterward.
local W = require("FlightWorld")
local R = {}

local want, mine, own = nil, nil, nil
local ours = false -- one of ours has been on the map during this contract
local wait = 0

local function active()
	if W.call("MAP::IS_WAYPOINT_ACTIVE", "->b") ~= true then return nil end
	local x, y = W.call("MAP::_GET_WAYPOINT_COORDS", "->v3")
	return { x = x or 0, y = y or 0 }
end
local function same(a, b) return (a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 < 900 end
local function put(p) W.call("HUD::_SET_NEW_WAYPOINT_AT_COORD", "f32,f32,f32,i32->", p.x, p.y, p.z or 0, 0) end

function R.off()
	want = nil
	local m = mine
	mine = nil
	if not m then return end
	local a = active()
	if a and same(a, m) then W.call("MAP::SET_WAYPOINT_OFF", "->") end
end
function R.to(x, y, z)
	R.off()
	want, wait = { x = x, y = y, z = z, tries = 0 }, 0
end

-- where: the player's position. The game may need a moment between taking one off and placing the next.
function R.tick(dt, idle, where)
	if not want and not (idle and (own or ours)) then return end
	wait = wait - dt
	if wait > 0 then return end
	wait = 0.3
	if idle then
		local p = own
		own, want, ours = nil, nil, false
		if p and not active() then put(p) end
		return
	end
	local w = want
	local x, y = where()
	if (x - w.x) ^ 2 + (y - w.y) ^ 2 < 150 ^ 2 then want = nil return end -- already there
	local a = active()
	if a and w.sent then
		-- wherever the game pinned it, that one is ours
		mine, want, ours = a, nil, true
		vise.log("flight_deck: waypoint set")
	elseif a and (ours or w.tries >= 3) then
		want = nil -- placed by the player on the way
	elseif a then
		own, w.tries = a, w.tries + 1
		W.call("MAP::SET_WAYPOINT_OFF", "->")
	elseif w.sent and w.tries >= 3 then
		want = nil
		vise.log("flight_deck: waypoint not accepted")
	else
		w.sent, w.tries = true, w.tries + 1
		put(w)
	end
end

function R.shutdown()
	R.off()
	if own and not active() then put(own) end
	own, ours = nil, false
end

return R
