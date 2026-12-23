-- A small stand-in for the game: entities, simple flight, spawning with delays, and strict native signatures.
math.atan2 = math.atan2 or function(y, x) return math.atan(y, x) end
local G = { t = 0, ents = {}, logs = {}, storage = {}, calls = {}, cash = 5000, keys = {}, wanted = 0, blips = {}, fail = {}, opts = {}, says = {}, notes = {}, events = {} }
local NONE = string.rep("\0", 16)
local nid = 0
local function H(n) return string.format("%016d", n) end
function G.add(kind, model, x, y, z, h, extra)
  nid = nid + 1
  local e = { id = H(nid), kind = kind, model = model, x = x, y = y, z = z, h = h or 0, vx = 0, vy = 0, vz = 0, seats = {}, eh = 1, bh = 1, roll = 0, pitch = 0, mission = false }
  for k, v in pairs(extra or {}) do e[k] = v end
  G.ents[e.id] = e
  return e
end
function G.reset(o)
  G.UI._busy = false
  G.ents, G.logs, G.calls, G.keys, G.blips, G.fail, G.opts, G.says, G.notes = {}, {}, {}, {}, {}, {}, o or {}, {}, {}
  G.names={}
  G.fx, G.fire, G.fx_ready = {}, nil, nil
  G.heard, G.talking, G.weapon = {}, nil, nil
  G.events, G.walks, G.callsTotal, G.peakPeople, G.badSeat, G.stale = {}, {}, 0, 0, false, false
  G.cash, G.wanted, G.t = 5000, 0, 0
  G.maxw = G.opts.maxw or 6
  G.me = G.add("ped", "0xB7431D4F0C0A634F", 0, 0, 5)
  G.colls, G.mate = {}, nil
  G.wears(G.me, "jason", "head skin hair beard tee jeans boots shades bag")
  G.loaded, G.pending, G.sets, G.nset = {}, {}, {}, 0
  G.weather, G.story, G.way, G.ignore, G.uiFrames, G.menuHeld = nil, false, nil, false, 0, false
end
-- Ground: flat at 5, towers at the roofs, sea east of x=2300.
G.roofs = {}
function G.top(x, y)
  for _, r in ipairs(G.roofs) do
    if math.abs(x - r.x) < 30 and math.abs(y - r.y) < 30 then return r.z - 1 end
  end
  if x > 2300 then return -30 end
  return G.opts.ground and G.opts.ground(x, y) or 5
end
local PLANES, HELIS = {}, {}
G.PLANES, G.HELIS = PLANES, HELIS
-- buffers
local mt = {}
buffer = {
  create = function(n) return setmetatable({ n = n, f = {}, s = nil }, mt) end,
  fill = function(b) b.f = {} b.s = nil end,
  writestring = function(b, _, s) b.s = s end,
  readf32 = function(b, o) return b.f[o] or 0 end,
  readu8 = function(b, o) return b.f[o] or 0 end,
  readi32 = function(b, o) return b.f[o] or 0 end,
  readu32 = function(b, o) return b.f[o] or 0 end,
}
local ENT = G.ents
local function E(h) return G.ents[h] end
local function veh_of(p)
  for _, v in pairs(G.ents) do if v.kind == "vehicle" then for i, q in pairs(v.seats) do if q == p then return v, i end end end end
end
G.veh_of = veh_of
local N = {}
N["MAP::_BLIP_SET_TEXT_BY_HASH"]=function(id,key) G.names[id]=key end
N["ITEMSETS::IS_ITEMSET_VALID"] = function(s) return G.sets[s] ~= nil end
N["PED::IS_PED_SITTING_IN_VEHICLE"] = function(p,v) return (veh_of(p) or {}).id == v end
N["TASK::TASK_GO_TO_ENTITY"] = function(p,v,_,_,pace) E(v) E(p).pace = pace E(p).walkTarget = v E(p).enterTask = nil end
N["TASK::TASK_WANDER_STANDARD"] = function(p) E(p).walkTarget = nil E(p).wander = true end
N["PED::_FAKE_SET_PED_LOCO_INJURED"] = function(p, on, a) assert(a >= 0 and a <= 1) E(p).limp = on and a G.limps = (G.limps or 0) + 1 end
N["PED::_SET_PED_DRUNKNESS"] = function(p, on, a) assert(a >= 0 and a <= 1) E(p).drunk = on and a end
N["PED::APPLY_PED_DAMAGE_PACK"] = function(p, k, a) assert(k > 0) E(p).blood = k if k ~= 0xBD2F3424 then E(p).packs = (E(p).packs or 0) + 1 end end
N["PED::_IS_BLOODY"] = function(p) return (E(p).packs or 0) > 0 end
N["VEHICLE::SET_VEHICLE_DOORS_SHUT"] = function(v) E(v).doorsClosed = true end
N["PLAYER::_GET_PARTNER_PED"] = function() return G.mate and G.ents[G.mate.id] and G.mate.id or NONE end
N["EVENT::SUPPRESS_SHOCKING_EVENTS_NEXT_FRAME"] = function() G.panic_off = G.t end
N["EVENT::SUPPRESS_AGITATION_EVENTS_NEXT_FRAME"] = function() end
N["PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS_FOR_AMBIENT_PEDS_THIS_FRAME"] = function(on) assert(on == true) end
N["PLAYER::PLAYER_PED_ID"] = function() return G.me.id end
N["ENTITY::DOES_ENTITY_EXIST"] = function(h) return E(h) ~= nil end
N["ENTITY::GET_ENTITY_COORDS"] = function(h) local e = E(h) if not e then error("dead handle") end local v = e.kind == "ped" and veh_of(h) if v then local out = 0 if G.opts.edges then local _, s = veh_of(h) out = (G.opts.edges[s] or 0) end return v.x + math.cos(v.h) * out, v.y + math.sin(v.h) * out, v.z end return e.x, e.y, e.z end
N["ENTITY::GET_ENTITY_MODEL"] = function(h) return E(h).model end
N["ENTITY::GET_ENTITY_SPEED"] = function(h) local e = E(h) return math.sqrt(e.vx ^ 2 + e.vy ^ 2 + e.vz ^ 2) end
N["ENTITY::GET_ENTITY_HEADING"] = function(h) return E(h).h end
N["ENTITY::IS_ENTITY_DEAD"] = function(h) return E(h).dead == true end
N["PED::IS_PED_DEAD_OR_DYING"] = function(h) return E(h).dead == true end
N["PED::GET_VEHICLE_PED_IS_USING"] = function(h) local v = veh_of(h) return v and v.id or NONE end
N["VEHICLE::GET_DRIVER_OF_VEHICLE"] = function(h) return E(h).seats[-1] or NONE end
N["VEHICLE::IS_THIS_MODEL_A_PLANE"] = function(m) return PLANES[m] == true end
N["VEHICLE::IS_THIS_MODEL_A_HELI"] = function(m) return HELIS[m] == true end
N["ENTITY::FREEZE_ENTITY_POSITION"] = function(h, on) E(h).frozen = on end
N["ENTITY::SET_ENTITY_INVINCIBLE"] = function(h, on) E(h).inv = on end
N["ENTITY::SET_ENTITY_COORDS_NO_OFFSET"] = function(h, x, y, z) local e = E(h) e.x, e.y, e.z = x, y, z end
N["ENTITY::SET_ENTITY_HEADING"] = function(h, a) E(h).h = a end
N["VEHICLE::SET_VEHICLE_ENGINE_ON"] = function(h, on) E(h).engine = on if on and E(h).eh >= 0.5 and not G.opts.wontstart then E(h).stalled = nil end end
-- As in the game, the new seat only shows on a later frame.
N["PED::SET_PED_INTO_VEHICLE"] = function(p, v, i) E(p).enterTask=nil assert(E(v), "no vehicle") assert(not E(v).seats[i], "seat taken " .. i)
  table.insert(G.events, { G.t + 0.001, function() if not E(p) or not E(v) or E(v).seats[i] or G.opts.noseat and G.opts.noseat(p, v, i) then return end local o, s = veh_of(p) if o then o.seats[s] = nil end E(v).seats[i] = p end }) end
N["PED::_WARP_PED_OUT_OF_VEHICLE"] = function(p) local o, s = veh_of(p) if o then o.seats[s] = nil E(p).x, E(p).y, E(p).z = o.x, o.y, o.z end end
N["VEHICLE::IS_VEHICLE_SEAT_FREE"] = function(v, i) if i < -1 or i > E(v).nseats - 2 then G.badSeat=true end return i <= E(v).nseats - 2 and E(v).seats[i] == nil end
N["VEHICLE::GET_VEHICLE_MAX_NUMBER_OF_PASSENGERS"] = function(v) return E(v).nseats - 1 end
N["PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS"] = function() end
N["VEHICLE::IS_VEHICLE_DRIVEABLE"] = function(v) return not E(v).dead and not E(v).stalled end
N["VEHICLE::GET_IS_VEHICLE_ENGINE_RUNNING"] = function(v) return not E(v).stalled end
N["ENTITY::IS_ENTITY_VISIBLE"] = function(h) return not E(h).hidden end
N["ENTITY::SET_ENTITY_ALPHA"] = function(h, a) assert(a >= 0 and a <= 255 and a % 1 == 0) E(h).alpha = a end
N["VEHICLE::GET_VEHICLE_ENGINE_HEALTH"] = function(v) return E(v).eh end
N["VEHICLE::SET_VEHICLE_ENGINE_HEALTH"] = function(v, f) assert(f >= 0 and f <= 1) E(v).eh = f end
N["VEHICLE::GET_VEHICLE_BODY_HEALTH"] = function(v) return E(v).bh end
N["ENTITY::IS_ENTITY_IN_AIR"] = function(v) local e = E(v) if e.perch and e.z < e.perch + 0.1 then return false end return e.z > G.top(e.x, e.y) + (G.opts.stiff and 1.05 or 2.5) and not (e.x > 2300 and e.z < 1.5) end
N["ENTITY::SET_ENTITY_VELOCITY"] = function(v, x, y, z) local e = E(v) if G.opts.stiff and not e.seats[-1] then return end local top, sp = e.limit, math.sqrt(x * x + y * y + z * z) if top and sp > 1 and e.turned and (e.x - G.pos().x) ^ 2 + (e.y - G.pos().y) ^ 2 > 250 ^ 2 then x, y, z = x / sp * top, y / sp * top, z / sp * top end e.vx, e.vy, e.vz, e.pushed = x, y, z, true end
N["ENTITY::SET_ENTITY_AS_MISSION_ENTITY"] = function(h) E(h).mission = true end
N["ENTITY::SET_ENTITY_AS_NO_LONGER_NEEDED"] = function(b) E(b.s).mission = false end
local function del(b) local e = E(b.s) assert(e, "delete twice") if e.kind == "ped" then local o, k = veh_of(e.id) if o then o.seats[k] = nil end end assert(not G.mate or e ~= G.mate, "deleted the partner") for i, p in pairs(e.seats) do assert(p ~= G.me.id, "deleted the vehicle the player is in") assert(not G.mate or p ~= G.mate.id, "deleted the vehicle the partner is in") if E(p) then E(p).x, E(p).y, E(p).z = e.x, e.y, e.z end end G.ents[b.s] = nil end
N["VEHICLE::DELETE_VEHICLE"], N["PED::DELETE_PED"], N["ENTITY::DELETE_ENTITY"] = del, del, del
N["ITEMSETS::CREATE_ITEMSET"] = function() G.nset = G.nset + 1 G.sets[G.nset] = {} return G.nset end
N["ITEMSETS::DESTROY_ITEMSET"] = function(s) assert(G.sets[s]) G.sets[s] = nil end
N["ITEMSETS::GET_ITEMSET_SIZE"] = function(s) return #G.sets[s] end
N["ITEMSETS::GET_INDEXED_ITEM_IN_ITEMSET"] = function(i, s) G.item = G.sets[s][i + 1] return i + 1 end
N["ENTITY::_GET_ENTITIES_NEAR_POINT"] = function(x, y, z, r, s, k)
  for _, e in pairs(G.ents) do
    if (k == 2) == (e.kind == "vehicle") and not (e.kind == "ped" and veh_of(e.id)) and math.sqrt((e.x - x) ^ 2 + (e.y - y) ^ 2 + (e.z - z) ^ 2) <= r then table.insert(G.sets[s], e.id) end
  end
  return #G.sets[s]
end
N["MISC::_GET_VEHICLE_FROM_INDEXED_ITEM"] = function() return G.item end
N["MISC::_GET_PED_FROM_INDEXED_ITEM"] = function() return G.item end
N["STREAMING::IS_MODEL_VALID"] = function(m) return not (G.opts.novalid and G.opts.novalid[m]) end
N["STREAMING::REQUEST_MODEL"] = function(m) G.loaded[m] = G.loaded[m] or G.t + 0.4 end
N["STREAMING::HAS_MODEL_LOADED"] = function(m) return G.loaded[m] ~= nil and G.t >= G.loaded[m] end
N["STREAMING::SET_MODEL_AS_NO_LONGER_NEEDED"] = function(m) G.loaded[m] = nil end
N["VISE::_CREATE_VEHICLE"] = function(m, x, y, z, h) assert(G.loaded[m], "model not loaded") if G.opts.refuse then return -1 end table.insert(G.pending, { G.t + 0.15, "vehicle", m, x, y, z, h }) return 1 end
N["VISE::_CREATE_PED"] = function(m, x, y, z, h) if G.opts.refuse_ped then return 0 end table.insert(G.pending, { G.t + 0.1, "ped", m, x, y, z, h }) return 1 end
N["VEHICLE::SET_VEHICLE_ON_GROUND_PROPERLY"] = function(v) local e = E(v) if e.z < G.top(e.x, e.y) + 1.5 then e.z = G.top(e.x, e.y) + 1 end return true end
N["VEHICLE::_APPLY_VEHICLE_PRESET_BY_HASH"] = function(v, kit) assert(type(kit) == "number" and kit > 0) E(v).kit = kit end
N["VEHICLE::DOES_VEHICLE_HAVE_WEAPONS"] = function(v) return E(v).kit ~= nil end
N["PHYSICS::ACTIVATE_PHYSICS"] = function(v) E(v) end
N["MISC::GET_GROUND_Z_AND_NORMAL_FOR_3D_COORD"] = function(x, y, z, o) if math.abs(x - G.pos().x) > (G.opts.stream or 700) or math.abs(y - G.pos().y) > (G.opts.stream or 700) then return false end local g = G.top(x, y) if g > z then return false end o.f[0] = g return true end
N["WATER::GET_WATER_HEIGHT_NO_WAVES"] = function(x, y, z, o) if x > 2300 then o.f[0] = 0 return true end return false end
N["SHAPETEST::START_EXPENSIVE_SYNCHRONOUS_SHAPE_TEST_LOS_PROBE"] = function(x, y, z, a, b, c) G.los = { x, y, z, a, b, c } return 1 end
N["SHAPETEST::GET_SHAPE_TEST_RESULT"] = function(_, hit) hit.f[0] = (G.opts.fence and G.opts.fence(G.los)) and 1 or 0 return 2 end
N["STREAMING::REQUEST_COLLISION_AT_COORD"] = function() end
N["PATH::GET_CLOSEST_VEHICLE_NODE_WITH_HEADING"] = function(x, y, z, o, h) o.f[0], o.f[4], o.f[8] = x + 3, y + 2, 5 h.f[0] = 1 return true end
N["TASK::TASK_ENTER_VEHICLE"] = function(p, v, _, i) table.insert(G.walks,{t=G.t,p=p,v=v,i=i}) if G.opts.lazy then return end E(p).enterTask=v table.insert(G.events, { G.t + 3, function() if E(p) and E(p).enterTask==v and E(v) and not veh_of(p) and not E(v).seats[i] then E(v).seats[i] = p end end }) end
N["TASK::TASK_LEAVE_VEHICLE"] = function(p, v) table.insert(G.events, { G.t + 1.5, function() if E(p) then N["PED::_WARP_PED_OUT_OF_VEHICLE"](p) end end }) end
N["MAP::IS_WAYPOINT_ACTIVE"] = function() return G.way ~= nil end
N["MAP::_GET_WAYPOINT_COORDS"] = function() return G.way[1], G.way[2], 0 end
N["MAP::SET_WAYPOINT_OFF"] = function() G.way = nil end
N["HUD::_SET_NEW_WAYPOINT_AT_COORD"] = function(x, y) G.way = { x, y } end
N["PED::SET_PED_KEEP_TASK"] = function() end
local function fly(p, v, _, _, x, y, z, m, sp) E(v).limit = sp if G.opts.dumb_ai then return end E(v).goal = { x, y, z, sp } end
-- as in the game: turning it this way stops it
N["ENTITY::SET_ENTITY_ROTATION"] = function(v, p, r, h, o, b) assert(o == 2 and b == false and p == p and r == r and h == h and math.abs(p) < 1.6 and math.abs(r) < 3.2) local e = E(v) e.pitch, e.roll, e.h = math.deg(p), math.deg(r), h e.vx, e.vy, e.vz = 0, 0, 0 G.turned = (G.turned or 0) + 1 e.turned = true end
-- effects: every looped one has to be stopped again
local fxid = 0
local function fx_new() fxid = fxid + 1 G.fx[fxid] = true G.fx_made = (G.fx_made or 0) + 1 return fxid end
N["STREAMING::HAS_NAMED_PTFX_ASSET_LOADED"] = function(a) assert(a == 0xC27BFEA1) return not G.opts.no_fx end
N["STREAMING::REQUEST_NAMED_PTFX_ASSET"] = function() end
N["GRAPHICS::USE_PARTICLE_FX_ASSET"] = function(a) assert(a == 0xC27BFEA1) G.fx_ready = true end
N["GRAPHICS::_START_PTFX_LOOPED_AT_COORD"] = function(f, x, y, z, a, b, c, scale) assert(G.fx_ready and f > 0 and x == x and scale > 0) G.fx_ready = nil return fx_new() end
N["GRAPHICS::_START_PTFX_LOOPED_ON_ENTITY"] = function(f, e, x, y, z, a, b, c, scale) assert(G.fx_ready and f > 0 and scale > 0) assert(E(e)) G.fx_ready = nil return fx_new() end
N["GRAPHICS::_START_PARTICLE_FX_NON_LOOPED_ON_ENTITY"] = function(f, e) assert(G.fx_ready and f > 0) assert(E(e)) G.fx_ready = nil G.flashes = (G.flashes or 0) + 1 return 0 end
N["GRAPHICS::STOP_PARTICLE_FX_LOOPED"] = function(h) assert(G.fx[h], "stopped twice") G.fx[h] = nil end
N["GRAPHICS::REMOVE_PARTICLE_FX"] = function(h) assert(type(h) == "number") end
N["GRAPHICS::SET_PARTICLE_FX_LOOPED_OFFSETS"] = function(h, x, y, z) assert(G.fx[h], "moved a dead effect") assert(x == x and y == y and z == z) end
N["CAMERA::SHAKE_GAMEPLAY_CAM"] = function(h, k) assert(h == 0x08C64645 and k > 0 and k <= 1.5) G.jolts = (G.jolts or 0) + 1 end
N["ENTITY::SET_ENTITY_ANGULAR_VELOCITY"] = function(v, x, y, z) E(v) assert(x == 0 and y == 0 and z == 0) end
N["GRAPHICS::GET_SCREEN_COORD_FROM_WORLD_COORD"] = function(x, y, z, a, b) a.f[0], b.f[0] = (x % 1000) / 1000, (z % 1000) / 1000 return true end
N["MISC::GET_FRAME_TIME"] = function() return (G.dt or 0.05) * (G.opts.slow or 1) end
N["VEHICLE::_GET_VEHICLE_PETROL_CAPACITY_AND_LEVEL"] = function(v, c, l) local e = E(v) if G.opts.no_fuel then return end c.f[0], l.f[0] = 80, 80 * (e.fuel or 1) end
N["VEHICLE::_SET_PETROL_LEVEL_FRACTION"] = function(v, k) E(v).fuel = k end
N["WEAPON::GET_CURRENT_PED_VEHICLE_WEAPON"] = function(p, o) E(p) if not G.weapon then return false end o.f[0] = G.weapon return true end
N["PAD::IS_CONTROL_PRESSED"] = function(g, h) assert(g == 0 and h > 0) return G.fire == true and h == 0xF4330038 end
N["PAD::DISABLE_CONTROL_ACTION"] = function(g, h, on) assert(g == 0 and on == false) G.wheel_off = G.t end
N["VEHICLE::SET_VEHICLE_ALLOW_HOMING_MISSLE_LOCKON"] = function(v, on) assert(on) E(v) end
N["TASK::TASK_PLANE_MISSION"], N["TASK::TASK_HELI_MISSION"], N["TASK::TASK_BOAT_MISSION"] = fly, fly, fly
N["TASK::TASK_VEHICLE_DRIVE_TO_COORD"] = function(p, v, x, y, z, sp) if G.opts.dumb_ai then return end E(v).goal = { x, y, z, sp } end
N["WEAPON::_GIVE_WEAPON_COLLECTION_TO_PED"] = function(p) E(p).gun = true end
N["FIRE::ADD_EXPLOSION"] = function(x, y, z, kind, size, loud, hidden, shake) assert(kind == 0 and size > 0 and size <= 0.6 and loud and not hidden and x == x and z == z) local p = G.pos() assert((x - p.x) ^ 2 + (y - p.y) ^ 2 + (z - p.z) ^ 2 > 2000, "shell went off at the player") G.shells = (G.shells or 0) + 1 end
N["VEHICLE::EXPLODE_VEHICLE"] = function(v) local e = E(v) assert(not e.inv, "blew up the escort") e.dead, e.broken = true, true G.blown = (G.blown or 0) + 1 end
N["TASK::TASK_HELI_CHASE"] = function(p, t) local v = veh_of(p) v.chase = t end
N["TASK::TASK_COMBAT_PED"] = function(p, t) local v = veh_of(p) assert(v, "ordered to fight on foot") E(p).foe = t if v.seats[-1] == p then local tv = veh_of(t) v.chase = tv and tv.id or t end end
N["VEHICLE::SET_VEHICLE_FORWARD_SPEED"] = function(v, s) local e = E(v) e.vx, e.vy = -math.sin(e.h) * s, math.cos(e.h) * s end
N["VEHICLE::SET_HELI_BLADES_FULL_SPEED"] = function() end
N["VEHICLE::CONTROL_LANDING_GEAR"] = function() end
N["VEHICLE::SET_PLANE_TURBULENCE_MULTIPLIER"] = function(v, f) E(v).chop = f end
N["LAW::_SUPPRESS_LAW_DETECTION_FOR_PED"] = function(p, on) E(p).quiet = on end
N["PED::SET_PED_CAN_RAGDOLL"] = function(p, on) E(p).stiff = not on end
N["PLAYER::SET_EVERYONE_IGNORE_PLAYER"] = function(p, on) E(p).unseen = on end
N["PLAYER::SET_POLICE_IGNORE_PLAYER"] = function(_, on) G.ignore = on end
N["PLAYER::SET_PLAYER_WANTED_LEVEL"] = function(_, l) G.wanted = l G.maxw = math.max(G.maxw, l) end
N["PLAYER::GET_MAX_WANTED_LEVEL"] = function() return G.maxw end
N["PLAYER::SET_MAX_WANTED_LEVEL"] = function(l) G.maxw = l end
N["PLAYER::CLEAR_PLAYER_WANTED_LEVEL"] = function() G.wanted = 0 end
function G.crime(l) G.wanted = math.max(G.wanted, math.min(l, G.maxw)) end
N["PLAYER::GET_PLAYER_WANTED_LEVEL"] = function() return G.wanted end
N["VISE::_IS_MISSION_ACTIVE"] = function() return G.story end
N["STREAMING::IS_PLAYER_SWITCH_IN_PROGRESS"] = function() return false end
N["VISE::_BANK_CREDIT"] = function(d) if G.opts.no_wallet or G.opts.no_bank then return -1 end local fits = math.min(d, G.opts.bank_room or d) G.bank = (G.bank or 0) + fits G.cash = G.cash + fits return fits end
N["VISE::_PHONE_NOTIFY"] = function(_, _, _, body) G.phone = body return 1 end
N["PLAYER::GET_PLAYERS_LAST_VEHICLE"] = function() return G.last_ride end
N["ENTITY::IS_ENTITY_A_MISSION_ENTITY"] = function(h) return E(h).mission == true end
N["VEHICLE::GET_VEHICLE_NUMBER_OF_PASSENGERS"] = function(v) local n = 0 for s in pairs(E(v).seats) do if s ~= -1 then n = n + 1 end end return n end
N["VISE::_ADD_CASH"] = function(_, d) if G.opts.no_wallet then return -1 end G.cash = G.cash + d return G.cash end
N["MISC::SET_WEATHER_TYPE"] = function(h) G.weather = h end
N["MISC::SET_WIND_SPEED"] = function() end
N["MISC::GET_NEXT_WEATHER_TYPE_HASH_NAME"] = function() return G.weather or 0 end
N["MISC::CLEAR_OVERRIDE_WEATHER"] = function() G.weather = nil end
N["MISC::CLEAR_WEATHER_TYPE_PERSIST"] = function() end
N["MISC::_SET_WEATHER_TYPE_FROZEN"] = function(on) G.sky_frozen = on end
N["MISC::FORCE_LIGHTNING_FLASH"] = function() end
N["ENTITY::GET_ENTITY_HEIGHT_ABOVE_GROUND"] = function(v) local e = E(v) local h = e.z - math.max(G.top(e.x, e.y), e.x > 2300 and 0 or -99) return G.opts.numb and math.min(h, 6) or h end
N["ENTITY::GET_ENTITY_FORWARD_VECTOR"] = function(v) local e = E(v) return -math.sin(e.h), math.cos(e.h), math.sin(math.rad(e.pitch)) end
N["ENTITY::GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS"] = function(v, a, b, c) local e = E(v) return e.x + math.cos(e.h), e.y + math.sin(e.h), e.z + math.sin(math.rad(e.roll)) end
function G.pos() local v = veh_of(G.me.id) return v or G.me end
-- Wardrobe: an item is "0x<state><kit>". The kit's first digits say what it is; kits only exist while somebody wears them.
local KIT = { shirt = 0x1B3E549C, jacket = 0xB82D0DBA, tee = 0xB7174333, pants = 0x1D4C528A, jeans = 0x1D4C528A, shoes = 0xD7C6BADD, boots = 0x777EC6EF, hat = 0x9925C067,
  tie = 0x5FC29285, suit = 0xAC82AD6B, dress = 0xE067789F, bag = 0xA0D27180, shades = 0xD49A5421, belt = 0xA6D134C6 }
G.kitname, G.kitid = {}, {}
local kits = 0
function G.kit_item(name) -- "pilot.shirt" -> item
  if not G.kitid[name] then kits = kits + 1 G.kitid[name] = string.format("0x44E21C90%08X", 0x1000 + kits) G.kitname[G.kitid[name]] = name end
  return G.kitid[name]
end
function G.wears(e, prefix, list) e.look = {} for w in list:gmatch("%S+") do e.look[#e.look + 1] = G.kit_item(prefix .. "." .. w) end end
function G.look(e) local t = {} for _, i in ipairs(e.look or {}) do t[#t + 1] = G.kitname[i] end table.sort(t) return table.concat(t, " ") end
function G.dress_new(e)
  if e.kind ~= "ped" or e.look then return end
  G.wears(e, "npc" .. e.model:sub(-6), G.opts.outfit or "head skin hair shirt jacket tie pants shoes hat")
end
G.colls, G.ncoll = {}, 0
N["ENTITY::IS_ENTITY_IN_WATER"] = function(h) return E(h).wet == true end
N["PED::IS_PED_MALE"] = function(p) return not E(p).female end
N["ENTITY::SET_ENTITY_VISIBLE"] = function(h, on) E(h).hidden = not on end
N["ENTITY::SET_ENTITY_COLLISION"] = function(h, on) E(h).ghost = not on end
N["MISC::_REQUEST_OUTFIT_COLLECTION"] = function() G.ncoll = G.ncoll + 1 G.colls[G.ncoll] = {} return G.ncoll end
N["MISC::_RELEASE_OUTFIT_COLLECTION"] = function(c) G.colls[c] = nil end
N["MISC::_COPY_PED_OUTFIT_TO_COLLECTION"] = function(p, c) local t = {} for i, v in ipairs(E(p).look or {}) do t[i] = v end G.colls[c] = t return true end
N["VISE::_GET_OUTFIT_COLLECTION_ITEM"] = function(c, i) return G.colls[c] and G.colls[c][i + 1] or "0x0000000000000000" end
N["MISC::_REMOVE_OUTFIT_COLLECTION_ITEMS_WITH_TAG"] = function(c, tag)
  for i, v in ipairs(G.colls[c] or {}) do if KIT[G.kitname[v]:match("%.(.*)$")] == tag then table.remove(G.colls[c], i) return true end end
  return false
end
N["MISC::_INSERT_OUTFIT_COLLECTION_ITEM"] = function(c, v)
  local here = false
  for _, e in pairs(G.ents) do for _, i in ipairs(e.look or {}) do if i == v then here = true end end end
  if not G.colls[c] or not here and not G.opts.allkits then return false end
  for _, i in ipairs(G.colls[c]) do if i == v then return false end end
  table.insert(G.colls[c], v) return true
end
N["VISE::_LOAD_OUTFIT_COLLECTION"] = function(c) if G.opts.noload or not G.colls[c] or #G.colls[c] == 0 then return false end G.colls[c].at = G.t + 0.15 return true end
N["MISC::_GET_APPEARANCE_OF_OUTFIT_COLLECTION"] = function(c) return G.colls[c].at and string.format("C%015d", c) or NONE end
N["MISC::_HAS_OUTFIT_REQUEST_LOADED"] = function(r) return not G.opts.neverloads and G.t >= G.colls[tonumber(r:sub(2))].at end
N["INVENTORY::_APPLY_INVENTORY_ITEM_TO_PED"] = function(p, r)
  if G.opts.refuselook then return false end
  local t = {} for i, v in ipairs(G.colls[tonumber(r:sub(2))]) do t[i] = v end E(p).look = t return true
end
local WIDTH = { v3 = 3 }
local function count(list) local n = 0 for t in string.gmatch(list, "[^,]+") do n = n + (WIDTH[t] or 1) end return n end
vise = {
  native = {
    available = function() return true end,
    handle_valid = function(h) return type(h) == "string" and #h == 16 and h ~= NONE end,
    resolve = function(n) return N[n] and "0x1" or nil end,
    call = function(name, sig, ...)
      -- looking whether the map pins are still there is the one thing that goes on while nothing happens
      if name ~= "MAP::DOES_BLIP_EXIST" and name ~= "MAP::GET_BLIP_COORDS" and name ~= "STREAMING::IS_PLAYER_SWITCH_IN_PROGRESS" then G.callsTotal = G.callsTotal + 1 end
      if sig:sub(1,1) == "h" and not name:find("OUTFIT_REQUEST") and name ~= "ENTITY::DOES_ENTITY_EXIST" and not E((...)) then G.stale=true end
      G.calls[name] = (G.calls[name] or 0) + 1
      if G.fail[name] then error("forced fault") end
      local f = N[name]
      if not f then error("FAKE GAME HAS NO " .. name) end
      local a = string.match(sig, "^(.-)%->")
      local got = select("#", ...)
      if count(a) ~= got then error("SIGNATURE " .. name .. " wants " .. count(a) .. " got " .. got) end
      local i, args = 0, { ... }
      for t in string.gmatch(a, "[^,]+") do
        for _ = 1, WIDTH[t] or 1 do
          i = i + 1
          local v, ty = args[i], type(args[i])
          local want = (t == "h" or (t == "u64" and ty == "string")) and "string" or t == "b" and "boolean" or t == "buf" and "table" or "number"
          if ty ~= want then error("ARG " .. name .. " #" .. i .. " is " .. ty .. ", wants " .. want) end
          if ty == "number" and (v ~= v or math.abs(v) == math.huge) then error("NOT A NUMBER " .. name) end
        end
      end
      return f(...)
    end,
  },
  joaat = function(s) local h = 7 for i = 1, #s do h = (h * 31 + s:byte(i)) % 4294967296 end return h end,
  log = function(s) table.insert(G.logs, s) if G.verbose then print("   log: " .. s) end end,
  storage = { get = function(k) return G.storage[k] end, set = function(k, v) G.storage[k] = v return true end, remove = function(k) G.storage[k] = nil return true end },
  audio = { play_at = function(path, x, y, z, o) if G.opts.mute then return nil end local f = assert(io.open("scripts/" .. path, "rb"), "no recording " .. path) f:close() assert(o.volume > 0 and o.volume <= 1) G.voice = (G.voice or 0) + 1 G.talking = { id = G.voice, till = G.t + 2, path = path } G.heard[#G.heard + 1] = path return G.voice end,
    playing = function(id) return G.talking ~= nil and G.talking.id == id and G.t < G.talking.till end, stop = function(id) if G.talking and G.talking.id == id then G.talking = nil end return true end },
  input = { is_down = function(k) return G.keys[k] == true end, pad_connected = function() return false end, pad_is_down = function() return false end },
  on_tick = function(f) G.tick = f end,
  on_unload = function(f) G.unload = f end,
}
-- UI kit and blips
local function noop() end
G.sprites, G.max_sprites = 0, 0
local UI = { _busy = false }
UI.draw = { line = function(a, b, c, d) assert(a == a and b == b and c == c and d == d) G.sprites = G.sprites + 1 end, rect = function(x, y, w, h, c) assert(x == x and w == w) G.sprites = G.sprites + 1 end }
function UI.text(s) assert(type(s) == "string", "text is " .. type(s)) G.sprites = G.sprites + #(s:gsub(" ", "")) G.lines[#G.lines + 1] = s end
function UI.width() return 1920 end
function UI.height() return 1080 end
function UI.busy() return UI._busy end
function UI.hud(f) G.hud = f return {} end
function UI.label() local l = { text = "" } function l:set(f) for k, v in pairs(f) do self[k] = v end end function l:show() self.on = true end function l:hide() self.on = false end G.label = l return l end
function UI.subtitles() return { say = function(_, w, t) table.insert(G.says, w .. ": " .. t) if G.verbose then print("   " .. w .. ": " .. t) end end } end
function UI.objective() return { set = function(_, t) G.goal = t end } end
function UI.notify(t) table.insert(G.notes, t) if G.verbose then print("   note: " .. t) end end
function UI.open_with(f) G.open_menu = f end
-- like the kit: a stack of pages, all of them drawn, only the top one with the controls
UI.stack = {}
function UI.is_open(m) for _, o in ipairs(UI.stack) do if o == m then return true end end return false end
function UI.replace(old, new) for i, o in ipairs(UI.stack) do if o == old then UI.stack[i] = new G.top_menu = new return end end new:open() end
function UI.back() local m = UI.stack[#UI.stack] if m.parent then UI.replace(m, m.parent) else table.remove(UI.stack) UI._busy = #UI.stack > 0 end end
function UI.close_all() UI._busy = false UI.stack = {} end
local function row(k) return function(label, a, b, c) assert(type(label) == "string") return { kind = k, label = label, a = a, b = b, c = c } end end
UI.action, UI.info, UI.header, UI.toggle, UI.choice, UI.submenu = row("action"), row("info"), row("header"), row("toggle"), row("choice"), row("submenu")
G.menus = {}
function UI.menu(title, rows) local m = { title = title, rows = rows } function m:set_rows(r) self.rows = r end function m:open() UI._busy = true G.top_menu = self for i, o in ipairs(UI.stack) do if o == self then table.remove(UI.stack, i) break end end table.insert(UI.stack, self) end G.menus[title] = m return m end
function UI.tick(dt)
  G.uiFrames=G.uiFrames+1
  if G.keys.PAGEUP and not G.menuHeld then G.open_menu() end
  G.menuHeld=G.keys.PAGEUP
  G.lines, G.sprites = {}, 0 G.hud(dt) G.max_sprites = math.max(G.max_sprites, G.sprites) end
package.loaded["ui_kit"] = UI
G.UI = UI
local BT = {}
BT.__index = BT
function BT.new() return setmetatable({ b = {} }, BT) end
local bid = 0
function BT:add_coord_blip(x, y, z, o) assert(x and y and z) assert(not (o and o.gps_slot), "GPS route is banned") bid = bid + 1 self.b[bid] = {x=x,y=y,opts=o} return bid end
function BT:add_entity_blip(h) assert(#h == 16) bid = bid + 1 self.b[bid] = true return bid end
function BT:remove_blip(i) assert(self.b[i], "unknown blip") self.b[i] = nil return true end
function BT:stop_gps_route() error("GPS route is banned") end
function BT:tick() end
function BT:cleanup() self.b = {} end
function BT:count() local n = 0 for _ in pairs(self.b) do n = n + 1 end return n end
package.loaded["world_nav"] = { BlipTracker = { new = function() local t = BT.new() table.insert(G.blips_all or {}, t) G.trackers = G.trackers or {} table.insert(G.trackers, t) return t end }, COLORS = { WHITE = 1, YELLOW = 2, RED = 3, OBJECTIVE = 4 } }
-- One step of the world, then of the mod.
-- opts.blow: this many new aircraft explode shortly after arriving. opts.perch: this many end up on top of something.
function G.made(e)
  if (G.opts.blow or 0) > 0 then G.opts.blow = G.opts.blow - 1 table.insert(G.events, { G.t + 0.6, function() e.dead = true end })
  elseif (G.opts.perch or 0) > 0 then G.opts.perch = G.opts.perch - 1 e.perch = G.top(e.x, e.y) + 3.3 end
end
function G.step(dt, control)
  G.dt = dt G.t = G.t + dt
  for i = #G.pending, 1, -1 do local p = G.pending[i] if G.t >= p[1] then table.remove(G.pending, i) G.add(p[2], p[3], p[4], p[5], p[6], p[7], { nseats = G.opts.seats and G.opts.seats[p[3]] or 6, hidden = p[2] == "ped" }) if p[2] == "vehicle" then G.made(G.ents[H(nid)]) end end end -- people arrive hidden, as in the game
  for _, e in pairs(G.ents) do G.dress_new(e) if e.kind == "vehicle" and e.eh < 0.5 then e.stalled = true end end
  for i = #G.events, 1, -1 do local e = G.events[i] if G.t >= e[1] then table.remove(G.events, i) e[2]() end end
  local list = {}
  for _, e in pairs(G.ents) do list[#list + 1] = e end
  for _, e in ipairs(list) do
    if e.kind == "vehicle" and not e.frozen then
      if e.chase and G.ents[e.chase] then
        local tx, ty, tz = N["ENTITY::GET_ENTITY_COORDS"](e.chase)
        e.goal = { tx + 30, ty, tz + 15, G.opts.slow_chase and 45 or 62 }
      end
      if e.seats[-1] and e.goal and not e.pushed then
        local dx, dy, dz = e.goal[1] - e.x, e.goal[2] - e.y, e.goal[3] - e.z
        local n = math.max(1, math.sqrt(dx * dx + dy * dy))
        local s = math.min(e.goal[4], n)
        e.vx, e.vy, e.vz = dx / n * s, dy / n * s, math.max(-9, math.min(9, dz))
      elseif not e.pushed and not (control and e.id == (veh_of(G.me.id) or {}).id) then
        e.vz = e.z > G.top(e.x, e.y) + 1.1 and (G.opts.hang and e.vz or e.vz - 9.8 * dt) or 0
      end
      e.pushed = nil
    end
  end
  if control then control(dt) end
  for _, e in ipairs(list) do
    if e.kind == "vehicle" and not e.frozen then
      local k = dt * (G.opts.slow or 1)
      e.x, e.y, e.z = e.x + e.vx * k, e.y + e.vy * k, e.z + e.vz * k
      local f = math.max(G.top(e.x, e.y), e.x > 2300 and 0 or -99) + 1
      if e.z < f then e.z = f if e.vz < 0 then e.vz = 0 end end
      if e.perch and e.z < e.perch and not e.seats[-1] then e.z = e.perch end
    end
  end
  G.tick(dt)
  -- people walk to what they were sent to
  for _, e in pairs(G.ents) do
    local t = e.walkTarget and G.ents[e.walkTarget]
    if t and not veh_of(e.id) and not G.opts.lazy then
      local dx, dy = t.x - e.x, t.y - e.y
      local step = G.opts.brisk and 1.4 * (e.pace or 1) or 1.4
      local d = math.sqrt(dx * dx + dy * dy)
      if d > 2.5 then e.x, e.y = e.x + dx / d * step * dt, e.y + dy / d * step * dt end
    end
  end
  local n=0
  for _,e in pairs(G.ents) do if e.kind=="ped" and e.mission then n=n+1 end end
  G.peakPeople=math.max(G.peakPeople,n)
end
return G
