--!nonstrict
-- Copyright (c) 2026 ywsav. All rights reserved. Not open source, do not reuse or re-upload: see LICENSE.txt.
-- What is aboard, and who. Pay follows value and danger: a crate of oranges is not a case of cash.
-- Pure data and a little arithmetic, no game calls. risk 1 to 5. mult multiplies the contract's pay.
local G = {}

-- Honest freight. care: how much a rough ride costs (the normal is 0.2). heavy: it can shift in flight.
G.freight = {
	{ id = "citrus", label = "Crates of citrus", mult = 0.88, risk = 1 },
	{ id = "mail", label = "Mail sacks", mult = 0.92, risk = 1 },
	{ id = "parts", label = "Boat engines", mult = 1.0, risk = 2, heavy = true, line = "Two boat engines on the floor. If those slide, you'll know about it." },
	{ id = "seafood", label = "Fresh seafood", mult = 1.0, risk = 2, rush = 0.92, line = "It's on ice and the ice is melting. Don't hang about." },
	{ id = "fish", label = "Live tropical fish", mult = 1.08, risk = 2, care = 0.5, line = "They're alive back there. Gentle hands, please." },
	{ id = "screens", label = "Hospital scanners", mult = 1.18, risk = 3, care = 0.6, heavy = true, line = "Worth more than the aircraft. Fly it like glass." },
	{ id = "art", label = "Gallery paintings", mult = 1.25, risk = 3, care = 0.7, line = "Insured for millions. Nobody wants to test that." },
}
-- Low runs. More risk means the radar finds you faster and more police come when it does.
G.contraband = {
	{ id = "smokes", label = "Untaxed cigarettes", mult = 0.85, risk = 1 },
	{ id = "fakes", label = "Fake designer bags", mult = 0.9, risk = 1 },
	{ id = "reptiles", label = "Smuggled reptiles", mult = 0.98, risk = 2, care = 0.4, line = "Don't open the tubs. Don't tip the tubs. Don't ask about the tubs." },
	{ id = "weed", label = "Bales of weed", mult = 1.0, risk = 2 },
	{ id = "cash", label = "Bags of cash", mult = 1.14, risk = 3, line = "It's been counted. Twice." },
	{ id = "pills", label = "Bootleg pills", mult = 1.14, risk = 3 },
	{ id = "guns", label = "Crates of guns", mult = 1.28, risk = 4, heavy = true, line = "Heavy, and worth ten years. Stay low." },
	{ id = "white", label = "Bricks of coke", mult = 1.4, risk = 5, line = "Everybody wants this one. The feds most of all." },
}
-- Escorts: what the plane, boat or convoy carries. risk decides how many times they come for it.
G.convoy = {
	{ id = "relief", label = "Hurricane relief", mult = 0.85, risk = 1, waves = 1 },
	{ id = "vaccine", label = "Medical supplies", mult = 0.94, risk = 2, waves = 2 },
	{ id = "chips", label = "Microchips", mult = 0.98, risk = 3, waves = 2 },
	{ id = "evidence", label = "Seized evidence", mult = 1.03, risk = 3, waves = 2, line = "Somebody would rather this never reached a courtroom." },
	{ id = "gold", label = "Gold bullion", mult = 1.1, risk = 4, waves = 3, line = "Gold. Word is out already. Expect company." },
	{ id = "rockets", label = "Military hardware", mult = 1.17, risk = 5, waves = 3, line = "If this goes missing we're all on the news. Nobody gets near it." },
}
-- Medevac triage, the way a dispatcher gives it.
G.triage = {
	{ id = "green", label = "Priority 3, stable", mult = 0.92, risk = 1, rush = 1.1 },
	{ id = "yellow", label = "Priority 2, serious", mult = 1.0, risk = 3 },
	{ id = "red", label = "Priority 1, critical", mult = 1.08, risk = 5, rush = 0.9, line = "Priority one. Every minute counts on this one." },
}
-- Who charters you. Invented people, no real names. models: who they look like. guard: they travel with security.
-- hello and bye are their words. wants: "smooth" or "fast", worth a tip.
G.clients = {
	{ id = "tycoon", label = "Property tycoon", mult = 1.12, risk = 4, guard = true, wants = "smooth", models = { "0x5E71AA00C46D8770", "0xC0234446BB032630" }, -- vise-validate: model-hash
		hello = "I own that building. And that one. Take us up, I'll point out the rest.", bye = "Perfect. I'm buying the company. Kidding. Probably." },
	{ id = "casino", label = "Casino owner", mult = 1.12, risk = 4, guard = true, wants = "fast", models = { "0x7059B405E39238C3", "0x37E46824DE0001A9" }, -- vise-validate: model-hash
		hello = "Time is money, and I have plenty of one of them.", bye = "House always wins, friend. Today, so did you." },
	{ id = "heiress", label = "Hotel heiress", mult = 1.08, risk = 3, guard = true, wants = "smooth", models = { "0x9E64B8BEF9416991", "0x99639DB7E96597F0" }, -- vise-validate: model-hash
		hello = "Don't spill my drink and we'll be great friends.", bye = "Not one drop. I'm telling everyone about you." },
	{ id = "dealer", label = "Art dealer", mult = 1.03, risk = 2, wants = "smooth", models = { "0x702D0B73C40FB133", "0x2AE01AB3BD591774" }, -- vise-validate: model-hash
		hello = "I'm holding something priceless. No sudden moves.", bye = "It survived. More than I can say for my last pilot's career." },
	{ id = "lawyer", label = "Defense attorney", mult = 1.0, risk = 2, wants = "fast", models = { "0x37E46824DE0001A9", "0x05FE32FB3876D61D" }, -- vise-validate: model-hash
		hello = "Court starts in half an hour. My client is guilty, so please, be quick.", bye = "On time. I may actually win this one." },
	{ id = "producer", label = "Record producer", mult = 1.0, risk = 2, wants = "smooth", models = { "0x65A0119E29FDFD3D", "0x5937DFEB3631FAB4" }, -- vise-validate: model-hash
		hello = "Hear those blades? That's a beat right there.", bye = "That landing? That's going on the album." },
	{ id = "broker", label = "Yacht broker", mult = 0.94, risk = 1, wants = "smooth", models = { "0xA2EFDCFD54060A34", "0xF445696978A971D6" }, -- vise-validate: model-hash
		hello = "Usually I go by boat. Today I'm late.", bye = "Faster than a boat. Don't tell my customers." },
}
-- A family on a private jet: grown-ups of different ages, each with their own pace.
G.family = { id = "family", label = "Family of four", mult = 1.0, risk = 2, wants = "smooth", family = true,
	hello = "Everybody wave at the house! Grandpa, that's not our house.", bye = "Say thank you to the captain, everybody. Grandpa! Your bag!" }

G.RISK = { "Low risk", "Low risk", "Some risk", "High risk", "Very high risk" }

local function pick(list, rnd) return list[math.min(#list, math.floor(rnd() * #list) + 1)] end
G.pick = pick

-- Gives a contract its load or client. Returns the pay multiplier.
function G.assign(c, rnd, want)
	local list
	if c.mode == "cargo" then list = c.low and G.contraband or G.freight
	elseif c.mode == "escort" then list = G.convoy
	elseif c.mode == "medevac" then list = G.triage
	elseif c.mode == "vip" then list = G.clients
	elseif c.mode == "charter" then list = G.clients end
	if not list then return 1 end
	local l = c.mode == "charter" and rnd() < 0.4 and G.family or pick(list, rnd)
	if want then
		for _, v in ipairs(list) do if v.id == want then l = v end end
		if want == "family" and c.mode == "charter" then l = G.family end
	end
	c.load = l
	if c.mode == "vip" or c.mode == "charter" then
		c.client = l
		if l.family then c.pax = 4 elseif l.guard then c.pax = 2 end
	end
	if l.waves then c.waves = l.waves end
	return l.mult
end

-- Radar: how fast it notices, and how many stars when it does.
function G.radar(c)
	local risk = c.load and c.load.risk or 2
	return 0.7 + 0.15 * risk, risk >= 5 and 4 or risk >= 3 and 3 or 2
end

return G
