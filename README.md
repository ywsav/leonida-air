<p align="center"><img src="docs/img/banner.png" alt="Leonida Air: a fan-made pilot career for story mode" width="100%"></p>

<p align="center">
  <b>Nine kinds of flying work, a career to build, and a uniform to do it in.</b><br>
  Fly passengers, VIPs, freight and storm sensors around Leonida, on your own or with Jason and Lucia side by side.
</p>

<p align="center"><sub>A free, unofficial fan mod for single-player story mode in GTA VI. Not affiliated with or endorsed by Rockstar Games or Take-Two Interactive.</sub></p>

<p align="center">
  <img alt="Version 0.4.0" src="https://img.shields.io/badge/version-0.4.0-FF2D92?style=for-the-badge&labelColor=1E0A33">
  <img alt="Status: pre-release" src="https://img.shields.io/badge/status-pre--release-FF8552?style=for-the-badge&labelColor=1E0A33">
  <img alt="Needs VISE 0.9.5 or later" src="https://img.shields.io/badge/VISE-0.9.5%2B-4169E1?style=for-the-badge&labelColor=1E0A33">
  <img alt="Licence: MIT" src="https://img.shields.io/badge/licence-MIT-8E2BC4?style=for-the-badge&labelColor=1E0A33">
</p>

<p align="center">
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
