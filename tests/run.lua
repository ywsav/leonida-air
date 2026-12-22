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
  G.storage = (o and o.storage) or {}
  for _, m in ipairs({ "FlightRunway", "FlightMap", "FlightDeparture", "FlightWardrobe", "FlightCrew", "FlightJobs", "FlightWorld", "FlightEscort", "FlightHud", "FlightMenu", "FlightData", "FlightRules" }) do package.loaded[m] = nil end
  G.trackers = {}
  local real = dofile("scripts/lib/FlightJobs.luau")
  package.loaded["FlightJobs"] = function(h) h.rnd = rng(seed or 7) host = h J = real(h) return J end
  dofile("scripts/flight_deck.luau")
  G.tick(0.03)
  assert(table.concat(G.logs, "\n"):find("ready v"), "mod did not start")
end
local function clean(what)
  for _, e in pairs(G.ents) do
    assert(not e.mission, what .. ": left a " .. e.kind .. " "..e.model.." as a mission entity")
  end
  assert(not G.stale, what .. ": native on a missing handle")
  assert(not G.badSeat, what .. ": seat beyond capacity")
  assert(G.peakPeople <= 4, what .. ": extra people "..G.peakPeople)
  local me = G.me
  assert(not me.frozen, what .. ": player still frozen")
  assert(not me.inv, what .. ": player still invincible")
  assert(G.trackers[1]:count() == 0, what .. ": blips left " .. G.trackers[1]:count())
  assert(G.weather == nil, what .. ": weather left changed")
  assert(not G.ignore, what .. ": police still ignoring")
  assert(J.black < 0.01 or J.dark == 0, what .. ": screen left black")
  for _, l in ipairs(G.logs) do
    assert(not l:find("FAKE GAME") and not l:find("SIGNATURE") and not l:find("ARG ") and not l:find("attempt to") and not l:find("callback") and not l:find("event .-:"), "bad log: " .. l)
  end
end
local function rules() return package.loaded["FlightRules"] or require("FlightRules") end
local function data() return package.loaded["FlightData"] or require("FlightData") end

-- A pilot who follows the job.
local style = {}
OWN = "jason.bag jason.beard jason.boots jason.hair jason.head jason.jeans jason.shades jason.skin jason.tee"
local function pilot(dt)
  local v = G.veh_of(G.me.id)
  G.keys["Y"] = false
  if J.action and not (style.refuse and J.action.label:find("Divert")) and not (style.noskip and J.action.label:find("Skip")) then G.keys["Y"] = true end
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
      if m.id ~= "medevac" and m.id ~= "storm" and m.id ~= "tour" and m.id ~= "escort" then assert(c.legs[#c.legs].place ~= c.start.id, m.id .. " goes nowhere") end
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
      style = {}
      boot({}, seed)
      fly(m, seed * 91, { level = seed % 3 == 0 and "busy" or nil })
      assert(host.store.flights == 1, m .. " seed " .. seed .. " not counted: " .. tostring(G.logs[#G.logs]))
      assert(G.cash > 5000, m .. " not paid")
    end
  end)
end
for _, u in ipairs({ "plane", "boat", "convoy" }) do
  test("fly: escort " .. u .. ", 6 seeds", function()
    for seed = 1, 6 do
      style = {}
      boot({}, seed)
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
test("a roof with no pad sends you back down and off the list", function()
  boot({}, 3)
  style = {}
  G.roofs = {}
  local c = contract("vip", 5)
  c.start.z = 900
  assert(J.accept(c))
  play(200)
  for _ = 1, 40 do G.step(0.05, pilot) end
  G.roofs = D.roofs
  assert(J.phase == "idle" and host.store.bad[c.start.id], "not listed")
  assert(G.me.z < 10, "left at " .. G.me.z)
  clean("bad roof")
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
  for _, id in ipairs({ "chop", "medical", "engine", "birds", "gear", "hold", "unruly" }) do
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
        assert(hi.pay <= c.pay * R.BEST + 5, m.id .. " over the limit")
        assert(lo.pay >= c.pay * R.WORST - 5 and lo.pay < hi.pay, m.id .. " floor")
        local hourly = R.settle(c, best, 1, 30).pay * 3600 / c.budget
        assert(hourly < 40000, m.id .. " pays " .. hourly .. " an hour")
        assert(R.settle(c, best, 4, 1).pay <= hi.pay * 1.25 + 5, "pay multiplies past High")
        assert(R.settle(c, best, 0.75, 1).pay < hi.pay and R.settle(c, best, 1.25, 1).pay > hi.pay)
        assert(R.settle(c, best, 1, 1, 9).pay <= hi.pay * 0.7 + 5, "repeating should pay less")
        local sum = 0
        for _, l in ipairs(hi.lines) do sum = sum + l[2] end
        assert(math.abs(sum - hi.pay) <= 5, "lines do not add up: " .. sum .. " vs " .. hi.pay)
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
  assert(paid > 0 and paid <= c.pay * R.BEST * 1.25 + 5, "paid " .. paid .. " on " .. c.pay)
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
  assert(#home.rows == 9 + 4, #home.rows)
  for i = 1, 9 do
    home.rows[i].a()
    local b = G.menus["Contracts"]
    assert(#b.rows >= 3, home.rows[i].label .. " has " .. #b.rows)
  end
  G.menus["Contracts"].rows[1].a()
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
  assert(n:find("20 of 20") and n:find("Uniforms 8 of 8"), n)
end)
test("route: waypoint when far, none when already there, cleared after, player's own kept", function()
  boot({}, 3)
  style = {}
  local c = contract("cargo", 5, { low = false })
  G.me.x, G.me.y = c.start.x + 2, c.start.y + 1
  assert(J.accept(c))
  assert(not G.way, "routed to where you stand")
  J.cancel()
  G.me.x, G.me.y = 0, 0
  assert(J.accept(contract("cargo", 5, { low = false })))
  assert(G.way)
  J.cancel()
  assert(not G.way, "waypoint left behind")
  G.way = { 77, 88 }
  assert(J.accept(contract("cargo", 5, { low = false })))
  J.cancel()
  assert(G.way and G.way[1] == 77, "took the player's waypoint")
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
    if m.id=="medevac" then assert(G.t-start<9) end
    if m.id=="passenger" then
      local walked=false
      for _,w in ipairs(G.walks) do if w.p==G.me.id then walked=true end end
      assert(walked and G.veh_of(G.me.id) and J.ride.flying)
    end
    assert(G.peakPeople<=4 and not G.badSeat and not G.stale)
    J.cancel()
    for i=1,90 do G.step(.05) end
    clean(m.id)
  end
end)
test("departure: airline boards in waves and respects four people",function()
  at_departure("airline","boarding")
  play(G.t+25,function() return J.phase=="fly" end)
  assert(#G.walks>=3 and G.walks[#G.walks].t-G.walks[1].t>=.7)
  assert(G.peakPeople<=4 and G.peakPeople>=3 and not G.badSeat)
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
  for i=1,18 do G.step(.05) end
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
test("departure: ground crew, VIP guard and low-run timing",function()
  local times={}
  for _,m in ipairs({"cargo","low","vip","charter","escort","storm","tour"}) do
    at_departure(m=="low" and "cargo" or m,"brief",{}, {low=m=="low"})
    local start=G.t
    local seen={}
    play(start+30,function()
      for _,e in pairs(G.ents) do if e.kind=="ped" and e.mission then seen[e.model]=true end end
      return J.phase=="fly"
    end)
    times[m]=G.t-start
    local pool=(m=="vip" or m=="charter") and D.people.guard or m=="escort" and D.people.military or m=="tour" and D.people.tourist or {"0x1C7D4A140580EC40"}
    local found=false
    for _,h in ipairs(pool) do if seen[h] then found=true end end
    assert(found,m.." missing actor")
    J.cancel()
  end
  assert(times.low<times.cargo)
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
  assert(G.peakPeople<=4)
  J.cancel()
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
test("map: airport logos, labels, one active pin and no duplicate waypoint",function()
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
  assert(not G.way and marker(c.start).size>before.size and icons[marker(c.start).sprite].shape=="pin")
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
  assert(G.trackers[1]:count()==1 and G.way[1]==77)
  J.cancel()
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
test("runway: short, obstructed, flooded or unloaded strips never create a jet",function()
  for _,o in ipairs({
    {stream=330},
    {ground=function(x,y) return y>G.me.y+430 and 9 or 5 end},
    {ground=function(x,y) return x>G.me.x+30 and 9 or 5 end},
    {ground=function(x,y) return y>G.me.y+300 and -30 or 5 end},
    {fence=function(p) return p[1]<G.me.x-32 and p[3]>9 end},
    {truck=true}
  }) do
    local s=line_up(o)
    if o.truck then G.add("vehicle","truck",s.x+30,s.y+405,5) end
    assert(J.bring_here())
    for _=1,200 do G.step(.05) end
    assert(not G.calls["VISE::_CREATE_VEHICLE"] and J.phase=="travel" and J.action)
    J.cancel()
    clean("blocked")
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
test("together: up to the roof side by side", function()
  local m, c = together({}, "vip")
  assert(run(100, function() return J.phase == "roof" end), J.phase) G.stay = true
  assert(run(100, function() return J.phase == "board" end), J.phase) G.stay = nil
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
  assert(run(200, function() return J.phase == "fly" end), J.phase) assert(seat_of(m), "left on the apron") J.cancel() whole(m, "skip")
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
print(pass .. " passed, " .. failn .. " failed")
os.exit(failn == 0 and 0 or 1)
