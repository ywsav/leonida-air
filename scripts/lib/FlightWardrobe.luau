--!nonstrict
-- Copyright (c) 2026 ywsav. All rights reserved. Not open source, do not reuse or re-upload: see LICENSE.txt.
-- Leonida Air: the pilot's uniform. A real character in that uniform is brought in out of sight, only their clothes are
-- copied over a copy of the player's own look, and the player's clothes go back on after the contract.
-- Steps follow VISE's luau-cookbook ("Dressing a Ped From an Outfit Collection"). No game calls while there is nothing to change.
local W = require("FlightWorld")
local D = require("FlightData")
local NOTHING = "0x0000000000000000"

-- Clothing by part of the body. Each value is a category of the game's own wardrobe (joaat of the name beside it).
local PARTS = {
	{ id = "whole", 0xAC82AD6B, 0xE067789F, 0x596DBAB8, 0x1FA32872 }, -- fullbody, dress, costume, swimsuit
	{ id = "top", 0x1B3E549C, 0xB7174333, 0x3F50F104, 0x690FFEE0, 0x70D4BE6A, 0xB82D0DBA, 0xE06D30CE, 0x34596CE1, 0x96B79275 }, -- shirts, tshirts, tanktops, sweatshirts, hoodies, jackets, coats, basetops, bodice
	{ id = "over", 0x485EE834, 0xAC641C9A, 0xF8BB65BE, 0x62835DE4, 0x877A2CF7, 0x76F0E272, 0x5FC29285,
		0x3F7F3587, 0xF833735A, 0xF964BFB7, 0x5374A87E }, -- vests, gilets, armortorso, loadout, suspenders, aprons, neckwear, badges, pins, tags, patches
	{ id = "legs", 0x1D4C528A, 0x917311A8, 0xA0E3AB7F, 0x4E347DC1 }, -- pants, shorts, skirts, basebottoms
	{ id = "belt", 0xA6D134C6, 0x44ED15BF, 0x2BBA24D3, 0xCB9390D3, 0x0BEFAAF4, 0xE193801E, 0x8E88BCDE }, -- belts, belt, beltbuckles, beltattachments, holsterswaist, holstersleg, armorleg
	{ id = "feet", 0xD7C6BADD, 0x777EC6EF, 0x7B420F92 }, -- shoes, boots, socks
	{ id = "hat", 0x9925C067, 0x119F1244, 0xB8F8D0AE, 0xBF718B3A, 0x7505EF42, 0xBCC9A791 }, -- hats, helmets, bandanas, wraps, masks, headphones
	{ id = "eyes", 0xD49A5421, 0x7A4CDFC3, 0xAA762282 }, -- shades, goggles, specs
	{ id = "hands", 0xEABE0032 }, -- gloves
	{ id = "bags", 0xA0D27180, 0x8D150D40, 0xB57E3AA1, 0x36F78B53, 0xBC87A0F7, 0x9BD332FB, 0xECA1A362, 0x1ED4D745 }, -- backpacks, handbags, dufflebags, bagstraps, slings, holsters, parachutes
}
-- Taken off even when the uniform brings nothing for that part.
local ALWAYS = { over = true, belt = true, hat = true, hands = true, bags = true }

return function(host, J)
	local M = {}
	local set = host.settings
	local job, plans, contract, last = nil, {}, false, nil
	-- Survives a script reload, per lead ("m" Jason, "f" Lucia): a live copy of their look, and the lists to check it against.
	local saved = {}
	local on_disk = vise.storage.get("wardrobe")
	if type(on_disk) == "table" then
		if on_disk.suit and on_disk.sex then on_disk = { [on_disk.sex] = on_disk } end -- 0.3.0 kept one
		for _, sex in ipairs({ "m", "f" }) do
			local k = on_disk[sex]
			if type(k) == "table" and type(k.suit) == "table" and type(k.own) == "table" and type(k.clothes) == "table" then saved[sex] = k end
		end
	end

	local function keep()
		if next(saved) then vise.storage.set("wardrobe", saved) else vise.storage.remove("wardrobe") end
	end
	local function say(text) vise.log("flight_deck: wardrobe " .. text) end

	-- Collections -------------------------------------------------------------------
	local function free(c) if c then W.call("MISC::_RELEASE_OUTFIT_COLLECTION", "i32->", c) end end
	local function copy(ped)
		local c = W.call("MISC::_REQUEST_OUTFIT_COLLECTION", "->i32")
		if type(c) ~= "number" or c == 0 or c == -1 or c == 65535 then return nil end
		if W.call("MISC::_COPY_PED_OUTFIT_TO_COLLECTION", "h,i32->b", ped, c) == true then return c end
		free(c)
		return nil
	end
	local function items(c)
		local out = {}
		for i = 0, 159 do
			local v = W.call("VISE::_GET_OUTFIT_COLLECTION_ITEM", "i32,i32->u64", c, i)
			if type(v) ~= "string" or v == NOTHING then break end
			table.insert(out, v)
		end
		return out
	end
	local function lookup(list)
		local s = {}
		for _, v in ipairs(list) do s[v] = true end
		return s
	end
	-- Takes one part's clothes out of a collection. Returns what came out and what is left.
	local function take(c, part, before)
		for _, tag in ipairs(part) do
			local n = 0
			while n < 24 and W.call("MISC::_REMOVE_OUTFIT_COLLECTION_ITEMS_WITH_TAG", "i32,u32->b", c, tag) == true do n = n + 1 end
		end
		local after = items(c)
		local left, out = lookup(after), {}
		for _, v in ipairs(before) do if not left[v] then table.insert(out, v) end end
		return out, after
	end
	local function insert(c, list)
		for _, v in ipairs(list) do W.call("MISC::_INSERT_OUTFIT_COLLECTION_ITEM", "i32,u64->b", c, v) end
		local has = lookup(items(c))
		for _, v in ipairs(list) do if not has[v] then return false end end
		return true
	end
	-- How much of a list the ped is wearing, 0 to 1.
	local function wearing(list, now)
		if #list == 0 then return 0 end
		local has, n = lookup(now), 0
		for _, v in ipairs(list) do if has[v] then n = n + 1 end end
		return n / #list
	end

	local function who(ped) return W.male(ped) and "m" or "f" end
	-- The ped of one lead, whether you play them or they are your partner.
	local function lead(sex)
		local me = W.player()
		if me and who(me) == sex then return me end
		local p = me and W.partner()
		if p and who(p) == sex then return p end
		return nil
	end
	local function add(p) table.insert(plans, p) end
	local function on_foot(me) return not W.vehicle_of(me) and not W.in_air(me) and not W.in_water(me) and not W.ped_dead(me) end

	local function drop(why)
		local j = job
		job = nil
		if not j then return end
		if why then say(why) end
		W.drop(j.q)
		if j.donor then W.delete(j.donor, "ped") end
		free(j.src)
		free(j.dst)
		if j.fresh then free(j.fresh.coll) end
	end
	local function forget(sex)
		if saved[sex] then free(saved[sex].coll) end
		saved[sex] = nil
		keep()
	end

	-- Putting a finished collection on ------------------------------------------------
	local function load(j, c)
		if W.call("VISE::_LOAD_OUTFIT_COLLECTION", "i32->b", c) ~= true then return false end
		j.load, j.step, j.t = c, "load", 0
		return true
	end
	-- true once on, false when refused, nil while it loads
	local function apply(j, me)
		local req = W.call("MISC::_GET_APPEARANCE_OF_OUTFIT_COLLECTION", "i32->h", j.load)
		if type(req) ~= "string" or req == W.NONE then return nil end
		if W.call("MISC::_HAS_OUTFIT_REQUEST_LOADED", "h->b", req) ~= true then return nil end
		return W.call("INVENTORY::_APPLY_INVENTORY_ITEM_TO_PED", "h,h,b->b", me, req, false) == true
	end

	-- Into uniform --------------------------------------------------------------------
	local function wear(look, me, sex)
		local you = W.player()
		local x, y, z = W.pos(you)
		if not x then return false end
		local h = W.heading(you)
		local bx, by = x + math.sin(h) * 4, y - math.cos(h) * 4
		local gz = W.ground(bx, by, z + 1.5)
		if not gz or math.abs(gz - z) > 2.5 then bx, by, gz = x + math.sin(h) * 1.5, y - math.cos(h) * 1.5, z - 1 end
		local j = { kind = "wear", look = look, sex = sex, me = me, step = "bring", t = 0, part = 1, got = {} }
		job = j
		say("bringing " .. look.id .. " (" .. sex .. ")")
		j.q = W.spawn("ped", { look[sex] }, bx, by, gz + 1, h, function(p)
			if job ~= j then W.delete(p, "ped") return end
			if not p then j.failed = true return end
			W.call("ENTITY::SET_ENTITY_VISIBLE", "h,b->", p, false)
			W.call("ENTITY::SET_ENTITY_COLLISION", "h,b,b,b->", p, false, false, false)
			W.freeze(p, true)
			W.invincible(p, true)
			W.calm(p)
			j.donor, j.step, j.t = p, "settle", 0
		end)
		j.q.hidden = true
		return true
	end
	local function build(j)
		local g = j.got
		if #g.whole == 0 and (#g.top == 0 or #g.legs == 0) then return "that character came without a full uniform" end
		j.dst = copy(j.me)
		if not j.dst then return "your look could not be copied" end
		local mine = items(j.dst)
		local own, off = mine, {}
		for _, part in ipairs(PARTS) do
			local id = part.id
			local clear = ALWAYS[id] or #g[id] > 0 or id == "whole" or (#g.whole > 0 and (id == "top" or id == "legs"))
			if clear then
				local out
				out, mine = take(j.dst, part, mine)
				for _, v in ipairs(out) do table.insert(off, v) end
			end
		end
		local suit = {}
		for _, part in ipairs(PARTS) do for _, v in ipairs(g[part.id]) do table.insert(suit, v) end end
		if not insert(j.dst, suit) then return "a piece of the uniform did not load" end
		j.suit = suit
		if not saved[j.sex] then
			local c = copy(j.me)
			if not c then return "your clothes could not be saved" end
			j.fresh = { sex = j.sex, coll = c, own = own, clothes = off }
		end
		say(#suit .. " pieces on, " .. #off .. " of yours off, " .. #j.rest .. " left on the character")
		if not load(j, j.dst) then return "the game refused the uniform" end
		return nil
	end
	local function give_up(j, why)
		drop("stopped: " .. why)
		if (j.tries or 0) < 2 then add({ sex = j.sex, look = j.look, mate = j.mate, wait = 5, tries = (j.tries or 0) + 1, loud = j.loud })
		elseif not j.mate then host.note("The uniform didn't load here. Try Wardrobe > Try It On in a quieter spot.") end
	end
	local function wear_tick(j)
		if j.failed then give_up(j, "nobody could be brought in") return end
		if j.step == "bring" then if j.t > 25 then give_up(j, "timed out") end return end
		if not W.valid(j.donor) then give_up(j, "the character left") return end
		if j.step == "settle" then
			if j.t < 1 then return end
			j.src = copy(j.donor)
			if not j.src then give_up(j, "no copy of the uniform") return end
			j.rest, j.step = items(j.src), "sort"
		elseif j.step == "sort" then
			local part = PARTS[j.part]
			if part then
				j.got[part.id], j.rest = take(j.src, part, j.rest)
				j.part = j.part + 1
				return
			end
			local why = build(j)
			if why then give_up(j, why) end
		elseif j.step == "load" then
			local ok = apply(j, j.me)
			if ok == nil and j.t < 6 then return end
			if not ok then give_up(j, ok == nil and "it did not load in time" or "it was refused") return end
			if j.fresh then saved[j.sex], j.fresh = j.fresh, nil end
			local kept = saved[j.sex]
			kept.suit, kept.look, kept.stuck = j.suit, j.look.id, nil
			keep()
			local look = j.look
			drop()
			say("wearing " .. look.id .. " (" .. j.sex .. ")")
			if j.loud then host.note(look.label .. " uniform on.") end
		end
	end

	-- Back into own clothes -------------------------------------------------------------
	local function restore(me, sex, loud)
		local kept = saved[sex]
		local now = copy(me)
		if not now then return false end
		local list = items(now)
		if wearing(kept.suit, list) < 0.5 then
			-- Changed since, at a shop or by the game. Leave it alone.
			free(now)
			say("you changed clothes yourself")
			forget(sex)
			return true
		end
		local j = { kind = "own", me = me, sex = sex, t = 0, dst = now, loud = loud }
		job = j
		local c = kept.coll
		if c then
			local there = items(c)
			if #there ~= #kept.own or wearing(kept.own, there) < 1 then c = nil end
		end
		if not c then
			-- The live copy went with the last game session: put it together again from the list.
			kept.coll = nil
			local left, back, suit = list, {}, lookup(kept.suit)
			for _, v in ipairs(kept.clothes) do table.insert(back, v) end
			for _, part in ipairs(PARTS) do
				local out
				out, left = take(now, part, left)
				-- anything of yours the uniform left on stays
				for _, v in ipairs(out) do if not suit[v] then table.insert(back, v) end end
			end
			if #kept.clothes > 0 and insert(now, back) then c = now end
		end
		if not c or not load(j, c) then
			drop("your own clothes are not available")
			kept.stuck = true
			keep()
			host.note("Your own clothes couldn't be brought back. Change at any wardrobe.")
			return false
		end
		return true
	end
	local function own_tick(j)
		local kept = saved[j.sex]
		local ok = apply(j, j.me)
		if ok == nil and j.t < 6 then return end
		drop()
		if ok then
			say("own clothes back on (" .. j.sex .. ")")
			forget(j.sex)
			if j.loud then host.note("Back in your own clothes.") end
		else
			kept.stuck = true
			keep()
			host.note("Your own clothes didn't go back on. Try Wardrobe > Back to My Own Clothes.")
		end
	end

	-- What to wear ----------------------------------------------------------------------
	function M.pick(c)
		if set.uniform == "own" or c.mode == "passenger" then return nil end
		if set.uniform ~= "match" then return D.find(D.looks, set.look) or D.looks[1] end
		local by = D.dress[c.mode] or {}
		local list = by[D.area(c.start)] or by.any or { "captain" }
		local pool = {}
		for _, id in ipairs(list) do if id ~= last or #list == 1 then table.insert(pool, id) end end
		return D.find(D.looks, pool[math.floor(host.rnd() * #pool) % #pool + 1])
	end
	local function undress(wait, loud)
		plans = {}
		for _, sex in ipairs({ "m", "f" }) do
			if saved[sex] and (loud or not saved[sex].stuck) then add({ sex = sex, own = true, wait = wait, loud = loud }) end
		end
	end
	local function dress(look, wait, loud)
		plans = {}
		local me = W.player()
		if not me then return end
		local sex = who(me)
		add({ sex = sex, look = look, wait = wait, loud = loud })
		-- your partner next, in the same uniform, whenever they are with you
		if set.crew then add({ sex = sex == "m" and "f" or "m", look = look, wait = wait + 0.5, mate = true }) end
	end
	function M.begin(c)
		contract = true
		local look = M.pick(c)
		if look then
			last = look.id
			dress(look, 0.3)
		else undress(0.3) end
	end
	function M.try(look) dress(look, 0.3, true) end
	function M.own_clothes()
		if not next(saved) then return false end
		for _, k in pairs(saved) do k.stuck = nil end
		undress(0.2, true)
		return true
	end
	-- A setting changed during a contract.
	function M.refresh()
		if J.busy() and J.c then
			local was = last
			last = nil
			M.begin(J.c)
			if set.uniform == "match" and not last then last = was end
			for _, p in ipairs(plans) do p.wait = p.wait + 0.8 end
			if not set.crew then
				for sex in pairs(saved) do
					local p = lead(sex)
					if p and p ~= W.player() then add({ sex = sex, own = true, wait = 1 }) end
				end
			end
		end
	end

	-- Tries one plan. True when it is finished with (done, started or pointless).
	local function attempt(p)
		local phase = J.phase
		if p.look then
			if phase ~= "idle" and phase ~= "travel" and phase ~= "stage" and phase ~= "board" then p.wait = 1 return false end
			if J.spawning or J.runway or not W.spawn_idle() then return false end
		end
		if J.black > 0 or J.roof then return false end
		if p.own and not saved[p.sex] then return true end
		if W.switching() then return false end
		local ped
		if p.mate then
			ped = J.crew.near()
			if ped and who(ped) ~= p.sex then ped = nil end
			if not ped then
				p.wait = 2
				return phase == "idle"
			end
		else ped = lead(p.sex) end
		if not ped then p.wait = 3 return false end
		if not on_foot(ped) then return false end
		if p.own then restore(ped, p.sex, p.loud) return true end
		if phase == "idle" and W.in_story() then
			if not p.mate then host.note("Not during a story mission.") end
			return true
		end
		local kept = saved[p.sex]
		if kept then
			local c = copy(ped)
			if not c then return false end
			local still = wearing(kept.suit, items(c)) >= 0.5
			free(c)
			if not still then forget(p.sex) elseif kept.look == p.look.id then return true end
		end
		if wear(p.look, ped, p.sex) then job.tries, job.loud, job.mate = p.tries, p.loud, p.mate end
		return true
	end

	-- pump: nobody else is driving the spawner this tick.
	function M.tick(dt, pump)
		if contract and not J.busy() then
			contract = false
			drop()
			undress(1.5)
		end
		if not job and #plans == 0 then return end
		if pump then W.pump(dt) end
		if job then
			job.t = job.t + dt
			-- Boarding brings its own people, and nobody gets dressed at the controls.
			local p = J.phase
			local clear = p == "idle" or p == "travel" or p == "stage" or p == "board"
			if job.step ~= "bring" and (not W.valid(job.me) or who(job.me) ~= job.sex or not on_foot(job.me)) or not clear and job.kind == "wear" then
				local j = job
				drop("paused")
				add({ sex = j.sex, look = j.look, own = j.kind == "own" or nil, mate = j.mate, wait = 2, loud = j.loud, tries = j.tries })
				return
			end
			if job.kind == "wear" then wear_tick(job) else own_tick(job) end
			return
		end
		for _, p in ipairs(plans) do
			p.wait = p.wait - dt
			if p.wait <= 0 then
				p.wait = 0.5
				if attempt(p) then
					for k = #plans, 1, -1 do if plans[k] == p then table.remove(plans, k) end end
				end
				return
			end
		end
	end
	function M.start()
		-- Left in uniform by a reload or a save.
		if not J.busy() then undress(6) end
	end
	function M.reset() drop("reset") plans = {} end
	function M.shutdown() drop() end
	return M
end
