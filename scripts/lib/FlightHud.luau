--!nonstrict
-- Leonida Air: the flight strip, the marker in the world, the result card and the black screen. Drawn with VISE's UI kit.
return function(UI, set)
	local H = { queue = {} }
	local Draw = UI.draw
	local BG, AMBER, WHITE, DIM, RED, GREEN = { 16, 20, 28, 0.80 }, { 255, 190, 92 }, { 246, 248, 250 }, { 168, 178, 192 }, { 255, 98, 84 }, { 128, 222, 158 }
	local TRACK = { 255, 255, 255, 0.16 }
	local view, telemetry, black, action, result = nil, nil, 0, nil, nil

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

	local W0 = 430
	local function strip()
		local v = view
		if not v or UI.busy() then return end
		local h = 78
		if v.fly then h = h + 28 end
		if v.brief then h = h + 24 * #v.brief end
		if v.bar then h = h + 34 end
		if action then h = h + 40 end
		local x, y = UI.width() - W0 - 44, 176
		Draw.rect(x, y, W0, h, BG)
		Draw.rect(x, y, 4, h, AMBER)
		local cx = x + 20
		text(v.title or "", cx, y + 11, 21, AMBER, nil, W0 - 100, true)
		if v.leg then text(v.leg, x + W0 - 18, y + 11, 21, DIM, "right") end
		text(v.line or "", cx, y + 40, 24, WHITE, nil, W0 - 40)
		local cy = y + 74
		if v.brief then
			for _, row in ipairs(v.brief) do
				text(row, cx, cy, 19, DIM, nil, W0 - 40)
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
			text("Hold " .. H.key .. "   " .. action.label, cx + 10, cy + 4, 20, WHITE, nil, W0 - 60, true)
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
			text(row[1], x + 26, ry, 21, row[3] and WHITE or DIM, nil, 330, row[3])
			text(row[2], x + w - 26, ry, 21, row[3] and AMBER or WHITE, "right", nil, row[3])
		end
	end

	local point = { 0, 0, 0 }
	local label = UI.label(point, "", { distance = false, color = AMBER })
	label:hide()

	H.key = "Y"
	-- One update a tick from the jobs.
	function H.update(J, T)
		view, telemetry, black, action = J.view(), T, J.black, J.action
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
			for i, l in ipairs(r.lines) do
				if #r.lines <= 6 or i <= 5 then table.insert(rows, { l[1], H.money(l[2]) }) else other = other + l[2] end
			end
			if other ~= 0 then table.insert(rows, { "Other", H.money(other) }) end
			table.insert(rows, { "Paid", H.money(r.paid or 0), true })
			if not r.paid then rows[#rows] = { "Owed", H.money(r.pay), true } end
			sub = r.stars .. " of 5 stars   +" .. r.xp .. " XP" .. (r.landing and "   " .. r.landing .. " landing" or "")
			if r.rank_up then table.insert(rows, { "Promoted", r.rank_up, true }) end
		end
		result = { ok = r.ok, title = r.title, sub = sub, rows = rows, left = r.pay and 14 or 7 }
	end
	function H.has_result() return result ~= nil end

	UI.hud(function(dt)
		if set.hud then strip() end
		card(dt)
		if black > 0.003 then Draw.rect(0, 0, UI.width(), UI.height(), { 0, 0, 0, math.min(1, black) }) end
	end)
	return H
end
