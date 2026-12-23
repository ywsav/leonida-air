--!nonstrict
-- Copyright (c) 2026 ywsav. All rights reserved. Not open source, do not reuse or re-upload: see LICENSE.txt.
-- Leonida Air 0.11.0: a pilot career for GTA VI story mode (VISE 0.9.x, build 1.0.2.1).
-- Page Up opens the menu (RB + D-pad Left on a pad). Hold Y (or D-pad Right) for the action on screen.
local MENU_KEY, MENU_PAD = "PAGEUP", { "RB", "DPAD_LEFT" }
local ACTION_KEY, ACTION_PAD = "Y", "DPAD_RIGHT"

local UI = require("ui_kit")
local Nav = require("world_nav")
local D = require("FlightData")
local W = require("FlightWorld")
local Route = require("FlightRoute")

local defaults = { weather = true, events = "normal", situations = "some", crowds = true, waypoints = "all", wingman = "always", enemies = "normal", missiles = "trigger", fuel = true, voices = "on", strict = 1, pay = 1, clearance = true, metric = false, hud = true, guide = true, map = true, jumbo = "big", uniform = "default", look = "captain", crew = true }
local saved = vise.storage.get("settings")
local settings = {}
for k, v in pairs(defaults) do
	settings[k] = v
	if type(saved) == "table" and type(saved[k]) == type(v) then settings[k] = saved[k] end
end
-- Older versions saved Half, Double or Four Times: move those to the nearest preset.
settings.pay = settings.pay < 1 and 0.75 or settings.pay > 1 and 1.25 or 1
local store = vise.storage.get("career")
if type(store) ~= "table" then store = {} end
if store.stands and store.pads ~= 1 then
	-- rooftop spots from before 0.11.0 may be squeezed in beside something that was parked on the pad
	for _, r in ipairs(D.roofs) do store.stands[r.id .. ":heli"] = nil end
end
store.pads = 1
store.bad = nil -- rooftops found blocked: only for this session, what stood there may be gone

local H = require("FlightHud")(UI, settings)
local talk = UI.subtitles()
local Voice = require("FlightVoice")
local goal_text = UI.objective("", { time = 0.01 })

local notice_time = 0
local host = { store = store, settings = settings, rnd = math.random, alt = H.alt, dist = H.dist, money = H.money }
function host.save()
	if not vise.storage.set("career", store) then vise.log("flight_deck: career not saved") end
end
function host.save_settings() vise.storage.set("settings", settings) end
function host.say(who, text)
	talk:say(who, text)
	Voice.say(who, text, settings.voices)
end
function host.hush() Voice.stop() end
function host.note(text)
	if H.note(text) then return end
	notice_time = 5
	UI.notify(text, { title = "Leonida Air" })
end
function host.objective(text) goal_text:set(text, 8) end
function host.result(r) H.result(r) end
function host.where()
	local me = W.player()
	local x, y
	if me then x, y = W.pos(me) end
	return x or D.fields[1].x, y or D.fields[1].y
end

-- Blips -----------------------------------------------------------------------------
local blips, map_blips, by_key = Nav.BlipTracker.new(), Nav.BlipTracker.new(), {}
local airports = require("FlightMap")(map_blips, settings)
local COLOR = { goal = Nav.COLORS.YELLOW, friend = Nav.COLORS.OBJECTIVE, foe = Nav.COLORS.RED }
function host.unblip(key)
	local id = by_key[key]
	by_key[key] = nil
	if id then blips:remove_blip(id) end
	if key == "goal" then Route.off() airports.restore() end
end
function host.blip(key, x, y, z, style, gps)
	host.unblip(key)
	local id
	if key == "goal" then id = airports.select(blips, x, y) end
	by_key[key] = id or blips:add_coord_blip(x, y, z or 0, { color = COLOR[style], scale = 1.1 })
	-- gps: a stop you travel to for your aircraft, otherwise one you fly to
	if key == "goal" and (settings.waypoints == "all" or gps and settings.waypoints == "start") then Route.to(x, y, z or 0) end
end
function host.blip_entity(key, h, style)
	host.unblip(key)
	by_key[key] = blips:add_entity_blip(h, { color = COLOR[style], scale = 1 })
end
host.refresh_map = airports.refresh

-- System check ----------------------------------------------------------------------
-- Looks for every native the mod uses, without calling them, and says so in vise.log.
local NEEDS = {
	"VISE::_CREATE_VEHICLE", "VISE::_CREATE_PED", "VISE::_ADD_CASH", "VISE::_BANK_CREDIT", "VISE::_PHONE_NOTIFY", "VISE::_IS_MISSION_ACTIVE", "ENTITY::_GET_ENTITIES_NEAR_POINT",
	"MISC::_GET_VEHICLE_FROM_INDEXED_ITEM", "MISC::GET_GROUND_Z_AND_NORMAL_FOR_3D_COORD", "TASK::TASK_PLANE_MISSION", "TASK::TASK_HELI_MISSION",
	"TASK::TASK_HELI_CHASE", "TASK::TASK_BOAT_MISSION", "TASK::TASK_VEHICLE_DRIVE_TO_COORD", "PED::SET_PED_INTO_VEHICLE",
	"VEHICLE::SET_PLANE_TURBULENCE_MULTIPLIER", "ENTITY::SET_ENTITY_VELOCITY", "MISC::SET_WEATHER_TYPE",
	"PLAYER::_GET_PARTNER_PED", "PLAYER::GET_MAX_WANTED_LEVEL", "PLAYER::SET_MAX_WANTED_LEVEL", "PLAYER::CLEAR_PLAYER_WANTED_LEVEL", "VISE::_LOAD_OUTFIT_COLLECTION", "VISE::_GET_OUTFIT_COLLECTION_ITEM", "INVENTORY::_APPLY_INVENTORY_ITEM_TO_PED",
}
function host.check()
	local missing = {}
	for _, n in ipairs(NEEDS) do
		local ok, found = pcall(vise.native.resolve, n)
		if not ok or not found then table.insert(missing, n) end
	end
	local models = 0
	local total = 0
	for k, a in pairs(D.aircraft) do
		total = total + 1
		if W.call("STREAMING::IS_MODEL_VALID", "u64->b", a.hash) == true then models = models + 1
		else vise.log("flight_deck: check: aircraft not in this build: " .. k) end
	end
	local looks = 0
	for _, l in ipairs(D.looks) do
		if W.call("STREAMING::IS_MODEL_VALID", "u64->b", l.m) == true and W.call("STREAMING::IS_MODEL_VALID", "u64->b", l.f) == true then looks = looks + 1
		else vise.log("flight_deck: check: uniform not in this build: " .. l.id) end
	end
	for _, n in ipairs(missing) do vise.log("flight_deck: check: missing " .. n) end
	for n, c in pairs(W.faults) do vise.log("flight_deck: check: " .. n .. " failed " .. c .. " times") end
	local text = "Game functions " .. (#NEEDS - #missing) .. " of " .. #NEEDS .. ". Aircraft " .. models .. " of " .. total .. ". Uniforms " .. looks .. " of " .. #D.looks .. "."
	vise.log("flight_deck: check: " .. text)
	host.note(text)
end

local J = require("FlightJobs")(host)
local Wardrobe = require("FlightWardrobe")(host, J)
host.wardrobe = Wardrobe
local M = require("FlightMenu")(UI, J, H, host)
UI.open_with(M.toggle, { key = MENU_KEY, pad = MENU_PAD })
H.key = ACTION_KEY

-- Tick ------------------------------------------------------------------------------
local started, blip_wait, wake, heal_wait, heal_n = false, 0, 0, 3, 0
local function menu_down()
	if vise.input.is_down(MENU_KEY) then return true end
	if not vise.input.pad_connected() then return false end
	for _, button in ipairs(MENU_PAD) do if not vise.input.pad_is_down(button) then return false end end
	return true
end
local function held()
	if UI.busy() then return false end
	if vise.input.is_down(ACTION_KEY) then return true end
	return vise.input.pad_connected() and vise.input.pad_is_down(ACTION_PAD) and not vise.input.pad_is_down("LB") and not vise.input.pad_is_down("RB")
end
-- Missiles: the button that fires the aircraft's own weapons, or both shoulder buttons at once. D-pad Right opens the
-- game's character wheel, so it is no good in a fight.
function host.firing() return not UI.busy() and W.firing() end
function host.fire_key() return H.fire end
function host.trigger(near)
	if UI.busy() then return false end
	if vise.input.pad_connected() and vise.input.pad_is_down("LB") and vise.input.pad_is_down("RB") then return true end
	return not near and W.firing()
end
vise.on_tick(function(dt)
	local d = math.max(0, math.min(dt or 0.016, 0.1))
	if (not started or J.busy()) and not W.ready() then return end
	if not started then
		if not W.player() or W.switching() then return end
		started = true
		if store.cap then
			W.restore_cap(store.cap)
			store.cap = nil
			host.save()
		end
		host.refresh_map()
		Wardrobe.start()
		vise.log("flight_deck: ready v" .. D.VERSION)
	end
	-- UI.tick polls screen size and controller natives even if nothing is drawn.
	-- Wake it from VISE input, and let it observe button release after closing.
	local menu_ok, menu_err = pcall(M.pump)
	if not menu_ok then
		vise.log("flight_deck: menu " .. tostring(menu_err))
		if J.busy() then J.fail("Menu action failed.", true) end
	end
	if UI.busy() or menu_down() then wake = 0.35 end
	local asleep = not J.busy() and J.black <= 0 and not H.has_result() and wake <= 0 and notice_time <= 0
	local dressed, dress_err = pcall(Wardrobe.tick, d, asleep)
	if not dressed then
		vise.log("flight_deck: wardrobe " .. tostring(dress_err))
		pcall(Wardrobe.reset)
	end
	local ok_crew, crew_err = pcall(J.crew.tick, d)
	if not ok_crew then vise.log("flight_deck: crew " .. tostring(crew_err)) end
	local ok_law, law_err = pcall(J.law, d)
	if not ok_law then vise.log("flight_deck: law " .. tostring(law_err)) end
	pcall(Route.tick, d, J.phase == "idle", host.where)
	heal_wait = heal_wait - d
	if heal_wait <= 0 then
		heal_n = heal_n + 1
		heal_wait = heal_n < 30 and 5 or 60 -- after the first minutes only a save that is loaded again can take them
		if not W.switching() then pcall(airports.heal) end
	end
	if asleep then return end
	wake, notice_time = math.max(0, wake - d), math.max(0, notice_time - d)
	Voice.tick(d)
	local ok, err = pcall(J.tick, d, J.busy() and held())
	if not ok then
		vise.log("flight_deck: " .. tostring(err))
		pcall(J.fail, "Something went wrong. See vise.log.", true)
	end
	H.key = vise.input.pad_connected() and "D-pad Right" or ACTION_KEY
	if not vise.input.pad_connected() then H.fire, H.fire_near = "Fire button or " .. ACTION_KEY, "Hold " .. ACTION_KEY
	else
		local kind = vise.input.pad_type()
		H.fire_near = (kind == "dualsense" or kind == "dualshock") and "L1 + R1" or "LB + RB"
		H.fire = "Fire or " .. H.fire_near
	end
	H.update(J, J.T)
	blip_wait = blip_wait - d
	if blip_wait <= 0 then
		blip_wait = 1
		blips:tick()
		map_blips:tick()
	end
	UI.tick(d)
end)

vise.on_unload(function(reason)
	if reason == "shutdown" then return end
	pcall(Voice.stop)
	pcall(Wardrobe.shutdown)
	pcall(J.shutdown)
	pcall(Route.shutdown)
	pcall(blips.cleanup, blips)
	pcall(map_blips.cleanup, map_blips)
end)
