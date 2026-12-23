--!nonstrict
-- Copyright (c) 2026 ywsav. All rights reserved. Not open source, do not reuse or re-upload: see LICENSE.txt.
-- Radio calls you can hear. One at a time, as on a real radio; a warning cuts in on whatever is being said.
local Lines = require("FlightLines")
local V = {}
local ROOT = "LeonidaAir/voice/"
local LOUD = { on = 1, quiet = 0.45 }
local queue, now, now_urgent, broken = {}, nil, false, 0

local function urgent(text)
	return string.find(text, "^Missile") ~= nil or string.find(text, "^You're hit") ~= nil or string.find(text, "^You're taking") ~= nil or string.find(text, "^Bandit behind") ~= nil
end
-- The recording for a call, or nil. Numbers that can be anything are left out of the spoken version.
function V.find(who, text)
	text = string.gsub(text, "take %d+%% of the pay", "take your share of the pay")
	return Lines[who .. ": " .. text]
end
local function start(q)
	local ok, id = pcall(vise.audio.play_at, ROOT .. q.file .. ".opus", 0, 0, 0, { volume = q.volume, near = 5, far = 50 })
	if ok and id then now, now_urgent, broken = id, q.urgent, 0
	else
		-- no sound device, or a system without the decoder: a few tries, then it stays quiet
		now, broken = nil, broken + 1
		if broken == 3 then vise.log("flight_deck: radio voices can't be played here") end
	end
end
function V.say(who, text, mode)
	local volume = LOUD[mode]
	if not volume or broken >= 3 or not vise.audio or not vise.audio.play_at then return false end
	local file = V.find(who, text)
	if not file then return false end
	local q = { file = file, volume = volume, urgent = urgent(text), age = 0 }
	if q.urgent and now and not now_urgent then
		pcall(vise.audio.stop, now)
		now = nil
	end
	if q.urgent then table.insert(queue, 1, q) else table.insert(queue, q) end
	while #queue > 2 do table.remove(queue) end
	return true
end
function V.tick(dt)
	if now then
		local ok, on = pcall(vise.audio.playing, now)
		if ok and on then
			for i = #queue, 1, -1 do
				queue[i].age = queue[i].age + dt
				-- old news
				if queue[i].age > 4 then table.remove(queue, i) end
			end
			return
		end
		now = nil
	end
	local q = table.remove(queue, 1)
	if q then start(q) end
end
function V.stop()
	for i = #queue, 1, -1 do queue[i] = nil end
	if now then pcall(vise.audio.stop, now) end
	now = nil
end
return V
