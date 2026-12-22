--!nonstrict
-- Copyright (c) 2026 ywsav. All rights reserved. Not open source, do not reuse or re-upload: see LICENSE.txt.
-- What the pilot words mean and what to do, in plain language. Shown under Pilot Terms in the menu.
return function(alt)
	return {
		{ "Tower Fly-By", "Your wheels light looks wrong. Fly past the airfield low, below " .. alt(150) .. ", so the tower can look at your wheels. Don't land yet. They'll clear you afterward." },
		{ "Go-Around", "Don't land this time. Climb, fly on past the runway to the marker, then turn back and try again." },
		{ "Holding", "Fly circles around the marker, above the height shown, until the bar fills. Then you're cleared to land." },
		{ "Diverting", "Land at a different place than planned. Follow the new marker." },
		{ "Ground Stop", "Takeoffs are paused. Stay parked and wait. You're paid for the delay." },
		{ "Clearance", "Permission to go. Wait until the card says cleared, then add power." },
		{ "Touch Down and Stop", "A landing counts once you've flown there, landed inside the marked area and stopped." },
		{ "Bandit", "An enemy aircraft. Red on the radar. Your wingmen are green, an airliner is amber." },
		{ "Lock", "Keep a bandit in front of your nose until it says LOCKED, then fire. The missile follows it. You carry six and get a new one every 12 seconds." },
		{ "Break", "Turn as hard as you can toward the side that's called out. Whoever is behind you can hardly hit you while you do." },
		{ "Gear", "Your wheels. Down before you land, up after you take off." },
		{ "Flaps", "Extra wing for flying slowly. They help on takeoff and landing." },
		{ "Runway Number", "Which way the runway points, in tens of degrees. Runway 09 points east, 27 west, 36 north." },
		{ "Cruise", "The height to fly at between airports. The guide shows a good one for the job and the weather. It never costs you pay." },
		{ "Final", "The last straight part before you land, lined up with the runway." },
		{ "Headwind and Tailwind", "Wind from the front slows you down and helps you land. Wind from behind pushes you along." },
		{ "Turbulence", "Bumpy air. Slow down and keep the wings level to keep your passengers happy." },
		{ "Storm Cell", "One thunderstorm. Flying around it is smoother, flying through it can pay a bonus." },
		{ "Knots", "Flying speed. 100 knots is about 115 mph or 185 km/h." },
		{ "Comfort", "How smooth the ride has been. Hard turns, dives and rough landings lower it, and your pay with it." },
		{ "Callsign", "Your name on the radio, like Leonida 412." },
	}
end
