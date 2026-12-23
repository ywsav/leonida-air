--!nonstrict
-- Copyright (c) 2026 ywsav. All rights reserved. Not open source, do not reuse or re-upload: see LICENSE.txt.
-- Leonida Air: the flight strip, the marker in the world, the result card and the black screen. Drawn with VISE's UI kit.
local Guide = require("FlightGuide")
local Fx = require("FlightFx")

return function(UI, set)
	local H = { queue = {} }
	local Draw = UI.draw
	local BG, AMBER, WHITE, DIM, RED, GREEN = { 16, 20, 28, 0.80 }, { 255, 190, 92 }, { 246, 248, 250 }, { 168, 178, 192 }, { 255, 98, 84 }, { 128, 222, 158 }
	local TRACK = { 255, 255, 255, 0.16 }
	local view, telemetry, black, action, result = nil, nil, 0, nil, nil
	local caption, waited = nil, 0

	function H.alt(m)
		if set.metric then return math.floor(m + 0.5) .. " m" end
		return math.floor(m * 3.28084 / 10 + 0.5) * 10 .. " ft"
	end
	function H.dist(m)
		if set.metric then
			if m < 1000 then return math.floor(m / 10 + 0.5) * 10 .. " m" end
			return string.format("%.1f km", m / 1000)
		end
		if m < 320 then return math.floor(m * 3.28084 / 50 + 0.5) * 50 .. " ft" end
		return string.format("%.1f mi", m / 1609.34)
	end
	-- A range of heights, rounded the way pilots say them.
	function H.band(lo, hi)
		if set.metric then
			local function r(v) return math.floor(v / 10 + 0.5) * 10 end
			return r(lo) .. "-" .. r(hi) .. " m"
		end
		local function r(v)
			local f = v * 3.28084
			local k = f < 1000 and 50 or 100
			local s = tostring(math.floor(f / k + 0.5) * k)
			return (string.gsub(s, "^(%d+)(%d%d%d)$", "%1,%2"))
		end
		return r(lo) .. "-" .. r(hi) .. " ft"
	end
	function H.speed(ms)
		if set.metric then return math.floor(ms * 3.6 + 0.5) .. " km/h" end
		return math.floor(ms * 2.23694 + 0.5) .. " mph"
	end
	function H.money(v)
		local s = tostring(math.floor(math.abs(v)))
		local n
		repeat s, n = string.gsub(s, "^(%d+)(%d%d%d)", "%1,%2") until n == 0
		return (v < 0 and "-$" or "$") .. s
	end

	local function text(s, x, y, size, color, align, max, bold)
		UI.text(s, x, y, { size = size, color = color, align = align, max_width = max, face = bold and "bold" or "plain" })
	end

	-- Long names get smaller letters instead of losing their end.
	local function fit(s, size, max, face)
		if not Draw.measure then return size end
		local w = Draw.measure(s, size, face)
		return w > max and math.max(size * 0.66, size * max / w) or size
	end

	-- Splits a sentence into lines that fit, so nothing is cut off.
	local function wrap(s, chars)
		local out, line = {}, ""
		for word in string.gmatch(s or "", "%S+") do
			if line ~= "" and #line + 1 + #word > chars then
				table.insert(out, line)
				line = word
			else line = line == "" and word or line .. " " .. word end
		end
		if line ~= "" then table.insert(out, line) end
		return out
	end
	H.wrap = wrap
	local note = nil
	-- While the strip is up its notes go inside it: the game's own notices would sit underneath. False when it is not up.
	function H.note(s)
		if not set.hud or not view then return false end
		note = { rows = wrap(s, 40), left = 7 }
		return true
	end

	local W0 = 430
	local function strip()
		local v = view
		if not v or UI.busy() then return end
		local h = 78
		if v.fly then h = h + 28 end
		if v.brief then h = h + 24 * #v.brief end
		if v.bar then h = h + 34 end
		if action then h = h + 40 end
		if note then h = h + 8 + 24 * #note.rows end
		local x, y = UI.width() - W0 - 44, 176
		Draw.rect(x, y, W0, h, BG)
		Draw.rect(x, y, 4, h, AMBER)
		local cx = x + 20
		local tw = W0 - (v.leg and 86 or 38)
		text(v.title or "", cx, y + 11, fit(v.title or "", 21, tw, "bold"), AMBER, nil, tw, true)
		if v.leg then text(v.leg, x + W0 - 18, y + 11, 21, DIM, "right") end
		local lw = W0 - (v.dist and not v.fly and 112 or 40)
		text(v.line or "", cx, y + 40, fit(v.line or "", 24, lw, "plain"), WHITE, nil, lw)
		local cy = y + 74
		if v.brief then
			for _, row in ipairs(v.brief) do
				text(row, cx, cy, fit(row, 19, W0 - 40, "plain"), DIM, nil, W0 - 40)
				cy = cy + 24
			end
		end
		if v.fly and telemetry then
			local s = H.alt(telemetry.agl or 0) .. "    " .. H.speed(telemetry.speed or 0)
			if v.dist then s = H.dist(v.dist) .. "    " .. s end
			text(s, cx, cy - 2, 20, DIM)
			cy = cy + 28
		elseif v.dist then
			text(H.dist(v.dist), x + W0 - 18, y + 40, 22, DIM, "right")
		end
		if v.bar then
			local c = v.bar.warn and RED or GREEN
			text(v.bar[2], cx, cy, 18, DIM, nil, W0 - 100)
			text(math.floor(v.bar[1] * 100 + 0.5) .. "%", x + W0 - 18, cy, 18, c, "right")
			Draw.rect(cx, cy + 22, W0 - 38, 5, TRACK)
			if v.bar[1] > 0.004 then Draw.rect(cx, cy + 22, (W0 - 38) * math.min(1, v.bar[1]), 5, c) end
			cy = cy + 34
		end
		if action then
			Draw.rect(cx, cy, W0 - 38, 30, { 255, 190, 92, 0.18 })
			local f = math.min(1, (action.held or 0) / 0.6)
			if f > 0 then Draw.rect(cx, cy, (W0 - 38) * f, 30, { 255, 190, 92, 0.55 }) end
			text(action.own and action.label .. "   " .. (action.near and H.fire_near or H.fire) or "Hold " .. H.key .. "   " .. action.label, cx + 10, cy + 4, 20, WHITE, nil, W0 - 60, true)
			cy = cy + 40
		end
		if note then
			for i, row in ipairs(note.rows) do text(row, cx, cy + 4 + (i - 1) * 24, 19, AMBER, nil, W0 - 40) end
		end
	end

	-- The guide: a small panel above the strip. On the way it shows how high to cruise; near a runway it is a little
	-- map with your nose up: bring the runway straight above the plane and you are lined up.
	local GH, SCOPE = 110, 94
	-- the part of a line inside a box, or nil
	local function clip(x1, y1, x2, y2, bx, by, w, h)
		local dx, dy, t0, t1 = x2 - x1, y2 - y1, 0, 1
		for _, e in ipairs({ { -dx, x1 - bx }, { dx, bx + w - x1 }, { -dy, y1 - by }, { dy, by + h - y1 } }) do
			local p, q = e[1], e[2]
			if math.abs(p) < 1e-6 then if q < 0 then return nil end
			elseif p < 0 then t0 = math.max(t0, q / p)
			else t1 = math.min(t1, q / p) end
		end
		if t0 >= t1 then return nil end
		return x1 + dx * t0, y1 + dy * t0, x1 + dx * t1, y1 + dy * t1
	end
	local function line(x1, y1, x2, y2, thick, c, bx, by)
		local a, b, d, e = clip(x1, y1, x2, y2, bx, by, SCOPE, SCOPE)
		if a then Draw.line(a, b, d, e, thick, c) end
	end
	local function guide()
		local g = view and view.guide
		if not g or UI.busy() then return end
		local x, y = UI.width() - W0 - 44, 176 - GH - 6
		Draw.rect(x, y, W0, GH, BG)
		Draw.rect(x, y, 4, GH, AMBER)
		local bx, by, tx, tw = x + 14, y + 8, x + 122, W0 - 138
		Draw.rect(bx, by, SCOPE, SCOPE, { 255, 255, 255, 0.07 })
		if g.sky then
			-- radar: you in the middle, nose up
			local cx, cy = bx + SCOPE / 2, by + SCOPE / 2
			local m = math.max(0.01, math.sqrt(g.me.dx ^ 2 + g.me.dy ^ 2))
			local fx, fy = g.me.dx / m, g.me.dy / m
			Draw.rect(cx - 0.5, by + 4, 1, SCOPE - 8, TRACK)
			Draw.rect(bx + 4, cy - 0.5, SCOPE - 8, 1, TRACK)
			for _, o in ipairs(g.dots) do
				local dx, dy = o.x - g.me.x, o.y - g.me.y
				local rx, ry = dx * fy - dy * fx, dx * fx + dy * fy
				local n = math.max(1, math.sqrt(rx * rx + ry * ry))
				-- closer ones get more room
				local k = math.min(1, math.sqrt(n / 2400)) * (SCOPE / 2 - 5) / n
				local px, py = cx + rx * k, cy - ry * k
				local s = o.mark and 8 or 6
				Draw.rect(px - s / 2, py - s / 2, s, s, o.side == "foe" and RED or o.side == "friend" and GREEN or AMBER)
			end
			Draw.rect(cx - 1.5, cy - 5, 3, 11, WHITE)
			Draw.rect(cx - 5, cy - 1, 10, 3, WHITE)
			local say, c = "Look for them", WHITE
			if g.tail then say = g.mate or "Wingman with you"
			elseif g.shot then say, c = "Missile away", AMBER
			elseif g.target then
				if g.lock >= 1 then say, c = g.missiles > 0 and "LOCKED" or "Locked, no missiles", GREEN else say, c = "Locking " .. math.floor(g.lock * 100) .. "%", AMBER end
			elseif g.clock then say = (g.word or "Bandit") .. " at " .. g.clock .. " o'clock" end
			text(say, tx, y + 7, 22, c, nil, tw, true)
			if g.n then text(H.dist(g.n) .. (not g.up and "" or g.up > 60 and ", above you" or g.up < -60 and ", below you" or ", level"), tx, y + 34, 18, DIM, nil, tw) end
			if not g.tail then text((g.weapon == "gun" and "Cannon   Missiles " or "Missiles ") .. g.missiles, tx, y + 57, 18, g.missiles > 0 and DIM or RED, nil, tw) end
			if g.alert then text(g.alert, tx, y + 80, 18, RED, nil, tw) end
			if g.mate and not g.alert and not g.tailed then text(g.mate, tx, y + 80, 18, GREEN, nil, tw) end
			if g.tailed then text("On your tail! Break " .. g.tailed.side, tx, y + 80, 18, RED, nil, tw) end
		elseif g.land then
			local n = math.max(0.01, math.sqrt(g.fx ^ 2 + g.fy ^ 2))
			local fx, fy, w = g.fx / n, g.fy / n, g.w
			-- metres to the right of the nose and ahead of it, then sized so that the whole way in fits
			local function at(wx, wy)
				local dx, dy = wx - g.x, wy - g.y
				return dx * fy - dy * fx, dx * fx + dy * fy
			end
			local pts = { { 0, 0 } }
			for k = 2, #(g.path or {}) do
				local a, b = at(g.path[k].x, g.path[k].y)
				table.insert(pts, { a, b })
			end
			local e1, f1 = at(w.x, w.y)
			local e2, f2 = at(w.x + w.ux * w.len, w.y + w.uy * w.len)
			local x0, x1, y0, y1 = math.min(-250, e1, e2), math.max(250, e1, e2), math.min(-120, f1, f2), math.max(250, f1, f2)
			for _, p in ipairs(pts) do x0, x1, y0, y1 = math.min(x0, p[1]), math.max(x1, p[1]), math.min(y0, p[2]), math.max(y1, p[2]) end
			local k = (SCOPE - 18) / math.max(x1 - x0, y1 - y0)
			local ox, oy = bx + SCOPE / 2 - (x0 + x1) / 2 * k, by + SCOPE / 2 + (y0 + y1) / 2 * k
			line(ox + e1 * k, oy - f1 * k, ox + e2 * k, oy - f2 * k, 5, g.lined and GREEN or WHITE, bx, by)
			-- the way to fly, curves included
			if not g.over then
				for i = 2, #pts do
					local last = i == #pts -- green: the straight part, where you slow down
					line(ox + pts[i - 1][1] * k, oy - pts[i - 1][2] * k, ox + pts[i][1] * k, oy - pts[i][2] * k, last and 3 or 2, last and GREEN or AMBER, bx, by)
				end
			end
			-- you, nose up
			Draw.rect(ox - 1.5, oy - 7, 3, 15, WHITE)
			Draw.rect(ox - 7, oy - 1, 14, 3, WHITE)
			Draw.rect(ox - 3.5, oy + 6, 7, 2, WHITE)
			local t = math.abs(g.turn)
			local say
			if g.over then say = "Over the runway"
			elseif g.lined then say = "Lined up"
			elseif t > 150 then say = g.turn > 0 and "Turn around, left" or "Turn around, right"
			elseif t > 60 then say = (g.turn > 0 and "Wide left turn, " or "Wide right turn, ") .. math.floor(t / 10 + 0.5) * 10
			elseif t > 7 then say = (g.turn > 0 and "Turn left " or "Turn right ") .. math.max(10, math.floor(t / 10 + 0.5) * 10)
			elseif math.abs(g.after) > 15 then say = "Straight, then " .. (g.after > 0 and "left " or "right ") .. math.floor(math.abs(g.after) / 10 + 0.5) * 10
			else say = "Hold this heading" end
			text(say, tx, y + 7, 22, (g.lined or g.over) and GREEN or WHITE, nil, tw, true)
			text("Runway " .. string.format("%02d", g.number) .. (g.short and "  short" or "") .. "   " .. H.dist(math.max(0, g.go)), tx, y + 34, 18, DIM, nil, tw)
			local s, c = "Height is good", GREEN
			if g.over then s, c = "Ease down and brake", DIM
			elseif g.radar then
				if g.high then s, c = "Radar! Get under " .. H.alt(g.radar), RED else s = "Low enough for the radar" end
			elseif g.high then s, c = "Too high, aim for " .. H.alt(g.alt), RED
			elseif g.low then s, c = "Too low, aim for " .. H.alt(g.alt), RED end
			text(s, tx, y + 57, 18, c, nil, tw)
			local gas, how = Guide.throttle(g, H.speed)
			text(gas, tx, y + 80, 18, how == 1 and GREEN or how == 2 and AMBER or RED, nil, tw)
		else
			-- a height scale with the band to be in
			local top = math.max(g.hi * 1.5, 150)
			local function at(v) return by + SCOPE - 4 - (SCOPE - 8) * math.max(0, math.min(1, v / top)) end
			local cx = bx + SCOPE / 2
			Draw.rect(cx - 1, by + 4, 2, SCOPE - 8, TRACK)
			Draw.rect(cx - 9, at(g.hi), 18, at(g.lo) - at(g.hi), { 128, 222, 158, 0.45 })
			Draw.rect(cx - 16, at(g.agl) - 1.5, 32, 3, WHITE)
			text("Cruise " .. H.band(g.lo, g.hi), tx, y + 7, 22, WHITE, nil, tw, true)
			text(g.why, tx, y + 34, 18, DIM, nil, tw)
			local s, c = "At a good height", GREEN
			if g.agl < g.lo * 0.93 then s, c = "Climb when you can", AMBER elseif g.agl > g.hi * 1.07 then s, c = "Come down a little", AMBER end
			text(s, tx, y + 57, 18, c, nil, tw)
		end
	end

	local function card(dt)
		local r = result
		if not r then return end
		r.left = r.left - dt
		if r.left <= 0 then result = nil return end
		if UI.busy() then return end
		local rows = r.rows
		local w, h = 560, 122 + #rows * 27
		local x, y = (UI.width() - w) / 2, 150
		Draw.rect(x, y, w, h, { 16, 20, 28, 0.90 })
		Draw.rect(x, y, w, 4, r.ok and AMBER or RED)
		text(r.title, x + 26, y + 20, 32, WHITE, nil, w - 52, true)
		text(r.sub, x + 26, y + 60, 21, DIM, nil, w - 52)
		for i, row in ipairs(rows) do
			local ry = y + 98 + (i - 1) * 27
			text(row[1], x + 26, ry, 21, row[3] and WHITE or DIM, nil, row.wide and w - 52 or 330, row[3])
			if not row.wide then text(row[2], x + w - 26, ry, 21, row[3] and AMBER or WHITE, "right", nil, row[3]) end
		end
	end

	local point = { 0, 0, 0 }
	local label = UI.label(point, "", { distance = false, color = AMBER })
	label:hide()

	H.key, H.fire, H.fire_near = "Y", "Y", "Y"
	-- One update a tick from the jobs.
	function H.update(J, T)
		view, telemetry, black, action = J.view(), T, J.black, J.action
		caption = J.phase == "roof" and "Going up" or nil
		local m = J.marker
		if m and view and set.hud and (view.fly or J.phase == "board" or J.aiming) then
			point[1], point[2], point[3] = m.x, m.y, m.z
			if label.text ~= m.label then label:set({ text = m.label }) end
			label:show()
		else
			label:hide()
		end
	end
	function H.result(r)
		local rows = {}
		local sub = r.why or ""
		if r.pay then
			-- the kit draws a letter per sprite, so only the lines that matter
			local other = 0
			-- the biggest ones by name, in their own order, the small change together
			local size = {}
			for i, l in ipairs(r.lines) do size[i] = i == 1 and 1e9 or math.abs(l[2]) end
			local order = {}
			for i in ipairs(size) do order[i] = i end
			table.sort(order, function(a, b) return size[a] > size[b] end)
			local keep = {}
			for n, i in ipairs(order) do keep[i] = #r.lines <= 8 or n <= 7 end
			for i, l in ipairs(r.lines) do
				if keep[i] then table.insert(rows, { l[1], H.money(l[2]) }) else other = other + l[2] end
			end
			if other ~= 0 then table.insert(rows, { "Other", H.money(other) }) end
			table.insert(rows, { r.banked and "Paid to your bank" or "Paid", H.money(r.paid or 0), true })
			if not r.paid then rows[#rows] = { "Owed", H.money(r.pay), true } end
			sub = r.stars .. " of 5 stars   +" .. r.xp .. " XP" .. (r.landing and "   " .. r.landing .. " landing" or "")
			if r.rank_up then table.insert(rows, { "Promoted", r.rank_up, true }) end
		end
		if not r.pay then
			local lines = wrap(sub, 44)
			sub = lines[1] or ""
			for i = 2, #lines do table.insert(rows, { lines[i], "", wide = true }) end
		end
		result = { ok = r.ok, title = r.title, sub = sub, rows = rows, left = r.pay and 14 or 7 + #rows * 2 }
	end
	function H.has_result() return result ~= nil end

	-- gunfire and missiles, drawn where they are in the world
	local function fight()
		if #Fx.rounds == 0 or UI.busy() then return end
		local w, h = UI.width(), UI.height()
		local T = telemetry or {}
		Fx.draw(function(x1, y1, x2, y2, near)
			x1, y1, x2, y2 = x1 * w, y1 * h, x2 * w, y2 * h
			-- a hot core, and close by the glow around it
			if near > 0.45 then Draw.line(x1, y1, x2, y2, 1.5 + 4 * near, { 255, 120, 40, 0.22 * near }) end
			Draw.line(x1, y1, x2, y2, 0.8 + 1.4 * near, { 255, 226, 186, 0.35 + 0.55 * near })
		end, T.x, T.y, T.z)
	end
	UI.hud(function(dt)
		if view and view.fly then fight() end
		if note then
			note.left = note.left - dt
			if note.left <= 0 or not view then note = nil end
		end
		if set.hud then guide() strip() end
		card(dt)
		if black > 0.003 then Draw.rect(0, 0, UI.width(), UI.height(), { 0, 0, 0, math.min(1, black) }) end
		waited = black > 0.98 and waited + dt or 0
		if caption and waited > 0.3 then UI.text(caption .. string.rep(".", 1 + math.floor(waited * 2) % 3), UI.width() / 2, UI.height() / 2 - 16, { size = 30, color = { 235, 235, 235, 0.9 }, align = "center", face = "plain" }) end
	end)
	return H
end
