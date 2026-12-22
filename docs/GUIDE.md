# Leonida Air: the full guide

[Uniforms](#wardrobe) · [Flying with your partner](#flying-with-your-partner) · [Jumbo flights](#jumbo-flights) · [Map](#airport-map) · [Departures](#departure) · [Settings](#settings) · [Troubleshooting](#troubleshooting)

## Wardrobe

You change into a pilot uniform a few seconds after accepting a contract, and back into your own clothes once you're on foot after it ends. Open **Wardrobe** in the menu to change this.

| Setting | What it does |
| --- | --- |
| On Contracts | **My Uniform** (the default), **Match the Contract** or **My Own Clothes** |
| My Uniform | Airline Captain, Island Captain, Executive Pilot, Bush Pilot, Flight Instructor, Navy Flight Suit, Coast Guard Crew or Air Medic |
| Try It On | Puts My Uniform on right now, no contract needed |
| Back to My Own Clothes | Changes you back |

**Match the Contract** goes by the job, then by where it starts: suits downtown, whites at the beach and in the Keys, bush gear upcountry, a flight suit for escorts, coast guard for storms and a medic uniform for medevac. Where two fit, they take turns. Passenger trips always keep your own clothes.

How it works: a character who wears that uniform is created behind you, hidden, and removed once their clothes are copied. Your head, hair and body stay yours. Clothes come from the game, so the exact shirt or hat can vary. The game has no female airline or navy pilot, so Lucia wears the yacht captain and coast guard uniforms for those. If you save while in uniform, the mod tries to change you back on the next load; if it can't, use any wardrobe.

## Flying with your partner

When Jason and Lucia are together (within 40 m), the other one comes along as co-pilot. Nothing to set up; **Settings > Fly With Your Partner** turns it off.

- They change into the same uniform as you, then back when you do.
- They get the front passenger seat before any passenger does. If they can't walk to it in time, they're seated when boarding ends.
- The co-pilot's radio lines come from them, by name.
- Rooftop jobs take them up in the elevator too. On passenger trips they fly with you.
- A single-seat aircraft leaves them behind, and they say so.
- They get out after you do when the contract ends.
- Swapping characters ends the contract without counting as a failure. If you were in the air, the one at the controls is told to keep flying.

The mod only seats, moves and dresses your partner. It never deletes them, and never removes an aircraft with them in it.

## Jumbo flights

Commercial Airline and Fly as a Passenger run between **Vice City International** and **Mile Zero Air Station**. Mile Zero is a military field. H J Edwards remains open for smaller jobs.

1. Follow the Leonida Air pin to the airport. It marks the field, not a surveyed runway end.
2. Stand on foot on the painted centerline near one end of the longest clear runway. Turn your character until **Takeoff direction** is centered down the runway. The preview is 200 m ahead.
3. Hold **Y** or **D-pad Right** for **Line up jet** or the displayed ticket price. Release and stand still. Use **Realign** to stop the check, or cancel the contract from the menu.
4. If the check passes, the plane appears 52 m ahead, facing the preview. Walk toward it and hold **Take the controls** when prompted. In passenger mode the pilot flies. A failed check lets you line up again without a fare.
5. Visually check the whole runway before starting the roll. Terrain and obstacle samples cannot identify pavement, guarantee full takeoff distance or exclude moving traffic. If a jet faces the wrong way, cancel and keep the runway line in vise.log for diagnosis.

Commercial flights always use a fresh lineup. Existing jumbo parking spots and occupied aircraft are ignored. Smaller aircraft retain their usual parking search and saved spots.

## Airport map

| Symbol | Meaning |
| --- | --- |
| White jet on navy with a mint ring | Commercial airport |
| Dark prop plane on mint | Local airfield |
| Gold fighter on a shield | Mile Zero Air Station |
| Large gold jet pin | Current departure or destination |

The Leonida Air filter and airport names use VISE's map and text support. The active pin replaces the ordinary airport icon. With the custom pin available, the mod leaves the game's road waypoint alone. If VISE cannot register a badge, ordinary markers remain available. The fallback only sets a normal waypoint when the start is at least 150 m away and you have no personal waypoint. **Settings > Airfields on the Map** hides background airports while keeping the active objective visible.

## Departure

The briefing shows the route, forecast, load and base pay or ticket. Wait for the crew, watch the loading count, and start rolling or lift once cleared. Remain parked during boarding. NPCs use the game's walking, entry and exit tasks. Up to four people are under the mod's control at once. A jumbo's full manifest uses a counter. Aircraft without passenger seats get a walk-up to the aircraft instead of an unsafe seat request.

| Contract | What to expect |
| --- | --- |
| Airline | Cabin crew and staggered groups of passengers |
| VIP and Charter | A client and guard, plus ground staff when space permits |
| Escort | Military crew, scramble clearance and rendezvous |
| Cargo | Ground operator and loading progress, with a shorter, quiet low run |
| Medevac | Priority clearance followed by a separate casualty pickup |
| Storm and Tour | Sensor or instrument checks, plus tourists on the sightseeing flight |
| Passenger | Gate boarding, cabin seat and captain's announcement. A fade covers the transition to climb because runway alignment and AI ground takeoff have not been verified. |

Boarding falls back to available seats after 13 seconds. A departure has a 32-second overall limit once the briefing begins. Cancelling a purchased passenger flight before departure refunds the fare. If the wallet refuses the refund, it is recorded for the next payout.

If the automatic parking search for a smaller aircraft fails, stand near a clear runway, face along it and select **Airfield Tools > Bring My Aircraft Here**.

## Pay and rank

**Base pay** is a rate for each minute the job is expected to take, so long jobs pay more.

| Job | Per minute |
| --- | --- |
| Military Escort | $260 |
| Commercial Airline, Medevac | $240 |
| Storm Recon | $230 |
| VIP Helicopter, Private Jet Charter | $220 |
| Cargo | $190 |
| Sky Tour | $180 |

A low cargo run pays 1.5 times as much, and storm or hurricane weather adds 15%.

**Your flying** moves that up or down: landing, time, passenger comfort, damage, escort condition, radar heat and event bonuses. The result stays between 25% and 135% of base pay.

**Variety pays.** The same kind of job back to back pays 10% less, then 20%, then 30%. Flying anything else resets it.

**Rank** adds 1% each, up to 29% at rank 30. Experience never drops.

In the simulator, a flawless pilot makes roughly $18,000 to $28,000 an hour at rank 1, and a careless one $4,000 to $7,000. [How that compares with other jobs](../README.md#the-economy).

## Settings

| Setting | Choices |
| --- | --- |
| Contracts Set the Weather | On or off |
| In-Flight Events | None, Normal or Busy |
| Passengers | Easygoing, Normal or Picky |
| Pay | Low, Normal or High ([what each pays](../README.md#the-economy)) |
| Airfield Clearance | On keeps the police off you at airfields during a contract |
| Fly With Your Partner | On or off |
| Metric Units | On or off |
| Flight Strip | Shows or hides the flight display |
| Airfields on the Map | Shows or hides airports you aren't using |

## Troubleshooting

**The menu doesn't open.** Look in `vise.log` for `flight_deck: ready`. If it isn't there, check that VISE is 0.9.5 or later. If the log says there are too many scripts, raise `max_scripts` under `[luau]` in `vise.ini`.

**No aircraft appears.** Stand near a clear stretch of runway, face along it, and use **Airfield Tools > Bring My Aircraft Here**.

**The jumbo runway check fails.** Move back onto the centerline and face straight down the runway. Traffic on the runway also stops it.

**The uniform didn't change.** You need to be on foot. Try **Wardrobe > Try It On** somewhere quieter.

**Your own clothes didn't come back.** Use **Wardrobe > Back to My Own Clothes**. If that can't do it, any wardrobe in the game will.

**The game crashed.** Copy `vise.log` before you relaunch, then open an issue with it attached.
