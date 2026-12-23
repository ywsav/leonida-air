-- texlua tests/run.lua   (from the mod folder)
package.path = "scripts/lib/?.luau;tests/?.lua;" .. package.path
local G = require("fakegame")
local D = require("FlightData")
local R = require("FlightRules")
for _, a in pairs(D.aircraft) do if a.kind == "plane" then G.PLANES[a.hash] = true else G.HELIS[a.hash] = true end end
G.roofs = D.roofs
local pass, failn = 0, 0
local only = arg[1]
local function test(name, fn)
  if only and not name:find(only, 1, true) then return end
  local ok, err = xpcall(fn, debug.traceback)
  if ok then pass = pass + 1 print("PASS " .. name) else failn = failn + 1 print("FAIL " .. name .. "\n   " .. tostring(err):sub(1, 900)) for i = math.max(1, #G.logs - 6), #G.logs do print("     log: " .. G.logs[i]) end end
end
local function rng(seed) local s = seed return function() s = (s * 1103515245 + 12345) % 2147483648 return s / 2147483648 end end

-- loads a fresh copy of the mod
local J, host
local function boot(o, seed)
  G.reset(o)
  G.storage = (o and o.storage) or { settings = { situations = SIT or "off", crowds = CROWD or false } }
  for _, m in ipairs({ "FlightLines", "FlightVoice", "FlightFx", "FlightAce", "FlightDogfight", "FlightStrike", "FlightGuide", "FlightRoute", "FlightTerms", "FlightGoods", "FlightCrowd", "FlightParty", "FlightSituations", "FlightScenes", "FlightBoarding", "FlightRunway", "FlightMap", "FlightDeparture", "FlightWardrobe", "FlightCrew", "FlightJobs", "FlightWorld", "FlightEscort", "FlightHud", "FlightMenu", "FlightData", "FlightRules" }) do package.loaded[m] = nil end
  G.trackers = {}
  local real = dofile("scripts/lib/FlightJobs.luau")
  package.loaded["FlightJobs"] = function(h) h.rnd = rng(seed or 7) host = h
    local note, res = h.note, h.result
    h.note = function(t) G.notes[#G.notes + 1] = t return note(t) end
    h.result = function(r) G.result = r return res(r) end
    J = real(h) return J end
  dofile("scripts/flight_deck.luau")
  G.tick(0.03)
  assert(table.concat(G.logs, "\n"):find("ready v"), "mod did not start")
end
local function settle_law() -- the grace after a contract runs out
  if J.phase == "idle" then J.law_left = 0 for _ = 1, 14 do G.step(0.05) end end
end
local function clean(what)
  settle_law()
  assert(G.maxw == 6 and not host.store.cap, what .. ": wanted cap left at " .. G.maxw)
  for _, e in pairs(G.ents) do
    assert(not e.mission, what .. ": left a " .. e.kind .. " "..e.model.." as a mission entity")
  end
  assert(not G.stale, what .. ": native on a missing handle")
  assert(not G.badSeat, what .. ": seat beyond capacity")
  assert(G.peakPeople <= (CROWD and 22 or SKY and 14 or G.calls["WEAPON::_GIVE_WEAPON_COLLECTION_TO_PED"] and 8 or 5), what .. ": extra people "..G.peakPeople)
  local me = G.me
  assert(not me.frozen, what .. ": player still frozen")
  assert(not me.inv, what .. ": player still invincible")
  assert(G.trackers[1]:count() == 0, what .. ": blips left " .. G.trackers[1]:count())
  assert(next(G.fx) == nil and #package.loaded["FlightFx"].rounds == 0 and #package.loaded["FlightFx"].shots == 0, what .. ": effects left running")
  assert(G.weather == nil and not G.sky_frozen, what .. ": weather left changed")
  assert(not G.ignore, what .. ": police still ignoring")
  assert(not me.unseen, what .. ": people still ignoring")
  assert(J.black < 0.01 or J.dark == 0, what .. ": screen left black")
  for _, l in ipairs(G.logs) do
    assert(not l:find("FAKE GAME") and not l:find("SIGNATURE") and not l:find("ARG ") and not l:find("attempt to") and not l:find("callback") and not l:find("event .-:"), "bad log: " .. l)
  end
end
local function rules() return package.loaded["FlightRules"] or require("FlightRules") end
local function data() return package.loaded["FlightData"] or require("FlightData") end

-- A pilot who follows the job.
local style = {}
-- A decent human in a fighter: turns no faster than a jet can, goes for the closest one, stays off the ground.
local function dogfighter(v, dt)
  local d, best, near = J.dog, nil, 1e9
  for _, f in ipairs(d.jets) do
    if f.state == "in" and f.side == "foe" and G.ents[f.v] then
      local e = G.ents[f.v]
      local n = math.sqrt((e.x - v.x) ^ 2 + (e.y - v.y) ^ 2 + (e.z - v.z) ^ 2)
      if f == d.target then n = n * 0.6 end
      if n < near then best, near = e, n end
    elseif f.state == "in" and f.side == "guest" and not best and S_alive(d) == 0 and G.ents[f.v] then best, near = G.ents[f.v], 5e8 end
  end
  local sp = 112
  local want, climb = math.atan2(-(d.x - v.x), d.y - v.y), ((d.base or 0) + 500 - v.z) / 900
  if best and not style.lazy then
    want = math.atan2(-(best.x - v.x), best.y - v.y)
    local n = math.sqrt((best.x - v.x) ^ 2 + (best.y - v.y) ^ 2)
    climb = (best.z - v.z) / math.max(120, n)
    if near == 5e8 then sp = n < 200 and 62 or 100 want = n < 260 and best.h or want end
  elseif math.abs(d.x - v.x) + math.abs(d.y - v.y) < 900 then want = v.h + (style.turn or 0.3) end
  local off = (want - v.h + math.pi) % (2 * math.pi) - math.pi
  v.h = v.h + math.max(-0.45 * dt, math.min(0.45 * dt, off * 2 * dt))
  climb = math.max(-0.4, math.min(0.4, climb))
  if v.z < G.top(v.x, v.y) + 140 then climb = 0.4 end
  local now = math.sin(math.rad(v.pitch or 0))
  now = now + math.max(-0.5 * dt, math.min(0.5 * dt, climb - now))
  v.pitch = math.deg(math.asin(now))
  local c = math.sqrt(1 - now * now)
  v.vx, v.vy, v.vz = -math.sin(v.h) * c * sp, math.cos(v.h) * c * sp, now * sp
end
-- Passes over the targets: at the closest one, nose down a little, then out and around again.
function striker(v, dt)
  local d, best, near = J.strike, nil, 1e9
  local heli = J.def.kind == "heli"
  local lx, ly = J.leg.x, J.leg.y
  for _, c in ipairs(d.cars) do
    if c.state == "in" then local n = math.sqrt((c.x - v.x) ^ 2 + (c.y - v.y) ^ 2) if c == d.target then n = n * 0.6 end if n < near then best, near = c, n end end
  end
  if best then lx, ly = best.x, best.y near = math.sqrt((lx - v.x) ^ 2 + (ly - v.y) ^ 2) end
  local away = math.sqrt((lx - v.x) ^ 2 + (ly - v.y) ^ 2)
  if best then if near < (heli and 120 or 260) then style.out = true elseif near > (heli and 420 or 1100) then style.out = nil end end
  local want = math.atan2(-(lx - v.x), ly - v.y)
  if style.out or not best and away < 400 then want = v.h end
  if not best and away < 400 then want = v.h + 0.3 end
  local sp, rate = heli and 48 or 100, heli and 0.7 or 0.45
  if d.sam and not style.brave then want = v.h + 1.2 rate = 0.45 end
  local off = (want - v.h + math.pi) % (2 * math.pi) - math.pi
  v.h = v.h + math.max(-rate * dt, math.min(rate * dt, off * 2 * dt))
  local g = G.top(v.x, v.y) + (heli and 110 or 190)
  local climb = math.max(-0.12, math.min(0.25, (g - v.z) / 200))
  v.pitch = math.deg(math.asin(climb))
  v.vx, v.vy, v.vz = -math.sin(v.h) * sp, math.cos(v.h) * sp, climb * sp
end
function S_alive(d) return package.loaded["FlightDogfight"].alive(d, "foe") end
OWN = "jason.bag jason.beard jason.boots jason.hair jason.head jason.jeans jason.shades jason.skin jason.tee"
local function pilot(dt)
  local v = G.veh_of(G.me.id)
  G.keys["Y"] = false
  if J.action and not (style.hands_off and J.action.own) and not (style.go_back and J.action.label:find("Finish here")) and not (style.refuse_story and J.departure and J.departure.story and J.departure.story.step=="ask") and not (style.refuse and J.action.label:find("Divert")) and not (style.noskip and J.action.label:find("Skip")) then G.keys["Y"] = true end
  local p = J.phase
  if p == "travel" and not v then
    local s = J.c.start
    G.me.x, G.me.y, G.me.z = s.x + 8, s.y + (J.c.start_kind == "roof" and 40 or 8), 5
    if J.c.start_kind == "roof" then G.me.z = 5 end
    return
  end
  if p == "board" and not v then
    local a = G.ents[J.ac]
    if a then G.me.x, G.me.y, G.me.z = a.x + 9, a.y, a.z end
    return
  end
  if not v or v.id ~= J.ac then return end
  if p ~= "fly" then v.vx, v.vy, v.vz = 0, 0, 0 return end
  local leg, top = J.leg, G.top(v.x, v.y)
  local gx, gy, alt = leg.x, leg.y, style.alt or 130
  if leg.t == "strike" and J.strike and J.strike.state ~= "wait" and v.z > top + 60 then return striker(v, dt) end
  if leg.t == "sky" and J.dog and v.z > top + 60 then return dogfighter(v, dt) end
  local e = J.escort
  if leg.t == "escort" and e then
    if e.v and G.ents[e.v] then
      local t = G.ents[e.v]
      gx, gy, alt = t.x + 60, t.y + 40, math.max(40, t.z + 20 - top)
      if not style.lazy then for _, f in ipairs(e.foes) do if f.state == "in" and G.ents[f.v] then gx, gy, alt = G.ents[f.v].x + 20, G.ents[f.v].y, G.ents[f.v].z - top break end end end
    else gx, gy = v.x, v.y + 400 end
  end
  if leg.max_agl then alt = math.min(alt, leg.max_agl - 15) end
  if leg.min_agl then alt = math.max(alt, leg.min_agl + 25) end
  if leg.low and not style.high then alt = 45 end
  local dx, dy = gx - v.x, gy - v.y
  local n = math.sqrt(dx * dx + dy * dy)
  local cruise = style.speed or 85
  local s = math.min(cruise, n * 0.6)
  if n > 1 then v.vx, v.vy = dx / n * s, dy / n * s v.h = math.atan2(-dx, dy) else v.vx, v.vy = 0, 0 end
  local ground = math.max(top, v.x > 2300 and 0 or -99)
  local want = (G.top(gx, gy) > top + 20 and G.top(gx, gy) or ground) + alt
  if leg.t == "land" and n < 12 then
    v.vx, v.vy = 0, 0
    v.vz = v.z > ground + 1.2 and -math.min(style.sink or 1.0 + (v.z - ground) * 0.25, 12) or 0
    if style.sink and v.z > ground + 1.2 then v.vz = -style.sink end
  else
    v.vz = math.max(-14, math.min(18, (want - v.z) * 0.8))
  end
  if J.event and J.event.id == "unruly" then v.roll = 2 end
end
local function play(max, until_fn)
  local n = 0
  while G.t < max do
    G.step(0.05, pilot)
    n = n + 1
    if until_fn and until_fn() then return true end
    if J.phase == "idle" then return true end
  end
  return false
end
local function contract(mode, seed, o)
  return rules().contract(mode, G.me.x, G.me.y, rng(seed), o or {})
end
local function fly(mode, seed, o, max)
  local c = assert(contract(mode, seed, o), "no contract")
  local ok, why = J.accept(c)
  assert(ok, why)
  host.wardrobe.begin(c)
  assert(play(max or 1500), mode .. " did not finish: phase " .. J.phase .. " line " .. tostring(J.line) .. " leg " .. tostring(J.leg and J.leg.name) .. " dist " .. tostring(J.dist))
  for _ = 1, 40 do G.step(0.05, pilot) end
  -- step out: own clothes come back
  local v = G.veh_of(G.me.id)
  if v then for i, q in pairs(v.seats) do if q == G.me.id then v.seats[i] = nil end end G.me.x, G.me.y, G.me.z = v.x + 5, v.y, v.z end
  for _ = 1, 100 do G.step(0.05) end
  assert(G.look(G.me) == OWN, mode .. ": left wearing " .. G.look(G.me))
  assert(next(G.colls) == nil, mode .. ": outfit collections leaked")
  clean(mode .. " seed " .. seed)
  return c
end

test("rules: thousands of contracts are sound", function()
  local r = rng(3)
  for _, m in ipairs(D.modes) do
    for i = 1, 1200 do
      local x, y = r() * 10000 - 8000, r() * 15000 - 7000
      local c = assert(R.contract(m.id, x, y, r, {}), m.id .. " gave nothing")
      assert(c.pay == c.pay and c.pay >= 0 and c.pay < 20000, m.id .. " pay " .. c.pay)
      assert(#c.legs >= 1 and c.km > 0 and c.budget > 0)
      if m.id ~= "medevac" and m.id ~= "storm" and m.id ~= "tour" and m.id ~= "escort" and m.id ~= "sky" and m.id ~= "strike" then assert(c.legs[#c.legs].place ~= c.start.id, m.id .. " goes nowhere") end
      for _, a in ipairs(c.aircraft) do assert(D.aircraft[a], a) end
      for _, l in ipairs(c.legs) do assert(l.x and l.y and l.z and l.name and l.r, m.id) end
      assert(D.weather[c.weather])
      assert(type(c.title) == "string" and #c.title < 70)
    end
  end
end)
test("rules: pay, rank and landings behave", function()
  local c = R.contract("airline", 0, 0, rng(5), {})
  local good = R.settle(c, { comfort = 100, health = 1, landing = 1.15, time = c.budget * 0.7, bonus = {} }, 1, 1)
  local bad = R.settle(c, { comfort = 10, health = 0.3, landing = 0.65, time = c.budget * 3, bonus = {} }, 1, 1)
  assert(good.pay > c.pay and bad.pay < c.pay * 0.5 and bad.pay > 0)
  assert(good.stars == 5 and bad.stars <= 2, good.stars .. " " .. bad.stars)
  assert(R.rank(0) == 1 and R.rank(1e9) == 30)
  local last = 1
  for xp = 0, 200000, 50 do local k = R.rank(xp) assert(k >= last) last = k end
  assert(R.touchdown(-0.5) == "Butter" and R.touchdown(-9) == "Slammed")
  assert(R.discomfort(5, 3, 1, 0.1) == 0 and R.discomfort(70, 0, 0, 0.1) > 0)
end)
for _, m in ipairs({ "airline", "vip", "charter", "cargo", "medevac", "storm", "tour" }) do
  test("fly: " .. m .. " start to payday, 12 seeds", function()
    for seed = 1, 12 do
      style = {} SIT = seed % 2 == 0 and "often" or "some"
      boot({}, seed) SIT = nil
      fly(m, seed * 91, { level = seed % 3 == 0 and "busy" or nil })
      assert(host.store.flights == 1, m .. " seed " .. seed .. " not counted: " .. tostring(G.logs[#G.logs]))
      assert(G.cash > 5000, m .. " not paid")
    end
  end)
end
for _, u in ipairs({ "plane", "boat", "convoy" }) do
  test("fly: escort " .. u .. ", 6 seeds", function()
    for seed = 1, 6 do
      style = {} SIT = "often"
      boot({}, seed) SIT = nil
      fly("escort", seed * 17, { escort = u })
      assert(host.store.flights == 1, u .. " seed " .. seed .. ": " .. tostring(G.logs[#G.logs]))
    end
  end)
end
test("escort: survives an AI that will not fly (steered by hand)", function()
  for _, u in ipairs({ "plane", "boat" }) do
    boot({ dumb_ai = true }, 4)
    style = {}
    fly("escort", 34, { escort = u })
    assert(host.store.flights == 1, u .. " " .. tostring(G.logs[#G.logs]))
    assert(table.concat(G.logs, "\n"):find("steered by hand"))
  end
end)
test("escort: attackers reach the plane even when it outruns them, and every wave comes", function()
  for seed = 1, 4 do
    boot({ slow_chase = true }, seed) style = {}
    local c = contract("escort", seed + 30, { escort = "plane" })
    assert(c.km > 5 and J.accept(c))
    local best, waves, said = {}, 0, false
    play(1500, function()
      local e = J.escort
      if e then
        waves = math.max(waves, e.wave)
        for _, f in ipairs(e.foes) do if f.best then best[f.key] = f.best end end
        if J.line and J.line:find("attacker") then said = true end
      end
      return J.phase == "idle"
    end)
    local n = 0
    for k, b in pairs(best) do n = n + 1 assert(b < 260, k .. " only got within " .. b) end
    assert(waves == c.waves and n >= 2 * waves - 1 and said, "waves " .. waves .. " of " .. c.waves .. ", attackers " .. n)
    assert(host.store.flights == 1, J.phase .. " " .. tostring(J.line)) clean("waves")
  end
end)
for _, m in ipairs(D.sky) do
  test("sky: " .. m.id .. ", 6 seeds, from takeoff to payday", function()
    SKY = true
    for seed = 1, 6 do
      boot({}, seed) style = {}
      local o = { sky = m.id }
      fly("sky", seed * 13, o)
      local r = assert(G.result, "no result")
      print(("    %s %d: %s  %.0f s  %s  tracers %d"):format(m.id, seed, r.ok == false and "lost " .. tostring(r.why) or "won", G.t, tostring(r.pay), G.tracers or 0))
      G.tracers = 0
    end
    SKY = nil
  end)
end
local function spoken_any(t) return table.concat(G.says, "\n"):find(t, 1, true) ~= nil end
-- in the air, with the fight going on
local function fight(o, seed, kind, st)
  SKY = true boot(o or {}, seed or 3) style = st or {} G.result = nil
  local c = assert(contract("sky", seed or 5, { sky = kind or "wing" })) assert(J.accept(c)) host.wardrobe.begin(c)
  assert(play(400, function() return J.dog and J.dog.wave > 0 and package.loaded["FlightDogfight"].alive(J.dog, "foe") > 0 and J.dog.jets[#J.dog.jets].state == "in" end) and J.dog, "no fight: " .. J.phase)
  return J.dog
end
local function lost(what, why)
  assert(J.phase == "idle" and G.result and G.result.ok == false and G.result.why:find(why), what .. ": " .. J.phase .. " " .. tostring(G.result and G.result.why))
  assert(not J.dog and not J.wing_mate and not J.marker, what .. ": still there")
  for _ = 1, 60 do G.step(0.05) end
  clean(what) SKY = nil
end
test("sky: shot to pieces, airliner lost, airfield lost, walking away: each ends it cleanly", function()
  local d = fight() d.hull = 0 play(G.t + 5) lost("hull", "too many hits")
  d = fight({}, 4, "clear") d.guard = 0 play(G.t + 5) lost("airliner", "airliner")
  d = fight({}, 5, "clear") for _, f in ipairs(d.jets) do if f.side == "guest" then G.ents[f.v].dead = true end end play(G.t + 5) lost("airliner blown up", "airliner")
  d = fight({}, 5, "hijack") for _, f in ipairs(d.jets) do if f.side == "guest" then G.ents[f.v].eh, G.ents[f.v].bh = 0.3, 0.3 end end play(G.t + 5) lost("hijacked one shot", "airliner")
  d = fight({}, 6, "base") d.guard = 0 play(G.t + 5) lost("base", "airfield")
  d = fight({}, 7, "wolf", { lazy = true }) d.x = d.x + 20000 d.sky = setmetatable({ waves = {} }, { __index = d.sky })
  local was = G.veh_of(G.me.id) local t0 = G.t
  while J.phase ~= "idle" and G.t < t0 + 45 do G.step(0.05, function() was.vx, was.vy, was.vz = 0, 60, 0 end) end
  assert(G.t - t0 > 25) lost("left", "left the fight")
end)
test("sky: cancel at any moment leaves nothing behind", function()
  for n = 1, 14 do
    SKY = true boot({}, n) style = {} assert(J.accept(contract("sky", n, { sky = n % 2 == 0 and "five" or "hijack" })))
    play(400, function() return J.phase == "fly" and J.leg.t == "sky" end)
    for _ = 1, n * n * 3 do G.step(0.05, pilot) end
    J.cancel() for _ = 1, 60 do G.step(0.05) end
    assert(J.phase == "idle" and not J.dog) clean("cancel " .. n)
  end SKY = nil
end)
test("sky: jets that vanish, pilots who will not sit, guns of your own", function()
  -- the game takes one away
  local d = fight() local k = d.kills
  for _, f in ipairs(d.jets) do if f.side == "foe" and f.state == "in" then G.ents[f.v] = nil break end end
  for _ = 1, 10 do G.step(0.05, pilot) end assert(d.kills == k + 1) assert(play(1500)) assert(G.result.ok ~= false) clean("vanished")
  -- your own guns
  d = fight({}, 3, "wolf", { lazy = true, noskip = true })
  local f for _, q in ipairs(d.jets) do if q.side == "foe" then f = q end end
  G.ents[f.v].bh = 0.7 for _ = 1, 10 do G.step(0.05) end assert(f.hp < 0.6 and f.state == "in", f.hp)
  G.ents[f.v].bh = 0.35 for _ = 1, 10 do G.step(0.05) end assert(f.state == "down" and d.kills == 1, f.state)
  J.cancel() for _ = 1, 60 do G.step(0.05) end clean("guns")
  -- nobody will sit in the enemy jets: the wave counts as flown off and the job still ends well
  SKY = true boot({ noseat = function(p, v, i) return i == -1 and p ~= G.me.id and J.dog ~= nil end }, 3) style = {}
  assert(J.accept(contract("sky", 5, { sky = "wing" }))) assert(play(900), J.phase .. tostring(J.line)) assert(G.result.ok ~= false, G.result.why)
  for _ = 1, 60 do G.step(0.05) end clean("no pilots") SKY = nil
end)
test("sky: never more than two on you, everybody clear of the ground, turned and pushed every frame", function()
  for seed = 1, 4 do
    local d = fight({}, seed, "five") G.turned = 0
    local frames, planes = 0, 0
    play(G.t + 90, function()
      if J.dog ~= d or J.leg.t ~= "sky" then return true end
      local on, n = 0, 0
      for _, f in ipairs(d.jets) do
        if f.state == "in" and G.ents[f.v] then
          local e = G.ents[f.v] n = n + 1
          if f.at == "me" then on = on + 1 end
          assert(e.z > G.top(e.x, e.y) + 12, f.key .. " in the ground") assert(math.sqrt(e.vx ^ 2 + e.vy ^ 2 + e.vz ^ 2) > 30, f.key .. " stopped")
          assert(math.abs(e.x - d.x) + math.abs(e.y - d.y) < 9000, f.key .. " flew away")
        end
      end
      frames, planes = frames + 1, planes + n
      assert(on <= 2, on .. " on you")
    end)
    assert(math.abs(G.turned - planes) < frames * 0.2 + 20, G.turned .. " " .. planes) J.cancel() for _ = 1, 60 do G.step(0.05) end
  end SKY = nil
end)
test("sky: a game that holds far jets still, or refuses to make them, doesn't stop the fight", function()
  SKY = true boot({}, 3) style = {}
  local old = G.step
  assert(J.accept(contract("sky", 5, { sky = "wolf" })))
  local real = package.loaded["FlightWorld"].fly
  package.loaded["FlightWorld"].fly = function(v, p, r, h) real(v, p, r, h, 0, 0, 0) end
  assert(play(900), J.phase .. tostring(J.line)) assert(G.result.ok ~= false, G.result.why)
  for _ = 1, 60 do G.step(0.05) end clean("held still")
  local d = fight({}, 3, "wing") G.opts.refuse = true assert(play(1500), J.phase .. tostring(J.line)) G.opts.refuse = nil for _ = 1, 60 do G.step(0.05) end clean("refused") SKY = nil
end)
test("sky: low on fuel, everybody goes home, then back up for the rest, or home with a share", function()
  for _, stop in ipairs({ false, true }) do
    local d = fight({}, 4, "wing", { go_back = not stop }) local k = d.kills
    G.ents[J.ac].fuel = 0.2
    assert(play(G.t + 6, function() return J.leg.t == "land" end) and J.leg.act == "rearm", "still fighting " .. tostring(J.leg.name)) for _ = 1, 160 do G.step(0.05, pilot) end assert(spoken_any("low on fuel"), table.concat(G.says, " / "))
    local pay, total = J.c.pay, 6 - d.kills
    local n = 0 for _, w in ipairs(d.waves) do n = n + w[1] end assert(n == total, n .. " left of " .. total)
    assert(play(1500, function() return J.phase == "service" end))
    if stop then
      assert(play(2000)) assert(G.result.ok ~= false) for _ = 1, 60 do G.step(0.05) end clean("took the share")
    else
      assert(play(2000, function() return J.phase == "fly" and J.leg.t == "sky" end), J.phase) assert(G.ents[J.ac].fuel == 1 and d.missiles == 6 and d.hull == 1, "not filled up")
      assert(play(4000), J.phase .. " " .. tostring(J.line)) assert(G.result.ok ~= false, G.result.why) assert(d.kills == 6, d.kills) for _ = 1, 60 do G.step(0.05) end clean("went back up")
    end
  end
  -- a game that doesn't tell the fuel: only a very long fight ends that way
  local d = fight({ no_fuel = true }, 4, "wing", { lazy = true, noskip = true }) for _ = 1, 200 do G.step(0.05, pilot) end assert(J.leg.t == "sky") d.fought = 560 d.hull = 1 play(G.t + 5, function() return J.leg.t == "land" end) assert(J.leg.act == "rearm") J.cancel() for _ = 1, 60 do G.step(0.05) end clean("long fight") SKY = nil
end)
test("sky: the airliner can be caught, from far behind too", function()
  local d = fight({}, 5, "hijack") local g for _, f in ipairs(d.jets) do if f.side == "guest" then g = f end end
  local far = 0
  for _ = 1, 400 do local e = G.ents[g.v] local x, y = e.x, e.y G.step(0.05, pilot) if G.ents[g.v] ~= e then break end local n = math.sqrt((e.x - x) ^ 2 + (e.y - y) ^ 2) / 0.05 far = math.max(far, n) end
  assert(far < 75, "airliner at " .. far .. " m/s") J.cancel() for _ = 1, 40 do G.step(0.05) end SKY = nil
end)
test("fuel: the refuel button, switched off for good, and no fuel breaks then", function()
  local d = fight({}, 4, "wing") G.ents[J.ac].fuel = 0.3 assert(J.refuel()) assert(G.ents[J.ac].fuel == 1) J.cancel() for _ = 1, 40 do G.step(0.05) end
  SKY = nil boot({}, 3) local ok, why = J.refuel() assert(not ok and why:find("Get in"))
  local car = G.add("vehicle", "0x00000000DEADBEEF", 0, 0, 6) car.seats[-1] = G.me.id ok, why = J.refuel() assert(not ok and why:find("only"))
  d = fight({}, 4, "wing", { lazy = true, noskip = true }) host.settings.fuel = false G.ents[J.ac].fuel = 0.1 d.fought = 5000 d.level = { skill = -0.2, hit = 0, rounds = 0 }
  for _ = 1, 200 do G.step(0.05, pilot) end assert(J.leg.t == "sky" and G.ents[J.ac].fuel == 1, J.leg.t) J.cancel() for _ = 1, 40 do G.step(0.05) end clean("no fuel") SKY = nil
  local r = rng(4) local X = package.loaded["FlightSituations"] boot({}, 3) host.settings.fuel = false J.c = contract("charter", 3) for _ = 1, 400 do X.plan(J, "often", r) assert(not (J.sit.ground and J.sit.ground.id == "fuel")) for _, a in ipairs(J.sit.air) do assert(a ~= "fuel") end end J.c, J.sit = nil, nil
end)
test("combat: already up in a fighter it starts right away, but not in a crop duster", function()
  for _, m in ipairs({ { "sky", { sky = "wing" } }, { "strike", { strike = "one", jet = true } } }) do
    SKY = true boot({}, 3) style = {} local me = G.me
    local v = G.add("vehicle", D.aircraft.lazer.hash, -3000, 3000, 500, 0) v.seats[-1] = me.id
    local c = contract(m[1], 5, m[2]) assert(J.accept(c)) for _ = 1, 30 do G.step(0.05, function() v.vx, v.vy, v.vz = 0, 90, 0 end) end
    assert(J.phase == "fly" and J.leg_i == 1 and J.leg.t ~= "land", m[1] .. " " .. J.phase .. " " .. tostring(J.leg and J.leg.t)) assert(play(1500)) assert(G.result.ok ~= false) for _ = 1, 60 do G.step(0.05) end clean("airborne " .. m[1])
    boot({}, 3) v = G.add("vehicle", D.aircraft.dodo.hash, -3000, 3000, 500, 0) v.seats[-1] = G.me.id
    assert(J.accept(contract(m[1], 5, m[2]))) for _ = 1, 30 do G.step(0.05, function() v.vx, v.vy, v.vz = 0, 50, 0 end) end assert(J.phase ~= "fly", "a Dodo in a dogfight") J.cancel() for _ = 1, 40 do G.step(0.05) end
  end SKY = nil
end)
test("sky: slow motion is not a jet that got stuck, and nobody is held to a cruising speed", function()
  local d = fight({ slow = 0.3 }, 3, "wing") for _ = 1, 400 do G.step(0.05, pilot) end
  J.cancel() for _ = 1, 40 do G.step(0.05) end
  d = fight({}, 3, "five") for _ = 1, 300 do G.step(0.05, pilot) end
  local n = 0 for _, l in ipairs(G.logs) do local off = l:match("([%d.]+) m from where it belongs") if off then n = n + 1 assert(tonumber(off) < 12, l) end end assert(n > 4) J.cancel() for _ = 1, 40 do G.step(0.05) end SKY = nil
end)
test("sky: missiles go off with the fire button or by themselves, fly there, and whoever dodges is seen dodging", function()
  for _, how in ipairs({ "button", "auto" }) do
    local d = fight({}, 5, "five", { noskip = true }) host.settings.missiles = how == "auto" and "auto" or "trigger"
    local Fx = package.loaded["FlightFx"] local mine, near, dodged, moved = 0, 0, 0, 0
    local real = Fx.missile Fx.missile = function(o) if math.abs(o.x - d.me.x) < 30 then mine = mine + 1 local done = o.done o.done = function(hit) if hit then near = near + 1 end done(hit) end end
      return real(o) end
    play(G.t + 200, function() G.fire = how == "button" and J.action and J.action.own == true
      if J.action and J.action.own then G.keys["Y"] = false end
      for _, f in ipairs(d.jets) do if f.a and f.a.dodge and f.a.dodge > 1.3 then dodged = dodged + 1 end end
      return J.leg == nil or J.leg.t ~= "sky" end)
    Fx.missile = real G.fire = nil
    assert(mine > 1 and near > 0, how .. " fired " .. mine .. " hit " .. near) assert(d.kills >= near)
    assert(G.fx_made > 6 and (G.flashes or 0) > 0) J.cancel() for _ = 1, 60 do G.step(0.05) end clean(how)
  end SKY = nil
end)
test("sky: damage shows, effects missing in the game don't matter, and the wheel stays shut while a button is asked for", function()
  local d = fight({}, 5, "wolf", { lazy = true, noskip = true, turn = 0.05 }) d.level = { skill = 0.25, hit = 1.45, rounds = 10 } d.rounds = 10 G.jolts = 0 local was
  for _ = 1, 9000 do G.step(0.05, pilot) if J.dog ~= d or d.hull < 0.7 then break end if J.action and J.action == was then assert(G.t - (G.wheel_off or 0) < 0.2, "wheel open") end was = J.action end
  assert(d.hull < 0.72 and G.jolts > 0 and (d.me_fx.stage or 0) >= 1, d.hull .. " " .. tostring(d.me_fx.stage)) J.cancel() for _ = 1, 60 do G.step(0.05) end clean("smoke")
  d = fight({ no_fx = true }, 5, "five") assert(play(1500)) assert(G.result.ok ~= false) for _ = 1, 60 do G.step(0.05) end clean("no effects") SKY = nil
end)
test("sky: easy, normal and ace differ, and the wing goes home before you land", function()
  local hits = {}
  for _, l in ipairs({ "easy", "normal", "ace" }) do local n = 0
    for seed = 1, 9 do SKY = true boot({}, seed) host.settings.enemies = l style = { lazy = true, turn = 0.08 } assert(J.accept(contract("sky", seed, { sky = "wolf" })))
      play(400, function() return J.dog and J.dog.wave > 0 end) local d = J.dog play(G.t + 90, function() return d.hull <= 0 end) n = n + 1 - d.hull J.cancel() for _ = 1, 40 do G.step(0.05) end end hits[l] = n end
  assert(hits.easy < hits.normal and hits.normal < hits.ace, hits.easy .. " " .. hits.normal .. " " .. hits.ace)
  local d = fight() assert(play(1500, function() return J.leg and J.leg.t == "land" and (J.dist or 1e9) < 1000 end)) for _ = 1, 8 do G.step(0.05, pilot) end
  for _, f in ipairs(d.jets) do assert(f.state ~= "in" and f.state ~= "coming", f.key) end
  assert(play(1500)) for _ = 1, 60 do G.step(0.05) end clean("home") SKY = nil
end)
for _, shape in ipairs({ "one", "route", "area" }) do for _, jet in ipairs({ false, true }) do
  test("strike: " .. shape .. (jet and ", jet" or ", helicopter") .. ", 8 seeds, from takeoff to payday", function()
    SKY = true
    for seed = 1, 8 do
      boot({}, seed) style = {} G.result = nil
      local c = fly("strike", seed * 7, { strike = shape, jet = jet }, 2500)
      local r = assert(G.result) assert(r.ok ~= false, r.why)
      local shots, big = 0, 0 for _, l in ipairs(G.logs) do shots = shots + tonumber(l:match("clear in %d+ s, (%d+) missiles") or 0) end
      print(("    %s %d: %s  %.0f s  %s, %d targets %d cars, %d missiles"):format(shape, seed, c.title, G.t, tostring(r.pay), c.strike.targets, c.strike.cars, shots))
    end SKY = nil
  end)
end end
-- over the targets, with everything set up
local function raid(o, seed, shape, st, jet)
  SKY = true boot(o or {}, seed or 3) style = st or {} G.result = nil
  local c = assert(contract("strike", seed or 5, { strike = shape or "area", jet = jet })) assert(J.accept(c)) host.wardrobe.begin(c)
  assert(play(500, function() return J.strike and J.strike.state == "run" and J.strike.cars[1] and J.strike.cars[1].state == "in" end) and J.strike, "nothing there: " .. J.phase)
  return J.strike
end
test("strike: sizes and shapes vary, places never repeat", function()
  local r = rng(9) local seen = { one = 0, route = 0, area = 0 } local sizes, legs, moving, aa = {}, {}, 0, 0
  for _ = 1, 600 do local c = assert(R.contract("strike", -800, -1500, r, {})) local s = c.strike
    seen[s.shape] = seen[s.shape] + 1 legs[#c.legs - 1] = true if s.aa then aa = aa + 1 end local at = {}
    assert(s.cars <= 18 and s.cars >= 1, s.cars)
    for _, l in ipairs(c.legs) do if l.t == "strike" then assert(not at[l.name]) at[l.name] = true for _, g in ipairs(l.spot.groups) do sizes[g.n] = true if g.move then moving = moving + 1 end end end end
    assert(c.legs[#c.legs].t == "land") end
  assert(seen.one > 100 and seen.route > 100 and seen.area > 100 and moving > 100 and aa > 100) assert(sizes[1] and sizes[2] and sizes[3] and sizes[4] and sizes[5]) assert(legs[1] and legs[2] and legs[3])
end)
test("cannon: explosive shells bring down jets and vehicles, and strafe the ground", function()
  local d = fight({}, 5, "wolf", { noskip = true }) G.shells = 0 local k = d.kills
  play(G.t + 120, function() G.fire = true G.keys["Y"] = false d.missiles, d.cool = 0, 99 return d.kills >= k + 2 or not J.leg or J.leg.t ~= "sky" end) G.fire = nil
  assert(d.kills >= k + 1 and G.shells > 2, d.kills .. " kills, " .. G.shells .. " shells") J.cancel() for _ = 1, 60 do G.step(0.05) end clean("cannon in the air")
  local s = raid({}, 5, "area", { noskip = true }, true) G.shells, G.blown = 0, 0
  play(G.t + 120, function() G.fire = true s.missiles, s.cool = 0, 99 return G.blown > 3 end) G.fire = nil
  assert(G.blown > 3 and G.shells > 3, G.blown .. " blown up, " .. G.shells) J.cancel() for _ = 1, 60 do G.step(0.05) end clean("cannon on the ground")
  local Fx = package.loaded["FlightFx"] local p = G.pos() local x, y, z = Fx.lands(p.x, p.y, 205, 0, 0.8, -0.6) assert(x and math.abs(z - 5) < 1 and math.abs(y - p.y - 266) < 6, tostring(y)) assert(not Fx.lands(0, 0, 200, 0, 1, 0.1)) SKY = nil
end)
test("voices: every call in a fight has its recording, one at a time, warnings first, and off is off", function()
  boot({}, 3) local V, Lines = package.loaded["FlightVoice"], package.loaded["FlightLines"]
  for k, f in pairs(Lines) do local h = assert(io.open("scripts/LeonidaAir/voice/" .. f .. ".opus", "rb"), "no file for " .. k) assert(#h:read("a") > 1500, f) h:close() end
  local missing = {}
  local function listen() local old = host.say host.say = function(who, text) if who ~= "Lucia" and who ~= "Jason" and who ~= "Loadmaster" and not V.find(who, text) then missing[who .. ": " .. text] = true end return old(who, text) end end
  SKY = true
  for _, m in ipairs(D.sky) do boot({}, 4) listen() style = { go_back = true } local c = contract("sky", 26, { sky = m.id }) assert(J.accept(c)) host.wardrobe.begin(c)
    if m.id == "wing" then play(500, function() return J.dog and J.dog.wave > 0 end) G.ents[J.ac].fuel = 0.2 end play(2500) assert(#G.heard > 4, m.id .. " said " .. #G.heard) end
  for _, sh in ipairs({ "one", "route", "area" }) do boot({}, 4) listen() style = {} local c = contract("strike", 5, { strike = sh, jet = true }) assert(J.accept(c)) host.wardrobe.begin(c) play(2000) assert(#G.heard > 2, sh) end
  local list = {} for k in pairs(missing) do list[#list + 1] = k end assert(#list == 0, "no recording: " .. table.concat(list, " | "))
  -- a warning cuts in, two never talk at once
  boot({}, 3) V = package.loaded["FlightVoice"] G.heard = {} V.say("Overlord", "Nothing left down there. Good work.", "on") V.tick(0.1) V.say("Overlord", "Splash one! Great kill.", "on") V.tick(0.1) assert(#G.heard == 1)
  V.say("Overlord", "Missile on you! Break, turn hard!", "on") V.tick(0.1) assert(#G.heard == 2 and G.heard[2]:find("missile"))
  assert(not V.say("Overlord", "Splash one! Great kill.", "off") and not V.say("Lucia", "Hello.", "on")) V.stop() assert(not G.talking)
  G.opts.mute = true for _ = 1, 6 do V.say("Overlord", "He's going down!", "on") V.tick(0.1) end assert(not V.say("Overlord", "He's going down!", "on"), "keeps trying") SKY = nil
end)
test("weapons: cannon selected fires no missiles, missiles selected fires no cannon, both shoulder buttons always do", function()
  local GUN, ROCKET = 0x5AAE9333, 0x750A50D2
  local function run(make, get, weapon, fire, auto)
    local d = make() host.settings.missiles = auto and "auto" or "trigger" G.weapon, G.shells = weapon, 0 for _ = 1, 6 do G.step(0.05, pilot) end
    local Fx = package.loaded["FlightFx"] local mine, bursts = 0, 0
    local m, b = Fx.missile, Fx.burst
    local had = d.missiles
    Fx.burst = function(v, ...) assert(v ~= J.ac, "lines painted over your own cannon") return b(v, ...) end
    local trig = host.trigger if fire == "both" then host.trigger = function() return true end end
    play(G.t + 60, function() G.fire = fire == "button" G.keys["Y"] = false if d.missiles < had then mine = mine + 1 end had = d.missiles return get() ~= d or not J.leg or J.leg.t == "land" end)
    Fx.burst, host.trigger, G.fire, G.weapon = b, trig, nil, nil J.cancel() for _ = 1, 40 do G.step(0.05) end
    return mine, d.bursts or 0
  end
  for _, k in ipairs({ { function() return fight({}, 5, "five", { noskip = true, hands_off = true }) end, function() return J.dog end }, { function() return raid({}, 5, "area", { noskip = true, hands_off = true }, true) end, function() return J.strike end } }) do
    local m, b = run(k[1], k[2], GUN, "button") assert(m == 0 and b > 0, "cannon: " .. m .. " missiles, " .. b)
    m, b = run(k[1], k[2], ROCKET, "button") assert(m > 0 and b == 0, "missiles: " .. m .. " missiles, " .. b)
    m, b = run(k[1], k[2], GUN, "both") assert(m > 0, "shoulder buttons")
    m, b = run(k[1], k[2], GUN, "none", true) assert(m == 0, "automatic with the cannon selected fired " .. m)
    m, b = run(k[1], k[2], ROCKET, "none", true) assert(m > 0, "automatic")
  end SKY = nil
end)
test("wing: overhead by the time you are up, in every mission that has one, clear of the ground", function()
  for _, m in ipairs(D.sky) do if m.wings then
    SKY = true boot({}, 3) style = {} assert(J.accept(contract("sky", 5, { sky = m.id })))
    -- a take-off run like a real one
    assert(play(400, function() return J.phase == "fly" end)) local v = G.veh_of(G.me.id) local t0, sp = G.t, 0
    while G.t < t0 + 13 do G.step(0.05, function(dt) sp = math.min(95, sp + 9 * dt) v.vx, v.vy, v.vz = -math.sin(v.h) * sp, math.cos(v.h) * sp, sp > 62 and 9 or 0 end) if J.dog then for _, f in ipairs(J.dog.jets) do if f.state == "in" then local e = G.ents[f.v] assert(e.z > G.top(e.x, e.y) + 60, "too low " .. e.z) end end end end
    local n = 0 for _, f in ipairs(J.dog.jets) do if f.side == "friend" and f.state == "in" then n = n + 1 local e = G.ents[f.v] assert((e.x - v.x) ^ 2 + (e.y - v.y) ^ 2 < 900 ^ 2, m.id .. " " .. f.key .. " far off: " .. math.floor(e.x - v.x) .. " " .. math.floor(e.y - v.y) .. " h " .. v.h .. " speed " .. f.a.speed .. " state " .. f.a.state .. " up " .. math.floor(e.z - v.z)) end end
    assert(n == m.wings, m.id .. " has " .. n .. " of " .. m.wings) J.cancel() for _ = 1, 40 do G.step(0.05) end
  end end SKY = nil
end)
test("strike: the launcher hits whoever flies straight on, warns first, and stops once it is gone", function()
  local d = raid({}, 5, "area", { brave = true, noskip = true }) local warned, hull = false, 1
  -- circles gently and never fires
  local v = G.veh_of(G.me.id)
  local t0 = G.t
  while G.t < t0 + 200 and J.phase == "fly" and d.hull > 0.5 do G.step(0.05, function(dt) v.h = v.h + 0.06 * dt local dx, dy = d.leg.x + 500 * math.cos(G.t * 0.1) - v.x, d.leg.y + 500 * math.sin(G.t * 0.1) - v.y local n = math.max(1, math.sqrt(dx * dx + dy * dy)) v.vx, v.vy, v.vz = dx / n * 50, dy / n * 50, G.top(v.x, v.y) + 200 - v.z end)
    if d.sam then warned = true end assert(not (d.hull < 1 and not warned), "hit without a warning") end
  assert(warned and d.hull < 1, "never fired")
  for _, c in ipairs(d.cars) do if c.armed then G.ents[c.v].dead = true end end for _ = 1, 20 do G.step(0.05, pilot) end d.sam = nil
  d.warn = 0 for _ = 1, 100 do G.step(0.05, pilot) assert(not d.sam, "fired from the grave") end
  d.hull = 0 play(G.t + 5) assert(J.phase == "idle" and G.result.ok == false and G.result.why:find("too many hits") and not J.strike) for _ = 1, 60 do G.step(0.05) end clean("shot down") SKY = nil
end)
test("strike: your own guns count, neighbours go up, vehicles that vanish count, cancel leaves nothing", function()
  local d = raid({}, 8, "one", { noskip = true }) for _ = 1, 60 do G.step(0.05) end
  assert(#d.cars > 1) G.ents[d.cars[1].v].bh = 0.2 for _ = 1, 80 do G.step(0.05) end
  local left = 0 for _, c in ipairs(d.cars) do if c.state == "in" then left = left + 1 end end assert(left < #d.cars and G.blown >= 1, left)
  J.cancel() for _ = 1, 60 do G.step(0.05) end clean("guns") assert(not J.strike)
  d = raid({}, 9, "one") for _, c in ipairs(d.cars) do if c.v and c.state == "in" and not c.p then G.ents[c.v] = nil end end assert(play(2500)) assert(G.result.ok ~= false) for _ = 1, 60 do G.step(0.05) end clean("vanished")
  for n = 1, 12 do SKY = true boot({}, n) style = {} assert(J.accept(contract("strike", n))) play(500, function() return J.strike and J.strike.state ~= "wait" end)
    for _ = 1, n * n * 2 do G.step(0.05, pilot) end J.cancel() for _ = 1, 60 do G.step(0.05) end assert(not J.strike and J.phase == "idle") clean("cancel " .. n) end SKY = nil
end)
test("strike: no flat ground, ground that loads late or never, nothing spawns: it always moves on", function()
  for i, o in ipairs({ { ground = function(x, y) return 5 + (math.floor(x / 5) % 2) * 4 end }, { stream = 330 }, { stream = 40 }, {} }) do
    SKY = true boot(i == 1 and {} or o, 3) style = {} G.result = nil
    assert(J.accept(contract("strike", 5, { strike = "route", jet = false })))
    assert(play(500, function() return J.phase == "fly" and J.strike and J.strike.leg == J.leg end), J.phase)
    if i == 1 then G.opts.ground = o.ground end if i == 4 then G.opts.refuse = true end
    local ok = play(900, function() return J.leg and J.leg.t == "land" end) assert(ok, i .. " stuck: " .. tostring(J.line)) J.cancel() for _ = 1, 60 do G.step(0.05) end clean("ground " .. i)
  end SKY = nil
end)
test("escort: Buzzards are the military version, yours and theirs, but only on escorts", function()
  boot({}, 3) style = {}
  local c = contract("escort", 5, { escort = "boat" })
  assert(J.accept(c))
  local mine, foes = nil, 0
  play(1500, function()
    if J.ac and G.ents[J.ac] then mine = G.ents[J.ac] end
    if J.escort then foes = 0 for _, f in ipairs(J.escort.foes) do if f.v and G.ents[f.v] then foes = foes + 1 assert(G.ents[f.v].kit, "unarmed attacker") end end if foes > 0 then return true end end
  end)
  assert(mine and mine.kit and foes > 0 and table.concat(G.logs, " "):find("weapons yes"), "kit missing")
  J.cancel() for _ = 1, 60 do G.step(0.05) end clean("armed")
  boot({}, 3) assert(J.accept(contract("vip", 5))) play(100, function() return J.phase == "board" end)
  assert(not G.calls["VEHICLE::_APPLY_VEHICLE_PRESET_BY_HASH"]) J.cancel()
end)
test("escort: a pilot who will not sit is replaced, then it is called off kindly", function()
  for _, bad in ipairs({ 1, 99 }) do
    local n, seen = 0, {}
    boot({ noseat = function(p, v, i) if i == -1 and p ~= G.me.id and J.escort and J.escort.state == "spawning" then if not seen[p] then seen[p] = true n = n + 1 end return n <= bad end end }, 3)
    style = {}
    local c = contract("escort", 5, { escort = "boat" })
    assert(J.accept(c))
    if bad == 1 then
      play(900, function() return J.escort and J.escort.state == "run" end)
      assert(J.escort and J.escort.state == "run" and n == 2, J.phase .. " tries " .. n)
      J.cancel()
    else
      play(900)
      assert(J.phase == "idle" and n == 3 and not host.store.failed and G.result.why:find("take the controls"), "tries " .. n)
    end
    for _ = 1, 60 do G.step(0.05) end
    clean("no pilot")
  end
end)
test("boarding: passengers seated by the fallback fly with you instead of vanishing", function()
  boot({ lazy = true }, 3) style = { noskip = true }
  local c = contract("charter", 7) c.pax = 2 c.events = {}
  assert(J.accept(c))
  play(300, function() return J.phase == "fly" end)
  assert(J.phase == "fly" and G.ents[J.ac].seats[0] and #J.guests >= 1, "guests " .. #J.guests)
  J.cancel() clean("fallback")
end)
test("escort: ignoring the attackers loses it", function()
  boot({}, 4)
  style = { lazy = true }
  G.opts.nothing = true
  local c = contract("escort", 34, { escort = "plane" })
  assert(J.accept(c))
  play(300, function() return J.escort and J.escort.state == "run" and J.escort.wave > 0 end)
  local e = J.escort
  e.hull = 0.02
  play(400)
  assert(J.phase == "idle" and host.store.flights == nil and host.store.failed == 1, "hull did not matter")
  for _ = 1, 40 do G.step(0.05, pilot) end
  clean("lost escort")
end)
test("passenger: skip and full ride both arrive", function()
  for i = 1, 6 do
    boot({}, i)
    style = { noskip = i % 2 == 0 }
    local c = fly("passenger", i * 7, {}, 900)
    local to = c.legs[1]
    assert(host.store.trips == 1, "no trip")
    assert(G.cash == 5000 - c.ticket, "ticket " .. G.cash)
    assert(not G.veh_of(G.me.id) and R.dist(G.me.x, G.me.y, to.x, to.y) < 1600 and G.me.z < 10, "arrived at " .. G.me.x .. "," .. G.me.y .. "," .. G.me.z)
  end
end)
test("passenger: no pilot means refund and home, never a fall", function()
  boot({ refuse_ped = true }, 2)
  style = {}
  local c = contract("passenger", 7)
  assert(J.accept(c))
  play(200)
  for _ = 1, 60 do G.step(0.05, pilot) end
  assert(J.phase == "idle", J.phase)
  assert(G.cash == 5000, "refund " .. G.cash)
  assert(G.me.z < 10 and not G.veh_of(G.me.id))
  clean("refund")
end)
test("passenger: cancelling mid-air lands you", function()
  boot({}, 2)
  style = { noskip = true }
  assert(J.accept(contract("passenger", 7)))
  assert(play(200, function() return J.phase == "ride" and J.ride.flying end))
  for _ = 1, 40 do G.step(0.05, pilot) end
  J.cancel()
  play(400)
  for _ = 1, 40 do G.step(0.05, pilot) end
  assert(J.phase == "idle" and G.me.z < 10 and not G.veh_of(G.me.id))
  clean("cancel in air")
end)
test("cancel and reload at every phase leave nothing behind", function()
  local reached, n = {}, 0
  for _, m in ipairs({ "airline", "vip", "escort", "medevac", "passenger" }) do
    for _, ph in ipairs({ "travel", "stage", "roof", "board", "load", "fly", "service", "depart", "ride", "arrive" }) do
      for _, how in ipairs({ "cancel", "unload" }) do
        boot({}, 3)
        style = { noskip = true }
        assert(J.accept(contract(m, 51)))
        local hit = play(900, function() return J.phase == ph end)
        if hit and J.phase == ph then
          if not reached[ph] then reached[ph] = true n = n + 1 end
          for _ = 1, 5 do G.step(0.05, pilot) end
          if how == "cancel" then J.cancel() else G.unload("reload") end
          for _ = 1, 700 do if how == "cancel" then G.step(0.05, pilot) end end
          if how == "cancel" then assert(J.phase == "idle", m .. " stuck in " .. J.phase .. " after cancel at " .. ph) end
          if how == "unload" then assert(not G.me.frozen and not G.me.inv, m .. " " .. ph .. " unload: player held") assert(G.veh_of(G.me.id) or G.me.z < 250, "left in the air") end
          if how == "cancel" then clean(m .. " cancel at " .. ph) end
        end
      end
    end
  end
  assert(n == 10, "only reached " .. n .. " of 10 phases")
end)
test("aircraft that will not spawn ends it kindly", function()
  boot({ refuse = true }, 3)
  style = {}
  for _, m in ipairs({ "airline", "vip", "cargo" }) do
    G.t = 0
    assert(J.accept(contract(m, 5)))
    play(200)
    assert(J.phase == "idle" and not host.store.failed, m)
    for _ = 1, 40 do G.step(0.05, pilot) end
    clean(m .. " refused")
  end
end)
test("missing models fall through to the next aircraft", function()
  local nv = {}
  nv[D.aircraft.volatus.hash] = true
  nv[D.aircraft.supervolito.hash] = true
  boot({ novalid = nv }, 3)
  style = {}
  fly("vip", 5)
  assert(host.store.flights == 1)
end)
local function on_roof(r, dx) G.me.x, G.me.y, G.me.z = r.x + (dx or 6), r.y, r.z end
local function roof_heli(r, model, dx) return G.add("vehicle", D.aircraft[model or "maverick"] and D.aircraft[model or "maverick"].hash or model, r.x + (dx or 0), r.y, r.z, 0, { nseats = 6 }) end
test("roof: blocked roofs move the pickup, then end the contract kindly", function()
  boot({}, 3)
  style = {}
  G.roofs = {}
  local c = contract("vip", 5)
  local first = c.start.id
  for _, r in ipairs(data().roofs) do r.z0 = r.z r.z = 900 end
  assert(J.accept(c))
  local starts = {}
  play(400, function() starts[c.start.id] = true return J.phase == "idle" end)
  for _ = 1, 40 do G.step(0.05, pilot) end
  for _, r in ipairs(data().roofs) do r.z = r.z0 end
  G.roofs = D.roofs
  local n = 0 for _ in pairs(starts) do n = n + 1 end
  assert(J.phase == "idle" and host.store.bad[first] and n == 3, "roofs tried " .. n)
  assert(not host.store.failed and table.concat(G.notes, " "):find("Pickup moved to"))
  assert(G.me.z < 10, "left at " .. G.me.z)
  clean("bad roof")
  boot({ storage = { career = { bad = { peacockn = true } } } }, 3)
  assert(not host.store.bad, "a roof stayed closed after a restart")
end)
test("roof: a moved pickup still flies to payday", function()
  boot({}, 3) style = {}
  local c = contract("vip", 5)
  local first, dest = c.start.id, c.legs[1].place
  G.roofs = {} for _, r in ipairs(D.roofs) do if r.id ~= first then table.insert(G.roofs, r) end end
  local z = c.start.z c.start.z = 900
  assert(J.accept(c)) play(1500)
  local start = c.start.id data().find(data().roofs, first).z = z G.roofs = D.roofs
  assert(host.store.flights == 1 and start ~= first and start ~= dest, J.phase .. " " .. tostring(J.line))
  clean("moved")
end)
test("roof: the elevator uses a helicopter already standing there", function()
  for _, model in ipairs({ "maverick", "swift" }) do
    boot({}, 3) style = {}
    local c = contract("vip", 5)
    local v = roof_heli(c.start, model)
    assert(J.accept(c))
    play(100, function() return J.phase == "board" end)
    assert(J.phase == "board" and J.ac == v.id and not G.calls["VISE::_CREATE_VEHICLE"], J.phase)
    assert(math.abs(G.me.z - c.start.z) < 4, "not on the roof")
    play(1500) assert(host.store.flights == 1, J.phase .. " " .. tostring(J.line)) clean("parked")
  end
end)
test("roof: whatever is parked on the pad makes room for the contract's own helicopter", function()
  for _, how in ipairs({ "street", "up", "teleport" }) do
    boot({}, 3) style = {}
    local c = contract("vip", 5)
    local parked = { roof_heli(c.start, "0x785D0AEFE4DFABBB"), roof_heli(c.start, "maverick", 14), roof_heli(c.start, "car", -12) }
    for _, v in ipairs(parked) do v.mission = v.model == "car" end
    parked[2].dead = true
    G.last_ride = parked[1].id
    if how == "up" then on_roof(c.start, 20) end
    assert(J.accept(c))
    local pulled
    play(100, function()
      if how == "teleport" and J.phase == "roof" and J.black > 0.99 and J.t > 1.8 and not pulled then pulled = true G.me.x, G.me.y, G.me.z = c.start.x + 30, c.start.y, 5 end
      return J.phase == "board" and not J.roof
    end)
    assert(J.phase == "board" and how ~= "teleport" or pulled, J.phase)
    for _, v in ipairs(parked) do assert(not G.ents[v.id], "still parked there: " .. v.model) end
    assert(math.abs(G.me.z - c.start.z) < 4 and J.def == data().aircraft.volatus, "not up there with the right one")
    G.last_ride = nil
    J.cancel() clean("pad cleared")
  end
end)
test("roof: the pad you fly to is empty when you get there, people in their aircraft are left alone", function()
  boot({}, 3) style = {}
  local c = contract("vip", 5)
  local to = data().find(data().roofs, c.legs[#c.legs].place)
  local a, b = roof_heli(to, "maverick"), roof_heli(to, "swift", 20)
  b.seats[0] = G.add("ped", "x", 0, 0, 0).id
  assert(J.accept(c)) play(1500)
  assert(host.store.flights == 1 and not G.ents[a.id] and G.ents[b.id], "pad at the other end")
end)
test("pay: into the bank with a notice on the phone, the rest and everything else to the wallet", function()
  for _, k in ipairs({ { {}, true }, { { bank_room = 100 }, false }, { { no_bank = true }, false } }) do
    boot(k[1], 3) style = {} G.bank, G.phone = 0, nil
    fly("vip", 5)
    local paid = G.cash - 5000
    assert(host.store.flights == 1 and paid > 1000 and host.store.earned == paid and G.result.paid == paid, "paid " .. paid)
    assert((G.bank == paid) == k[2] and G.result.banked == k[2] and G.phone, "bank " .. G.bank .. " of " .. paid)
    if k[1].bank_room then assert(G.bank == 100) end
  end
end)
test("party: nobody is left standing outside when the clients are already seated", function()
  local seen = 0
  for seed = 1, 40 do
    boot({}, seed) style = {}
    local c = contract("vip", seed) assert(J.accept(c))
    play(100, function() return J.party and #J.party.todo == 0 end)
    if J.party and J.party.inside then
      seen = seen + 1
      for _, g in ipairs(J.party.people) do assert(g.rider, "a " .. g.role .. " stands outside") end
    end
    if seen >= 3 then break end
  end
  assert(seen >= 2, "never seated first")
end)
test("roof: a car or an occupied helicopter up there is not taken", function()
  boot({}, 3) style = {}
  local c = contract("vip", 5)
  roof_heli(c.start, "car", 25)
  local busy = roof_heli(c.start, "swift", -25) busy.seats[-1] = G.add("ped", "x", 0, 0, 0).id
  assert(J.accept(c)) play(100, function() return J.phase == "board" end)
  assert(J.phase == "board" and G.calls["VISE::_CREATE_VEHICLE"] and J.ac ~= busy.id)
  J.cancel() clean("not taken")
end)
test("roof: getting in the helicopter yourself starts the contract, no elevator", function()
  for _, how in ipairs({ "travel", "accept", "board" }) do
    boot({}, 3) style = {}
    local c = contract("vip", 5)
    local v = roof_heli(c.start, "swift", how == "board" and 25 or 0)
    on_roof(c.start)
    if how == "accept" then v.seats[-1] = G.me.id end
    assert(J.accept(c))
    if how == "travel" then
      for _ = 1, 20 do G.step(0.05) end
      assert(J.phase == "travel" and J.action.label == "Call a helicopter", J.action and J.action.label)
      v.seats[-1] = G.me.id
      for _ = 1, 10 do G.step(0.05) end
    elseif how == "board" then
      v.seats[-1] = G.add("ped", "x", 0, 0, 0).id
      play(100, function() return J.phase == "board" end)
      assert(J.ac ~= v.id)
      v.seats[-1] = G.me.id
      for _ = 1, 240 do G.step(0.05) end
    end
    assert(J.ac == v.id and J.phase == "load", how .. " " .. J.phase .. " " .. tostring(J.line))
    play(1500) assert(host.store.flights == 1, how .. " " .. J.phase .. " " .. tostring(J.line)) clean(how)
  end
  -- flown up from the street
  boot({}, 3) style = {}
  local c = contract("vip", 5) assert(J.accept(c))
  local v = G.add("vehicle", D.aircraft.maverick.hash, c.start.x + 300, c.start.y, 60, 0, { nseats = 6 }) v.seats[-1] = G.me.id
  for _ = 1, 10 do G.step(0.05) end
  assert(J.phase == "fly" and J.leg.initial, J.phase) play(1500) assert(host.store.flights == 1) clean("flown up")
end)
test("hold: landing during it finishes the job without the bonus, circling keeps it", function()
  for _, land in ipairs({ true, false }) do
    boot({}, 3) style = {}
    local c = contract("charter", 5) c.events = { "hold" }
    assert(J.accept(c))
    play(1500, function() return J.leg and J.leg.hold ~= nil end)
    assert(J.leg.hold, "no hold")
    G.step(0.2)
    if land then
      local v, l = G.ents[J.ac], c.legs[J.leg_i + 1]
      v.x, v.y, v.z, v.vx, v.vy, v.vz = l.x, l.y, G.top(l.x, l.y) + 1, 0, 0, 0
      for _ = 1, 10 do v.vx, v.vy, v.vz = 0, 0, 0 G.step(0.05) end
      assert(J.phase == "service" or J.leg.t == "land", J.phase .. " " .. J.leg.t)
    end
    play(1500)
    assert(host.store.flights == 1, J.phase .. " " .. tostring(J.line))
    local paid = false
    for _, r in ipairs(G.result.lines) do if r[1] == "Held for traffic" then paid = true end end
    assert(paid == not land, "bonus " .. tostring(paid))
    clean("hold")
  end
end)
test("notes and results: nothing is cut off or drawn under the strip", function()
  boot({}, 3) style = {}
  local c = contract("vip", 5) assert(J.accept(c)) for _ = 1, 10 do G.step(0.05) end
  local shown = G.UI.notify local n = 0 G.UI.notify = function() n = n + 1 end
  host.note("No room on that roof. Pickup moved to General Something Long Tower.")
  G.UI.notify = shown assert(n == 0, "native notice under the strip")
  for _ = 1, 200 do G.step(0.05) end
  J.fail("No room for a helicopter on Peacock Bay North Tower. Fly one there yourself, or pick another job.", true)
  for _ = 1, 10 do G.step(0.05) end clean("notes")
end)
test("rough ground: search says so, then Bring Aircraft Here works", function()
  local rough = true
  boot({ ground = function(x, y) return rough and 5 + (math.floor(x / 4) % 2) * 3 or 5 end }, 3)
  style = {}
  assert(J.accept(contract("cargo", 5, { low = false })))
  local s = J.c.start
  G.me.x, G.me.y = s.x + 8, s.y + 8
  for _ = 1, 400 do G.step(0.05) end
  assert(J.phase == "stage" and J.action, "phase " .. J.phase)
  local ok, why = J.bring_here()
  assert(not ok and why:find("flat"))
  rough = false
  assert(J.bring_here())
  play(1500)
  assert(host.store.flights == 1)
end)
test("parking: quick on every small field, also with things standing on the strip", function()
  for _, f in ipairs(D.fields) do if not f.big then for n = 0, 2 do
    local ps = {} for _, w in ipairs(f.runways) do for i = 1, n do local t = (i - 0.4) / n ps[#ps + 1] = { w[1] + (w[3] - w[1]) * t, w[2] + (w[4] - w[2]) * t } end end
    boot({ fence = function(l) local dx, dy = l[4] - l[1], l[5] - l[2] local q = dx * dx + dy * dy if q < 1 then return false end
      for _, p in ipairs(ps) do local t = math.max(0, math.min(1, ((p[1] - l[1]) * dx + (p[2] - l[2]) * dy) / q)) if (l[1] + dx * t - p[1]) ^ 2 + (l[2] + dy * t - p[2]) ^ 2 < 9 then return true end end return false end }, 3) style = {}
    G.me.x, G.me.y = f.x, f.y local c = contract("sky", 3, { sky = "wolf" }) c.start = f assert(J.accept(c))
    local t0, t1 for _ = 1, 28 * 40 do G.step(1 / 28) if J.phase == "stage" and not t0 then t0 = G.t end if t0 and (J.spawning or J.phase == "board") then t1 = G.t break end end
    assert(t1 and t1 - t0 < 5, f.id .. " with " .. n .. ": " .. tostring(t1 and t1 - t0)) J.cancel()
  end end end
end)
test("saved parking spot is reused", function()
  boot({}, 3)
  style = {}
  fly("cargo", 5, { low = false })
  local keep = G.storage
  local n = 0
  for _ in pairs(host.store.stands) do n = n + 1 end
  assert(n >= 1)
  boot({ storage = keep }, 3)
  fly("cargo", 5, { low = false })
  assert(host.store.flights == 2, "flights " .. tostring(host.store.flights))
end)
test("events: every one runs and resolves", function()
  for _, id in ipairs({ "chop", "medical", "birds", "gear", "hold", "unruly" }) do
    for _, refuse in ipairs({ false, true }) do
      boot({}, 3)
      style = { refuse = refuse }
      local c = contract("airline", 5)
      c.events = { id }
      assert(J.accept(c))
      local seen = false
      play(1500, function() if J.queue_events and #J.queue_events == 0 and J.phase == "fly" then seen = true end return false end)
      assert(seen, id .. " never fired")
      assert(host.store.flights == 1, id .. " did not finish: " .. J.phase .. " " .. tostring(J.line))
      for _ = 1, 40 do G.step(0.05, pilot) end
      clean(id)
    end
  end
  boot({}, 3)
  style = {}
  local c = contract("vip", 5)
  c.events = { "plans" }
  assert(J.accept(c))
  play(1500)
  assert(host.store.flights == 1)
end)
test("low run: flying high brings the law, low does not", function()
  for _, high in ipairs({ true, false }) do
    boot({}, 3)
    style = { high = high, alt = 160 }
    local c = contract("cargo", 5, { low = true })
    c.events = {}
    assert(J.accept(c))
    play(1500)
    assert((G.wanted == 3) == high, "wanted " .. G.wanted)
  end
end)
test("economy: pay is bounded, follows job length and tires with repeats", function()
  local r = rng(11)
  for _, m in ipairs(D.modes) do
    if m.id ~= "passenger" then
      for _ = 1, 400 do
        local c = assert(R.contract(m.id, r() * 10000 - 8000, r() * 15000 - 7000, r, {}))
        local best = { comfort = 100, health = 1, landing = 1.10, time = c.budget * 0.5, hull = m.id == "escort" and 1 or nil,
          bonus = { { "a", 400 }, { "b", 350 }, { "c", 300 } } }
        local worst = { comfort = 0, health = 0, landing = 0.65, time = c.budget * 4, heat = 1, hull = m.id == "escort" and 0 or nil, bonus = {} }
        local hi, lo = R.settle(c, best, 1, 1), R.settle(c, worst, 1, 1)
        assert(hi.pay <= c.pay * (R.BEST + R.TOP) + math.max(c.pay * R.BONUS, 900) + 5, m.id .. " over the limit")
        local more = 0 for _, e in ipairs(c.extras) do more = more + e[2] assert(#e[1] <= 24 and e[2] > 0) end assert(more <= 1.3)
        assert(lo.pay >= c.pay * R.WORST - 5 and lo.pay < hi.pay, m.id .. " floor")
        local hourly = R.settle(c, best, 1, 30).pay * 3600 / c.budget
        assert(hourly < 215000, m.id .. " pays " .. hourly .. " an hour")
        assert(R.settle(c, best, 4, 1).pay <= hi.pay * 1.25 + 5, "pay multiplies past High")
        assert(R.settle(c, best, 0.75, 1).pay < hi.pay and R.settle(c, best, 1.25, 1).pay > hi.pay)
        assert(R.settle(c, best, 1, 1, 9).pay <= hi.pay * 0.85 + 5, "repeating should pay less")
        local sum = 0
        for _, l in ipairs(hi.lines) do sum = sum + l[2] end
        assert(math.abs(sum - hi.pay) <= 5, "lines do not add up: " .. sum .. " vs " .. hi.pay)
        for _, k in ipairs({ 0.75, 1.25 }) do
          local p, n = R.settle(c, best, k, 7), 0
          for _, l in ipairs(p.lines) do n = n + l[2] end
          assert(math.abs(n - p.pay) <= 5, "lines do not add up with the pay setting: " .. n .. " vs " .. p.pay)
        end
      end
    end
  end
end)
test("economy: old pay settings move to a preset", function()
  for old, new in pairs({ [0.5] = 0.75, [0.75] = 0.75, [1] = 1, [2] = 1.25 }) do
    boot({ storage = { settings = { pay = old } } }, 3)
    assert(host.settings.pay == new, old .. " became " .. host.settings.pay)
  end
end)
test("economy: an old pay setting is brought down on load", function()
  boot({ storage = { settings = { pay = 4 } } }, 3)
  local c = contract("cargo", 5)
  c.events = {}
  assert(J.accept(c))
  style = {}
  play(1500)
  local paid = G.cash - 5000
  assert(paid > 0 and paid <= (c.pay * (R.BEST + R.BONUS + R.TOP) + 2400 + R.TRAVEL * R.TRAVEL_MAX) * 1.25 + 5, "paid " .. paid .. " on " .. c.pay)
  assert(host.settings.pay == 1.25, "old Four Times should become High")
end)
test("hard landing costs you, smooth pays", function()
  local got = {}
  for _, s in ipairs({ 0.8, 6 }) do
    boot({}, 3)
    style = { sink = s }
    local c = contract("airline", 5)
    c.events = {}
    c.legs[1].x, c.legs[1].y = c.start.x + 2500, c.start.y
    assert(J.accept(c))
    play(1500)
    got[#got + 1] = G.cash
  end
  assert(got[1] > got[2] + 100, got[1] .. " vs " .. got[2])
end)
test("already flying: the job starts from where you are", function()
  boot({}, 3)
  style = {}
  local a = D.aircraft.maverick
  local v = G.add("vehicle", a.hash, 100, 100, 80, 0, { nseats = 6 })
  v.seats[-1] = G.me.id
  assert(J.accept(contract("vip", 5)))
  assert(J.phase == "fly" and J.leg.act == "board")
  play(1500)
  assert(host.store.flights == 1)
  assert(G.ents[v.id], "took the player's own helicopter away")
end)
test("wrecks, death, story missions and walking away end it", function()
  for _, k in ipairs({ "wreck", "death", "story", "leave" }) do
    boot({}, 3)
    style = {}
    assert(J.accept(contract("cargo", 5, { low = false })))
    assert(play(400, function() return J.phase == "fly" and J.T.air end))
    if k == "wreck" then G.ents[J.ac].dead = true
    elseif k == "death" then G.me.dead = true
    elseif k == "story" then G.story = true
    else local v = G.veh_of(G.me.id) v.seats[-1] = nil G.me.x, G.me.y, G.me.z = v.x + 300, v.y, 5 end
    for _ = 1, 1100 do G.step(0.05) end
    assert(J.phase == "idle" and host.store.flights == nil, k .. " " .. J.phase)
    clean(k)
  end
end)
test("a wallet that refuses is owed, then paid once", function()
  boot({ no_wallet = true }, 3)
  style = {}
  fly("cargo", 5, { low = false })
  local owed = host.store.owed
  assert(owed > 0 and G.cash == 5000)
  G.opts.no_wallet = false
  G.t = 0
  fly("cargo", 5, { low = false })
  assert(host.store.owed == 0 and G.cash > 5000 + owed)
end)
test("natives that fault are switched off, the mod lives", function()
  boot({}, 3)
  style = {}
  G.fail["TASK::TASK_ENTER_VEHICLE"] = true
  G.fail["VEHICLE::SET_PLANE_TURBULENCE_MULTIPLIER"] = true
  G.fail["MISC::SET_WEATHER_TYPE"] = true
  local c = contract("charter", 5)
  assert(J.accept(c))
  play(1500)
  assert(host.store.flights == 1, tostring(J.line))
  assert(G.calls["VEHICLE::SET_PLANE_TURBULENCE_MULTIPLIER"] <= 4)
end)
test("lazy passengers are seated anyway", function()
  boot({ lazy = true }, 3)
  style = {}
  fly("vip", 5)
  assert(host.store.flights == 1)
end)
test("passenger: a jumbo with no cabin seats is swapped for a smaller jet", function()
  boot({ seats = { [D.aircraft.jet.hash] = 1, [D.aircraft.jet2.hash] = 1 } }, 2)
  style = { noskip = true }
  assert(J.accept(contract("passenger", 7)))
  assert(play(200, function() return J.phase == "ride" and J.ride.flying end), J.phase)
  assert(G.veh_of(G.me.id).model == D.aircraft.nimbus.hash)
  play(900)
  for _ = 1, 40 do G.step(0.05, pilot) end
  assert(host.store.trips == 1)
  clean("swap")
end)
test("menu builds, offers and accepts; system check runs", function()
  boot({}, 3)
  G.open_menu()
  local home = G.menus["Leonida Air"]
  assert(#home.rows == 12 + 5, #home.rows)
  local most = 0
  -- as the side panel draws it: letters, lines and a little of its own
  local function count(rows, title)
    local n = #title:gsub(" ", "") + 22
    for _, r in ipairs(rows) do
      local right = r.kind == "info" and r.a or r.b and r.b.badge or ""
      assert(#r.label + #tostring(right or "") <= 38, "too long for a row: " .. r.label .. " | " .. tostring(right))
      n = n + #(r.label .. tostring(right or "")):gsub(" ", "") + 1
    end
    most = math.max(most, n)
  end
  local function jobs() local n = {} for _, r in ipairs(G.top_menu.rows) do if r.kind == "action" and r.label ~= "Refresh" then n[#n + 1] = r end end return n end
  for i = 1, 12 do
    G.top_menu = nil home.rows[i].a()
    local n = jobs()
    assert(#n >= 1 and #n <= 3, home.rows[i].label .. " has " .. #n) assert(#G.top_menu.rows <= 12, "refresh is off the screen")
    count(G.top_menu.rows, G.top_menu.title)
    local listing = G.top_menu
    local fresh, before = false, {}
    for _, r in ipairs(n) do
      before[r.label .. r.b.badge] = true assert(r.b.badge:find("^%$"), "no pay")
      r.a() local page = G.top_menu
      assert(page ~= listing and page.rows[1].label == "Accept Contract" and page.rows[2].label:gsub("^(%d) hurt at", "%1 at"):find(r.label:gsub("^(%d) hurt at", "%1 at"), 1, true), "page is about something else")
      local all = "" for _, q in ipairs(page.rows) do all = all .. q.label .. "|" end
      assert(all:find("Weather") and all:find("Cruise at") and all:find("From"), all)
      count(page.rows, page.title)
      -- one page on screen, and Back goes to the list, then to the front page
      assert(#G.UI.stack == 1 and G.UI.stack[1] == page, #G.UI.stack .. " pages on top of each other")
      G.UI.back() assert(#G.UI.stack == 1 and G.UI.stack[1] == listing, "back did not return to the list")
      G.top_menu = listing
    end
    for _ = 1, 8 do
      local rows = G.top_menu.rows rows[#rows].a() G.tick(0.05)
      for _, r in ipairs(jobs()) do if not before[r.label .. r.b.badge] then fresh = true end end
    end
    assert(fresh or home.rows[i].label:find("Passenger"), "refresh changed nothing in " .. home.rows[i].label)
  end
  G.UI.back() assert(#G.UI.stack == 1 and G.UI.stack[1] == home, "back did not return to the front page")
  for _, r in ipairs(home.rows) do if r.label == "Career" then r.a() end end
  assert(#G.UI.stack == 1 and G.UI.stack[1].title == "Career") G.UI.back() assert(G.UI.stack[1] == home)
  assert(most <= 345, "too many letters for the game to show: " .. most)
  home.rows[2].a() jobs()[1].a() G.top_menu.rows[1].a()
  G.tick(0.05)
  assert(J.phase == "travel", J.phase)
  G.open_menu()
  for _, r in ipairs(home.rows) do if r.label == "Cancel Contract" then r.a() end end
  G.tick(0.05)
  assert(J.phase == "idle")
  G.open_menu()
  for _, r in ipairs(home.rows) do if r.label == "Career" then r.a() end end
  for _, r in ipairs(G.menus["Airfield Tools"].rows) do if r.kind == "action" then r.a() G.tick(0.05) end end
  local n = G.notes[#G.notes]
  assert(n:find("25 of 25") and n:find("Uniforms 8 of 8"), n)
end)
test("route: a waypoint for every stop, yours to remove, your own back afterward", function()
  local function run(n) for _ = 1, n or 40 do G.step(0.05) end end
  local function at(p) return G.way and (G.way[1] - p.x) ^ 2 + (G.way[2] - p.y) ^ 2 < 900 end
  boot({}, 3) style = { noskip = true }
  local c = contract("cargo", 5, { low = false })
  G.me.x, G.me.y = c.start.x + 2, c.start.y + 1
  assert(J.accept(c)) run() assert(not G.way, "routed to where you stand") J.cancel() run()
  G.me.x, G.me.y = 0, 0
  c = contract("cargo", 5, { low = false })
  assert(J.accept(c)) run() assert(at(c.start), "none to the start")
  G.way = nil run(200) assert(not G.way, "came back after the player removed it")
  play(300, function() return J.phase == "fly" end) for _ = 1, 20 do G.step(0.05, pilot) end
  assert(at(J.leg), "none to the destination")
  J.cancel() run() assert(not G.way, "waypoint left behind")
  -- your own from before returns, one placed on the way stays
  G.me.x, G.me.y = 0, 0 G.way = { 77, 888 }
  c = contract("cargo", 5, { low = false })
  assert(J.accept(c)) run() assert(at(c.start), "own one not replaced")
  J.cancel() run() assert(G.way and G.way[1] == 77, "own one not returned")
  boot({}, 3) style = { noskip = true } G.way = nil G.me.x, G.me.y = 0, 0
  assert(J.accept(contract("cargo", 5, { low = false }))) run() assert(J.phase == "travel")
  G.way = { 55, 999 }
  play(300, function() return J.phase == "fly" end) for _ = 1, 20 do G.step(0.05, pilot) end
  assert(G.way[1] == 55, "took one placed on the way") J.cancel() run() assert(G.way[1] == 55)
  -- settings
  for _, m in ipairs({ "start", "off" }) do
    boot({}, 3) style = { noskip = true } G.way = nil G.me.x, G.me.y = 0, 0 host.settings.waypoints = m
    c = contract("cargo", 5, { low = false })
    assert(J.accept(c)) run() assert((G.way ~= nil) == (m == "start"), m)
    play(300, function() return J.phase == "fly" end) for _ = 1, 20 do G.step(0.05, pilot) end
    assert(not G.way, m .. " in the air") J.cancel() run()
  end
  -- every kind of job, start to payday
  for _, m in ipairs({ "vip", "charter", "medevac", "storm", "tour", "escort", "airline", "passenger" }) do
    boot({}, 3) style = {} G.way = nil assert(J.accept(contract(m, 5))) play(2500) assert(J.phase == "idle", m)
    run() assert(not G.way, m .. " left a waypoint") clean("route " .. m)
  end
  boot({}) local b = G.callsTotal for _ = 1, 600 do G.step(1 / 60) end
  assert(G.callsTotal == b or (G.callsTotal - b) / 600 < 1, "busy while idle")
  assert(not G.calls["VISE::_START_GPS_ROUTE"])
end)
test("idle: a full minute without a single native",function()
  boot({})
  local before=G.callsTotal
  for i=1,3600 do G.tick(1/60) end
  assert(G.callsTotal==before, "idle calls "..(G.callsTotal-before))
end)
local function at_departure(mode,step,opts,settings)
  boot(opts or {},3)
  style={noskip=true}
  assert(J.accept(contract(mode,7,settings)))
  play(100,function() return J.departure and J.departure.step==step end)
  assert(J.departure and J.departure.step==step, mode.." missed "..step.." in "..J.phase)
end
test("departure: all nine modes show a brief, board, check and clear before flight",function()
  for _,m in ipairs(D.modes) do
    at_departure(m.id,"brief")
    local c=J.c
    local rows=assert(J.view().brief)
    local summary=table.concat(rows," ")
    assert(summary:find(c.start.name,1,true) and summary:find(D.weather[c.weather].label,1,true))
    assert(summary:find(tostring(c.ticket or c.pay),1,true))
    local steps={}
    local start=G.t
    play(start+36,function()
      if J.departure then steps[J.departure.step]=true end
      return J.phase=="fly" or (J.ride and J.ride.flying)
    end)
    assert(steps.walk and steps.boarding and steps.checks and steps.clearance and steps.takeoff,m.id)
    assert(G.pos().engine and G.pos().doorsClosed,m.id.." skipped checks")
    if m.id=="medevac" then assert(G.t-start<11.5, G.t-start) end -- the first time, with the seats looked at
    if m.id=="passenger" then
      local walked=false
      for _,w in ipairs(G.walks) do if w.p==G.me.id then walked=true end end
      assert(walked and G.veh_of(G.me.id) and J.ride.flying)
    end
    assert(G.peakPeople<=5 and not G.badSeat and not G.stale)
    J.cancel()
    for i=1,90 do G.step(.05) end
    clean(m.id)
  end
end)
test("departure: a medevac is quick once the helicopter's seats are known",function()
  boot({storage={settings={situations="off",crowds=false},career={edges={["polmav:5"]={s0=.5,s1=.4,s2=.4,s3=1.1,s4=1.1}}}}},3) style={noskip=true}
  assert(J.accept(contract("medevac",7,{casualties=1}))) play(100,function() return J.departure and J.departure.step=="brief" end)
  local start=G.t play(start+36,function() return J.phase=="fly" end) assert(G.t-start<9,G.t-start) J.cancel()
end)
test("departure: airline boards in waves and respects four people",function()
  at_departure("airline","boarding")
  play(G.t+25,function() return J.phase=="fly" end)
  assert(#G.walks>=3 and G.walks[#G.walks].t-G.walks[1].t>=.7)
  assert(G.peakPeople<=5 and G.peakPeople>=3 and not G.badSeat)
  J.cancel()
end)
test("departure: cancel during each step and refund a ticket once",function()
  for _,m in ipairs({"airline","passenger"}) do
    for _,step in ipairs({"brief","walk","boarding","checks","clearance","takeoff"}) do
      at_departure(m,step)
      if step=="boarding" then for i=1,12 do G.step(.05,pilot) end end
      J.cancel()
      J.cancel()
      for i=1,170 do G.step(.05) end
      assert(G.cash==5000 and not host.store.trips and J.phase=="idle" and not J.departure)
      clean("cancel "..m.." "..step)
    end
  end
end)
test("departure: held input does not skip twice, fresh hold skips",function()
  at_departure("charter","brief")
  G.keys.Y=true
  for i=1,20 do G.step(.05) end
  assert(J.phase=="load","held input leaked through")
  G.keys.Y=false G.step(.05)
  G.keys.Y=true
  for i=1,50 do G.step(.05) end
  assert(J.phase=="fly" and G.pos().engine)
  J.cancel()
end)
test("departure: lazy boarders use the 13 second fallback, never invalid seats",function()
  at_departure("charter","boarding",{lazy=true,seats={[D.aircraft.nimbus.hash]=2,[D.aircraft.shamal.hash]=2}})
  local start=G.t
  play(G.t+22,function() return J.phase=="fly" end)
  assert(J.phase=="fly" and G.t-start>=13 and G.pos().seats[0] and not G.badSeat)
  J.cancel()
end)
test("departure: disappearing aircraft cancels without touching a stale handle",function()
  at_departure("tour","boarding")
  G.ents[J.ac]=nil
  for i=1,80 do G.step(.05) end
  assert(J.phase=="idle")
  clean("aircraft lost")
end)
test("departure: an unavailable cabin and pilot never strand the player",function()
  local seats={}
  for _,a in pairs(D.aircraft) do seats[a.hash]=1 end
  boot({seats=seats})
  style={noskip=true}
  assert(J.accept(contract("passenger",7)))
  play(90)
  assert(G.cash==5000 and not G.veh_of(G.me.id) and J.phase=="idle" and G.me.z<10)
  clean("no seats")
end)
test("departure: moving during boarding times out",function()
  at_departure("airline","boarding")
  for i=1,800 do G.step(.05,function() G.pos().vx=6 end) end
  assert(J.phase=="idle" and not host.store.failed)
  clean("moving")
end)
test("scenes: every one plays on every job it suits, alone and together, and the flight goes on", function()
  local S = require("FlightScenes")
  local seen = 0
  for _, scene in ipairs(S.SCENES) do
    local jobs = {}
    for job in pairs(scene.jobs or { medevac = true }) do jobs[#jobs + 1] = job end
    for _, job in ipairs(jobs) do for _, lazy in ipairs({ false, true }) do
      boot({ lazy = lazy }, 3) style = { noskip = true } J.no_party = true
      local real = package.loaded["FlightScenes"]
      local pick = real.pick
      real.pick = function(o, r) if (o.pickup == true) == (scene.pickup == true) then for _, s in ipairs(real.SCENES) do if s.id == scene.id then return s end end end return pick(o, r) end
      if job == "passenger" then style.noskip = true end
      local c = contract(job == "low" and "cargo" or job, 7, job == "low" and { low = true } or job == "cargo" and { low = false } or nil)
      c.events = {} c.pax = math.max(c.pax or 0, scene.pax or 0)
      assert(J.accept(c))
      local said, limped, t0, longest = false, false, nil, 0
      play(900, function()
        local d = J.departure
        if d and d.scene and d.scene.id == scene.id then
          t0 = t0 or G.t longest = G.t - t0
          for _, g in ipairs(d.people) do local e = g.ped and G.ents[g.ped] if e then
            if g.hurt then assert(e.limp, "no limp") limped = true end
            if g.dizzy then assert(e.drunk) end
          end end
          if d.said then said = true end
        end
        assert(G.peakPeople <= 5, scene.id .. " people " .. G.peakPeople)
        return t0 and not J.departure
      end)
      assert(t0 and J.phase ~= "idle", scene.id .. " on " .. job .. ": " .. J.phase .. " " .. tostring(G.result and G.result.why))
      assert(said and longest < 48, scene.id .. " took " .. longest)
      if lazy then for _, g in ipairs(J.guests or {}) do assert(G.veh_of(g.ped), scene.id .. ": left outside") end end
      seen = seen + 1
      style.noskip = nil
      play(3000) for _ = 1, 40 do G.step(0.05) end
      if J.phase ~= "idle" then J.cancel() end
      clean(scene.id .. " " .. job)
    end end
  end
  assert(seen > 60, seen)
end)
test("scenes: no repeats in a row, and the medevac tells the whole story", function()
  boot({}, 3)
  local S = package.loaded["FlightScenes"]
  local r, last, kinds = rng(5), nil, {}
  for _ = 1, 200 do local s = S.pick({ pickup = true, last = last }, r) assert(s and s.id ~= last) last = s.id kinds[last] = true end
  local n = 0 for _ in pairs(kinds) do n = n + 1 end assert(n == 5, n)
  style = { noskip = true }
  local c = contract("medevac", 5) c.events = {} assert(J.accept(c))
  local aboard, nurse = 0, false
  play(1500, function() if J.leg_i == 2 and J.phase == "fly" then aboard = math.max(aboard, #J.guests) end if J.nurse then nurse = true end end)
  assert(aboard == 2 and nurse and host.store.flights == 1, "aboard " .. aboard .. " nurse " .. tostring(nurse)) clean("medevac story")
end)
test("scenes: nowhere to stand means fewer people, never a stuck departure", function()
  boot({ fence = function(p) return true end }, 3) style = { noskip = true }
  local c = contract("charter", 7) c.events = {}
  J.crew.near = function() return nil end
  c.legs[1].x, c.legs[1].y = c.start.x + 3000, c.start.y
  local v = G.add("vehicle", D.aircraft.shamal.hash, c.start.x, c.start.y, 6, 0, { nseats = 6 }) v.seats[-1] = G.me.id
  G.me.x, G.me.y = c.start.x, c.start.y
  assert(J.accept(c)) play(60, function() return J.phase == "fly" end)
  assert(J.phase == "fly", J.phase) J.cancel()
end)

test("departure: passenger cancellation leaves the jet and returns to gate",function()
  at_departure("passenger","checks")
  assert(G.veh_of(G.me.id))
  local home=J.ride.home
  J.cancel()
  for i=1,100 do G.step(.05) end
  assert(not G.veh_of(G.me.id) and R.dist(G.me.x,G.me.y,home.x,home.y)<3 and G.cash==5000)
  clean("gate")
end)
test("departure: mid-queue cancellation and immediate restart",function()
  at_departure("airline","walk")
  play(G.t+3,function() return #G.pending>0 end)
  assert(#G.pending>0)
  J.cancel()
  J.law_off()
  local n=G.callsTotal
  for i=1,40 do G.step(.05) end
  assert(n==G.callsTotal,"spawn work leaked into idle")
  clean("queue")
  local prior=assert(G.veh_of(G.me.id))
  assert(prior.seats[-1]==G.me.id,"cancel removed the pilot")
  prior.seats[-1]=nil -- leave the jumbo to collect a helicopter
  assert(J.accept(contract("tour",3)))
  play(G.t+80,function() return J.phase=="fly" end)
  assert(J.phase=="fly")
  J.cancel()
  clean("restarted")
end)
test("departure: skip from each step still checks passenger seats and flies",function()
  for _,m in ipairs({"passenger","airline"}) do
    for _,step in ipairs({"brief","walk","boarding","checks","clearance","takeoff"}) do
      at_departure(m,step)
      if J.action and J.action.label:find("Welcome") then J.action.fn() end
      G.keys.Y=false G.step(.05)
      G.keys.Y=true
      for i=1,40 do G.step(.05) end
      assert(J.phase=="fly" or (J.phase=="ride" and J.ride.flying),m.." "..step.." "..J.phase)
      assert(G.pos().engine and G.pos().doorsClosed)
      J.cancel()
      for i=1,100 do G.step(.05) end
      clean("skip "..m.." "..step)
    end
  end
end)
test("escort: target lost while pilot is spawning",function()
  boot({})
  style={noskip=true}
  assert(J.accept(contract("escort",34,{escort="plane"})))
  play(150,function() return J.escort and J.escort.v and not J.escort.pilot end)
  assert(J.escort and J.escort.v)
  G.ents[J.escort.v]=nil
  for i=1,260 do G.step(.05,pilot) end
  assert(J.phase=="idle" and not host.store.failed)
  clean("target gone")
end)
test("performance: flight and boarding calls at 60 Hz",function()
  boot({})
  style={noskip=true}
  assert(J.accept(contract("airline",7)))
  local counts={}
  for i=1,3600 do
    local p=J.phase
    local before=G.callsTotal
    G.step(1/60,pilot)
    local n=G.callsTotal-before
    local row=counts[p] or {0,0,0}
    row[1],row[2],row[3]=row[1]+1,row[2]+n,math.max(row[3],n)
    counts[p]=row
    if counts.fly and counts.fly[1]>=900 then break end
  end
  for _,p in ipairs({"stage","load","fly"}) do
    local row=assert(counts[p])
    print(string.format("     %s / %d ticks / mean %.2f / peak %d",p,row[1],row[2]/row[1],row[3]))
    assert(row[3]<=111 and row[2]/row[1]<=15)
  end
  assert(G.peakPeople<=5)
  J.cancel()
end)

local function with_story(mode,id,opts)
  boot(opts or {},3) style={noskip=true,refuse_story=true}
  local B=package.loaded["FlightBoarding"]
  local real=B.plan
  B.plan=function(d) d.gifts={} for _,s in ipairs(B.STORIES) do if s.id==id then d.story={s=s,step="wait"} end end end
  local c=contract(mode,7) c.events={} c.weather="fair"
  assert(J.accept(c))
  play(200,function() return J.departure and J.departure.story and J.departure.story.step=="ask" end)
  assert(J.departure and J.departure.story.step=="ask",id.." never asked in "..J.phase)
  return c,B
end
test("boarding: every story can be answered or ignored, and the flight goes on",function()
  for _,s in ipairs(require("FlightBoarding").STORIES) do for mode in pairs(s.modes) do for _,yes in ipairs({true,false}) do
    local c=with_story(mode,s.id)
    local budget=c.budget
    if yes then J.action.fn() end
    play(G.t+45,function() return J.phase=="fly" end)
    assert(J.phase=="fly",s.id.." stuck in "..J.phase.." "..tostring(J.line))
    assert(G.peakPeople<=5,s.id.." people "..G.peakPeople)
    if s.id=="late" then assert((c.budget<budget)==yes) end
    if s.id=="drunk" then assert((c.events[1]=="unruly")==not yes) end
    style.refuse_story=nil
    play(1500)
    assert(host.store.flights==1,s.id.." "..J.phase.." "..tostring(J.line))
    assert(G.result.pay<=c.pay*(R.BEST+R.TOP)+5+3600)
    clean(s.id)
  end end end
end)
test("boarding: a promise only pays when the flight was smooth",function()
  for _,smooth in ipairs({true,false}) do
    with_story("airline","star") J.action.fn()
    play(G.t+45,function() return J.phase=="fly" end)
    if not smooth then J.score.comfort=50 end
    play(1500)
    local tip=false for _,l in ipairs(G.result.lines) do if l[1]=="Celebrity tip" then tip=true end end
    assert(tip==smooth) assert(not J.promise)
  end
end)
test("boarding: cancel or skip during a question or a late run leaves nobody behind",function()
  for _,how in ipairs({"cancel","skip","run"}) do
    local c=with_story("airline","late")
    local d=J.departure
    if how=="run" then J.action.fn() for _=1,30 do G.step(.05) end assert(d.runner,"no runner") end
    if how=="skip" then d.skip=true for _=1,30 do G.step(.05) end assert(J.phase=="fly",J.phase) end
    J.cancel() for _=1,90 do G.step(.05) end clean(how)
  end
end)
test("boarding: no stories when events are off, on passenger trips or on cargo",function()
  for _,mode in ipairs({"passenger","cargo","airline"}) do
    boot({storage={settings={events=mode=="airline" and "calm" or "busy"}}},3) style={noskip=true}
    assert(J.accept(contract(mode,7)))
    local asked=false
    play(150,function() if J.departure and J.departure.story then asked=true end return J.phase=="fly" or (J.ride and J.ride.flying) end)
    assert(not asked,mode) J.cancel()
  end
end)
test("cabin: a passenger who takes the controls is put back and you fly on", function()
  for _, full in ipairs({ false, true }) do
    boot({}, 3) style = { noskip = true }
    local c = contract("medevac", 5) c.events = {} assert(J.accept(c))
    play(900, function() return J.phase == "fly" and J.leg_i == 2 and J.T.agl and J.T.agl > 30 end)
    local v = G.ents[J.ac]
    assert(#J.guests == 2 and G.ents[J.guests[2].ped].mission, "the patient was handed back in flight")
    local p = J.guests[2].ped
    for k, q in pairs(v.seats) do if q == p then v.seats[k] = nil end end
    v.seats[-1] = p
    G.me.x, G.me.y, G.me.z = v.x + 6, v.y, 5
    if full then for k = 0, v.nseats - 2 do v.seats[k] = v.seats[k] or G.add("ped", "x", 0, 0, 0).id end end
    for _ = 1, 60 do G.step(0.05) v.vx, v.vy, v.vz = 0, 0, 0 end
    assert(v.seats[-1] == G.me.id and J.phase == "fly", "never got the seat back")
    play(1500) assert(host.store.flights == 1, J.phase .. " " .. tostring(J.line)) clean("thief")
  end
end)
test("cabin: standing up in flight is not abandoning, leaving is",function()
  boot({},3) style={}
  local c=contract("charter",7) c.events={} assert(J.accept(c))
  play(300,function() return J.phase=="fly" and J.T.agl and J.T.agl>80 end)
  local v=G.ents[J.ac] v.seats[-1]=nil v.frozen=true
  for _=1,1200 do G.me.x,G.me.y,G.me.z=v.x+2,v.y,v.z G.step(.05) end
  assert(J.phase=="fly" and J.gone==0 and J.line:find("Nobody is flying"),J.phase.." "..J.line)
  for _=1,1000 do G.me.x,G.me.y,G.me.z=v.x+300,v.y,5 G.step(.05) end
  assert(J.phase=="idle","never abandoned") v.frozen=nil
end)
test("idle: sleep the UI kit and wake on the menu key",function()
  boot({})
  local n=G.uiFrames
  for i=1,600 do G.tick(1/60) end
  assert(G.uiFrames==n,"UI kit still polling in idle")
  G.keys.PAGEUP=true G.tick(.05)
  assert(G.UI.busy(),"menu did not wake")
  G.keys.PAGEUP=false G.tick(.05)
  G.keys.PAGEUP=true G.tick(.05)
  assert(not G.UI.busy(),"menu did not close")
end)
test("departure: roll immediately upon clearance without getting stuck",function()
  at_departure("cargo","clearance")
  for i=1,45 do G.step(.05,function() G.pos().vx=9 end) end
  assert(J.phase=="fly",J.phase)
  J.cancel()
  clean("rolling")
end)
test("departure: player exits during checks without a free flight",function()
  at_departure("passenger","checks")
  local v,seat=G.veh_of(G.me.id)
  v.seats[seat]=nil
  for i=1,12 do G.step(.05) end
  assert(J.phase=="idle" and G.cash==5000)
  clean("left seat")
end)
test("departure: denied ramp spawns never stall a pilot",function()
  at_departure("airline","brief",{refuse_ped=true})
  play(G.t+32,function() return J.phase=="fly" end)
  assert(J.phase=="fly")
  J.cancel()
  clean("ramp refused")
end)
local function map_boot(failure)
  local icons, styles, labels, registrations = {}, {}, {}, 0
  local function newId() registrations=registrations+1 return 100+registrations end
  vise.gameui = {
    text_key=function(text) local id=newId() labels[id]=text return id end,
    map={
      row_add=function(name,o) assert(o.label:find("Leonida Air")) return newId() end,
      sprite_add=function(name,o)
        if failure then return false,"unavailable" end
        local id=newId()
        icons[id]=o
        return id
      end,
      style_add=function(name,o) local id=newId() styles[id]=o return id end,
    }
  }
  boot({})
  return icons,styles,labels,function() return registrations end
end
test("map: airport logos, labels, one active pin and an ordinary waypoint",function()
  local icons,styles,labels,registrations=map_boot()
  local count=registrations()
  local function marker(f)
    local n,found=0,nil
    for _,tracker in ipairs(G.trackers) do
      for id,b in pairs(tracker.b) do
        if b.x==f.x and b.y==f.y then
          n=n+1
          assert(labels[G.names[id]]==f.name,"missing label for "..f.name)
          found=assert(styles[b.opts.style],"no logo style")
        end
      end
    end
    assert(n==1,"airport markers "..n)
    return found
  end
  for _,f in ipairs(D.fields) do assert(icons[marker(f).sprite] and marker(f).category) end
  assert(marker(D.fields[1]).sprite~=marker(D.fields[2]).sprite)
  assert(marker(D.fields[1]).sprite~=marker(D.fields[4]).sprite)
  local c=contract("airline",7)
  local before=marker(c.start)
  assert(J.accept(c))
  assert(marker(c.start).size>before.size and icons[marker(c.start).sprite].shape=="pin")
  host.refresh_map()
  assert(registrations()==count and marker(c.start).size>before.size)
  style={noskip=true}
  play(90,function() return J.phase=="fly" end)
  local dest=D.find(D.fields,c.legs[1].place)
  assert(J.phase=="fly" and marker(dest).size>before.size and marker(c.start)==before)
  host.settings.map=false host.refresh_map()
  assert(G.trackers[2]:count()==0 and marker(dest).size>before.size)
  host.settings.map=true host.refresh_map()
  J.cancel()
  assert(G.trackers[2]:count()==#D.fields and registrations()==count)
  clean("airport logos")
  vise.gameui=nil
end)
test("map: missing sprite support falls back safely and preserves a private waypoint",function()
  map_boot(true)
  G.way={77,88}
  assert(J.accept(contract("cargo",5)))
  assert(G.trackers[1]:count()==1)
  for _=1,30 do G.step(0.05) end
  J.cancel()
  for _=1,30 do G.step(0.05) end
  assert(G.way[2]==88 and G.trackers[2]:count()==#D.fields)
  vise.gameui=nil
end)

test("runway: only the two hubs in both directions, including passenger tickets",function()
  boot({})
  for _,mode in ipairs({"airline","passenger"}) do
    for _,f in ipairs(data().fields) do
      for i=1,20 do
        local c=assert(rules().contract(mode,f.x,f.y,rng(i)))
        local a,b=c.start.id,c.legs[1].place
        assert((a=="vcia" and b=="milezero") or (a=="milezero" and b=="vcia"),a.." / "..b)
      end
    end
    assert(not contract(mode,4,{bad={milezero=true}}))
    for _,endpoint in ipairs({"start","dest"}) do
      local c=contract(mode,4)
      if endpoint=="start" then c.start=data().find(data().fields,"edwards") else c.legs[1].place="edwards" end
      assert(not J.accept(c) and J.phase=="idle")
    end
  end
end)
local function line_up(opts,mode,h)
  boot(opts)
  style={noskip=true}
  local c=contract(mode or "airline",7)
  local s=c.start
  host.store.stands={[s.id..":big"]={x=s.x+90,y=s.y,z=5,h=2}}
  G.me.x,G.me.y,G.me.h=s.x,s.y,h or 0
  assert(J.accept(c))
  for _=1,40 do G.step(.05) end
  assert(J.phase=="travel" and J.action and J.marker and J.marker.label=="Takeoff direction",J.phase)
  assert(not G.calls["VISE::_CREATE_VEHICLE"])
  return s
end
test("runway: heading preview and spawn stay on the chosen line, ignoring old parking",function()
  for _,h in ipairs({0,math.pi/2,-1.3,math.pi}) do
    local s=line_up({},nil,h)
    local dx,dy=-math.sin(h),math.cos(h)
    assert(R.dist(J.marker.x,J.marker.y,s.x+200*dx,s.y+200*dy)<.01)
    assert(J.bring_here())
    for i=1,200 do G.step(.05) if J.phase=="board" then break end end
    local a=assert(G.ents[J.ac],J.phase)
    assert(R.dist(a.x,a.y,s.x+52*dx,s.y+52*dy)<.01 and math.cos(a.h-h)>.999)
    J.cancel()
    clean("heading")
  end
end)
local function taxi(model,x,y,z) local v=G.add("vehicle",model,x,y,z) v.seats[-1]=G.add("ped","x",0,0,0).id return v end -- somebody at the controls
test("runway: short, obstructed, flooded or unloaded strips never create a jet",function()
  for _,o in ipairs({
    {stream=60},
    {ground=function(x,y) return y>G.me.y+330 and 9 or 5 end},
    {ground=function(x,y) return x>G.me.x+30 and 9 or 5 end},
    {ground=function(x,y) return y>G.me.y+300 and -30 or 5 end},
    {fence=function(p) return p[1]<G.me.x-32 and p[3]>9 end},
    {truck=true}
  }) do
    local s=line_up(o)
    if o.truck then for k=0,3 do taxi("truck",s.x+30,s.y+52+k*40,5) end end
    assert(J.bring_here())
    for _=1,700 do G.step(.05) end
    assert(not G.calls["VISE::_CREATE_VEHICLE"] and J.phase=="travel" and J.action)
    J.cancel()
    clean("blocked")
  end
end)
local function lined_up(steps) for _=1,steps or 700 do G.step(.05) if J.phase=="board" then return true end end return false end
test("runway: landed planes ahead, a car beside you and planes behind never block it",function()
  for name,at in pairs({ahead={0,300},near={20,160},beside={5,2},behind={0,-15}}) do
    local s=line_up({})
    taxi("plane",s.x+at[1],s.y+at[2],5)
    assert(J.bring_here())
    assert(lined_up(200),name.." blocked it: "..J.phase.." "..table.concat(G.notes," / "))
    if name=="ahead" then assert(table.concat(G.notes," "):find("Aircraft ahead"),"no warning") end
    J.cancel() clean(name)
  end
end)
test("runway: a plane on the spot makes it slide forward, or wait until it taxies off",function()
  local s=line_up({})
  local empty=G.add("vehicle","plane",s.x,s.y+52,5)
  assert(J.bring_here() and lined_up())
  assert(not G.ents[empty.id] and math.abs(G.ents[J.ac].y-(s.y+52))<1,"an empty one is cleared away")
  J.cancel() clean("cleared")
  s=line_up({})
  taxi("plane",s.x,s.y+52,5)
  assert(J.bring_here() and lined_up())
  assert(math.abs(G.ents[J.ac].y-(s.y+132))<1,"at "..G.ents[J.ac].y-s.y)
  J.cancel() clean("slide")
  s=line_up({})
  local all={}
  for k=0,3 do all[k+1]=taxi("plane",s.x+10,s.y+52+k*40,5) end
  assert(J.bring_here())
  for _=1,100 do G.step(.05) end
  assert(J.phase=="stage" and J.line:find("Waiting for traffic"),J.line)
  for _,p in ipairs(all) do p.x=p.x+500 end
  assert(lined_up(),"never went after traffic cleared")
  J.cancel() clean("wait")
end)
test("runway: a refused spot can be used anyway, but never on top of a vehicle",function()
  for _,o in ipairs({{stream=60},{ground=function(x,y) return y>G.me.y+200 and 9 or 5 end},{fence=function(p) return p[2]>G.me.y+150 end}}) do
    for _,mode in ipairs({"airline","passenger"}) do
      local s=line_up(o,mode)
      J.action.fn()
      for _=1,400 do G.step(.05) end
      assert(J.phase=="travel" and J.action.label=="Use this spot anyway",J.phase.." "..tostring(J.action and J.action.label))
      G.me.h=1 for _=1,10 do G.step(.05) end
      assert(J.action.label~="Use this spot anyway","still offered after turning away")
      G.me.h=0 for _=1,10 do G.step(.05) end
      local v=G.add("vehicle","truck",s.x,s.y+60,5)
      J.action.fn() assert(J.phase=="travel" and not G.calls["VISE::_CREATE_VEHICLE"])
      G.ents[v.id]=nil
      for _=1,10 do G.step(.05) end
      J.action.fn()
      for _=1,600 do G.step(.05) if J.phase=="travel" and J.action then J.action.fn() end if G.calls["VISE::_CREATE_VEHICLE"] then break end end
      assert(G.calls["VISE::_CREATE_VEHICLE"],"never spawned")
      for _=1,10 do G.step(.05) end
      J.cancel() for _=1,60 do G.step(.05) end clean("anyway")
    end
  end
end)
test("law: no stars at airfields, in the air or on the job, normal law elsewhere",function()
  boot({},3) style={noskip=true}
  local c=contract("cargo",5) c.events={}
  G.me.x,G.me.y=c.start.x+6000,c.start.y+6000
  local far=true for _,f in ipairs(data().fields) do if R.dist(G.me.x,G.me.y,f.x,f.y)<f.r+700 then far=false end end
  assert(far and J.accept(c))
  for _=1,20 do G.step(.05) end
  assert(G.maxw==6 and not G.ignore,"the law should still work in town")
  G.crime(2) for _=1,20 do G.step(.05) end assert(G.wanted==2,"stars earned in town were wiped")
  G.me.x,G.me.y=c.start.x+c.start.r+500,c.start.y
  for _=1,20 do G.step(.05) end
  assert(G.wanted==0 and G.maxw==0 and G.ignore,"not covered on the way in")
  G.me.x=c.start.x
  local seen={}
  play(1500,function() G.crime(4) seen[J.phase]=true assert(G.wanted==0 or J.phase=="idle",J.phase) return J.phase=="idle" end)
  assert(host.store.flights==1 and seen.fly and seen.board and seen.service)
  for _=1,60 do G.step(.05) G.crime(3) end
  assert(G.wanted==0,"stars straight after payday")
  G.me.x,G.me.y=c.start.x+6000,c.start.y+6000
  for id,e in pairs(G.ents) do if e.kind=="vehicle" then for k,p in pairs(e.seats) do if p==G.me.id then e.seats[k]=nil end end end end
  for _=1,40 do G.step(.05) end
  assert(G.maxw==6 and not G.ignore,"cover did not end away from the field")
end)
test("law: guards at an airfield leave you alone on the ground, attackers in the air don't",function()
  boot({},3) style={noskip=true}
  local c=contract("escort",5,{escort="plane"}) c.events={}
  G.me.x,G.me.y=c.start.x+8,c.start.y+8 assert(J.accept(c))
  local ground,air=false,false
  play(1500,function()
    if J.phase=="load" and J.t>2 then ground=true assert(G.me.unseen,"guards still see you") end
    if J.escort and J.escort.state=="run" then air=true assert(not G.me.unseen,"attackers can't see you") end
  end)
  assert(ground and air and host.store.flights==1) settle_law() assert(not G.me.unseen)
  boot({storage={settings={clearance=false}}},3) c=contract("cargo",5) G.me.x,G.me.y=c.start.x,c.start.y assert(J.accept(c))
  for _=1,20 do G.step(.05) end assert(not G.me.unseen) J.cancel()
end)
test("law: grace runs out, setting off, other mods' cap, reload and story missions are respected",function()
  boot({},3) style={noskip=true}
  local c=contract("cargo",5) G.me.x,G.me.y=c.start.x,c.start.y assert(J.accept(c))
  for _=1,20 do G.step(.05) end assert(G.maxw==0 and host.store.cap==6)
  J.cancel() for _=1,12100 do G.step(.05) end
  assert(G.maxw==6 and not G.ignore,"grace never ended")
  boot({storage={settings={clearance=false}}},3) c=contract("cargo",5) G.me.x,G.me.y=c.start.x,c.start.y assert(J.accept(c))
  for _=1,20 do G.step(.05) end assert(G.maxw==6 and not G.ignore) J.cancel()
  boot({maxw=0},3) c=contract("cargo",5) G.me.x,G.me.y=c.start.x,c.start.y assert(J.accept(c))
  for _=1,20 do G.step(.05) end J.cancel() settle_law() assert(G.maxw==0,"took another mod's cap")
  boot({maxw=0,storage={career={cap=5}}},3) assert(G.maxw==5 and not host.store.cap,"cap lost by a crash was not returned")
  boot({},3) c=contract("cargo",5) G.me.x,G.me.y=c.start.x,c.start.y assert(J.accept(c))
  for _=1,20 do G.step(.05) end G.story=true for _=1,30 do G.step(.05) end
  assert(J.phase=="idle" and G.maxw==6 and not G.ignore,"a story mission started without its police")
end)
test("jumbo: stands on the ground even when the game leaves it hanging, for both seats",function()
  for _,stiff in ipairs({false,true}) do for _,mode in ipairs({"airline","passenger"}) do
    line_up({hang=true,stiff=stiff},mode)
    J.action.fn()
    local jet
    for _=1,900 do G.step(.05) jet=G.ents[J.ac or J.ride and J.ride.jet or 0] if jet and not J.settle then break end end
    assert(jet and not J.settle,"never set down")
    assert(math.abs(jet.z-G.top(jet.x,jet.y)-1)<.3,mode.." floats at "..jet.z-G.top(jet.x,jet.y)-1)
    assert((jet.frozen==true)==(mode=="passenger"),"frozen")
    J.cancel() for _=1,60 do G.step(.05) end clean("set down")
  end end
end)
test("jumbo: the big one is never made inside the ground",function()
  for _,mode in ipairs({"airline","passenger"}) do
    line_up({},mode) J.action.fn()
    local made for _=1,900 do G.step(.05) for _,p in ipairs(G.pending) do if p[2]=="vehicle" then made=p end end if made then break end end
    assert(made and made[3]==D.aircraft.jet.hash and made[6]>=13.9,mode.." made at "..tostring(made and made[6]))
    J.cancel() for _=1,60 do G.step(.05) end clean("lift")
  end
end)
test("jumbo: the setting picks the airliner",function()
  for want,key in pairs({big="jet",small="jet2"}) do for seed=1,4 do
    boot({storage={settings={jumbo=want}}},seed) local c=contract("airline",seed) assert(J.accept(c))
    assert(c.aircraft[1]==key,want) J.cancel()
  end end
  boot({},3) local c=contract("cargo",5) local first=c.aircraft[1] assert(J.accept(c) and c.aircraft[1]==first)
end)
test("runway: a jumbo still lines up when the far end is not streamed in",function()
  for _,stream in ipairs({150,330,450}) do
    line_up({stream=stream})
    assert(J.bring_here())
    for _=1,600 do G.step(.05) if J.phase=="board" then break end end
    assert(J.ac and G.ents[J.ac],"no jet at stream "..stream..": "..J.phase)
    assert(table.concat(G.logs,"\n"):find("not loaded past"),"not logged")
    J.cancel()
    clean("streamed")
  end
end)
test("runway: cancelling a scan cannot spawn or charge a fare",function()
  for _,mode in ipairs({"passenger","airline"}) do
    line_up({},mode)
    play(6,function() return J.phase=="stage" end)
    assert(J.phase=="stage")
    for i=1,16 do G.step(.05) end
    J.cancel()
    for i=1,140 do G.step(.05) end
    assert(not G.calls["VISE::_CREATE_VEHICLE"] and G.cash==5000)
    clean("scan")
  end
end)
test("runway: recheck occupancy after loading and refuse out-of-field placement",function()
  local s=line_up({})
  G.me.x=s.x+3000
  assert(not J.bring_here())
  G.me.x=s.x
  assert(J.bring_here())
  for i=1,240 do G.step(.05) if J.spawning then break end end
  assert(J.spawning)
  G.add("vehicle","truck",s.x+31,s.y+52,5)
  for i=1,80 do G.step(.05) end
  assert(not G.calls["VISE::_CREATE_VEHICLE"])
  J.cancel()
  clean("late vehicle")
end)

-- Wardrobe ------------------------------------------------------------------------
local function steps(n) for _ = 1, n do G.step(0.05) end end
local function in_uniform(p) return G.look(p or G.me):find("npc%x+%.shirt") ~= nil end
local function leaks() local n = 0 for _ in pairs(G.colls) do n = n + 1 end return n end
local function hired() local n = 0 for _, e in pairs(G.ents) do if e.kind == "ped" and e.mission then n = n + 1 end end return n end
local function look_of(id) return D.find(D.looks, id) end
local function take(mode, seed) local c = assert(contract(mode, seed or 5)) assert(J.accept(c)) host.wardrobe.begin(c) return c end

test("wardrobe: uniform goes on after accepting, own body stays, own clothes come back", function()
  boot() take("cargo") steps(120)
  local m = look_of("captain").m:sub(-6)
  assert(G.look(G.me) == "jason.beard jason.hair jason.head jason.shades jason.skin npc" .. m .. ".hat npc" .. m .. ".jacket npc" .. m .. ".pants npc" .. m .. ".shirt npc" .. m .. ".shoes npc" .. m .. ".tie", G.look(G.me))
  assert(hired() == 0, "the pilot who lent the uniform is still here")
  assert(leaks() == 1, "only the saved look stays: " .. leaks())
  J.cancel() steps(100)
  assert(G.look(G.me) == OWN and leaks() == 0 and not G.storage.wardrobe, G.look(G.me))
  clean("wardrobe")
end)
test("wardrobe: the donor is hidden and out of the way", function()
  boot() take("cargo")
  local seen = false
  for _ = 1, 120 do G.step(0.05) for _, e in pairs(G.ents) do if e.kind == "ped" and e.mission then seen = true assert(e.hidden and e.ghost and e.frozen) end end end
  assert(seen) J.cancel() steps(100) clean("donor")
end)
test("wardrobe: nothing the uniform lacks is lost, and a one-piece replaces both halves", function()
  boot({ outfit = "head skin shirt pants" }) take("cargo") steps(120)
  assert(G.look(G.me):find("jason.boots") and in_uniform(), G.look(G.me))
  J.cancel() steps(100) assert(G.look(G.me) == OWN)
  boot({ outfit = "head skin suit boots" }) take("cargo") steps(120)
  assert(G.look(G.me):find("%.suit") and not G.look(G.me):find("jason.tee") and not G.look(G.me):find("jason.jeans"), G.look(G.me))
  J.cancel() steps(100) assert(G.look(G.me) == OWN)
end)
test("wardrobe: a half-dressed character never undresses the player", function()
  for _, o in ipairs({ "head skin shirt shoes", "head skin pants", "head skin" }) do
    boot({ outfit = o }) take("cargo") steps(900)
    assert(G.look(G.me) == OWN and hired() == 0 and leaks() == 0, o .. ": " .. G.look(G.me))
    assert(#G.notes > 0, "not told")
    J.cancel() steps(100) clean("half")
  end
end)
test("wardrobe: every failure leaves own clothes and a working contract", function()
  for _, o in ipairs({ { noload = true }, { neverloads = true }, { refuselook = true }, { refuse_ped = true } }) do
    boot(o) take("cargo") steps(1200)
    assert(G.look(G.me) == OWN and leaks() == 0 and hired() == 0, G.look(G.me))
    assert(J.phase ~= "idle", "contract lost")
    J.cancel() steps(100) clean("failure")
  end
  for _, n in ipairs({ "VISE::_LOAD_OUTFIT_COLLECTION", "MISC::_REQUEST_OUTFIT_COLLECTION", "MISC::_COPY_PED_OUTFIT_TO_COLLECTION", "VISE::_GET_OUTFIT_COLLECTION_ITEM", "INVENTORY::_APPLY_INVENTORY_ITEM_TO_PED", "ENTITY::SET_ENTITY_VISIBLE" }) do
    boot() G.fail[n] = true take("cargo") steps(1200)
    if n ~= "ENTITY::SET_ENTITY_VISIBLE" then assert(G.look(G.me) == OWN, n .. ": " .. G.look(G.me)) end
    assert(J.phase ~= "idle", n) J.cancel() steps(100)
  end
end)
test("wardrobe: cancel at any moment", function()
  for n = 1, 90, 3 do
    boot() take("cargo") steps(n) J.cancel() steps(160)
    assert(G.look(G.me) == OWN and leaks() == 0 and hired() == 0, n .. ": " .. G.look(G.me) .. " leaks " .. leaks())
    clean("cancel " .. n)
  end
end)
test("wardrobe: passengers and 'my own clothes' stay as they are", function()
  boot() take("passenger") steps(120) assert(G.look(G.me) == OWN)
  boot() host.settings.uniform = "own" take("cargo") steps(120) assert(G.look(G.me) == OWN)
end)
test("wardrobe: matching follows the job and the place, and takes turns", function()
  boot() host.settings.uniform = "match"
  local P = function(mode, id) local s = D.find(D.fields, id) or D.find(D.roofs, id) return host.wardrobe.pick({ mode = mode, start = s }) end
  for _ = 1, 30 do
    assert(P("escort", "milezero").id == "navy") assert(P("medevac", "kelly").id == "medic") assert(P("storm", "vcia").id == "coast")
    assert(P("cargo", "kelly").id == "bush") assert(P("airline", "vcia").id == "captain") assert(P("charter", "southpoint").id == "island")
    local v = P("vip", "emerald").id assert(v == "island" or v == "executive")
    v = P("vip", "bawsaq").id assert(v == "executive" or v == "captain")
  end
  for _, m in ipairs(D.modes) do for _, list in ipairs({ D.fields, D.roofs }) do for _, s in ipairs(list) do
    local l = host.wardrobe.pick({ mode = m.id, start = s }) assert(l and l.m and l.f or m.id == "passenger", m.id .. s.id) end end end
  for _, by in pairs(D.dress) do for _, l in pairs(by) do for _, id in ipairs(l) do assert(look_of(id), id) end end end
end)
test("wardrobe: straight into another contract changes uniform and still remembers own clothes", function()
  boot() take("cargo") steps(120) J.cancel() steps(3)
  host.settings.look = "navy" take("cargo", 6) steps(160)
  assert(G.look(G.me):find("npc" .. look_of("navy").m:sub(-6) .. ".shirt"), G.look(G.me))
  assert(not G.look(G.me):find(look_of("captain").m:sub(-6)), "two uniforms at once")
  J.cancel() steps(100) assert(G.look(G.me) == OWN and leaks() == 0, G.look(G.me))
end)
test("wardrobe: Lucia gets her own, and nobody gets the other lead's clothes back", function()
  boot() G.me.female = true G.wears(G.me, "lucia", "head skin hair dress shoes") local hers = G.look(G.me)
  take("cargo") steps(120)
  assert(G.look(G.me):find("npc" .. look_of("captain").f:sub(-6) .. ".shirt") and not G.look(G.me):find("lucia.dress"), G.look(G.me))
  local lucia = G.me
  local jason = G.add("ped", "0xB7431D4F0C0A634F", 5, 5, 5) G.wears(jason, "jason", "head skin tee jeans") local his = G.look(jason)
  G.me = jason J.cancel() steps(200)
  assert(G.look(jason) == his and in_uniform(lucia), "wrong person dressed")
  G.me = lucia steps(200) assert(G.look(lucia) == hers and leaks() == 0, G.look(lucia))
end)
test("wardrobe: new clothes from a shop are kept", function()
  boot() take("cargo") steps(120)
  G.wears(G.me, "shop", "head skin hair tee jeans boots") local bought = G.look(G.me)
  J.cancel() steps(100) assert(G.look(G.me) == bought and leaks() == 0 and not G.storage.wardrobe)
end)
test("wardrobe: a script reload or a save made in uniform is put right", function()
  boot() take("cargo") steps(120) assert(in_uniform())
  local function again(o)
    local st, me, colls, n, ents = G.storage, G.me, G.colls, G.ncoll, G.ents
    G.unload("reload") steps(1)
    boot({ storage = st, allkits = o.allkits })
    G.wears(G.me, "x", "head") G.me.look = me.look
    if not o.lost then G.colls, G.ncoll = colls, n end
    steps(260)
  end
  again({}) assert(G.look(G.me) == OWN and leaks() == 0, G.look(G.me))
  boot() take("cargo") steps(120)
  again({ lost = true, allkits = true }) assert(G.look(G.me) == OWN, G.look(G.me))
  boot() take("cargo") steps(120)
  again({ lost = true }) assert(in_uniform() and table.concat(G.notes, " "):find("wardrobe"), "not told")
  local n = G.callsTotal steps(200) assert(G.callsTotal == n, "keeps trying")
end)
test("wardrobe: try it on, then back, from the menu", function()
  boot()
  local r = G.menus["Wardrobe"].rows
  r[2].c("", 4) assert(host.settings.look == "bush" and G.storage.settings.look == "bush")
  r[3].a() steps(120) assert(G.look(G.me):find("npc" .. look_of("bush").m:sub(-6) .. ".shirt"), G.look(G.me))
  steps(200) local n = G.callsTotal steps(200) assert(G.callsTotal == n, "busy while just wearing it")
  r[4].a() steps(120) assert(G.look(G.me) == OWN and leaks() == 0)
  r[4].a() steps(2) assert(G.notes[#G.notes]:find("already"))
  G.story = true r[3].a() steps(60) assert(G.look(G.me) == OWN)
end)
test("wardrobe: cost while changing at 60 Hz", function()
  boot() take("cargo") local most, total, n = 0, 0, 0
  for _ = 1, 360 do local b = G.callsTotal G.step(1 / 60) local c = G.callsTotal - b most = math.max(most, c) total = total + c n = n + 1 end
  assert(in_uniform())
  print(string.format("     changing / %d ticks / mean %.2f / peak %d", n, total / n, most))
  J.cancel()
end)
test("wardrobe: changing the setting mid-contract", function()
  boot() take("cargo") steps(120)
  local r = G.menus["Wardrobe"].rows
  r[1].c("", 3) steps(160) assert(G.look(G.me) == OWN, G.look(G.me))
  for i = 1, 8 do r[2].c("", i) end r[1].c("", 1) steps(200)
  assert(G.look(G.me):find("npc" .. look_of("medic").m:sub(-6)), G.look(G.me))
  J.cancel() steps(100) assert(G.look(G.me) == OWN and leaks() == 0)
end)

-- Flying together -------------------------------------------------------------------
local HERS = "lucia.dress lucia.hair lucia.head lucia.shoes lucia.skin"
local function together(o, mode, seed, far)
  boot(o or {}, 3)
  local m = G.add("ped", "0x1C1A000000000001", 3, 0, 5, 0, { female = true })
  G.wears(m, "lucia", "head skin hair dress shoes")
  G.mate = m
  style, G.rush = { noskip = true }, nil
  local c = assert(contract(mode or "charter", seed or 7))
  assert(J.accept(c)) host.wardrobe.begin(c)
  return m, c
end
-- like the game's own companion: stays by the player on foot
local function walk(dt)
  if G.t > 9 or G.rush then pilot(dt) end -- the drive to the airfield
  local m = G.mate
  if m and not G.stay and not G.veh_of(m.id) and not G.veh_of(G.me.id) then m.x, m.y, m.z = G.me.x + 3, G.me.y, G.me.z end
end
local function run(max, fn) while G.t < max do G.step(0.05, walk) if fn and fn() then return true end if J.phase == "idle" then return not fn end end return false end
local function seat_of(p) local v, i = G.veh_of(p.id) return i, v end
local function get_out() local v = G.veh_of(G.me.id) if v then v.vx, v.vy, v.vz = 0, 0, 0 for i, q in pairs(v.seats) do if q == G.me.id then v.seats[i] = nil end end v.z = G.top(v.x, v.y) + 1 G.me.x, G.me.y, G.me.z = v.x + 6, v.y, G.top(v.x + 6, v.y) + 1 end end
local function spoken(t) return table.concat(G.says, "\n"):find(t, 1, true) ~= nil end
local function whole(m, what)
  assert(G.ents[m.id] == m, what .. ": partner gone")
  assert(not m.mission and not m.frozen and not m.inv and not m.hidden and not m.ghost, what .. ": partner tampered with")
end

test("together: full contract in every mode, both dressed, both home", function()
  for _, mode in ipairs({ "airline", "vip", "charter", "cargo", "medevac", "storm", "tour" }) do for seed = 7, 9 do
    local m = together({}, mode, seed)
    assert(run(200, function() return J.phase == "fly" end), mode .. " stuck in " .. J.phase .. " " .. tostring(J.line))
    assert(seat_of(m) == 0, mode .. ": front seat is " .. tostring(seat_of(m)))
    assert(G.look(G.me):find("npc") and G.look(m):find("npc") and not G.look(m):find("lucia.dress"), mode .. ": " .. G.look(m))
    assert(spoken("Lucia:"), mode .. ": silent partner")
    assert(run(1500), mode .. " not finished: " .. J.phase .. " " .. tostring(J.line))
    get_out() for _ = 1, 260 do G.step(0.05) end
    assert(not seat_of(m), mode .. ": partner still aboard")
    assert(G.look(m) == HERS and G.look(G.me) == OWN, mode .. ": " .. G.look(m) .. " / " .. G.look(G.me))
    assert(next(G.colls) == nil and not G.storage.wardrobe) whole(m, mode) clean(mode)
  end end
end)
test("together: escorts, with one seat or with two", function()
  for _, kind in ipairs({ "plane", "boat", "convoy" }) do
    local m = (function() boot({}, 3) end)()
    boot({}, 3) m = G.add("ped", "0x1C1A000000000001", 3, 0, 5, 0, { female = true }) G.wears(m, "lucia", "head skin hair dress shoes") G.mate = m style = {}
    local c = contract("escort", 34, { escort = kind }) assert(J.accept(c)) host.wardrobe.begin(c)
    assert(run(1500), kind .. " " .. J.phase) get_out() for _ = 1, 260 do G.step(0.05) end
    whole(m, kind) assert(G.look(m) == HERS, kind .. ": " .. G.look(m)) clean(kind)
  end
  local seats = {} for _, a in pairs(D.aircraft) do seats[a.hash] = 1 end
  local m = together({ seats = seats }, "charter")
  assert(run(200, function() return J.phase == "fly" end), J.phase)
  assert(not seat_of(m) and spoken("No seat for me")) J.cancel() whole(m, "one seat")
end)
test("together: a partner without a seat takes a jet of their own, in dogfights and on air cargo escorts", function()
  for _, k in ipairs({ { "sky", { sky = "wolf" } }, { "sky", { sky = "five" } }, { "escort", { escort = "plane" } }, { "strike", { strike = "route", jet = true } } }) do
    SKY = true local seats = { [D.aircraft.lazer.hash] = 1 }
    boot({ seats = seats }, 3) local m = G.add("ped", "0x1C1A000000000001", 3, 0, 5, 0, { female = true }) G.wears(m, "lucia", "head skin hair dress shoes") G.mate = m style = {}
    local c = contract(k[1], 34, k[2]) c.aircraft = { "lazer" } assert(J.accept(c)) host.wardrobe.begin(c)
    local seen, helped = false, false
    assert(run(1500, function() local d = J.dog
      if d then for _, f in ipairs(d.jets) do if f.name == "Lucia" and f.state == "in" then seen = true if f.at or k[1] == "strike" then helped = true end end end end return seen and helped end), k[1] .. ": no jet for Lucia " .. J.phase)
    assert(spoken("other jet") and not seat_of(m)) assert(run(2500), J.phase) get_out() for _ = 1, 260 do G.step(0.05) end
    whole(m, k[1]) clean(k[1]) assert(not J.wing_mate and not J.dog)
  end SKY = nil
end)
test("together: passenger trip, and the jet is never removed around the partner", function()
  local m = together({}, "passenger")
  assert(run(200, function() return J.phase == "ride" and J.ride.flying end), J.phase)
  assert(seat_of(m) and seat_of(G.me) and seat_of(m) ~= seat_of(G.me), "not aboard together")
  assert(run(1500)) for _ = 1, 100 do G.step(0.05) end
  assert(not seat_of(m) and math.abs(m.z - G.me.z) < 2 and math.abs(m.x - G.me.x) < 3, "left at " .. m.x .. " " .. m.z)
  assert(G.look(m) == HERS and G.look(G.me) == OWN) whole(m, "passenger") clean("passenger")
  -- climbed in by the game's own doing, with the setting off
  m = together({}, "passenger") host.settings.crew = false
  assert(run(200, function() return J.phase == "ride" and J.ride.flying end))
  if not seat_of(m) then G.ents[J.ride.jet].seats[3] = m.id end
  J.cancel() assert(run(1500)) for _ = 1, 100 do G.step(0.05) end
  assert(not seat_of(m) and m.z < 20) whole(m, "setting off") clean("setting off")
end)
test("together: cancel at every phase leaves the partner alone", function()
  for _, mode in ipairs({ "charter", "passenger", "vip" }) do for _, n in ipairs({ 5, 25, 45, 70, 100, 140, 180, 210, 240, 280, 320, 420, 500 }) do
    local m = together({}, mode)
    for _ = 1, n do G.step(0.05, walk) end
    J.cancel() for _ = 1, 200 do G.step(0.05, walk) end
    if J.phase ~= "idle" then run(1500) end
    get_out() for _ = 1, 300 do G.step(0.05) end
    whole(m, mode .. n) clean(mode .. n)
    assert(G.look(m) == HERS and G.look(G.me) == OWN and next(G.colls) == nil, mode .. n .. ": " .. G.look(m) .. " / " .. G.look(G.me))
  end end
end)
test("crowd: a big airliner gets a real queue, gone before it rolls, whatever you do", function()
  CROWD = true
  local ok, err = pcall(function()
    local function around() local n = 0 for _, e in pairs(G.ents) do if e.kind == "ped" and e.mission and e ~= G.me then n = n + 1 end end return n end
    for _, m in ipairs({ "airline", "passenger" }) do for seed = 1, 4 do
      boot({}, seed) style = { noskip = true }
      assert(J.accept(contract(m, 7)))
      local hit
      play(200, function()
        local v = J.ac and G.ents[J.ac]
        if v and J.phase == "fly" and J.t > 1 then
          for _, e in pairs(G.ents) do if e.kind == "ped" and e.mission and e ~= G.me and not G.veh_of(e.id) and math.abs(e.x - v.x) + math.abs(e.y - v.y) < 60 then hit = true end end
        end
        return J.phase == "fly" and J.t > 4 or J.phase == "ride" and J.ride.flying
      end)
      for _ = 1, 25 do G.step(0.05, pilot) end
      assert(G.peakPeople >= 9, m .. " only " .. G.peakPeople) assert(not hit, "somebody in the way")
      local out = 0 for _, e in pairs(G.ents) do if e.kind == "ped" and e.mission and e ~= G.me and not G.veh_of(e.id) then out = out + 1 end end
      assert(out == 0, m .. " left " .. out .. " outside")
      play(1500) clean("crowd " .. m) assert(m == "passenger" or host.store.flights == 1)
    end end
    for _, step in ipairs({ "walk", "boarding", "checks", "clearance", "takeoff" }) do
      at_departure("airline", step) for _ = 1, 25 do G.step(0.05, pilot) end
      J.cancel() for _ = 1, 170 do G.step(0.05) end
      assert(around() == 0, step .. " left " .. around()) clean("crowd cancel " .. step)
      at_departure("airline", step) if J.departure then J.departure.skip = true end
      for _ = 1, 60 do G.step(0.05) end
      assert(J.phase == "fly", J.phase) play(1500) assert(host.store.flights == 1) clean("crowd skip " .. step)
    end
    at_departure("airline", "boarding", { refuse_ped = true }) play(1500) assert(host.store.flights == 1)
    -- small aircraft never get one
    at_departure("charter", "checks") assert(G.peakPeople <= 5) J.cancel()
    boot({}) style = { noskip = true } assert(J.accept(contract("airline", 7)))
    local sum, n, top = 0, 0, 0
    for _ = 1, 3600 do local p, b = J.phase, G.callsTotal G.step(1 / 60, pilot) if p == "load" then local k = G.callsTotal - b sum, n, top = sum + k, n + 1, math.max(top, k) end end
    print(string.format("     crowd load / mean %.2f / peak %d", sum / n, top)) assert(top <= 111 and sum / n <= 25)
  end)
  CROWD = nil
  assert(ok, err)
end)
test("medevac: ambulances only, a reason for anything else, everybody hurt gets a seat, and the look is kept", function()
  local seen = {} local r = rng(5) for _ = 1, 300 do local c = R.contract("medevac", -800, -1500, r, {}) seen[c.casualties] = (seen[c.casualties] or 0) + 1 assert(c.aircraft[1] == (c.casualties == 3 and "cargobob" or "polmav")) end
  assert(seen[1] > seen[2] and seen[2] > 20 and seen[3] > 20)
  local function said(t) return table.concat(G.says, " / "):find(t, 1, true) ~= nil end
  for n = 1, 3 do for seed = 1, 3 do
    boot({}, seed) style = { noskip = true } G.result = nil local c = contract("medevac", seed * 3, { casualties = n }) assert(J.accept(c)) host.wardrobe.begin(c)
    local most = 0
    play(1500, function() if J.phase == "fly" and J.leg_i == 2 then local k = 0 for i, p in pairs(G.veh_of(G.me.id).seats) do if i >= 0 then k = k + 1 end end most = math.max(most, k) end end)
    assert(host.store.flights == 1, "not finished") assert(most >= n + 1, n .. " hurt, " .. most .. " aboard") for _ = 1, 60 do G.step(0.05) end
    assert(said("lending us") == (n == 3), "reason " .. n)
  end end
  -- somebody comes with a helicopter of their own
  boot({}, 3) style = {} local c = contract("medevac", 5, { casualties = 1 }) assert(J.accept(c)) local v = G.add("vehicle", D.aircraft.swift.hash, c.start.x, c.start.y, 5, 0) v.seats[-1] = G.me.id
  play(200, function() return J.phase == "load" end) for _ = 1, 60 do G.step(0.05) end assert(said("cleared to use this one"), table.concat(G.says, " / ")) J.cancel() for _ = 1, 40 do G.step(0.05) end
  -- looks
  local ok = J.next_look() assert(not ok) v.seats[-1] = nil local p = G.add("vehicle", D.aircraft.polmav.hash, 0, 0, 6) p.seats[-1] = G.me.id
  for k = 1, 11 do local good, text = J.next_look() assert(good and text:find("Look " .. ((k - 1) % 10 + 1) .. " of 10")) end assert(host.store.medlook == D.looks_of.polmav[1] and p.kit == D.looks_of.polmav[1])
  J.next_look() local keep = G.storage boot({ storage = keep }, 3) style = {} c = contract("medevac", 5, { casualties = 1 }) assert(J.accept(c)) play(400, function() return J.phase == "fly" end) assert(G.ents[J.ac].kit == D.looks_of.polmav[2], "look forgotten") J.cancel()
end)
test("medevac: the medic rides at the open door, whoever is hurt goes inside and is really hurt", function()
  local EMT = { ["0x903978ED51A7B94A"] = true, ["0x6134999300302880"] = true }
  -- which seats are open is different every time, the way the versions of the helicopter differ
  for _, case in ipairs({ { 6, { [0] = 0.5, -0.4, 0.4, -1.1, 1.1 }, 1 }, { 6, { [0] = 0.5, -1.1, 1.1, -0.4, 0.4 }, 2 }, { 8, { [0] = 0.5, -0.4, 0, 0.4, 0.3, -1.1, 1.1 }, 1 }, { 6, nil, 2 } }) do for seed = 1, 4 do
    local nseats, edges, hurt = case[1], case[2], case[3]
    boot({ edges = edges }, seed) style = { noskip = true } local c = contract("medevac", seed * 3, { casualties = hurt }) c.events = {} assert(J.accept(c))
    local v = G.add("vehicle", D.aircraft.polmav.hash, c.start.x, c.start.y, 5, 0, { nseats = nseats }) v.seats[-1] = G.me.id G.me.x, G.me.y = c.start.x, c.start.y
    play(1500, function() return J.phase == "fly" and J.leg_i == 2 end) assert(J.leg_i == 2 and J.phase == "fly", J.phase)
    local sick, medics = 0, 0
    for s, p in pairs(G.veh_of(G.me.id).seats) do if s >= 0 and p ~= G.me.id then local e = G.ents[p]
      local out = edges and math.abs(edges[s]) > 1 or not edges and s >= nseats - 3
      if EMT[e.model] then medics = medics + 1 assert(out, "medic inside, seat " .. s)
      elseif e.packs then sick = sick + 1 assert(not out, "patient on the edge, seat " .. s) assert(s > 0, "patient up front") assert(e.packs >= 3, "hardly a scratch") end
    end end
    assert(medics >= 1 and sick == hurt, medics .. " medics, " .. sick .. " hurt")
    if edges then assert(host.store.edges["polmav:" .. nseats - 1], "not remembered") else assert(not host.store.edges, "remembered nonsense") end
    local n = 0 for _, e in pairs(G.ents) do if e.kind == "ped" and EMT[e.model] and not G.veh_of(e.id) then n = n + 1 end end
    J.cancel() for _ = 1, 60 do G.step(0.05) end clean("medevac seats")
  end end
end)
test("economy: extremely good work on a hard job passes $10,000, harder pays more, and the list says why", function()
  local function perfect(c) return { comfort = 100, health = 1, landing = 1.10, time = c.budget * 0.9, hull = 1, bonus = {} } end
  local r = rng(4) local top = {}
  for _, id in ipairs({ "sky", "strike", "medevac" }) do for _ = 1, 200 do local c = R.contract(id, -800, -1500, r, {}) if c then top[id] = math.max(top[id] or 0, R.settle(c, perfect(c), 1, 1).pay) end end assert(top[id] > 10000, id .. " tops out at " .. top[id]) end
  local c = R.contract("sky", -800, -1500, r, { sky = "five" }) local a, b = perfect(c), perfect(c) b.aces = true assert(R.settle(c, b, 1, 1).pay > R.settle(c, a, 1, 1).pay * 1.1)
  local poor = perfect(c) poor.hull, poor.health, poor.landing = 0.3, 0.4, 0.65 assert(R.settle(c, poor, 1, 1).pay < R.settle(c, a, 1, 1).pay * 0.6)
  local kinds = {} for _ = 1, 400 do for _, e in ipairs(R.contract("medevac", -800, -1500, r, {}).extras) do kinds[e[1]] = true end end
  for _, k in ipairs({ "Short notice", "Thunderstorm", "3 casualties" }) do assert(kinds[k], k) end
end)
test("crowd: nearly everybody gets inside, and nobody waits forever", function()
  CROWD = true
  local ok, err = pcall(function()
    local all, left, worst = 0, 0, 0
    for seed = 1, 10 do
      boot({ brisk = true }, seed) style = { noskip = true } assert(J.accept(contract("airline", seed)))
      local t0 play(300, function() if J.phase == "load" and not t0 then t0 = G.t end return J.phase == "fly" end) assert(J.phase == "fly", J.phase)
      worst = math.max(worst, G.t - t0)
      for _ = 1, 100 do G.step(0.05, pilot) end
      local a, b, c for _, l in ipairs(G.logs) do local x, y, z = l:match("crowd: (%d+) went in, (%d+) gave up, (%d+) still") if x then a, b, c = tonumber(x), tonumber(y), tonumber(z) end end
      assert(a, "no count") all, left = all + a, left + b + c J.cancel() for _ = 1, 40 do G.step(0.05) end
    end
    print(("     %d went in, %d did not, longest boarding %.0f s"):format(all, left, worst)) assert(all >= 100 and left <= all * 0.05 and worst < 55)
  end) CROWD = nil assert(ok, err)
end)
test("engines: nobody outside is unprotected, and the big jets wait for the crowd", function()
  CROWD = true
  local ok, err = pcall(function()
    boot({}, 3) style = { noskip = true }
    local bad
    assert(J.accept(contract("airline", 7)))
    local cold = false
    for _ = 1, 6000 do
      G.step(0.05, pilot)
      if J.departure and J.departure.cold then cold = true end
      for _, e in pairs(G.ents) do
        if e.kind == "ped" and e.mission and e ~= G.me and not G.veh_of(e.id) and J.phase == "load" and J.departure and J.departure.step ~= "brief" and not e.inv then e.bare = (e.bare or 0) + 1 if e.bare > 40 then bad = J.departure.step end end
      end
      if J.phase == "fly" then break end
    end
    assert(J.phase == "fly" and cold, "never waited") assert(not bad, "unprotected at " .. tostring(bad))
    play(1500) clean("engines")
    for _, e in pairs(G.ents) do assert(e.kind ~= "ped" or not e.inv, "left invincible") end
  end)
  CROWD = nil
  assert(ok, err)
end)
test("guards: kept calm on the ground at a field, and put back afterward", function()
  boot({}, 3) style = {} local c = contract("cargo", 5) assert(J.accept(c))
  G.me.x, G.me.y = c.start.x + 900, c.start.y
  for _ = 1, 30 do G.step(0.05) end
  assert(G.me.unseen and G.me.quiet, "not calm") G.me.unseen = false for _ = 1, 20 do G.step(0.05) end assert(G.me.unseen, "not said again")
  J.cancel() J.law_left = 0 for _ = 1, 30 do G.step(0.05) end
  assert(not G.me.unseen and not G.me.quiet, "left on")
end)
local function strip_ground(f, a)
  local ux, uy = -math.sin(a), math.cos(a)
  return ux, uy, function(x, y)
    local d, o = (x - f.x) * ux + (y - f.y) * uy, (x - f.x) * uy - (y - f.y) * ux
    if math.abs(o) < 26 and d > -230 and d < 900 then return 5 end
    return 7 + 3 * math.abs(math.sin(x * 0.4) + math.cos(y * 0.4))
  end
end
local function spawn_strip(known, saved, stream, seed)
  local f0 = data().find(data().fields, "mariana")
  local a = 0.7
  local ux, uy, ground = strip_ground(f0, a)
  boot({ ground = ground, stream = stream }, seed) style = { noskip = true }
  local f = data().find(data().fields, "mariana")
  f.runways = known and { { f.x - ux * 230, f.y - uy * 230, f.x + ux * 900, f.y + uy * 900 } } or nil
  if saved then host.store.stands = { ["mariana:plane"] = { x = f.x, y = f.y, z = 5, h = a + math.pi, aimed = true } } end
  local c = contract("charter", 5) c.start = f assert(J.accept(c))
  G.me.x, G.me.y, G.me.z = f.x + ux * 20, f.y + uy * 20, 6
  for _ = 1, 2400 do G.step(0.05) if J.phase == "board" and not J.settle and J.party and #J.party.todo == 0 then break end end
  assert(J.phase == "board", "no plane, known " .. tostring(known) .. " saved " .. tostring(saved) .. " seed " .. seed .. " " .. J.phase)
  local v = G.ents[J.ac]
  for _, g in ipairs(J.party and J.party.people or {}) do
    local e = g.ped and G.ents[g.ped]
    if e then
      local side = (e.x - v.x) * math.cos(v.h) + (e.y - v.y) * math.sin(v.h)
      local fwd = -(e.x - v.x) * math.sin(v.h) + (e.y - v.y) * math.cos(v.h)
      assert(side < 0 and fwd > 1, "waits at " .. side .. " " .. fwd)
    end
  end
  local off = math.abs((v.h - a + math.pi) % (2 * math.pi) - math.pi)
  local lat = math.abs((v.x - f.x) * uy - (v.y - f.y) * ux)
  J.cancel()
  return off, lat
end
test("field: a plane faces the long side of the runway, also from a saved spot, and people wait at its left door", function()
  for seed = 1, 4 do
    for _, saved in ipairs({ false, true }) do
      local off = spawn_strip(false, saved, 1200, seed)
      assert(off < 0.3, "faces the short side, " .. off .. " off, saved " .. tostring(saved))
    end
  end
end)
test("field: on a known runway a plane stands on the centreline, mostly the long way", function()
  local other = 0
  for seed = 1, 12 do
    local off, lat = spawn_strip(true, seed % 2 == 0, 400, seed)
    assert(lat < 3, "beside the runway by " .. lat)
    if off > 1 then other = other + 1 else assert(off < 0.02, "crooked " .. off) end
  end
  assert(other <= 4, "the short way " .. other .. " of 12")
end)
test("guide: spots on every small runway face the long way most of the time", function()
  boot()
  local Guide = require("FlightGuide")
  local D = data()
  for _, f in ipairs(D.fields) do
    assert(#f.runways > 0, f.id)
    for _, w in ipairs(Guide.ways(f)) do
      local mx, my = w.x + w.ux * w.len / 2, w.y + w.uy * w.len / 2
      assert((mx - f.x) ^ 2 + (my - f.y) ^ 2 < f.r * f.r, f.id .. " runway is not at the field")
      assert(math.abs(w.ux ^ 2 + w.uy ^ 2 - 1) < 1e-6)
    end
    local flips, all = 0, 0
    for i = 1, 200 do
      local list = Guide.lineup(f, f.x, f.y, D.aircraft.nimbus, host.rnd)
      if f.big then assert(not list, f.id) else
        assert(list, f.id .. " has no spot")
        all = all + 1
        if list[1].left < Guide.longest(f) * 0.55 then flips = flips + 1 end
        assert(list[1].left >= (f.id == "mariana" and 95 or 215), f.id)
      end
    end
    if all > 0 then assert(flips < all * 0.3, f.id .. " flips " .. flips) end
  end
end)
test("field: at Mariana the plane stands on the strip, never in the woods, also with the last one still there", function()
  boot()
  local D = data()
  local f = D.find(D.fields, "mariana")
  local r = f.runways[1]
  local n = math.sqrt((r[3] - r[1]) ^ 2 + (r[4] - r[2]) ^ 2)
  local ux, uy = (r[3] - r[1]) / n, (r[4] - r[2]) / n
  local function off(v) return math.abs((v.x - r[1]) * uy - (v.y - r[2]) * ux), (v.x - r[1]) * ux + (v.y - r[2]) * uy end
  for seed = 1, 6 do
    boot({}, seed) style = {}
    -- where it stood in the woods, saved by an older version
    host.store.stands = { ["mariana:plane"] = { x = -4207.0, y = -3050.8, z = 5, h = 5.17, aimed = true } }
    local spent
    for round = 1, 2 do
      local c = contract("cargo", 5, { low = false }) c.start = D.find(data().fields, "mariana") assert(J.accept(c))
      G.me.x, G.me.y, G.me.z = -4205, -3040, 5
      for _ = 1, 2400 do G.step(0.05) if J.phase == "board" and not J.settle then break end end
      assert(J.phase == "board", "round " .. round .. " " .. J.phase .. " " .. tostring(J.line))
      local v = G.ents[J.ac]
      local side, along = off(v)
      assert(side < 3 and along > 0 and along < n, "off the strip: " .. side .. " " .. along .. " round " .. round .. " seed " .. seed .. " start " .. J.c.start.id .. " at " .. v.x .. " " .. v.y)
      if spent then assert(not G.ents[spent] or G.ents[spent].gone or G.ents[spent].deleted, "the old one is still there") end
      if round == 1 then
        -- a finished job leaves its aircraft behind
        spent = J.ac
        J.spent = { spent } require("FlightWorld").release(spent) J.ac = nil J.def = J.def
        J.cancel()
      else J.cancel() end
    end
  end
  for seed = 1, 300 do
    local c = contract("charter", seed)
    assert(c.start.id ~= "mariana", "a jet can't leave from Mariana")
  end
end)
test("roof: on a pad with no room beside the helicopter the clients still come along", function()
  local seen, all = 0, 0
  for seed = 1, 8 do
    boot({}, seed) style = {}
    local W = require("FlightWorld")
    local Scenes = require("FlightScenes")
    Scenes.place = function() return nil end
    local c = contract("vip", seed) assert(J.accept(c))
    local most = 0
    play(900, function()
      if J.phase == "fly" then
        local n = 0
        for _, g in ipairs(J.guests or {}) do if g.ped and W.valid(g.ped) and W.sitting(g.ped, J.ac) then n = n + 1 end end
        most = math.max(most, n)
      end
      return J.phase == "service"
    end)
    all = all + 1
    if most > 0 then seen = seen + 1 end
    J.cancel()
  end
  assert(seen == all, "clients on " .. seen .. " of " .. all)
end)
test("vip: a bodyguard rides in the back, unless your partner is along", function()
  for seed = 1, 10 do
    boot({}, seed) style = {}
    local c = contract("vip", seed) assert(J.accept(c))
    local most, calm = 0, false
    play(900, function()
      if J.phase == "load" and G.panic_off and G.t - G.panic_off < 0.2 then calm = true end
      if J.phase == "fly" then
        local n = 0
        for _, g in ipairs(J.guests or {}) do if g.ped and G.ents[g.ped] and G.veh_of(g.ped) then n = n + 1 end end
        most = math.max(most, n)
      end
      return J.phase == "service"
    end)
    assert(most >= 2, "only " .. most .. " aboard, seed " .. seed)
    assert(calm, "bystanders not kept calm")
    J.cancel()
  end
end)
test("roof: landing in the street close by counts too, without the bonus, and far away it does not", function()
  for _, q in ipairs({ { 0, true }, { 120, true }, { 400, false } }) do
    local paid = 0
    for seed = 1, 40 do
      boot({}, seed) style = {}
      local c = contract("vip", seed) c.events = {}
      local leg = c.legs[1]
      if require("FlightGuide").roof(leg, data().aircraft.swift) then
        assert(J.accept(c))
        play(600, function() return J.phase == "fly" and J.T.air end)
        local v = G.ents[J.ac]
        local bonus
        local real = J.bonus J.bonus = function(l, p) if l:lower():find("rooftop") then bonus = true end return real(l, p) end
        local keep = G.roofs G.roofs = {}
        v.x, v.y, v.z, v.vx, v.vy, v.vz = leg.x + q[1], leg.y, 6, 0, 0, 0
        for _ = 1, 80 do G.step(0.05) v.vx, v.vy, v.vz = 0, 0, 0 v.x, v.y = leg.x + q[1], leg.y if J.phase ~= "fly" then break end end
        G.roofs = keep
        assert((J.phase ~= "fly") == q[2], q[1] .. " m away: " .. J.phase .. " " .. tostring(J.line))
        G.roofs = keep
        assert(not bonus, "roof bonus for the street")
        J.cancel()
        paid = paid + 1
        break
      end
    end
    assert(paid == 1, "no roof job found")
  end
end)
test("roof: already up there by other means, no elevator, whatever the surveyed height says", function()
  for _, low in ipairs({ 0, 30 }) do
    boot({}, 3) style = {}
    local c for seed = 1, 400 do c = contract("vip", seed) if c.start.z > 90 then break end end
    assert(J.accept(c))
    local s = J.c.start
    G.me.x, G.me.y, G.me.z = s.x + 6, s.y + 4, s.z - low
    for _ = 1, 20 do G.step(0.05) end
    assert(J.action and J.action.label == "Call a helicopter", low .. " " .. tostring(J.line))
    G.me.z = 6 for _ = 1, 20 do G.step(0.05) end
    assert(J.action and J.action.label == "Elevator to the roof", tostring(J.line))
    J.cancel()
  end
end)
test("guide: following it from anywhere, at any speed, ends lined up over the runway", function()
  boot()
  local Guide = require("FlightGuide")
  local D = data()
  local miss, all, longest = 0, 0, 0
  for _, f in ipairs(D.fields) do
    for _, speed in ipairs({ 45, 65, 85 }) do for k = 0, 11 do
      local a, face = k * math.pi / 6, k * 2.1
      local T = { x = f.x + math.cos(a) * 3500, y = f.y + math.sin(a) * 3500, h = face, agl = 250, speed = speed, land = math.min(speed, 45) }
      local keep, ok, swaps = nil, false, 0
      -- a pilot who reacts a little late and banks a little less than asked
      local most, held = speed * 0.1 / Guide.radius(speed) * 0.95, 0
      for n = 0, 3000 do
        T.fx, T.fy = -math.sin(T.h), math.cos(T.h)
        local g = Guide.best(f, T, 0, keep)
        if keep and keep ~= g.id then swaps = swaps + 1 end
        keep = g.id
        if n % 50 == 0 then assert(#Guide.path(T, g) <= 44, "path of " .. #Guide.path(T, g)) end
        -- eases off as told
        if g.go < 5000 then T.speed = math.max(T.land, T.speed - 0.16) end
        most = math.min(T.speed * 0.1 / Guide.radius(T.speed), 0.1 * 9.8 * 0.6 / T.speed)
        if g.over then ok = math.abs(g.off) < 15 and math.abs(g.skew) < 8 longest = math.max(longest, n * speed / 10) break end
        if n % 4 == 0 then held = math.rad(g.turn) end
        T.h = T.h + math.max(-most, math.min(most, held))
        T.x, T.y = T.x - math.sin(T.h) * T.speed * 0.1, T.y + math.cos(T.h) * T.speed * 0.1
      end
      all = all + 1
      if not ok then miss = miss + 1 print("  missed " .. f.id .. " from " .. k .. " at " .. speed) end
      assert(swaps < 3, f.id .. " keeps changing its mind")
    end end
  end
  print("  longest way in " .. math.floor(longest) .. " m")
  assert(miss == 0, miss .. " of " .. all .. " approaches missed")
end)
test("guide: on a low run it never sends you up into the radar", function()
  boot(nil, 3) style = {}
  local c for seed = 1, 200 do c = contract("cargo", seed, { low = true }) if c.low then break end end
  c.events = {} assert(J.accept(c))
  local seen
  play(1500, function()
    local v = J.view() local g = v and v.guide
    if g and g.land and J.dist > J.leg.r * 1.2 then
      seen = true assert(g.radar and not g.low and g.alt <= 55, "wants " .. g.alt)
    elseif g and g.hi then assert(g.hi < 70, "cruise " .. g.hi) end
  end)
  assert(seen, "never near the field")
end)
test("guide: heights fit the job, and the panel fits the budget", function()
  boot(nil, 4) style = {}
  local Guide = require("FlightGuide")
  local band = require("FlightHud")(G.UI, { metric = false }).band
  for _, m in ipairs(data().modes) do
    for seed = 1, 12 do
      local c = contract(m.id, seed)
      if c then
        local lo, hi, why = Guide.cruise(c)
        assert(lo > 0 and hi > lo and hi <= 1500 and #why > 3, m.id)
        if c.low then assert(hi < 70, "over the radar") end
        if m.id == "tour" then assert(hi <= 260) end
        assert(#band(lo, hi) <= 16, band(lo, hi))
      end
    end
  end
end)
test("guide: a jet on a short strip earns a bonus, a slammed landing doesn't", function()
  boot()
  local Guide = require("FlightGuide")
  local D = data()
  local function f(id) return D.find(D.fields, id) end
  local a, hard = Guide.short(f("mariana"), D.aircraft.nimbus)
  local b, some = Guide.short(f("southpoint"), D.aircraft.shamal)
  assert(a == "Very short runway" and b == "Short runway" and hard > some)
  assert(not Guide.short(f("vcia"), D.aircraft.jet) and not Guide.short(f("southpoint"), D.aircraft.maverick) and not Guide.short(f("southpoint"), D.aircraft.dodo))
  for _, land in ipairs({ 1.05, 0.65 }) do
    boot(nil, 3) style = {}
    local c = contract("charter", 5) assert(J.accept(c))
    local to = D.find(data().fields, "southpoint")
    local leg = c.legs[#c.legs] leg.x, leg.y, leg.z, leg.r, leg.place, leg.name = to.x, to.y, to.z, to.r, to.id, to.name
    local seen
    local real = J.bonus
    J.bonus = function(l, p) if l == "Short runway" then seen = true end return real(l, p) end
    play(1500, function() if J.phase == "fly" and not J.T.air then J.score.landing = land end return J.phase == "service" end)
    if land > 1 then assert(seen, "no bonus, phase " .. J.phase) else assert(not seen, "paid for a slammed landing") end
  end
end)
test("medevac: nobody who should fly along walks away, and the patient still has a seat", function()
  local two, one = 0, 0
  for seed = 1, 12 do for _, mate in ipairs({ false, true }) do
    if mate then together({}, "medevac", seed) else boot({}, seed) style = { noskip = true } assert(J.accept(contract("medevac", seed))) end
    local function on() return J.phase == "fly" end
    if mate then run(200, on) else play(400, on) end
    local n = 0 for _, g in ipairs(J.guests) do n = n + 1 end
    if n == 2 then two = two + 1 elseif n == 1 then one = one + 1 end
    for _, e in pairs(G.ents) do if e.kind == "ped" and e.model and (e.model == "0x903978ED51A7B94A" or e.model == "0x6134999300302880") then assert(G.veh_of(e.id), "a medic was left behind") end end
    J.cancel()
  end end
  assert(two > 0 and one > 0, two .. " " .. one)
end)
test("escort: a crew member comes along, with and without your partner, and gets out again", function()
  for _, w in ipairs({ "always", "alone", "off" }) do for _, mate in ipairs({ false, true }) do for seed = 3, 5 do
    if mate then together({}, "escort", seed) host.settings.wingman = w run(200, function() return J.phase == "fly" end)
    else
      boot({}, seed) host.settings.wingman = w style = { noskip = true } assert(J.accept(contract("escort", seed)))
      play(400, function() return J.phase == "fly" end)
    end
    assert(J.phase == "fly", J.phase)
    local n = 0
    for _, g in ipairs(J.guests) do if G.ents[g.ped] and G.ents[g.ped].model == "0x6CDD53B4F85A54FC" then n = n + 1 assert(G.veh_of(g.ped) == G.ents[J.ac], "not aboard") end end
    local want = w == "always" or w == "alone" and not mate
    assert((n == 1) == want, w .. " partner " .. tostring(mate) .. ": " .. n)
    J.cancel() for _ = 1, 40 do G.step(0.05) end clean("wingman " .. w)
  end end end
  for seed = 1, 6 do boot({}, seed) style = {} assert(J.accept(contract("escort", seed))) play(2500) assert(J.phase == "idle") clean("wingman payday") end
end)
test("travel: a long way to the aircraft is paid, a short one is not, and driving never beats flying", function()
  assert(R.travel(300) == 0 and R.travel(5000) > 1400 and R.travel(5000) < 2300 and R.travel(1e6) == R.TRAVEL * R.TRAVEL_MAX)
  local got = {}
  for _, far in ipairs({ 0, 6000 }) do
    boot({}, 3) style = {} local c = contract("cargo", 5, { low = false })
    G.me.x, G.me.y = c.start.x + far, c.start.y
    assert(J.accept(c)) play(1500) assert(host.store.flights == 1) got[far] = false
    for _, l in ipairs(G.result.lines) do if l[1]:find("Travel") then got[far] = l[2] end end
  end
  assert(got[0] == false and got[6000] == R.travel(6000), tostring(got[6000]))
end)
test("weather: what the contract asked for stays, and it isn't started over", function()
  boot({}, 3) style = {} local c = contract("cargo", 5, { low = false }) c.weather = "storm"
  assert(J.accept(c)) play(400, function() return J.phase == "fly" end)
  for _ = 1, 1200 do G.step(0.05) end local n = G.calls["MISC::SET_WEATHER_TYPE"] -- set, and held once it has arrived
  assert(n <= 2) for _ = 1, 800 do G.step(0.05) end
  local want = G.weather assert(G.calls["MISC::SET_WEATHER_TYPE"] == n, "started over")
  G.weather = 123 for _ = 1, 200 do G.step(0.05) end
  assert(G.weather == want, "not put back") J.cancel() clean("weather")
end)
test("door: at a big jet everybody goes in ahead of the engines", function()
  CROWD = true
  local ok, err = pcall(function()
    for seed = 1, 4 do
      boot({}, seed) style = { noskip = true } assert(J.accept(contract("airline", 7)))
      local worst, seen = nil, 0
      for _ = 1, 4000 do
        G.step(0.05, pilot)
        local v = J.ac and G.ents[J.ac]
        if v and J.phase == "load" then for _, e in pairs(G.ents) do
          if e.kind == "ped" and e.mission and e ~= G.me and not G.veh_of(e.id) then
            local h = v.h or 0
            local fwd = -(e.x - v.x) * math.sin(h) + (e.y - v.y) * math.cos(h)
            seen = seen + 1
            if fwd < 12 then worst = math.min(worst or 99, fwd) end
          end
        end end
        if J.phase == "fly" then break end
      end
      assert(seen > 100 and not worst, "somebody " .. tostring(worst) .. " m along, by the engines")
      J.cancel()
    end
  end)
  CROWD = nil assert(ok, err)
end)
test("height: a reading stuck at the wheels is caught, with and without loaded ground", function()
  for _, stream in ipairs({ 700, -1 }) do for _, m in ipairs({ "airline", "charter", "escort" }) do
    boot({ numb = true, stream = nil }, 3) style = {}
    assert(J.accept(contract(m, 5)))
    play(400, function() return J.phase == "fly" and J.T.air end)
    G.opts.stream = stream
    play(400, function() return J.phase == "fly" and G.ents[J.ac].z - G.top(G.ents[J.ac].x, G.ents[J.ac].y) > 90 end)
    play(3, function() return false end)
    local v = G.ents[J.ac] local real = v.z - math.max(G.top(v.x, v.y), v.x > 2300 and 0 or -99)
    assert(J.phase == "fly" and math.abs(J.T.agl - real) < 20, m .. " says " .. J.T.agl .. ", really " .. real)
    G.opts.stream = nil J.cancel()
  end end
  boot({ numb = true }, 3) style = {} assert(J.accept(contract("airline", 5))) play(1500) assert(host.store.flights == 1) clean("numb")
end)
test("together: up to the roof side by side", function()
  local m, c = together({}, "vip")
  assert(run(100, function() return J.phase == "roof" end), J.phase) G.stay = true
  assert(run(100, function() return J.phase == "board" and not J.roof end), J.phase) G.stay = nil
  assert(math.abs(m.z - G.me.z) < 3 and math.abs(m.x - G.me.x) + math.abs(m.y - G.me.y) > 1, "partner at " .. m.z .. ", you at " .. G.me.z)
  J.cancel() whole(m, "roof")
end)
test("together: swapping to the co-pilot ends it and the plane keeps a pilot", function()
  local m = together({}, "charter")
  assert(run(300, function() return J.phase == "fly" and J.T.agl and J.T.agl > 80 end), J.phase)
  local ac, jason = G.ents[J.ac], G.me
  G.me, G.mate = m, jason
  G.step(0.05) G.step(0.05) G.step(0.05)
  assert(J.phase == "idle", J.phase) assert(ac.goal and ac.seats[-1] == jason.id, "nobody told to fly")
  assert(host.store.failed == nil, "counted against you") clean("swap")
end)
test("together: a lazy partner is seated, and one who wanders off is not dragged along", function()
  local m = together({ lazy = true }, "charter")
  assert(run(200, function() return J.phase == "fly" end), J.phase) assert(seat_of(m) == 0) J.cancel() whole(m, "lazy")
  m = together({}, "charter") G.stay = true m.x = 900
  assert(run(200, function() return J.phase == "fly" end), J.phase) G.stay = nil
  assert(not seat_of(m) and m.x == 900 and G.look(m) == HERS and not spoken("Lucia:")) J.cancel() whole(m, "far")
end)
test("together: skipping still brings them, small cabins keep their seat", function()
  local m = together({}, "charter")
  assert(run(200, function() return J.departure ~= nil end)) J.departure.skip = true
  assert(run(200, function() return J.phase == "fly" end), J.phase) G.step(0.05) assert(seat_of(m), "left on the apron") J.cancel() whole(m, "skip")
  local seats = {} for _, a in pairs(D.aircraft) do seats[a.hash] = 2 end
  m = together({ seats = seats }, "charter")
  assert(run(200, function() return J.phase == "fly" end), J.phase) assert(seat_of(m) == 0, "a passenger took the seat") J.cancel() whole(m, "two seats")
end)
test("together: off means solo, and the partner disappearing is survived", function()
  boot({}, 3) local m = G.add("ped", "0x1C1A000000000001", 3, 0, 5, 0, { female = true }) G.wears(m, "lucia", "head skin hair dress shoes") G.mate = m
  host.settings.crew = false style = { noskip = true }
  local c = contract("charter", 7) assert(J.accept(c)) host.wardrobe.begin(c)
  assert(run(200, function() return J.phase == "fly" end)) assert(not seat_of(m) and G.look(m) == HERS and not spoken("Lucia:")) J.cancel()
  for _, step in ipairs({ "brief", "walk", "boarding", "checks" }) do
    m = together({}, "charter")
    assert(run(200, function() return J.departure and J.departure.step == step end), step)
    local v = G.veh_of(m.id) if v then for i, q in pairs(v.seats) do if q == m.id then v.seats[i] = nil end end end
    G.ents[m.id] = nil G.mate = nil
    assert(run(200, function() return J.phase == "fly" end), step .. " " .. J.phase) J.cancel() clean("gone at " .. step)
  end
end)
test("together: cost at 60 Hz", function()
  together({}, "charter")
  local r = {}
  while G.t < 90 do local p = J.phase local b = G.callsTotal G.step(1 / 60, walk) local n = G.callsTotal - b
    r[p] = r[p] or { 0, 0, 0 } r[p][1] = r[p][1] + 1 r[p][2] = r[p][2] + n r[p][3] = math.max(r[p][3], n) end
  for _, p in ipairs({ "travel", "stage", "board", "load", "fly" }) do if r[p] then print(string.format("     together: %s / mean %.2f / peak %d", p, r[p][2] / r[p][1], r[p][3])) end end
  assert(r.fly[2] / r.fly[1] < 6) J.cancel()
end)

test("sprites stay inside the kit's budget", function()
  assert(G.max_sprites > 0 and G.max_sprites < 330, "max " .. G.max_sprites)
  print("     most sprites in a frame: " .. G.max_sprites)
end)
-- 0.8.0 ------------------------------------------------------------------------------
test("goods: value and danger set the pay, and nothing pays too much", function()
  local Goods = require("FlightGoods")
  local r = rng(8)
  for _, case in ipairs({ { "cargo", Goods.contraband, { low = true } }, { "cargo", Goods.freight, { low = false } }, { "escort", Goods.convoy, {} }, { "medevac", Goods.triage, {} }, { "vip", Goods.clients, {} }, { "charter", Goods.clients, {} } }) do
    local last, lastr = 0, 0
    for _, g in ipairs(case[2]) do
      local lo, hi = 1e9, 0
      for _ = 1, 60 do
        local o = { load = g.id } for k, v in pairs(case[3]) do o[k] = v end
        local c = assert(R.contract(case[1], 0, 0, r, o))
        assert(c.load.id == g.id and #c.title < 70)
        local perfect = { comfort = 100, health = 1, landing = 1.10, time = c.budget * 0.5, hull = case[1] == "escort" and 1 or nil, bonus = { { "a", 2000 } } }
        for _ = 1, 3 do local h = R.settle(c, perfect, 1, 30).pay * 3600 / c.budget assert(h < 215000, g.id .. " " .. h) R.overtime(c, 200) end
        assert(c.pay <= c.base.pay * 1.6 + 1)
      end
      if case[2] ~= Goods.clients then assert(g.mult >= last and g.risk >= lastr, g.id .. " out of order") end
      last, lastr = g.mult, g.risk
    end
  end
  local a, sa = Goods.radar({ load = Goods.contraband[1] }) local b, sb = Goods.radar({ load = Goods.contraband[8] })
  assert(b > a and sa == 2 and sb == 4)
end)
local function with_air(mode, id, take, o, seed)
  boot({}, seed or 3) style = {}
  local c = assert(contract(mode, 7, o)) c.events = {}
  assert(J.accept(c)) J.sit.air = { id } J.sit.ground = nil
  local real = J.ask
  local asked, seen = nil, false
  J.ask = function(l, fn, secs) if secs then asked = l if not take then return end end real(l, fn, secs) end
  play(2200, function()
    if J.event and J.event.id == id then seen = true end
    if J.last_air == id then seen = true end
    if J.event and J.event.id == "shift" or J.event and J.event.id == "worse" then local v = G.ents[J.ac] v.roll = take and 2 or 40 elseif J.ac and G.ents[J.ac] then G.ents[J.ac].roll = 0 end
  end)
  return c, seen, asked
end
test("situations: every one in the air can be taken or left, on every job, and still pays", function()
  local X = require("FlightSituations")
  local hit = {}
  for job, list in pairs(X.AIR) do for _, id in ipairs(list) do for _, take in ipairs({ true, false }) do
    local fired = false
    for seed = 1, 4 do if not fired then
      local mode = job == "low" and "cargo" or job
      boot({}, seed)
      local c, seen = with_air(mode, id, take, job == "low" and { low = true } or job == "cargo" and { low = false } or nil, seed)
      assert(host.store.flights == 1, job .. " " .. id .. " " .. tostring(take) .. " seed " .. seed .. ": " .. J.phase .. " " .. tostring(J.line) .. " " .. tostring(G.result and G.result.why))
      assert(G.result.pay > 0 and G.result.pay <= c.pay * (R.BEST + R.TOP) + 5 + 3600)
      for _ = 1, 60 do G.step(0.05) end clean(job .. " " .. id)
      fired = seen
    end end
    if fired then hit[id] = true end
    if not fired then print("     never fired: " .. job .. " " .. id) end
  end end end
  for _, list in pairs(X.AIR) do for _, id in ipairs(list) do assert(hit[id], id .. " never happened") end end
end)
test("situations: every one on the ground can be taken or left, cancelled, skipped or flown away from", function()
  local X = require("FlightSituations")
  for _, s in ipairs(X.GROUND) do for job in pairs(s.jobs) do for _, how in ipairs({ "yes", "no", "cancel", "skip", "leave" }) do
    boot({}, 3) style = { noskip = true }
    local c = contract(job == "low" and "cargo" or job, 7, job == "low" and { low = true } or job == "cargo" and { low = false } or nil)
    c.events = {} c.weather = "rain"
    local base, paid = c.budget, c.pay
    assert(J.accept(c)) J.sit.ground = s J.sit.air = {}
    local ask = J.ask
    J.ask = function(l, fn, t) if l == s.yes then G.asked = true if how == "no" or how == "leave" then J.action = nil return end end ask(l, fn, t) end
    G.asked = false
    play(200, function() return J.departure and J.departure.delay end)
    assert(J.departure and J.departure.delay and G.asked, s.id .. " " .. job .. " not asked: " .. J.phase .. " " .. tostring(J.line))
    if how == "cancel" then for _ = 1, 40 do G.step(0.05, pilot) end J.cancel()
    elseif how == "skip" then J.departure.skip = true
    elseif how == "leave" then local v = G.ents[J.ac] v.z = v.z + 30 v.vz = 1 end
    if how ~= "cancel" then
      play(G.t + 60, function() return J.phase == "fly" end)
      assert(J.phase == "fly", s.id .. " " .. how .. " stuck in " .. J.phase .. " " .. tostring(J.line))
      if how == "leave" then local f = false for _, b in ipairs(J.score.bonus) do if b[1] == "Left without clearance" then f = true end end assert(f, s.id) end
      style = {} play(2500)
      assert(host.store.flights == 1, s.id .. " " .. how .. " " .. J.phase .. " " .. tostring(J.line) .. tostring(G.result and G.result.why))
    end
    for _ = 1, 90 do G.step(0.05) end
    clean(s.id .. " " .. how)
    assert(G.peakPeople <= 5)
  end end end
end)
test("situations: ground decisions come back in the air, and off means off", function()
  local X = require("FlightSituations")
  local function ground(id) for _, s in ipairs(X.GROUND) do if s.id == id then return s end end end
  for _, yes in ipairs({ true, false }) do
    boot({}, 3) style = { noskip = true }
    local c = contract("charter", 7) c.events = {}
    assert(J.accept(c)) J.sit.ground = ground("fuel") J.sit.air = { "fuel" }
    local ask = J.ask J.ask = function(l, fn, t) if l == "Take extra fuel" and not yes then return end ask(l, fn, t) end
    play(200, function() return J.phase == "fly" end)
    local n = 0 for _, q in ipairs(J.queue_events) do if q.id == "fuel" then n = n + 1 end end
    assert(n == (yes and 0 or 1), "fuel stop " .. n)
    J.cancel()
  end
  for seed = 1, 25 do
    boot({ storage = { settings = { situations = "off" } } }, seed)
    for _, m in ipairs({ "airline", "vip", "cargo" }) do
      local c = contract(m, seed) assert(J.accept(c)) assert(not J.sit.ground and #J.sit.air == 0) J.cancel()
    end
  end
  local g, a = 0, 0
  for seed = 1, 60 do
    boot({ storage = { settings = { situations = "often" } } }, seed)
    assert(J.accept(contract("charter", seed))) if J.sit.ground then g = g + 1 end a = a + #J.sit.air J.cancel()
  end
  assert(g > 40 and a > 70, g .. " " .. a)
end)
test("clients: they are there before you, get in, and are met at the other end", function()
  local kinds = {}
  for seed = 1, 24 do for _, m in ipairs({ "vip", "charter", "tour" }) do
    boot({}, seed) style = { noskip = true }
    local c = contract(m, seed * 7) c.events = {}
    assert(J.accept(c))
    local first, met, aboard, bye = nil, false, 0, false
    play(1800, function()
      if J.party then first = J.party.scene.id
        if J.phase == "board" and not J.roof and J.black < 0.5 and m == "vip" then assert(J.party.ready or #J.party.todo == 0, "clients not there yet") end end
      if J.phase == "fly" then aboard = math.max(aboard, #J.guests + #(J.cabin or {})) end
      if J.nurse then met = true end
    end)
    assert(host.store.flights == 1, m .. " " .. seed .. " " .. J.phase .. " " .. tostring(J.line) .. " " .. tostring(G.result and G.result.why))
    kinds[(first or "walk") .. " " .. m] = (kinds[(first or "walk") .. " " .. m] or 0) + 1
    assert(not first or aboard >= math.min(4, c.pax) and aboard <= 4, m .. " aboard " .. aboard .. " of " .. c.pax .. " " .. tostring(first))
    if m ~= "tour" then
      assert(met or c.client.family or aboard >= 4, m .. " nobody met them")
      for _, s in ipairs(G.says) do if s:find(c.client.bye, 1, true) then bye = true end end assert(bye, "no goodbye")
    end
    for _ = 1, 60 do G.step(0.05) end clean(m .. " clients")
  end end
  assert(kinds["aboard vip"] and kinds["waiting vip"] and kinds["waiting charter"] and kinds["waiting tour"] and kinds["aboard charter"], "missing a kind")
end)
test("clients: an aircraft without seats still gets everybody in and out, nobody wanders off", function()
  for _, m in ipairs({ "vip", "charter", "tour", "medevac", "airline" }) do for seed = 1, 6 do for _, lazy in ipairs({ false, true }) do for _, n in ipairs({ 1, 2 }) do
    local seats = {} for _, a in pairs(D.aircraft) do seats[a.hash] = n end
    boot({ seats = seats, lazy = lazy }, seed) style = { noskip = true }
    if seed % 2 == 0 then G.mate = G.add("ped", "0xAAAABBBBCCCCDDDD", 0, 3, 5, 0, { female = true }) G.wears(G.mate, "lucia", "head") end
    local c = contract(m, seed * 7) c.events = {}
    assert(J.accept(c))
    local aboard, out = 0, 0
    play(1800, function()
      if G.mate and J.ac and G.ents[J.ac] and not G.veh_of(G.mate.id) and J.phase ~= "fly" then local a = G.ents[J.ac] G.mate.x, G.mate.y, G.mate.z = a.x + 6, a.y + 6, a.z end
      if J.phase == "load" and J.departure and c.client then for _, e in pairs(G.ents) do
        if e.kind == "ped" and e.wander and e.mission then error("a client walked off") end end end
      if J.phase == "fly" then aboard = math.max(aboard, #J.guests + #(J.cabin or {})) end
      if J.phase == "service" and J.serve.act == "deboard" then out = math.max(out, #J.guests) end
    end)
    local what = m .. " seats " .. n .. " seed " .. seed .. " " .. tostring(lazy)
    assert(host.store.flights == 1, what .. " " .. J.phase .. " " .. tostring(J.line) .. " " .. tostring(G.result and G.result.why))
    assert(aboard > 0 and out >= aboard, what .. " aboard " .. aboard .. " out " .. out)
    if c.client then assert(aboard >= math.min(c.pax, 2) , what .. " aboard " .. aboard .. " of " .. c.pax) end
    for _ = 1, 60 do G.step(0.05) end G.mate = nil clean(what)
  end end end end
end)
test("clients: an aircraft with room for them is preferred once seats are known", function()
  local seats = { [D.aircraft.shamal.hash] = 7, [D.aircraft.nimbus.hash] = 2 }
  local picked = {}
  boot({ seats = seats, storage = { career = { seats = { shamal = 6, nimbus = 1 } }, settings = { situations = "off" } } }, 3) style = {}
  for seed = 1, 6 do
    local c = contract("charter", seed) assert(J.accept(c))
    play(G.t + 100, function() return J.phase == "board" end)
    assert(J.def.label:find("Shamal"), J.def.label) J.cancel() for _ = 1, 40 do G.step(0.05) end
  end
end)
test("clients: cancel, skip, another helicopter or no room never leave anyone behind", function()
  for _, m in ipairs({ "vip", "charter", "tour" }) do for seed = 1, 6 do for _, how in ipairs({ "cancel", "skip", "nopeds", "partner" }) do
    boot({ refuse_ped = how == "nopeds", lazy = how == "skip" }, seed) style = { noskip = how ~= "skip" }
    if how == "partner" then G.mate = G.add("ped", "0xAAAABBBBCCCCDDDD", 0, 3, 5, 0, { female = true }) G.wears(G.mate, "lucia", "head") end
    local c = contract(m, seed * 5) c.events = {}
    assert(J.accept(c))
    play(100, function() return J.party and #J.party.todo == 0 or J.phase == "load" end)
    if how == "cancel" then J.cancel()
    elseif how == "partner" then
      play(200, function() if J.phase ~= "load" and J.phase ~= "fly" and J.ac and G.ents[J.ac] and G.mate then local a = G.ents[J.ac] G.mate.x, G.mate.y, G.mate.z = a.x + 6, a.y + 6, a.z end return J.phase == "fly" end)
      assert(J.phase == "fly", J.phase .. " " .. tostring(J.line)) J.cancel()
    else play(1800) assert(host.store.flights == 1, m .. how .. J.phase .. tostring(J.line)) end
    for _ = 1, 90 do G.step(0.05) end
    G.mate = nil
    clean(m .. " " .. how)
  end end end
end)
test("escort: the boat keeps to its lane, goes round a pier, and only attackers hurt it", function()
  local function run_boat(o, wall, seed)
    boot(o or {}, seed or 3) style = {}
    local c = contract("escort", 5, { escort = "boat" })
    local lane = c.legs[2]
    local up = lane.dest.y > lane.y and 1 or -1
    local wy = lane.y + up * 900
    if wall then G.opts.fence = function(p) -- a pier from the shore to past the lane
      if p[3] > 6 or (p[2] - wy) * (p[5] - wy) > 0 then return false end
      local t = (wy - p[2]) / (p[5] - p[2] + 1e-9) return p[1] + (p[4] - p[1]) * t < lane.x + 60
    end end
    assert(J.accept(c))
    local far, crossed, last, jump, turn, lh = 0, false, nil, 0, 0, nil
    play(1500, function()
      local e = J.escort
      local v = e and e.state == "run" and G.ents[e.v]
      if v then
        assert(v.inv, "can be damaged by a bump")
        local t = math.max(0, math.min(1, (v.y - lane.y) / (lane.dest.y - lane.y)))
        far = math.max(far, math.abs(v.x - (lane.x + (lane.dest.x - lane.x) * t)))
        if last then
          jump = math.max(jump, math.sqrt((v.x - last[1]) ^ 2 + (v.y - last[2]) ^ 2))
          if (last[2] - wy) * (v.y - wy) <= 0 and last[2] ~= v.y and wall and v.x < lane.x + 60 then crossed = true end
        end
        last = { v.x, v.y }
      end
    end)
    assert(host.store.flights == 1, tostring(G.result and G.result.why) .. " " .. J.phase)
    assert(not crossed, "went through the pier")
    assert(jump < 3, "jumped " .. jump)
    return far
  end
  assert(run_boat() < 40)
  assert(run_boat({ dumb_ai = true }) < 40)
  assert(run_boat({}, true) > 50)
  assert(run_boat({ dumb_ai = true }, true) > 50)
  clean("boat")
end)
test("escort: gun boats come alongside, everybody shoots at the boat's crew, and nobody is left behind", function()
  local kinds, shot, near = {}, 0, 0
  for seed = 1, 5 do for _, o in ipairs({ {}, { dumb_ai = true } }) do
    boot(o, seed) style = { lazy = true } host.settings.wingman = "off"
    local c = contract("escort", 5, { escort = "boat" }) c.waves = 3 assert(J.accept(c))
    local last = {}
    play(2500, function()
      local e = J.escort
      if not e or e.state ~= "run" then return end
      e.hull = 1
      local u = G.ents[e.v]
      for _, f in ipairs(e.foes) do
        local v = f.v and G.ents[f.v]
        if v and f.state == "in" then
          kinds[f.boat or "heli"] = true
          if f.boat then
            assert(v.x > 2300, "gun boat on land")
            if last[f.key] then assert((v.x - last[f.key][1]) ^ 2 + (v.y - last[f.key][2]) ^ 2 < 25, "gun boat jumped") end
            last[f.key] = { v.x, v.y }
            if f.t > 7 then local d = math.sqrt((v.x - u.x) ^ 2 + (v.y - u.y) ^ 2) assert(d < 175 and d > 9, "gun boat " .. d .. " m away") if d < 60 then near = near + 1 end end
            if f.g and G.ents[f.g] and G.ents[f.g].foe then shot = shot + 1 assert(G.ents[f.g].gun, "no gun") end
          elseif G.ents[f.p] and G.ents[f.p].foe == e.pilot then shot = shot + 1 end
        end
      end
    end)
    assert(host.store.flights == 1, tostring(G.result and G.result.why) .. " " .. J.phase) clean("gun boats")
  end end
  assert(kinds.heli and kinds.dinghy and kinds.ski and shot > 200 and near > 50, "missing " .. shot .. " " .. near)
end)
test("escort: whoever flies along shoots attackers down, nobody aboard means nobody does", function()
  local got = {}
  for _, w in ipairs({ "always", "off" }) do
    got[w] = 0
    for seed = 1, 6 do
      boot({}, seed) style = { noskip = true, lazy = true } host.settings.wingman = w G.blown = 0
      assert(J.accept(contract("escort", 5, { escort = seed % 2 == 0 and "boat" or "convoy" }))) play(2500)
      assert(host.store.flights == 1, tostring(G.result and G.result.why)) clean("cover " .. w)
      for _, l in ipairs(G.says) do if l:find("one less", 1, true) then got[w] = got[w] + 1 end end
    end
  end
  assert(got.off == 0 and got.always >= 4, got.off .. " " .. got.always) print("     shot down by the crew: " .. got.always .. " in 6 escorts")
end)
test("escort: rerouted and broken down, and the convoy still gets there", function()
  for _, u in ipairs({ "plane", "boat", "convoy" }) do
    local seen = 0
    for seed = 1, 6 do
      SIT = "often" boot({}, seed) SIT = nil style = {}
      fly("escort", seed * 13, { escort = u })
      assert(host.store.flights == 1)
      if table.concat(G.logs, "\n"):find("situation escort") then seen = seen + 1 end
    end
    assert(seen > 0, u .. " never had anything happen")
  end
end)
test("people: everybody who comes is visible, except the hidden wardrobe character", function()
  for _, m in ipairs({ "vip", "charter", "tour", "airline", "medevac", "cargo" }) do for seed = 1, 5 do
    boot({}, seed) style = { noskip = true }
    assert(J.accept(contract(m, seed * 3)))
    local n, since = 0, {}
    play(1500, function()
      local all = {}
      for _, g in ipairs(J.party and J.party.people or {}) do all[#all + 1] = g.ped end
      for _, g in ipairs(J.departure and J.departure.people or {}) do all[#all + 1] = g.ped end
      for _, g in ipairs(J.guests or {}) do all[#all + 1] = g.ped end
      for _, p in ipairs(all) do if G.ents[p] then n = n + 1 assert(not G.ents[p].hidden, m .. ": somebody is invisible") end end
    end)
    assert(n > 0, m) clean(m .. " visible")
  end end
  boot({}, 3) style = { noskip = true }
  local c = contract("charter", 5) assert(J.accept(c)) host.wardrobe.begin(c)
  local donor = false
  for _ = 1, 200 do G.step(0.05) for _, e in pairs(G.ents) do if e.ghost then donor = true assert(e.hidden, "wardrobe character showing") end end end
  assert(donor) J.cancel() for _ = 1, 100 do G.step(0.05) end
end)
test("engine: no event ever stops it, and one that stops is restarted in the air", function()
  for _, m in ipairs({ "charter", "airline", "cargo", "storm" }) do for seed = 1, 4 do
    boot({}, seed) style = {}
    local c = contract(m, seed * 3, m == "cargo" and { low = false } or nil) c.events = { "birds", "chop" }
    assert(J.accept(c))
    play(1500, function() local v = J.ac and G.ents[J.ac] if v then assert(v.eh >= 0.95 and not v.stalled, "engine hurt by the mod") end end)
    assert(host.store.flights == 1)
  end end
  boot({}, 3) style = {}
  assert(J.accept(contract("charter", 5)))
  play(300, function() return J.phase == "fly" and J.T.air and J.T.agl > 80 end)
  local v = G.ents[J.ac] v.eh = 0.2
  for _ = 1, 60 do G.step(0.05, pilot) end
  assert(J.phase == "fly" and not v.stalled, J.phase)
  play(1500) assert(host.store.flights == 1) clean("restart")
  -- it will not start again: no failing in mid-air, only once it is down
  boot({ wontstart = true }, 3) style = {}
  assert(J.accept(contract("charter", 5)))
  play(300, function() return J.phase == "fly" and J.T.air and J.T.agl > 80 end)
  v = G.ents[J.ac] v.stalled = true
  for _ = 1, 100 do G.step(0.05, function() v.vx, v.vy, v.vz = 40, 0, -1 end) end
  assert(J.phase == "fly" and J.line:find("Engine out"), "called wrecked while gliding")
  for _ = 1, 100 do G.step(0.05, function() v.vx, v.vy, v.vz = 0, 0, -40 end) end
  assert(J.phase == "idle") clean("glide")
end)
test("roof: a helicopter that blows up or lands on something is replaced before you see it", function()
  for _, o in ipairs({ { blow = 1 }, { blow = 2 }, { perch = 1 }, { perch = 2 }, { blow = 1, perch = 1 } }) do
    boot(o, 3) style = {}
    local c = contract("vip", 5) assert(J.accept(c))
    local lit = false
    play(1500, function()
      local v = J.ac and G.ents[J.ac]
      if J.phase == "board" and J.black < 0.5 and v then lit = true assert(not v.dead and not v.perch, "you could see it") end
    end)
    assert(lit and host.store.flights == 1, J.phase .. " " .. tostring(G.result and G.result.why))
    assert(not G.me.dead and (host.store.failed or 0) == 0) clean("bad heli")
  end
  -- every one of them fails: called off kindly, never counted against you
  boot({ blow = 99 }, 3) style = {}
  assert(J.accept(contract("vip", 5))) play(900)
  assert(J.phase == "idle" and (host.store.failed or 0) == 0, tostring(G.result and G.result.why)) clean("all bad")
end)
test("roof: only the roof itself, with clear air around, never a ledge or an old bad spot", function()
  -- a wall on the east side of the pad
  boot({}, 3) style = {}
  local c = contract("vip", 5)
  local s = c.start
  G.opts.fence = function(p) return p[1] > s.x + 6 or p[4] > s.x + 6 end
  assert(J.accept(c)) play(100, function() return J.phase == "board" and not J.roof end)
  assert(J.phase == "board" and G.ents[J.ac].x < s.x - 2, "stood against the wall") J.cancel()
  -- saved by an older version, thirty metres down
  boot({}, 3)
  host.store.stands = { [s.id .. ":heli"] = { x = s.x + 40, y = s.y, z = s.z - 30, h = 0, aimed = true } }
  assert(J.accept(c)) play(100, function() return J.phase == "board" and not J.roof end)
  assert(math.abs(G.ents[J.ac].z - s.z) < 5, "used the ledge") J.cancel()
end)
test("roof: a small raised pad works, and where you stand on it comes first", function()
  local s = data().find(data().roofs, "peacocks")
  local function pad(px, py, r, base) -- the roof is a mess of machinery, the pad is a level disc two metres up
    return function(x, y)
      if (x - px) ^ 2 + (y - py) ^ 2 <= r * r then return s.z + 2 end
      if math.abs(x - s.x) < 45 and math.abs(y - s.y) < 45 then return s.z - 3 + (math.floor(x * 3) * 7 + math.floor(y * 3) * 13) % 5 * 0.9 end
      return 5
    end
  end
  for _, r in ipairs({ 7, 8, 9, 12 }) do for _, walked in ipairs({ true, false }) do for _, fenced in ipairs({ false, true }) do
    local px, py = s.x + 14, s.y - 9
    if not walked then px, py = s.x - 27, s.y + 23 end
    local keep = G.roofs G.roofs = {}
    boot({ ground = pad(px, py, r) }, 3) style = {}
    -- lamps and rails round the pad: every line outward is blocked
    if fenced then G.opts.fence = function(p) return math.abs(p[1] - p[4]) + math.abs(p[2] - p[5]) > 1 end end
    local c for seed = 1, 400 do c = contract("vip", seed) if c.start.id == "peacocks" then break end end
    if c.start.id ~= "peacocks" then c.start = s end
    assert(J.accept(c))
    if walked then
      G.me.x, G.me.y, G.me.z = px + r + 2, py, s.z + 1.5 -- on the stairs beside it
      for _ = 1, 10 do G.step(0.05) end
      assert(J.action and J.action.label == "Call a helicopter", J.phase) J.action.fn()
    else G.me.x, G.me.y, G.me.z = s.x + 5, s.y + 5, 5 for _ = 1, 10 do G.step(0.05) end J.action.fn() end
    for _ = 1, 800 do G.step(0.05) if J.phase == "board" and not J.roof and J.black < 0.1 then break end end
    local v = J.ac and G.ents[J.ac]
    assert(J.phase == "board" and v and c.start.id == "peacocks", r .. " " .. tostring(walked) .. " " .. tostring(fenced) .. " " .. J.phase .. " " .. c.start.id)
    assert((v.x - px) ^ 2 + (v.y - py) ^ 2 < 3.2 ^ 2, "not in the middle of the pad: " .. math.sqrt((v.x - px) ^ 2 + (v.y - py) ^ 2) .. " off, pad " .. r)
    assert(G.veh_of(G.me.id) or math.abs(G.me.z - v.z) < 4, "left you behind")
    J.cancel() G.roofs = keep
  end end end
end)
test("roof: the raised pad is found across the roof, not the level bit beside you, whatever its shape or height", function()
  for _, k in ipairs({ { 27, -7, 9, 1.2, 0.3 }, { -20, 25, 11, 0.6, 0.8 }, { 16, 1, 10, 1.8, 0 }, { 30, 12, 8, 1.1, 0.5 } }) do for _, off in ipairs({ 0, 41 }) do
    boot({}, 3) style = {}
    local c = contract("vip", 5)
    local s, half, turn = c.start, k[3], k[5]
    local px, py, deck = s.x + k[1], s.y + k[2], s.z - off * 0.5
    local keep = G.roofs G.roofs = {}
    G.opts.ground = function(x, y)
      local dx, dy = x - px, y - py
      local a, b = dx * math.cos(turn) + dy * math.sin(turn), dy * math.cos(turn) - dx * math.sin(turn)
      if math.abs(a) <= half and math.abs(b) <= half then return deck + k[4] end
      if math.abs(x - s.x) > 48 or math.abs(y - s.y) > 44 then return 5 end
      if (x - s.x + 30) ^ 2 + (y - s.y + 20) ^ 2 < 40 then return deck + 3.2 end -- a stair house
      return deck
    end
    assert(J.accept(c)) G.me.x, G.me.y, G.me.z = s.x, s.y, deck + 1
    play(100, function() return J.phase == "board" and not J.roof end)
    local v = J.ac and G.ents[J.ac]
    assert(v and J.phase == "board", tostring(J.line))
    local far = math.sqrt((v.x - px) ^ 2 + (v.y - py) ^ 2)
    assert(far < 2.5 and math.abs(v.z - deck) < 6, "off the pad by " .. far)
    G.roofs = keep J.cancel()
  end end
end)
-- A sign: something about a metre tall and wide that stands at a point.
local function sign(sx, sy, w, top)
  return function(p)
    if math.min(p[3], p[6]) > top then return false end
    local dx, dy = p[4] - p[1], p[5] - p[2]
    local l2 = dx * dx + dy * dy
    local t = l2 > 0 and math.max(0, math.min(1, ((sx - p[1]) * dx + (sy - p[2]) * dy) / l2)) or 0
    return (p[1] + dx * t - sx) ^ 2 + (p[2] + dy * t - sy) ^ 2 < w * w
  end
end
test("field: never beside or behind a low sign, also not from a saved spot", function()
  local c, s
  local function go()
    G.me.x, G.me.y = s.x + 8, s.y + 8
    for _ = 1, 1300 do G.step(0.05) if J.phase == "board" then break end end
    assert(J.phase == "board", J.phase .. " " .. tostring(J.line))
    return G.ents[J.ac]
  end
  boot({}, 3) c = contract("charter", 5) s = c.start
  assert(J.accept(c)) local v = go() local at = { x = v.x, y = v.y, h = v.h } J.cancel()
  local fx, fy = -math.sin(at.h), math.cos(at.h)
  for _, place in ipairs({ { 2, 7 }, { 2, -7 }, { 25, 4 }, { 90, -6 }, { 200, 0 } }) do
    for _, kept in ipairs({ true, false }) do
      boot({}, 3)
      local x, y = at.x + fx * place[1] + fy * place[2], at.y + fy * place[1] - fx * place[2]
      G.opts.fence = sign(x, y, 1.2, 6.1)
      if kept then host.store.stands = { [s.id .. ":plane"] = { x = at.x, y = at.y, z = 5, h = at.h, aimed = true } } end
      assert(J.accept(c)) v = go()
      local dx, dy = x - v.x, y - v.y
      local ahead, off = -math.sin(v.h) * dx + math.cos(v.h) * dy, math.cos(v.h) * dx + math.sin(v.h) * dy
      assert(ahead < -8 or ahead > 235 or math.abs(off) > 8.5, "sign " .. ahead .. " ahead, " .. off .. " aside")
      J.cancel()
    end
  end
  -- things everywhere: still an aircraft, at the best place there is
  boot({}, 3) G.opts.fence = function(p) return p[3] < 6 and (math.floor(p[1] / 70) + math.floor(p[2] / 70)) ~= (math.floor(p[4] / 70) + math.floor(p[5] / 70)) end
  assert(J.accept(c)) go() J.cancel()
end)
test("replace: far from your aircraft you can ask for another and carry on, in every mode", function()
  for _, m in ipairs({ "vip", "charter", "cargo", "medevac", "storm", "tour", "escort" }) do
    boot({}, 3) style = {}
    local c = contract(m, 5, m == "escort" and { escort = "convoy" } or m == "cargo" and { low = false } or nil) c.events = {}
    assert(J.accept(c))
    play(600, function() return J.phase == "fly" and J.T.air and J.T.agl > 60 and J.leg_i == math.min(#c.legs, m == "medevac" and 2 or 1) and (J.progress or 0) > 0.1 end)
    assert(J.phase == "fly", m .. " " .. J.phase)
    local leg, old, with = J.leg_i, J.ac, #J.guests + #(J.cabin or {})
    local v = G.ents[old] v.vx, v.vy, v.vz = 0, 0, 0 v.frozen = true
    for i, q in pairs(v.seats) do if q == G.me.id then v.seats[i] = nil end end
    -- far off, on open ground
    G.me.x, G.me.y, G.me.z = -5000, 1500, 6
    for _ = 1, 10 do G.step(0.05) end
    assert(J.action and J.action.label == "Bring me a new aircraft", m .. " no button: " .. tostring(J.action and J.action.label))
    J.action.fn()
    for _ = 1, 900 do G.step(0.05) if J.phase == "board" then break end end
    assert(J.phase == "board" and J.ac ~= old and not G.ents[old], m .. " " .. J.phase .. " " .. tostring(J.line))
    local a = G.ents[J.ac]
    assert(math.sqrt((a.x - G.me.x) ^ 2 + (a.y - G.me.y) ^ 2) < 130, "new one far away")
    play(G.t + 60, function() return J.phase == "fly" end)
    assert(J.phase == "fly" and J.leg_i == leg, m .. " leg " .. tostring(J.leg_i) .. " was " .. leg)
    assert(#J.guests + #(J.cabin or {}) >= with, m .. " lost passengers")
    if m ~= "escort" then
      play(2500)
      assert(host.store.flights == 1, m .. " " .. J.phase .. " " .. tostring(J.line) .. " " .. tostring(G.result and G.result.why))
    else J.cancel() end
    for _ = 1, 60 do G.step(0.05) end clean("replace " .. m)
  end
end)
test("replace: a ride to a distant aircraft, or a closer one when it is very far", function()
  boot({}, 3) style = {}
  local c = contract("charter", 5) c.events = {} assert(J.accept(c))
  G.me.x, G.me.y = c.start.x + 8, c.start.y + 8
  for _ = 1, 900 do G.step(0.05) if J.phase == "board" then break end end
  local a = G.ents[J.ac]
  G.me.x, G.me.y, G.me.z = a.x + 200, a.y + 40, 6
  for _ = 1, 40 do G.step(0.05) end
  assert(J.action and J.action.label == "Get a ride to it", tostring(J.action and J.action.label)) J.action.fn()
  for _ = 1, 80 do G.step(0.05) end
  assert(math.sqrt((a.x - G.me.x) ^ 2 + (a.y - G.me.y) ^ 2) < 25 and not G.me.frozen and J.black < 0.05, "no ride")
  -- far away: one here, and the pickup is flown first
  G.me.x, G.me.y = a.x - 2500, a.y - 900
  for _ = 1, 10 do G.step(0.05) end
  assert(J.action.label == "Bring one here instead") J.action.fn()
  for _ = 1, 900 do G.step(0.05) if J.phase == "board" then break end end
  play(G.t + 90, function() return J.phase == "fly" end)
  assert(J.phase == "fly" and J.leg.initial, J.phase) play(2500)
  assert(host.store.flights == 1, tostring(G.result and G.result.why)) clean("ride")
  -- cancelled on the way
  boot({}, 3) assert(J.accept(contract("charter", 5)))
  local s = J.c.start G.me.x, G.me.y = s.x + 8, s.y + 8
  for _ = 1, 900 do G.step(0.05) if J.phase == "board" then break end end
  G.me.x = G.me.x + 250 for _ = 1, 50 do G.step(0.05) end J.action.fn()
  for _ = 1, 14 do G.step(0.05) end J.cancel() for _ = 1, 60 do G.step(0.05) end clean("ride cancelled")
end)
test("spot: at the big airport too, it is close to you", function()
  for seed = 1, 8 do
    boot({}, seed)
    local f = data().find(data().fields, "vcia")
    local c = contract("charter", 5) c.start = f
    assert(J.accept(c))
    local r = rng(seed) G.me.x, G.me.y = f.x + r() * 500 - 250, f.y + r() * 400 - 200
    for _ = 1, 900 do G.step(0.05) if J.phase == "board" then break end end
    local a = G.ents[J.ac]
    local d = math.sqrt((a.x - G.me.x) ^ 2 + (a.y - G.me.y) ^ 2)
    assert(d < 80, "spawned " .. d .. " m away") J.cancel()
  end
end)
test("spot: Move My Aircraft takes it elsewhere, for good, on fields and roofs", function()
  for _, m in ipairs({ "charter", "medevac", "vip" }) do
    boot({}, 3) style = {}
    local c = contract(m, 5) c.events = {} assert(J.accept(c))
    if m == "vip" then G.me.x, G.me.y, G.me.z = c.start.x + 8, c.start.y + 40, 5 for _ = 1, 10 do G.step(0.05) end J.action.fn()
    else G.me.x, G.me.y = c.start.x + 8, c.start.y + 8 end
    local function wait() for _ = 1, 900 do G.step(0.05) if J.phase == "board" and not J.roof and not J.settle then break end end assert(J.phase == "board", m .. J.phase) return G.ents[J.ac].x, G.ents[J.ac].y end
    local spots = {}
    for _ = 1, 3 do
      local x, y = wait()
      for _, q in ipairs(spots) do assert((q[1] - x) ^ 2 + (q[2] - y) ^ 2 > 60, m .. ": same spot again") end
      spots[#spots + 1] = { x, y }
      local ok, why = J.move_aircraft() assert(ok, why)
      for _ = 1, 30 do G.step(0.05) end
    end
    wait() play(2500) assert(host.store.flights == 1, m .. " " .. J.phase .. " " .. tostring(G.result and G.result.why)) clean("moved " .. m)
    assert(#host.store.avoid == 3)
  end
end)
test("spot: known signs are avoided even when nothing can see them", function()
  local f = data().find(data().fields, "vcia")
  local o = data().obstacles[1]
  for _, m in ipairs({ "charter", "medevac" }) do
    boot({}, 3)
    host.store.stands = { ["vcia:plane"] = { x = -2628.96, y = -215.9, z = 5, h = 4.22, aimed = true }, ["vcia:heli"] = { x = -2627.06, y = -210.4, z = 5, h = 0, aimed = true } }
    local c = contract(m, 5) c.start = f assert(J.accept(c))
    G.me.x, G.me.y = o.x + 14, o.y - 12
    for _ = 1, 900 do G.step(0.05) if J.phase == "board" then break end end
    local v = G.ents[J.ac]
    assert(J.phase == "board" and math.sqrt((v.x - o.x) ^ 2 + (v.y - o.y) ^ 2) > 9, "on the sign") J.cancel()
  end
end)
test("medevac: the hospital is a real flight away, and nothing ends where it started", function()
  local r = rng(4)
  for _ = 1, 3000 do
    local c = R.contract("medevac", r() * 10000 - 8000, r() * 15000 - 7000, r, {})
    local a, b = c.legs[1], c.legs[2]
    assert(R.dist(a.x, a.y, b.x, b.y) > a.r + b.r + 500, a.name .. " to " .. b.name)
  end
  -- even if the two did overlap, landing at the first must not finish the second
  boot({}, 3) style = { noskip = true }
  local c = contract("medevac", 5) c.events = {}
  c.legs[2].x, c.legs[2].y = c.legs[1].x + 100, c.legs[1].y
  assert(J.accept(c)) J.sit.air = {}
  play(900, function() return J.phase == "fly" and J.leg_i == 2 end)
  assert(J.leg_i == 2)
  for _ = 1, 120 do G.step(0.05, function() local v = G.ents[J.ac] v.vx, v.vy, v.vz = 0, 0, 0 end) end
  assert(J.phase == "fly" and J.line:find("Take off"), J.phase .. " " .. tostring(J.line))
  play(1500) assert(host.store.flights == 1) clean("overlap")
end)
test("field: an aircraft lost before you reach it is replaced", function()
  boot({ blow = 1 }, 3) style = {}
  local c = contract("cargo", 5, { low = false }) assert(J.accept(c))
  local s = c.start
  G.me.x, G.me.y = s.x + 8, s.y + 8
  local redo = false
  for _ = 1, 700 do G.step(0.05) if J.redo == 1 then redo = true end end
  assert(redo and J.phase == "board" and not G.ents[J.ac].dead, J.phase)
  play(1500) assert(host.store.flights == 1)
end)
test("spot: quick, near where you look, lined up with the runway, patient while loading", function()
  local field = data().find(data().fields, "kelly")
  local function strip(ang, wide) -- a runway of open ground at an angle, rough either side
    return function(x, y)
      local dx, dy = x - field.x, y - field.y
      local along, across = -math.sin(ang) * dx + math.cos(ang) * dy, math.cos(ang) * dx + math.sin(ang) * dy
      if math.abs(across) < wide and math.abs(along) < 700 then return 5 end
      return 5 + (math.floor(x / 5) * 7919 + math.floor(y / 5) * 104729) % 13 / 3
    end
  end
  for _, deg in ipairs({ 0, 22, 41, 67, 100, 158 }) do
    local ang = math.rad(deg)
    boot({ ground = strip(ang, 45) }, 3)
    G.me.x, G.me.y = field.x, field.y
    local W = package.loaded["FlightWorld"]
    local s = W.find_stand({ x = field.x, y = field.y, z = 5, size = 14, run = 240, reach = 270, look = ang, band = 14 })
    local steps = 0
    repeat steps = steps + 1 until s.step(3) or steps > 400
    assert(s.best and s.best.run >= 240, deg .. " found nothing")
    local off = math.abs(math.sin(s.best.h - ang))
    assert(off < math.sin(math.rad(5)), deg .. " off by " .. math.deg(math.asin(off)))
    assert(steps * 0.2 < 14, deg .. " took " .. steps * 0.2 .. " s")
    print(string.format("     runway %d: %.0f m clear, %.1f degrees off, %.1f s", deg, s.best.run, math.deg(math.asin(off)), steps * 0.2))
  end
  -- the field is not there yet: wait, then find it
  boot({}, 3) style = {}
  G.opts.stream = 0
  local c = contract("cargo", 5, { low = false }) assert(J.accept(c))
  G.me.x, G.me.y = c.start.x + 8, c.start.y + 8
  local waited = false
  for i = 1, 400 do G.step(0.05) if i == 200 then G.opts.stream = 700 end if J.line == "Waiting for the airfield to load" then waited = true end end
  assert(waited and J.phase == "board", J.phase .. " " .. tostring(J.line))
  J.cancel()
  -- nothing here, then you walk on: it looks again by itself
  local rough = true
  boot({ ground = function(x, y) return rough and 5 + (math.floor(x / 4) % 2) * 3 or 5 end }, 3)
  assert(J.accept(c)) G.me.x, G.me.y = c.start.x + 8, c.start.y + 8
  play(G.t + 60, function() return J.stage_hint end) assert(J.stage_hint, J.phase)
  rough = false G.me.x = G.me.x + 60
  for _ = 1, 200 do G.step(0.05) end
  assert(J.phase == "board", J.phase .. " " .. tostring(J.line)) J.cancel()
end)
print(pass .. " passed, " .. failn .. " failed")
os.exit(failn == 0 and 0 or 1)
