# Changelog

## 0.11.1 - 2026-12-23

### Fixed
- **Your helicopter lands on the helipad.** On some roofs it was set down on a level spot beside the pad. The elevator now measures the whole roof and finds the raised pad itself, on every rooftop. Spots saved by older versions are looked for again.
- ShoreFront HQ was listed about 40 m too high.

## 0.11.0 - 2026-12-23

### Added
- **Paid into your bank.** Contract money goes straight to your bank account, with a payment notice on your phone. If the account is full or can't be reached, the rest goes to your wallet.
- **Helipads are kept clear.** Empty vehicles parked on a rooftop pad are moved out of the way before your helicopter arrives, and again on the roof you fly to. Vehicles with somebody in them stay. At airfields the exact spot your aircraft needs is cleared too, but never the vehicle you drove last.
- The Decker Crake counts as a helicopter you can bring to a contract yourself.

### Changed
- **Your own cannon looks like the cannon.** The yellow lines that were painted over it are gone: what you see now are the game's own shells. Other jets fire short, hot streaks that get thinner and fainter with distance.
- **Missiles leave from under the wings**, left and right in turn. They drop off the rail first, then the motor lights and the smoke starts.
- The elevator looks for the painted pad first and says "Going up" while the screen is black.
- When the clients are already in their seats, no assistant is left standing beside the helicopter.

### Fixed
- Contract pages were drawn on top of the list behind them, which also cut off the highlight. There's one page at a time now, and Back returns to the list.
- On Limit Tower the helicopter could end up on the edge of the roof, because another one stood on the pad.
- Using another mod's teleport during the elevator ride no longer leaves you off the roof.
- Contract weather is now held in place instead of slipping every 40 seconds or so.
- Airfield icons that vanished while a save was loading come back by themselves.

## 0.10.2 - 2026-12-22

### Added
- **Seek and Destroy.** A new kind of contract against targets on the ground, in a jet or an armed helicopter. Destroy them, then land to get paid.
  - One target: a weapon convoy, a drug shipment or a stash spot, with one to five vehicles.
  - Two or three places, one after the other, each a different size.
  - A stronghold: one area with four to six targets close together. Come around as often as you need.
- Some targets drive along the road, others are parked.
- **Chain reactions.** Vehicles that stand close together set each other off, one after another. Three or more from one hit pays a bonus.
- Only vehicles count as targets, never single people. The one thing that shoots back is a missile launcher at strongholds and some single targets. It warns you first: turn hard or get low, or destroy it.
- The radar and missile lock work as in Sky Dominion, and point you to the closest target that's left.
- **Missiles you can see.** Yours, your wingmen's and the bandits' really fly, follow their target and trail smoke. When a pilot dodges, you see the jet break away and the missile go past.
- **Guns you can see.** Every jet that fires has flashes at the nose and glowing rounds.
- **Damage you can see.** Hits throw sparks and shake your view. A hurt jet smokes, then burns, yours included.
- **Radio voices.** In Sky Dominion and Seek and Destroy you hear the radio: briefings, kills, missile warnings and which way to break. New recordings, not the game's actors. **Settings > Radio Voices** has On, Quiet and Off.
- **Explosive cannon.** In Sky Dominion and Seek and Destroy your jet fires explosive shells: a short burst brings down a bandit, and strafing a target sets it off.
- **Aim assist.** Your guns get some help when a target is close to your sight, and missiles follow whatever you locked.
- If your partner flies their own jet, the radar panel says so and tells you what they're doing.
- **Fuel in dogfights.** Low on fuel, or after a very long fight, everybody breaks off and lands. Get fuel, missiles and repairs and go back up for whoever is left, or finish there and take your share of the pay.
- **Airfield Tools > Refuel My Aircraft** fills the tank of whatever aircraft you're in, even in the air.
- **Settings > Fuel**: turn it off and your contract aircraft never runs low, and nobody has to land for fuel.
- **Medevac with two or three casualties.** Two or three people to load, more pay, and Dispatch tells you how many.
- **Airfield Tools > Change Air Ambulance Look** goes through the ten looks the game has for the helicopter. The one you stop at stays.
- **Extras on every contract**: bad weather, long flights, more casualties, short notice. Each is listed with its share before you accept.
- **Outstanding work pays.** Five stars add 25%, four stars 10%, and ace pilots add 20% to a dogfight.
- Already flying a fighter? Sky Dominion and Seek and Destroy start right away instead of sending you to the airfield first.
- **Settings > Guided Missiles**: My Button, or Automatic to have them fire by themselves once locked.

### Changed
- **Every job pays much more**, about half again as much per minute. The hardest dogfights, ground strikes and medevacs pay up to 1.6 times that, and risky loads are worth more. Extremely good work there now passes $10,000 a flight.
- Travel pay, short runways and rooftops pay half again as much. Flying the same kind of job in a row costs 5%, 10%, then 15%, instead of 10%, 20% and 30%.
- **Medevac uses emergency helicopters**, not civilian ones. A bigger one only comes when there are too many casualties for the air ambulance, and Dispatch says why.
- **The medic rides at the open door and the casualties sit inside.**
- **Casualties look it.** Wounds are layered, the worst cases the most, and the rain doesn't wash them clean.
- Fire a locked missile with your jet's own fire button, or L1 + R1 (LB + RB). What you have selected counts: with the cannon, the fire button only fires the cannon, and with missiles only missiles. L1 + R1 fires a missile either way. D-pad Right opened the character wheel in the middle of a fight. The wheel now also stays shut whenever the mod asks for D-pad Right in the air.
- Boarding a big airliner: more passengers, walking quicker, and the door waits for the ones on their way. Anybody left outside walks off instead of vanishing.
- Your wingmen, and your partner in their own jet, join while you are still on the runway instead of long after takeoff.
- Bandits and wingmen can keep up with you now. The game had been holding them to about 210 mph.

### Fixed
- Finding a place to park your plane could take well over a minute on a small airfield with a lot standing around. In the simulator it is now about six times as fast.
- Bandits and wingmen shook, most of all after the character wheel had slowed time down.
- The weather of a contract kept popping to something else and back, on every kind of flight.
- Wingmen rocked from side to side while they flew next to you.

## 0.9.0 - 2026-12-22

### Added
- **Sky Dominion: dogfights in a fighter jet.** A new kind of contract with six missions. You take off from an airfield, fly to the fight, win it, and land again to get paid.
  - Lone Wolf: five bandits in three waves, and nobody but you.
  - Wingmen: you and two others against six.
  - Five on Five: exactly that.
  - Hijack: shoot down the fighters around a hijacked airliner, then fly beside it until it gives up. Don't hit the airliner.
  - Base Defense: jets and helicopters are strafing an airfield. Get them off it.
  - Clear Skies: bandits are harassing an airliner. Draw them off.
- Enemy pilots that chase, lead their shots, break when you get behind them, and make mistakes. They fly about as fast as you do, and no more than two go for you at once. **Settings > Enemy Pilots** has Easy, Normal and Ace.
- A radar above the flight card: bandits red, your wing green, with the clock direction, distance, missile lock, and a warning that says which way to break when somebody is behind you.
- Hold a bandit in front of you until it says LOCKED, then fire a missile. Your jet's own guns and missiles count as well.
- **Your partner gets a jet too.** If the fighter has no seat for Jason or Lucia, they join you in the air in their own, in Sky Dominion and on air cargo escorts, and go after attackers.
- Pilot Terms explains Bandit, Lock and Break.

## 0.8.8 - 2026-12-22

### Added
- VIPs bring a bodyguard who rides in the back. When your partner is along, they do that job instead.
- The landing guide draws the whole way in: a green straight line in front of the runway, long enough to slow down and settle, and an amber curve gentle enough to keep passengers comfortable. It follows your speed and position, and picks the end of the runway that's quickest to reach.
- Throttle tips while you land: when to take the gas off, about how much to give, the speed to aim for, and a warning when you sink too fast.
- **Contract Info** in the menu shows everything about the job you're flying.
- Too hard to land on the roof? Put down in a parking lot or any open spot within about 590 ft (180 m) of it. The job pays in full, and the rooftop bonus is only for the roof.

### Changed
- Clearer contract list: three at a time in the side panel, so you still see the game. Each has its name and pay, then where it starts, the weather, what you carry and any landing bonus. Select one for all the details, then accept it. **Refresh** is at the bottom of every list.
- Landing bonuses are real money now: $800 for a short runway, $1,600 for a very short one, $500 for a roof and $1,000 for a tight one, before the Pay setting.
- Event bonuses are worth twice as much and come on top of the pay limit instead of disappearing into it, up to 45% of the contract.
- The payday card shows up to eight lines and puts the biggest ones first in line, so bonuses no longer hide under "Other".
- Long names on the flight card get smaller letters instead of being cut off.

### Fixed
- On low runs the landing guide told you to climb, straight into the radar. Now it keeps you under the radar until you're close to the airfield.
- If you were already on the roof, for example by teleport, the mod could still tell you to take the elevator.
- People near a waiting, loading or landing aircraft should no longer panic and run away.

## 0.8.7 - 2026-12-22

### Added
- A normal map waypoint is set when you accept a contract, and again for each stop you fly to. Take it off whenever you like. A waypoint you had before comes back after the contract. **Settings > Set Waypoints** has Every Stop, To My Aircraft and Off.
- A military crew member flies along on escorts, with or without your partner, if the aircraft has a free seat. **Settings > Escort Crew Member** has Always, When Alone and Off.
- **Landing guide.** A small panel above the flight card shows the runway as you approach in a plane. It tells you which way to turn, when you're lined up, and whether you're too high or too low, so you don't need the map to plan it.
- **Recommended altitude.** The same panel shows a good cruising height for the job and the weather, such as above the clouds for airliners or below them for helicopters. It's also in **Contract Details**. It's only advice and never costs you pay. **Settings > Landing and Altitude Guide** switches the panel off.
- **Short runway bonus.** Landing a plane where the runway is short for it pays about 8% of the contract extra, or 16% where it is very short. Diversions count. A hard landing doesn't earn it. **Contract Details** says when a job has one.
- **Rooftop bonus.** Landing on a roof pays about 8% extra, or 16% on a tight one with hardly more room than the helicopter needs.
- **Pilot Terms** in the menu explains every pilot word in plain language. Tower fly-bys, go-arounds and holds now tell you on screen what to do.

### Changed
- The contract list has one line for each contract. Pick one to see its pay, distance, weather and load on a page of its own, then accept it. **Refresh Contracts** is at the top, each list has up to six, and **Contracts Near You** shows one of each kind, nearest first.
- Boat escorts also bring gun boats and jet skis. Attackers now shoot at whoever you protect, and at you when you get close. Only the escort's condition meter counts, as before.
- Your partner and the escort crew member shoot back. Hold an attacker close and in front or beside you and they wear it down.
- Every job pays about 1.4 times as much, on Low, Normal and High.
- New travel pay for the drive to your aircraft, up to $2,400 before the Pay setting. The contract list shows it.
- At big airliners everybody walks to a crew member at the front door, ahead of the wings, instead of to the wheels.
- Guards at airfields and at Mile Zero should stay calm while you're on a contract. The mod now also keeps the restricted area itself from noticing you.

### Fixed
- At small airfields, planes and jets now appear on the runway itself, lined up with it, close to you and usually with the long way ahead. Once in a while they face the other way, if that still leaves plenty of room. Elsewhere, an aircraft with more runway behind it than ahead is turned around.
- An aircraft could be placed far outside a small airfield, even in the trees, when its saved spot or the space around you looked flat enough. Aircraft now only appear on the runway or right beside it, and old saved spots outside the airfield are ignored.
- The plane you came in with is cleared away when you start the next contract there, so it no longer takes up the runway. A plane you're sitting in stays.
- Jet contracts no longer start at Mariana Airfield. Its runway is too short for a jet to take off. You can still land there, for a bonus.
- VIPs could be missing on small rooftops because there was no room for them beside the helicopter. They now stand closer, or are already in their seats.
- Clients and passengers wait on the left of a plane, by the front door, instead of beside the right wing where they got stuck.
- The second medic no longer walks away. Both fly along when there is room for them and the patient.
- Starting the engines could kill people still standing by the aircraft. Everyone on the apron is now protected, and a big airliner waits for the crowd to clear before it starts up.
- The contract's weather is checked while you fly and put back if the game moves on to its own. It is no longer started over at takeoff.

## 0.8.6 - 2026-12-22

### Added
- Big airliners get a proper boarding crowd: up to ten more passengers and two ground crew around the aircraft, besides the ones who take a seat. Nothing waits for them, and they're gone before you roll. Switch it off with **Settings > Airliner Boarding Crowds**.

### Fixed
- The height on the flight card could stay at 20 ft while you were at cloud level, seen on the jumbo. It is now checked against the ground or water below. Events that wait for height, such as bird strikes, diversions and escort attackers, no longer hold back because of it.

### Changed
- New licence. Leonida Air is not open source and all rights are reserved: play it for free, but don't re-upload it, repack it or reuse its code or art without permission. See [LICENSE](LICENSE).

## 0.8.5 - 2026-12-22

### Fixed
- The payday card shows what the Pay setting adds or takes off, so its lines add up.

## 0.8.4 - 2026-12-22

### Added
- Away from your aircraft during a contract? Hold the action button for **Bring me a new aircraft** and carry on from the same leg. No more waiting out the countdown. It costs a little pay.
- **Get a ride to it** when a waiting aircraft is more than about 45 m away, and **Bring one here instead** when it's very far.
- **Airfield Tools > Move My Aircraft** puts a waiting aircraft somewhere else and never uses that spot again.

### Fixed
- Medevac could finish at the pickup when the nearest hospital was next door. Hospitals are now a real flight away, and a landing only counts after you've flown to it.
- Escort boats stay on their lane, steer around piers and no longer jerk about. Bumping into something doesn't damage what you're escorting; only attackers do.
- Aircraft no longer appear on or beside airport signs. The earlier checks looked straight through them.

- Airport guards and staff no longer get suspicious of you while you're on the ground at an airfield on a contract, which could end with the alarm going off. After a contract the cover lasts longer while you're still at the airfield. **No Wanted Level On Contracts** switches both off.

### Changed
- Aircraft appear closer to where you're standing, at Vice City International above all.

## 0.8.3 - 2026-12-22

### Fixed
- Rooftops with a perfectly good helipad no longer say there's no room. The roof is searched in a tight grid instead of wide circles, and the helicopter is put in the middle of the pad.
- If you're already up there, the pad next to you is tried first.
- Planes no longer appear with a taxiway sign or another low obstacle by the wing or in the takeoff path. The full wingspan is swept close to the ground, and so are parking spots saved earlier.
- `vise.log` says why a rooftop was refused.

## 0.8.2 - 2026-12-22

### Fixed
- Rooftop helicopters no longer appear on a ledge beside the building or on top of something. The spot needs clear air all around it, at roof height.
- Each rooftop helicopter is checked while the screen is still black. If it's damaged or standing on something, it's replaced from another spot.
- Clients no longer walk away when the aircraft has no free cabin seat, for instance with your partner in front. They walk up, go inside, and step out again when you arrive.
- An aircraft that breaks before you reach it is replaced instead of ending your contract.

### Changed
- The mod remembers how many seats each aircraft has and picks one with room for everybody when it can.

## 0.8.1 - 2026-12-22

### Fixed
- Clients, passengers and crew are visible. The game creates people hidden, and the mod never showed them, so they boarded and flew unseen.
- The aircraft is no longer called wrecked while it's still gliding.

### Removed
- Engine failures, for now. Lowering engine health makes the game cut the engine dead in mid-air. If an engine stops for any other reason, the mod tries to restart it.

### Changed
- Finding a parking spot is faster, starts where you're looking and lines the aircraft up with the longest clear run it finds. It waits for a field that's still loading, tries rougher ground before giving up, and searches again when you move.

## 0.8.0 - 2026-12-22

### Added
- Delays and diversions, on the ground and in the air: ground stops, closed runways, go-arounds, storm cells, fuel stops, full hospitals, patrol planes and more. Each has its own way out, and unplanned time is paid. **Settings > Delays and Diversions** turns them off or up.
- What you decide on the ground matters later. Skip the extra fuel and you may have to stop.
- Every freight run, low run, escort and medevac has a load or a priority. Value and risk set the pay, how fast radar finds you, how many police come and how many attackers you meet.
- Named clients for VIP and charter jobs, with their own look, words and wishes. They wait by the aircraft or are already aboard, then get out and are met at the other end.
- Families of four on private jets.
- Radio callsigns, and the wind in the departure briefing.

### Changed
- Low runs start from a lower base, since the load now sets the rest.
- Events no longer happen on the way to pick somebody up.

## 0.7.0 - 2026-12-22

### Added
- Arrival scenes for every job that brings people to the aircraft. Casualties limp, stagger or get helped over, clients stroll, run late or arrive tipsy, security checks the aircraft first, and crews scramble. No scene plays twice in a row.
- A medic flies out with you on medevacs, and the hospital sends somebody to meet the patient.
- Your partner has something to say about it when they fly along.

### Changed
- Anyone who gets stuck on the way in is helped into their seat, so boarding no longer hangs at 95%.

## 0.6.4 - 2026-12-22

### Fixed
- A passenger can no longer end up flying the aircraft and leave you behind. If it ever happens, you get the controls back.
- On medevac and low cargo runs, anyone slow to climb in is seated after 6 seconds instead of 13.

## 0.6.3 - 2026-12-22

### Fixed
- Escort attackers come from ahead and keep up with the plane. Before, they were left behind and never seen.
- Later waves no longer wait for attackers that were left behind.
- Escort Buzzards are now the armed military version. The plain one has no weapons.

### Changed
- The flight strip shows how many attackers there are and how far away the nearest one is.
- Air cargo escorts are longer.

## 0.6.2 - 2026-12-22

### Fixed
- Escorts and cargo jobs used two vehicles that were not what their names suggest: the "boat" was a camper trailer and the "cargo plane" a train car. Both are replaced with a real boat and a real plane.
- If an escort crew can't take the controls, the next try uses a different vehicle.

## 0.6.1 - 2026-12-22

### Fixed
- Military Escort no longer ends with "Escort pilot could not take control". Pilots get time to take their seat, and a fresh crew is sent if one doesn't.
- The same mistake could stop enemy helicopters, passenger flights and slow boarders. Those are fixed too.

## 0.6.0 - 2026-12-21

### Added
- Boarding stories: a late runner, a nervous flyer, an overbooked seat, a famous passenger or a rowdy one. Hold the button to act, or let it pass.
- Welcome the passengers from the flight deck before you go.

### Changed
- Getting up and walking around inside a flying aircraft no longer counts as abandoning it.

## 0.5.4 - 2026-12-21

### Added
- Airliner setting: fly the four-engine Bottcher 020 (default), the two-engine 015A, or a mix.

### Fixed
- Aircraft are set down on their wheels. The two-engine jet hung above the ground and the four-engine one sank into it.
- Long flight titles fit in the flight strip.

## 0.5.3 - 2026-12-21

### Fixed
- Landing while the tower has you holding now finishes the job, without the hold bonus, instead of getting stuck.
- The hold says to circle the airfield and counts down the seconds.

## 0.5.2 - 2026-12-21

### Fixed
- Jumbo lineup only needs the patch under the jet to be open. Landed planes, a car beside you and ground that hasn't loaded no longer stop it.
- If a plane is on the spot, the jet appears a little further along or waits for it to move. A refused spot can be used anyway.
- No wanted level at airfields, in the air or around your aircraft during a contract, or for a short while after.
- Getting into a helicopter or plane yourself starts the contract with it instead of asking for the elevator.
- Rooftop pickups use a helicopter already standing there. A roof with no room moves the pickup instead of ending the contract.
- Blocked rooftops are forgotten when the game restarts.
- Notes appear inside the flight strip instead of underneath it, and long messages are no longer cut off.

## 0.5.1 - 2026-12-21

### Changed
- The Pay setting has three presets: Low (25% less), Normal and High (25% more). Older settings move to the nearest one.

## 0.5.0 - 2026-12-21

### Changed
- Pay now follows how long a job should take, so short hops can't be farmed.
- Flying well or badly moves a contract between 25% and 135% of its base pay.
- Each rank adds 1% (was 2%).
- Flying the same kind of job back to back pays 10%, 20%, then 30% less.
- The Pay setting is now Half, Lean or Standard. Double and Four Times are gone.

## 0.4.0 - 2026-12-21

### Added
- Fly with your partner: with Jason and Lucia together, the other one takes the front seat, wears the uniform and speaks the co-pilot's lines.
- Your partner comes up to rooftops and along on passenger trips.

### Fixed
- An aircraft is never removed with your partner inside.
- Swapping characters ends the contract at once, and whoever has the controls is told to keep flying.
- Cancelling while your partner is climbing in no longer leaves them in the aircraft.

## 0.3.0 - 2026-12-21

### Added
- Wardrobe: eight uniforms, one of your choice or matched to the contract, with your own clothes back afterward.

## 0.2.1 - 2026-12-21

### Changed
- Jumbo flights run between Vice City International and Mile Zero Air Station, lined up by you on the runway.

## 0.2.0 - 2026-12-21

### Added
- Departures with a briefing, ground crew, boarding, checks and clearance for every contract.
- Airport icons on the map.

## 0.1.1 - 2026-12-21

### Fixed
- The game no longer crashes when you accept a contract. The scripted GPS route was the cause.

## 0.1.0 - 2026-12-21

- First version, with nine kinds of contract.
