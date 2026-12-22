# Working on Leonida Air

Leonida Air is not open source. All rights are reserved, and these notes are for its own upkeep, not permission to reuse the code. Bug reports are welcome as issues. Please ask in an issue before you send code. See [LICENSE](LICENSE).

## Layout

| File | What it does |
| --- | --- |
| `scripts/flight_deck.luau` | Start-up, keys, map markers, saved data, system check |
| `FlightData` | Airfields, rooftops, aircraft, characters, uniforms, contracts |
| `FlightRules` | Offers, events, scoring, pay and rank. No game calls |
| `FlightWorld` | Every game call, spawning and ground search |
| `FlightJobs` | One contract from accept to payday |
| `FlightDeparture`, `FlightRunway` | Boarding and clearance, and the jumbo lineup |
| `FlightEscort` | Escort target and attackers |
| `FlightWardrobe`, `FlightCrew` | Uniforms, and flying with your partner |
| `FlightMap`, `FlightHud`, `FlightMenu` | What you see |

## Rules that keep it from crashing

- `pcall` can't catch a bad native call. Check every name and signature first.
- Never use `_START_GPS_ROUTE`, `gps_slot` or `GET_CLOSEST_VEHICLE`.
- Create things only through `W.spawn`, and remove them only through `W.delete`.
- Every way out of a contract goes through `wrap()` in `FlightJobs.luau`.
- Never own, freeze or delete the other lead.
- Keep idle at zero game calls, and at most four extra people at once, apart from the airliner boarding crowd.
- Use only animations already in the game.

## Tests

    lua5.3 tests/run.lua

They run against a stand-in for the game, so they check logic, not whether the real game accepts a call. Write code that both Lua 5.3 and Luau can read. `tests/audit_natives.py` checks signatures against a VISE checkout; [docs/AUDIT.md](docs/AUDIT.md) has the details.

## Making a release

1. Update `D.VERSION` in `FlightData.luau`, `CHANGELOG.md` and the badge in `README.md`.
2. Run `python3 tools/package.py`. It stops if the versions disagree.
3. Push a tag such as `v0.4.0`. GitHub runs the tests and prepares a draft release with the zip.
4. Read the draft, then publish it.
