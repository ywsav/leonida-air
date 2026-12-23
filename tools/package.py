#!/usr/bin/env python3
"""Builds dist/Leonida-Air-<version>.zip, the file players download."""
import re, sys, zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
read = lambda p: (ROOT / p).read_text(encoding="utf8")
version = re.search(r'D\.VERSION = "([^"]+)"', read("scripts/lib/FlightData.luau"))[1]
problems = []
if not re.search(rf"^## {re.escape(version)} ", read("CHANGELOG.md"), re.M): problems.append("CHANGELOG.md has no entry")
if f"badge/version-{version}-" not in read("README.md"): problems.append("the README badge differs")
if f"Leonida Air {version}" not in read("scripts/flight_deck.luau"): problems.append("the flight_deck.luau header differs")
if len(sys.argv) > 1 and sys.argv[1].removeprefix("v") != version: problems.append(f"the tag is {sys.argv[1]}")
if problems: sys.exit(f"Version {version}: " + "; ".join(problems))

readme = f"""Leonida Air {version}

You need game build 1.0.2.1 and VISE 0.9.5 or later.

INSTALL
1. Close the game.
2. Copy the "scripts" folder into the folder that holds vise.ini.
   Merge it with the one that is there. Do not replace it.
3. Start the game. Open the menu with Page Up, or RB + D-pad Left.

REMOVE
Delete scripts\\flight_deck.luau, the folder scripts\\LeonidaAir,
and the files in scripts\\lib that start with "Flight".

COPYRIGHT
Copyright (c) 2026 ywsav. All rights reserved. This is not open source.
Please don't re-upload, repack or reuse it without permission. The terms are
in LICENSE.txt. Official source: https://github.com/ywsav/leonida-air

Free, story mode only. Not affiliated with Rockstar Games or Take-Two Interactive.
"""
out = ROOT / "dist" / f"Leonida-Air-{version}.zip"
out.parent.mkdir(exist_ok=True)
files = {p.relative_to(ROOT).as_posix(): p.read_bytes() for p in sorted((ROOT / "scripts").rglob("*")) if p.suffix in (".luau", ".png", ".opus")}
files |= {"README.txt": readme.replace("\n", "\r\n").encode(), "LICENSE.txt": (ROOT / "LICENSE").read_bytes(), "THIRD_PARTY.txt": (ROOT / "THIRD_PARTY.md").read_bytes()}
with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
    for name, data in files.items():
        info = zipfile.ZipInfo(name, (2026, 1, 1, 0, 0, 0))
        info.compress_type, info.external_attr = zipfile.ZIP_DEFLATED, 0o644 << 16
        z.writestr(info, data)
print(out.relative_to(ROOT), len(files), "files")
