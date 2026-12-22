<p align="center"><img src="docs/img/banner.png" alt="Leonida Air: a fan-made pilot career for story mode" width="100%"></p>

<p align="center">
  <b>Nine kinds of flying work, a career to build, and a uniform to do it in.</b><br>
  Fly passengers, VIPs, freight and storm sensors around Leonida, on your own or with Jason and Lucia side by side.
</p>

<p align="center"><sub>A free, unofficial fan mod for single-player story mode in GTA VI. Not affiliated with or endorsed by Rockstar Games or Take-Two Interactive.</sub></p>

<p align="center">
  <img alt="Version 0.5.1" src="https://img.shields.io/badge/version-0.5.1-FF2D92?style=for-the-badge&labelColor=1E0A33">
  <img alt="Status: pre-release" src="https://img.shields.io/badge/status-pre--release-FF8552?style=for-the-badge&labelColor=1E0A33">
  <img alt="Needs VISE 0.9.5 or later" src="https://img.shields.io/badge/VISE-0.9.5%2B-4169E1?style=for-the-badge&labelColor=1E0A33">
  <img alt="Licence: MIT" src="https://img.shields.io/badge/licence-MIT-8E2BC4?style=for-the-badge&labelColor=1E0A33">
</p>

<p align="center">
  <a href="#the-economy"><b>Economy</b></a> &nbsp;·&nbsp;
  <a href="#install"><b>Install</b></a> &nbsp;·&nbsp;
  <a href="#your-first-flight"><b>First flight</b></a> &nbsp;·&nbsp;
  <a href="docs/GUIDE.md"><b>Full guide</b></a> &nbsp;·&nbsp;
  <a href="CHANGELOG.md"><b>Changelog</b></a> &nbsp;·&nbsp;
  <a href="#something-went-wrong"><b>Help</b></a>
</p>

> [!WARNING]
> **Pre-release.** A full cargo contract has been flown from start to payday in the game. The wardrobe, co-pilot, jumbo flights and other contracts have only been tested in a simulator so far. Keep a save you can go back to.

<img src="docs/img/departures.png" alt="Departures board listing nine contracts: Commercial Airline, VIP Helicopter, Private Jet Charter, Military Escort, Cargo and Smuggling, Medevac, Storm Recon, Sky Tour and Fly as a Passenger" width="100%">

## On board

<table>
<tr>
<td width="50%" valign="top">

### Real departures
Crew meet you at the aircraft and passengers board in groups. Then come the doors, the engine check and clearance from the tower. In a hurry? Hold a button to skip it.

</td>
<td width="50%" valign="top">

### Things go wrong
Turbulence, bird strikes, failing engines, sick passengers, unruly ones, and clients who change their minds. Weather comes with the contract.

</td>
</tr>
<tr>
<td valign="top">

### Dress for the job
Eight uniforms, from airline captain to flight suit. Keep one, or let it change with the job and the part of Leonida you're flying from. Your own clothes come back afterward.

</td>
<td valign="top">

### Fly together
With Jason and Lucia together, your partner takes the front seat, wears the uniform and handles the radio.

</td>
</tr>
<tr>
<td valign="top">

### A career
Earn experience and rank on every contract. Pay depends on time, landing, damage and how comfortable the cabin was.

</td>
<td valign="top">

### Light on the game
The simulator counts zero game calls while you're not flying. Real FPS hasn't been measured yet.

</td>
</tr>
</table>

## The economy

Skilled flying is worth your time, and no job makes you rich overnight. Pay follows how long a job takes and how well you fly it.

| Leonida Air job | Flawless payout | Flawless, per hour |
| --- | --- | --- |
| Military Escort | $2,320 | $28,000 |
| Commercial Airline | $1,535 | $26,000 |
| Storm Recon | $3,990 | $25,000 |
| Medevac | $2,080 | $24,000 |
| VIP Helicopter | $1,145 | $24,000 |
| Private Jet Charter | $1,275 | $23,000 |
| Sky Tour | $3,870 | $19,000 |
| Cargo | $1,435 | $18,000 |

*Simulated, rank 1, typical job, Normal pay, no back-to-back repeats. These are not timed in-game runs. Careless flying earns about $4,000 to $7,000 an hour; a flawless rank 30 pilot tops out near $36,000.*

### Pick your pay

**Settings > Pay** has three presets. The table above is Normal.

| Preset | Flawless, rank 1, per hour | Flawless, rank 30, best job |
| --- | --- | --- |
| Low (25% less) | about $14,000 to $21,000 | about $27,000 |
| **Normal** | about $18,000 to $28,000 | about $36,000 |
| High (25% more) | about $23,000 to $35,000 | about $45,000 |

Ticket prices don't change with the preset.

### Compared with other ways to earn in story mode

| Activity | Reported earnings | Source |
| --- | --- | --- |
| Pool in bars | about $1,500 an hour | [MMOGAH][m] |
| Monster truck races | about $3,000 an hour | [MMOGAH][m] |
| Store robberies | a few thousand an hour | [Red Bull][r] |
| Street, track and dirt races | about $5,000 an hour | [MMOGAH][m] |
| Treasure diving | about $6,000 an hour | [MMOGAH][m] |
| Hunting | about $8,000 an hour | [MMOGAH][m] |
| Phone tip events (random) | about $10,000 an hour | [MMOGAH][m] |
| Car fence orders | about $12,000 to $20,000 an hour | [MMOGAH][m] |
| **Leonida Air, flawless, rank 1** | **about $18,000 to $28,000 an hour** | simulator |
| Pilot Pete's drops | $10,000 to $20,000 a run (run time not given) | [Red Bull][r] |

Other figures are third-party estimates, checked 21 December 2026, and were not measured by this project. In short: flawless flying pays more than most side activities, while the game's biggest scores pay far more.

[m]: https://www.mmogah.com/news/gta6/gta-6-8-best-side-jobs-to-make-money
[r]: https://www.redbull.com/us-en/gta-6-make-money-fast-single-player-guide

## Install

**You need** your own copy of the game (build 1.0.2.1), and [VISE](https://github.com/letilav0/VISE) 0.9.5 or later.

1. Close the game.
2. Download `Leonida-Air-x.y.z.zip` from this repository's **Releases** page.
3. Copy the `scripts` folder from the zip into the folder that holds `vise.ini`. Merge it with the one that's there. Don't replace it.
4. Start the game and load your save. `vise.log` should say `flight_deck: ready`.

**To update,** copy the new files over the old ones. Your career is kept.
**To remove it,** delete `scripts/flight_deck.luau`, the `scripts/LeonidaAir` folder, and the files in `scripts/lib` that start with `Flight`.

## Your first flight

1. Open the menu, pick **Cargo & Smuggling** and choose a contract.
2. Follow the gold jet on your map. Your aircraft appears when you get there.
3. Walk up and hold the action button to take the controls. Wait for clearance.
4. Fly to the next gold jet, land, and stop to get paid.

| | Keyboard | Controller |
| --- | --- | --- |
| Open the menu | <kbd>Page Up</kbd> | <kbd>RB</kbd> + <kbd>D-pad Left</kbd> |
| Action on screen (hold) | <kbd>Y</kbd> | <kbd>D-pad Right</kbd> |

Jumbos work differently: you line them up on the runway yourself. [The guide](docs/GUIDE.md#jumbo-flights) shows how.

## Something went wrong?

Close the game and copy `vise.log` **before you start it again**, because every launch replaces it. The last `flight_deck:` line shows where it stopped. Then open an issue with the log attached.

Common fixes are in [the guide](docs/GUIDE.md#troubleshooting).

## Credits

Built on [VISE](https://github.com/letilav0/VISE) by letilav0, with locations from [Kerosene](https://github.com/ACDevkit/Kerosene) by ACDevkit and contributors, and native declarations from [vi-natives](https://github.com/ragetools/vi-natives). Written with help from Claude and ChatGPT. Details are in [THIRD_PARTY.md](THIRD_PARTY.md).

## Fair play

- **Single-player only.** Please don't use it online.
- **Free.** No sales, paid tiers or paywalled downloads.
- **Your own game required.** This repository holds no game files, and the mod doesn't replace or edit any.
- **Its own side contracts.** It doesn't edit the official story missions.
- **Rights holders:** if anything here concerns you, please open an issue and we'll address it.

Leonida Air is released under the [MIT licence](LICENSE), which covers this project's own work. It is an unofficial fan project, not affiliated with, sponsored by or endorsed by Rockstar Games or Take-Two Interactive. Grand Theft Auto and related names are trademarks of their owners.
