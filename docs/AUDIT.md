# Leonida Air 0.2.1 audit

## Native and model checks

Both installed 1.0.2.1 native profiles match the [VISE 0.9.5 profile](https://github.com/letilav0/VISE/blob/v0.9.5/profiles/natives.1.0.2.1.json) byte for byte. SHA-256 is 2AE5631F14F1C71BA3309EC6371226841128AF288C10C6068C3819B2E24E15FD.

The JSON supplies names, hashes and handler addresses. It contains no parameter or return types. The audit maps each direct call to its handler and checks the signature against the [VISE verification tables](https://github.com/letilav0/VISE/blob/v0.9.5/docs/natives-verified-1.0.2.1.md) at commit 5f08670876891d680828b344b8e0f765ee5199f9. It checks four extension calls against the SDK and validator. Five item-set calls and the helicopter chase call use [vi-natives prototypes](https://github.com/ragetools/vi-natives/tree/a8b349159fd28da7a86da203204b39dc5d92173c/natives) matched by hash and address. VISE passes aligned buffer arguments as pointer-sized slots. Run it with --list for the full list.

| Check | Result |
| --- | --- |
| Original 0.1.1 | 83 game natives and 4 extensions. The road-node handler ignores two trailing arguments. |
| 0.2.1 | 87 game natives and 4 extensions. All 91 resolved. |
| Model catalogues | All 40 aircraft, vehicle and character hashes matched VISE. |
| Luau compiler and strict VISE validator | All eleven scripts compiled. No validator errors or warnings with the installed UI and navigation modules available. |
| Simulation | 61 passed, 0 failed. Includes the original 35 tests. |

## What changed after review

- Restricted unlisted aircraft detection to the plane predicate. The profile's generic helicopter lookup and the reference's car lookup share a handler. The helicopters in FlightData still work by exact model hash.
- Matched the road-node lookup to the VISE handler. Kept the one-argument model request used by the VISE SDK. The two declarations renamed upstream for waypoint coordinates and wanted level were matched by hash and address.
- Checked item sets, shortened spawn searches, rejected incomplete area snapshots and limited each search to 12 candidates. Models are released once. Only one spawn is processed at a time. On cancellation, a request already accepted internally by the game may still materialize as a game-managed entity. The mod stops polling and never claims it after cancellation.
- Guarded deferred callbacks, pilot seating, occupancy, missing positions and aircraft loss. Turbulence calls only target planes. A player-occupied aircraft is never deliberately deleted. Seating uses valid indices and rechecks availability before a forced seat.
- Delayed new escort waves until the previous pilots retire. A maximum of four mod-controlled people was observed in the simulator. Released actors can remain visible under game control.
- Removed periodic idle location queries and suspended the UI kit when idle. All checks use tick timers. No custom animation files, shared sprite replacements or changes to other mods are needed.
- The map uses [VISE's per-script styles and sprites](https://github.com/letilav0/VISE/blob/v0.9.5/docs/ui/map.md) and one optional filter. Markers are registered once and reused on contract changes. Airport labels use a verified name hash call.

## Commercial runway changes

The previous parking search could accept a jumbo with just 135 m of clear roll and reuse the heading from a saved generic stand. Flight 134 at H J Edwards exposed the risk of picking an open patch behind containers. The commercial list now covers Vice City International and Mile Zero, including medical diversions. No surveyed thresholds are available. The player chooses the actual centerline and heading on foot.

The check samples a strip from 40 m behind the spawn center to 520 m ahead. Each 5 Hz step examines one section for elevation changes, water, vehicles and obstacles out to 40 m on each side. Missing terrain gets three collision requests per section. Failed checks return to alignment. Moving away or new vehicles at the spawn can stop creation after model loading. Passenger payment follows the strip check. The sample distances are conservative screening choices, not measured aircraft requirements. The game still needs sight checks, a full takeoff in each direction and a real landing at each airport.

## Performance evidence

| Simulated scenario at 60 ticks per second | Mean direct native calls per tick | Peak |
| --- | ---: | ---: |
| Idle for 3,600 ticks after startup | 0 | 0 |
| Runway check and spawn, airline sample | 3.33 | 56 |
| Departure, airline sample | 1.44 | 43 |
| First 900 flight ticks, airline sample | 2.39 | 16 |

The simulated HUD peaked at 186 sprites. The simulator stubs VISE's UI drawing and map libraries. Counts exclude their internal native work and cannot predict renderer, streaming or AI costs. No live crash-free or zero-FPS-loss claim is made. Follow the checks in README.md before treating this as live-tested.


## 0.3.0: wardrobe

- New `FlightWardrobe.luau`. Uniforms and the job and area table are in `FlightData.luau` (`D.looks`, `D.dress`, `D.area`). `FlightJobs.luau` is unchanged from 0.2.1.
- The outfit calls and signatures are the ones in VISE's `docs/luau-cookbook.md`, which records them as tested in game 1.0.2.1. The audit now reads that file for them. `MISC::_GET_ELEMENTS_OF_OUTFIT` is not used: Leonida Patrol's notes record a fault right after it.
- Sorting clothes from body parts relies on a wardrobe category working as a tag for `_REMOVE_OUTFIT_COLLECTION_ITEMS_WITH_TAG`. vi-natives documents that for shoes and tank tops. The other categories are **not verified live**. If a piece is missed, the "left on the character" count in the wardrobe log line is the place to start.
- It refuses to change anything unless the uniform has a top and trousers (or a one-piece) and every piece is accepted. All failures leave the player's own clothes on and the contract running.
- Simulated cost: mean 3.06 native calls a tick while changing, one-off peak 168 on the tick that builds the outfit, 0 while wearing it.
- 76 tests pass, 15 of them for the wardrobe. Six deliberate breakages were each caught.


## 0.4.0: flying together

- New `FlightCrew.luau`. The partner comes from `PLAYER::_GET_PARTNER_PED` (`->h`), the same call VISE's protagonist switcher uses.
- `W.delete` now refuses to remove a vehicle with the partner inside: they are moved to the player first. Before this, a partner who boarded a passenger jet by the game's own doing would have been left in the air on arrival.
- `FlightJobs.luau` ends a contract as soon as the player's character changes. Before this it relied on catching the switch scene, which a swap between two seats may not show.
- The wardrobe keeps one record per lead, and reads the single record 0.3.0 saved.
- 86 tests pass, 10 of them for flying together. Six deliberate breakages were each caught.
- **Not verified live:** whether the game's own companion AI fights the seat request, whether the partner takes the outfit as the player does, and whether a story lead obeys the keep-flying task.
