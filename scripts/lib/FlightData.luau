--!nonstrict
-- Copyright (c) 2026 ywsav. All rights reserved. Not open source, do not reuse or re-upload: see LICENSE.txt.
-- Leonida Air: world data. Pure tables, no game calls.
-- Aircraft and character hashes: VISE's 1.0.2.1 catalogs (MIT). Places: VISE's and Kerosene's location lists (MIT).
-- `sure = false` marks a place those lists call unconfirmed.
local D = {}

D.VERSION = "0.11.1"

-- size: footprint radius in metres kept clear around the aircraft. run: metres of clear strip it wants ahead.
-- speed: cruise m/s used for time budgets and AI pilots.
D.aircraft = {
	jet = { hash = "0x719E595BD68E4625", label = "Bottcher 020", kind = "plane", size = 34, lift = 9, run = 520, speed = 95, big = true }, -- vise-validate: model-hash
	jet2 = { hash = "0xC4B9356855245200", label = "Bottcher 015A", kind = "plane", size = 34, run = 520, speed = 95, big = true }, -- vise-validate: model-hash
	shamal = { hash = "0xA12D0ADFB58E0BC1", label = "Buckingham Shamal", kind = "plane", size = 14, run = 240, speed = 85 }, -- vise-validate: model-hash
	nimbus = { hash = "0xE083106878133705", label = "Lapwing Nimbus", kind = "plane", size = 14, run = 240, speed = 85 }, -- vise-validate: model-hash
	streamer = { hash = "0xA10BB1F7EDA7D841", label = "Streamer 216-C", kind = "plane", size = 13, run = 200, speed = 60 }, -- vise-validate: model-hash
	mammatus = { hash = "0x67A1CBFE0ADDFD54", label = "Lapwing Mammatus", kind = "plane", size = 10, run = 160, speed = 50 }, -- vise-validate: model-hash
	dodo = { hash = "0xAFBE251620DAF34D", label = "Mammoth Dodo", kind = "plane", size = 11, run = 160, speed = 50 }, -- vise-validate: model-hash
	lazer = { hash = "0x6C0088BE0B1440A1", label = "Hauners P-996 LAZER", kind = "plane", size = 12, run = 240, speed = 120 }, -- vise-validate: model-hash
	supervolito = { hash = "0x1B71D2901009EB57", label = "SuperVolito", kind = "heli", size = 8, run = 0, speed = 55 }, -- vise-validate: model-hash
	volatus = { hash = "0xD1AC77F0E14DBC67", label = "Buckingham Volatus", kind = "heli", size = 8, run = 0, speed = 55 }, -- vise-validate: model-hash
	swift = { hash = "0x82DB2B6C2C21A79A", label = "Buckingham Swift", kind = "heli", size = 8, run = 0, speed = 55 }, -- vise-validate: model-hash
	maverick = { hash = "0x7261F9EAA39B720E", label = "Buckingham Maverick", kind = "heli", size = 7, run = 0, speed = 50 }, -- vise-validate: model-hash
	annihilator = { hash = "0x1D2791CEE56C976B", label = "Annihilator", kind = "heli", size = 9, run = 0, speed = 55 }, -- vise-validate: model-hash
	buzzard = { hash = "0x964E35F77D2E6F77", label = "Bottcher Buzzard", kind = "heli", size = 7, run = 0, speed = 58 }, -- vise-validate: model-hash
	cargobob = { hash = "0x27169B29EB40B641", label = "Hauners Cargobob", kind = "heli", size = 13, run = 0, speed = 48 }, -- vise-validate: model-hash
	polmav = { hash = "0x58FC7079F9A30ABA", label = "Police Maverick", kind = "heli", size = 7, run = 0, speed = 50 }, -- vise-validate: model-hash
}

D.units = {
	-- Checked against two model lists: "voyager" and "airmule" sound right but are a camper trailer and a train car.
	boat = { hash = "0x13BE53D008CE965F", label = "Calder Yakuruna" }, -- vise-validate: model-hash
	boat2 = { hash = "0x14B868D41CBF2B96", label = "Rugger Fortune" }, -- vise-validate: model-hash
	boat3 = { hash = "0x12AD0BECCB5DE87C", label = "Dingus Garda" }, -- vise-validate: model-hash
	dinghy = { hash = "0xCA0D7CD291657C2A", label = "Dingus Como" }, -- vise-validate: model-hash
	ski = { hash = "0x22E9AE3CD4DC5EFF", label = "Hydroblast" }, -- vise-validate: model-hash
	truck = { hash = "0x813B4B530E463889", label = "Hauners Brigade" }, -- vise-validate: model-hash
	mule = { hash = "0x2E5F37F8732E594F", label = "Maibatsu Mule" }, -- vise-validate: model-hash
	benson = { hash = "0xB1AABBE379E6C06B", label = "Interstate Benson" }, -- vise-validate: model-hash
	burrito = { hash = "0x6D2E53BDC0867BE1", label = "Declasse Burrito" }, -- vise-validate: model-hash
	speedo = { hash = "0xFBE64412FD712CE6", label = "Vapid Speedo" }, -- vise-validate: model-hash
	mesa = { hash = "0xBFB1B6CF400D352A", label = "Canis Mesa" }, -- vise-validate: model-hash
}

-- A plain Buzzard is the unarmed civilian one. These kits make it the military version (joaat of "buzzard_military_preset0" to 6).
D.armed = { model = "0x964E35F77D2E6F77", kits = { 0x063B3046, 0xD7E55393, 0xE9B1F72C, 0x6D4AFE64, 0x4010A3F0, 0x109AC505, 0x2395EAFB } } -- vise-validate: model-hash

-- The looks the game itself has for the Police Maverick. Which one is the ambulance isn't written down anywhere, so the
-- pilot can go through them and keep one.
D.looks_of = { polmav = { 0xEEC56AEB, 0x78E2871E, 0xFE2FBD2C, 0x6C9538C4, 0x3F2F2C27, 0x1C273A58, 0x54AE2B65, 0x22DBC7C1, 0x91367D67, 0x5582EBC7 } } -- vise-validate: model-hash
-- What a helicopter is called while it does an ambulance's work.
D.rescue = { polmav = "Air Ambulance", cargobob = "Rescue Cargobob" }

-- Helicopters the mod never brings itself but accepts when you fly in with one or find it on the roof.
D.other_helis = {
	{ hash = "0xA71A14DE62ABC578", label = "Nagasaki Sea Sparrow", kind = "heli", size = 7, run = 0, speed = 50 }, -- vise-validate: model-hash
	{ hash = "0x785D0AEFE4DFABBB", label = "Decker Crake", kind = "heli", size = 7, run = 0, speed = 55 }, -- vise-validate: model-hash
}

-- Characters by role.
D.people = {
	ground = { "0x1C7D4A140580EC40" }, -- vise-validate: model-hash
	pad = { "0x0FBAC237FCA88135" }, -- vise-validate: model-hash
	emt = { "0x903978ED51A7B94A", "0x6134999300302880" }, -- vise-validate: model-hash
	pilot = { "0x4C7734F50820B5A9" }, -- vise-validate: model-hash
	crew = { "0xFE5E4104BCFACA32", "0x12B5F77FAD7BC664" }, -- vise-validate: model-hash
	military = { "0x6CDD53B4F85A54FC" }, -- vise-validate: model-hash
	vip = { "0x5E71AA00C46D8770", "0xD610B36A27C02818", "0xFD8BE3600D59CC8B", "0x7CA631FEDD1F9B70", "0xA2EFDCFD54060A34" }, -- vise-validate: model-hash
	guard = { "0x4C526F3BBA2D8444", "0x338C29CB996D7D58" }, -- vise-validate: model-hash
	tourist = { "0x57703B892E19BFB7", "0x97B7F23250C42101", "0xA7B8976C35D998B8", "0x3CBFCE2AD8D44D7A" }, -- vise-validate: model-hash
	family = { "0xBBF66301592A7E7B", "0xE913EF7DC1E531BA", "0xBA0D6ADB776DB4E3", "0x99EA21C3B0BE2844" }, -- vise-validate: model-hash
	assistant = { "0xBEB10DB4355073C8", "0x2BB2B91B64B55801" }, -- vise-validate: model-hash
	valet = { "0x72203D01DECD2655", "0x2BB2B91B64B55801" }, -- vise-validate: model-hash
	hostile = { "0xDFED216B39D75100" }, -- vise-validate: model-hash
}

-- Airfields. runways: both ends of each, x1, y1, x2, y2, measured off the map, main one first. r: how far from the point still counts as "at the field". hint: where the runway is, if known.
-- Candidate hubs only. Players must still identify and check the departure strip.
D.commercial = { vcia = true, milezero = true }
D.fields = {
	{ id = "vcia", name = "Vice City International", runways = { { -2112, -257.4, -3610, -257.4 }, { -2126, -1484, -3590, -562 } }, x = -2426, y = -300, z = 5, r = 1500, meet = 330, big = true, sure = true,
		hint = { x = -2860.3, y = -273.3 }, door = { x = -1726.4, y = -487.0, z = 4.7 } },
	{ id = "milezero", name = "Mile Zero Air Station", runways = { { -7508, -7054, -6755, -6213 } }, x = -7177.9, y = -6867.5, z = 4.1, r = 1000, meet = 420, big = true, sure = true, military = true, door = { x = -7212.5, y = -7011.0, z = 4.1 } },
	{ id = "edwards", name = "H J Edwards Airport", runways = { { -5938, -2312, -5686, -2669 } }, x = -5918.5, y = -2384.3, z = 2.7, r = 800, meet = 320, sure = true, door = { x = -5894.4, y = -2456.2, z = 2.8 } },
	{ id = "wildhog", name = "Wild Hog Airfield", runways = { { -7124.8, 3504.7, -7542.6, 3020.2 } }, x = -7241.5, y = 3421.1, z = 7.5, r = 700, meet = 300, sure = true },
	{ id = "kelly", name = "Kelly County Airfield", runways = { { -4478, 5550.7, -4029.6, 5550.7 } }, x = -4257, y = 5549.9, z = 110, r = 700, meet = 300, sure = true },
	{ id = "mariana", name = "Mariana Airfield", runways = { { -4160, -2918, -4045, -2897.5 } }, x = -4106.5, y = -2917.1, z = 3, r = 700, meet = 300, sure = true },
	{ id = "southpoint", name = "Southpoint Airfield", runways = { { -2777.5, -4202.5, -2777.5, -4604 } }, x = -2776.2, y = -4421.3, z = 3, r = 650, meet = 300, sure = false },
	{ id = "ambrosia", name = "Ambrosia Airfield", runways = { { -4454.5, 4053.4, -4022.6, 4083.1 } }, x = -4237.6, y = 4070.9, z = 38, r = 650, meet = 300, sure = false },
	{ id = "leonard", name = "Leonard Private Airfield", runways = { { -1572, 3550, -1572, 3150 } }, x = -1572.9, y = 3338.7, z = 30, r = 600, meet = 300, sure = false },
	{ id = "lummox", name = "Lummox Airfield", runways = { { -3568, 7947, -3646, 7708 } }, x = -3606.7, y = 7822.9, z = 60, r = 600, meet = 300, sure = false },
}

-- Rooftops. z is a surveyed height on or near the roof; the pad itself is found by probing.
D.roofs = {
	{ id = "huxley", name = "Rico Huxley Hotel", x = -578.2, y = -594.0, z = 183.6 },
	{ id = "emerald", name = "The Emerald", x = 1968.7, y = -293.7, z = 132.9 },
	{ id = "peacockn", name = "Peacock Bay North Tower", x = -1154.4, y = -1995.1, z = 88.7 },
	{ id = "peacocks", name = "Peacock Bay South Tower", x = -1130.1, y = -2059.1, z = 89.8 },
	{ id = "harrison", name = "Harrison Harbor", x = 1382.7, y = 241.4, z = 68.0 },
	{ id = "oceanbay", name = "Ocean Bay Apartments", x = 2073.2, y = 967.6, z = 55.7 },
	{ id = "vesper", name = "The Vesper", x = -1028.0, y = -1014.2, z = 36.5 },
	{ id = "bawsaq", name = "BAWSAQ Tower", x = -744.0, y = -1013.8, z = 186.0 },
	{ id = "shorefront", name = "ShoreFront HQ", x = -425.0, y = -496.8, z = 152, pad = { x = -398, y = -504, z = 152.2 } },
	{ id = "maven", name = "Maven Tower", x = -512.5, y = 530.4, z = 175.7 },
	{ id = "lombank", name = "Lombank Tower", x = -1135.6, y = -1449.5, z = 118.4 },
	-- pad: where the painted one is, where that is known
	{ id = "limit", name = "Limit Tower", x = -901.1, y = -133.7, z = 113.8, pad = { x = -885.2, y = -132.5, z = 103 } },
}

-- Open ground a helicopter can reach. r is generous: any safe spot nearby counts.
D.spots = {
	{ id = "speedway", name = "Boone Speedway", x = -3178.5, y = -3364.0, z = 10.6 },
	{ id = "raceway", name = "Ambrosia Raceway Park", x = -2978.9, y = 4638.7, z = 25.7 },
	{ id = "gellhorn", name = "Gellhorn International Raceway", x = -6690.1, y = 2328.1, z = 18.7 },
	{ id = "mudclub", name = "Thrillbilly Mud Club", x = -4092.1, y = 4710.9, z = 32.6 },
	{ id = "golf", name = "Mount Hailes Golf Course", x = -1137.4, y = 5274.2, z = 35.0 },
	{ id = "refinery", name = "A. C. Refinery", x = -2994.9, y = 3407.5, z = 15.9 },
	{ id = "sawmill", name = "Moreau Sawmill", x = -3519.8, y = 7559.4, z = 74.8 },
	{ id = "stripmine", name = "Strip Mine", x = -2845.3, y = 7422.1, z = 71.2 },
	{ id = "walker", name = "Walker Farm", x = -4739.3, y = 4143.5, z = 43.8 },
	{ id = "hornback", name = "Hornback Farm", x = -5108.7, y = -1791.0, z = 7.9 },
}

D.hospitals = {
	{ id = "vch", name = "Vice City Hospital", x = -1100.2, y = 947.0, z = 6.6 },
	{ id = "vitus", name = "St. Vitus Medical Center", x = 1036.6, y = 2105.6, z = 4 },
	{ id = "capri", name = "Capri Regional Medical Center", x = -6876.5, y = -123.4, z = 4 },
	{ id = "adams", name = "Adams-Olsen Medical Center", x = -2958.1, y = 4498.4, z = 25 },
	{ id = "west", name = "Donald West Medical Center", x = -1418.0, y = 2873.2, z = 10 },
}

D.sights = {
	{ id = "beach", name = "Vice Beach", x = 2060, y = 1100, z = 5 },
	{ id = "vercetti", name = "Vercetti Estate", x = 906.3, y = 661.1, z = 5 },
	{ id = "cruise", name = "the Lazaretto cruise ship", x = 340.5, y = -289.5, z = 38 },
	{ id = "oceanarium", name = "Vice City Oceanarium", x = 0.3, y = -1754.0, z = 5 },
	{ id = "stiltsville", name = "Stiltsville", x = -645.9, y = -3249.7, z = 5 },
	{ id = "downtown", name = "the downtown skyline", x = -600, y = -520, z = 190 },
	{ id = "prison", name = "Leonida State Prison", x = -5183.7, y = 1640, z = 27 },
	{ id = "firewatch", name = "the Stone Hills firewatch tower", x = -4253.1, y = 6546.5, z = 280 },
	{ id = "switchback", name = "Switchback Point", x = -2674.2, y = 6286.9, z = 196 },
	{ id = "sharktooth", name = "Sharktooth Island", x = 155.9, y = 5289.8, z = 5 },
}

-- Convoy routes, by road: the ends snap to the nearest road at run time.
D.convoys = {
	{ from = { name = "Port VC", x = 236.5, y = -348.0, z = 5 }, to = { name = "Rockridge", x = -1052.9, y = 912.1, z = 6 } },
	{ from = { name = "Boone Speedway", x = -3133.0, y = -3430.2, z = 9 }, to = { name = "Mariana Airfield", x = -4106.5, y = -2917.1, z = 3 } },
	{ from = { name = "A. C. Refinery", x = -2994.9, y = 3407.5, z = 16 }, to = { name = "Ambrosia Raceway Park", x = -2978.9, y = 4638.7, z = 25 } },
}

-- Sea lanes off the east coast. Checked for water before anything is put there.
D.lanes = {
	{ from = { name = "the southern sea lane", x = 2700, y = -1500, z = 0 }, to = { name = "the northern sea lane", x = 2700, y = 900, z = 0 } },
	{ from = { name = "the outer reef", x = 2900, y = 1700, z = 0 }, to = { name = "the shipping lane", x = 2800, y = -700, z = 0 } },
}

-- Things that stand where an aircraft would like to be, found in the game.
D.obstacles = {
	{ x = -2625.7, y = -209.8 }, -- the taxiway A sign at Vice City International
}

D.weather = {
	fair = { key = "clear", label = "Clear", wind = 2, chop = 0.15 },
	cloudy = { key = "overcast", label = "Overcast", wind = 5, chop = 0.35 },
	rain = { key = "rain", label = "Rain", wind = 8, chop = 0.6 },
	fog = { key = "foggy", label = "Fog", wind = 1, chop = 0.1 },
	storm = { key = "thunderstorm", label = "Thunderstorm", wind = 12, chop = 1.0 },
	hurricane = { key = "hurricane", label = "Hurricane", wind = 12, chop = 1.0 },
}

D.modes = {
	{ id = "airline", name = "Commercial Airline", desc = "Fly a jumbo jet between airports. Keep the cabin comfortable and handle what comes up." },
	{ id = "vip", name = "VIP Helicopter", desc = "Private pick-ups from rooftops across Vice City." },
	{ id = "charter", name = "Private Jet Charter", desc = "Business jets, demanding clients, plans that change mid-air." },
	{ id = "escort", name = "Military Escort", desc = "Keep a cargo plane, a boat or a road convoy alive until it gets there." },
	{ id = "sky", name = "Sky Dominion / Dogfight", desc = "Dogfights in a fighter jet: alone, with wingmen, or five against five." },
	{ id = "strike", name = "Seek and Destroy", desc = "Hunt convoys, shipments and stash spots from a jet or a helicopter. One good hit can set off the lot." },
	{ id = "cargo", name = "Cargo & Smuggling", desc = "Honest freight, or a low run under the radar for a lot more." },
	{ id = "medevac", name = "Medevac", desc = "Reach the casualties, one or a few, then the hospital, fast and smooth." },
	{ id = "storm", name = "Storm Recon", desc = "Fly instruments through a storm front, one sensor point at a time." },
	{ id = "tour", name = "Sky Tour", desc = "Show tourists the sights. Slow, low and level." },
	{ id = "passenger", name = "Fly as a Passenger", desc = "Buy a ticket, sit back, and get off at another airport." },
}

-- Sky Dominion. waves: { how many, skill 0 to 1, how many of them are helicopters }. wings: who flies with you.
-- post: they came for the airfield below. guest: an airliner in the middle of it; taken: by hijackers.
D.sky = {
	{ id = "wolf", name = "Lone Wolf", worth = 1.2, secs = 210, waves = { { 2, 0.35 }, { 2, 0.45 }, { 1, 0.75 } },
		brief = "Two bandits on patrol. You're alone up there. Get behind them.", won = "Sky's clear. That was all you. Come home." },
	{ id = "wing", name = "Wingmen", worth = 1.25, secs = 200, wings = 2, waves = { { 3, 0.4 }, { 3, 0.55 } },
		brief = "Bandits ahead. Your wingmen will pick their own. Good hunting.", won = "That's the last of them. Bring your wing home." },
	{ id = "five", name = "Five on Five", worth = 1.6, secs = 260, wings = 4, waves = { { 5, 0.5 } },
		brief = "Five of them, five of you. Whoever owns the sky goes home.", won = "The sky is ours. Outstanding work." },
	{ id = "hijack", name = "Hijack", worth = 1.5, secs = 220, wings = 1, taken = true, guest = "Airliner", waves = { { 2, 0.45 }, { 2, 0.6 } },
		brief = "Hijackers have an airliner, with fighters guarding it. Take the fighters. Do not hit the airliner!",
		won = "They're giving up. The airliner will follow our tanker in.", lost = "The airliner was shot down." },
	{ id = "base", name = "Base Defense", worth = 1.4, secs = 230, wings = 1, post = true, waves = { { 3, 0.35, 2 }, { 3, 0.5, 1 } },
		brief = "They're strafing the field. Jets and helicopters. Get them off it!", won = "They're gone. The base owes you one.", lost = "The airfield took too much damage." },
	{ id = "clear", name = "Clear Skies", worth = 1.3, secs = 200, wings = 1, guest = "Airliner", waves = { { 2, 0.4 }, { 2, 0.5 } },
		brief = "Bandits are harassing an airliner. Draw them off and take them down.", won = "The airliner is safe. They'll be talking about you on board.", lost = "The airliner was shot down." },
}

-- Seek and Destroy. What stands at a target, the big one first: few models at a time, so little has to be loaded.
D.strike = {
	kinds = { "weapons", "drugs", "stash" },
	name = { weapons = "Weapon convoy", drugs = "Drug shipment", stash = "Stash spot" },
	cars = { weapons = { "truck", "mesa" }, drugs = { "mule", "burrito" }, stash = { "benson", "speedo" } },
}

-- Uniforms. m, f: a character of the game who wears it, for Jason and for Lucia.
-- The game has no female airline or navy pilot, so Lucia gets the closest uniform there is.
D.looks = {
	{ id = "captain", label = "Airline Captain", m = "0x4C7734F50820B5A9", f = "0x63F6990A2891EF6A" }, -- vise-validate: model-hash
	{ id = "island", label = "Island Captain", m = "0x2DC8B5A4BD0C556B", f = "0x63F6990A2891EF6A" }, -- vise-validate: model-hash
	{ id = "executive", label = "Executive Pilot", m = "0x338C29CB996D7D58", f = "0x1DB6838691F188B1" }, -- vise-validate: model-hash
	{ id = "bush", label = "Bush Pilot", m = "0xA7B8976C35D998B8", f = "0x3CBFCE2AD8D44D7A" }, -- vise-validate: model-hash
	{ id = "school", label = "Flight Instructor", m = "0xC1DDD3ED8A670316", f = "0xFC3A5AFED4E3E575" }, -- vise-validate: model-hash
	{ id = "navy", label = "Navy Flight Suit", m = "0x6CDD53B4F85A54FC", f = "0x12CD96FF8452592A" }, -- vise-validate: model-hash
	{ id = "coast", label = "Coast Guard Crew", m = "0x7C1609848CA49D85", f = "0x12CD96FF8452592A" }, -- vise-validate: model-hash
	{ id = "medic", label = "Air Medic", m = "0x903978ED51A7B94A", f = "0x6134999300302880" }, -- vise-validate: model-hash
}
-- "Match the Contract": by job, then by the part of Leonida it starts in. Two choices take turns.
D.dress = {
	airline = { any = { "captain" }, keys = { "island", "captain" } },
	charter = { city = { "executive", "captain" }, country = { "bush", "school" }, keys = { "island" }, any = { "captain" } },
	vip = { city = { "executive", "captain" }, beach = { "island", "executive" }, any = { "executive" } },
	cargo = { country = { "bush" }, any = { "bush", "school" } },
	tour = { country = { "bush", "school" }, keys = { "island" }, beach = { "island", "school" }, any = { "school" } },
	escort = { any = { "navy" } },
	sky = { any = { "navy" } },
	strike = { any = { "navy" } },
	storm = { any = { "coast" } },
	medevac = { any = { "medic" } },
}
local AREA = { vcia = "city", milezero = "keys", southpoint = "keys", mariana = "keys", edwards = "country" }
-- city, beach, keys or country, from where a contract starts.
function D.area(place)
	if AREA[place.id] then return AREA[place.id] end
	for _, r in ipairs(D.roofs) do if r.id == place.id then return place.x > 900 and "beach" or "city" end end
	return "country"
end

function D.find(list, id)
	for _, v in ipairs(list) do
		if v.id == id then return v end
	end
	return nil
end

return D
