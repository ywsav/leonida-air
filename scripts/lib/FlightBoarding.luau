--!nonstrict
-- Copyright (c) 2026 ywsav. All rights reserved. Not open source, do not reuse or re-upload: see LICENSE.txt.
-- Small stories while passengers board: one per flight, one question, answered by holding the action or letting it pass.
-- Every person uses the same walk as the rest of boarding, and nobody is added on top of the four-person limit.
local W = require("FlightWorld")
local Scenes = require("FlightScenes")
local D = require("FlightData")
local B = {}

local CHANCE, WAIT = 0.85, 8
-- ask: what the strip shows. yes: the action. on(d, c) and off(d, c) set what happens; points are out of 2000 a contract.
-- promise: { label, points, comfort } pays at the end if the cabin was at least that comfortable.
local STORIES = {
	{
		id = "late", modes = { airline = true, charter = true, tour = true }, who = "Gate",
		text = "We're one short. They're running for it now. Can you hold the door?",
		ask = "Late passenger", yes = "Hold the door",
		on = function(d, c)
			d.runner = { left = 9 }
			c.budget = c.budget - 20
			table.insert(d.gifts, { "Waited for a passenger", 140 })
			return "Thank you, Captain. We'll have to make up the time."
		end,
		off = function(d)
			table.insert(d.gifts, { "Left on time", 50 })
			return "Understood. Closing up without them."
		end,
	},
	{
		id = "nervous", modes = { airline = true, tour = true }, who = "Cabin crew",
		text = "There's a nervous flyer near the front. A word from you might help.",
		ask = "Nervous flyer", yes = "Say hello to them",
		on = function(d)
			d.promise = { "Calmed a nervous flyer", 200, 85 }
			return "They look better already. Keep it smooth for them."
		end,
		off = function(d)
			d.unease = 6
			return "All right. We'll keep an eye on them."
		end,
	},
	{
		id = "seat", modes = { airline = true }, who = "Cabin crew",
		text = "Two people, one seat. Shall we move one of them up to first class?",
		ask = "Overbooked seat", yes = "Give them the upgrade",
		on = function(d)
			table.insert(d.gifts, { "Free upgrade", -40 })
			d.promise = { "Grateful passenger", 180, 75 }
			return "You've made somebody's day."
		end,
		off = function(d)
			d.unease = 8
			return "They've found a seat at the back. They're not happy."
		end,
	},
	{
		id = "star", modes = { airline = true, charter = true }, who = "Cabin crew",
		text = "We have somebody famous aboard, and they want a quiet ride.",
		ask = "Famous passenger", yes = "Welcome them aboard",
		on = function(d)
			d.promise = { "Celebrity tip", 260, 92 }
			return "They liked that. No bumps, please."
		end,
		off = function() return "I'll tell them you're busy." end,
	},
	{
		id = "drunk", modes = { airline = true }, who = "Gate",
		text = "This one's had a few. Do you want him on your aircraft?",
		ask = "Rowdy passenger", yes = "Refuse boarding",
		on = function(d)
			table.insert(d.gifts, { "Kept the cabin calm", 60 })
			return "Good call. Security has him."
		end,
		off = function(_, c)
			local there = false
			for _, e in ipairs(c.events) do if e == "unruly" then there = true end end
			if not there then table.insert(c.events, "unruly") end
			return "He's aboard. Good luck."
		end,
	},
}
B.STORIES = STORIES

-- Called once when boarding starts to be planned. level: the In-Flight Events setting.
function B.plan(d, mode, rnd, level, last)
	d.gifts = {}
	if level == "calm" or rnd() > (level == "busy" and 1 or CHANCE) then return end
	local pool = {}
	for _, s in ipairs(STORIES) do
		if s.modes[mode] and s.id ~= last then table.insert(pool, s) end
	end
	if #pool == 0 then return end
	d.story = { s = pool[math.min(#pool, math.floor(rnd() * #pool) + 1)], step = "wait" }
end

local function answer(J, d, yes)
	local st = d.story
	st.step = "done"
	local line = (yes and st.s.on or st.s.off)(d, J.c)
	J.say(st.s.who, line)
	J.action = nil
	d.offer_skip()
end

-- Somebody running to the aircraft from further out. Gone from the list when they reach it or time is up.
local function run_in(J, d, dt)
	local r = d.runner
	r.left = r.left - dt
	if not r.asked then
		r.asked = true
		local around = 0
		for _, q in ipairs(d.people) do if q.ped or not q.done then around = around + 1 end end
		if around >= 4 then r.g = { done = true } return end -- a full apron: they come up unseen
		local x, y, z = W.pos(d.v)
		local h = x and W.heading(d.v)
		if not x or not h then d.runner = nil return end
		local off = J.def.size * 0.65 + 22
		local sd, fwd = Scenes.door(J.def, 1)
		local px, py = x + math.cos(h) * off * sd - math.sin(h) * fwd, y + math.sin(h) * off * sd + math.cos(h) * fwd
		local gz = W.ground(px, py, z + 5)
		if not gz or math.abs(gz - z) > (J.def.big and 10 or 4) then d.runner = nil return end
		local g = { rider = true, sent = true, delay = 0, late = true }
		r.g = g
		table.insert(d.people, g)
		table.insert(d.requests, W.spawn("ped", { D.people.tourist[1], D.people.tourist[2] }, px, py, gz + 1, h + math.pi / 2 * sd, function(p)
			g.done = true
			if not p then return end
			if J.departure ~= d or not W.valid(d.v) then W.delete(p, "ped") return end
			g.ped = p
			W.guest(p)
			local aim = Scenes.toward(d)
			W.approach(p, aim, aim ~= d.v and 2 or math.max(3, J.def.size * 0.35), 2.6)
		end))
		return
	end
	local g = r.g
	local arrived = g.done and not g.ped
	if g.ped then
		local x, y = W.pos(g.ped)
		local aim = Scenes.toward(d)
		local vx, vy = W.pos(aim)
		arrived = not x or not vx or (x - vx) ^ 2 + (y - vy) ^ 2 < (aim ~= d.v and 5 or J.def.size * 0.5) ^ 2
	end
	if arrived or r.left <= 0 then
		d.runner = nil
		J.say("Gate", "That's everyone. Doors closing.")
	end
end

-- True while boarding has to wait for the story.
function B.tick(J, d, dt)
	local st = d.story
	if not st or d.skip then return false end
	if st.step == "wait" then
		if d.t < 1.8 then return true end
		st.step, st.left = "ask", WAIT
		d.extra = WAIT + 9
		J.last_story = st.s.id
		vise.log("flight_deck: boarding story " .. st.s.id)
		J.say(st.s.who, st.s.text)
		J.ask(st.s.yes, function() if J.departure == d and st.step == "ask" then answer(J, d, true) end end)
		return true
	elseif st.step == "ask" then
		st.left = st.left - dt
		J.line = st.s.ask .. " (" .. math.max(0, math.ceil(st.left)) .. ")"
		if st.left <= 0 then answer(J, d, false) return d.runner ~= nil end
		return true
	end
	if d.runner then
		J.line = "Holding the door"
		run_in(J, d, dt)
		return true
	end
	J.line = "Boarding"
	return false
end

-- A welcome from the flight deck, offered while the doors close.
function B.greet(J, d)
	if d.skip or J.ride or J.c.pax < 1 or not d.gifts then return end
	J.ask("Welcome the passengers", function()
		if J.departure ~= d then return end
		J.say("You", J.c.mode == "tour" and "Welcome aboard. Cameras ready, belts on, and enjoy the view."
			or "Good day from the flight deck. We'll be on our way shortly. Sit back and enjoy the flight.")
		table.insert(d.gifts, { "Warm welcome", 40 })
		d.offer_skip()
	end)
end

-- Boarding is over and the flight has a score: hand over what was earned.
function B.apply(J, d)
	if not d.gifts or not J.c or not J.score then return end
	for _, g in ipairs(d.gifts) do J.bonus(g[1], g[2]) end
	if d.unease then J.score.comfort = math.max(0, J.score.comfort - d.unease) end
	if d.promise then J.promise = d.promise end
end

-- At the end of the contract.
function B.settle(J)
	local p = J.promise
	J.promise = nil
	if p and J.score.comfort >= p[3] then J.bonus(p[1], p[2]) end
end

return B
