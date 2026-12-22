"""Every vehicle must be what the mod thinks it is. Usage: audit_models.py <Kerosene checkout> <VISE checkout>
Two independent lists: VISE gives the name behind a hash, Kerosene says what kind of vehicle that name is."""
import re, sys
from pathlib import Path
kerosene, vise = map(Path, sys.argv[1:3])
data = (Path(__file__).parent.parent / "scripts/lib/FlightData.luau").read_text(encoding="utf8")
kind = {}
for line in (kerosene / "data/vehicles.txt").read_text(encoding="utf8").splitlines():
    p = line.split("|")
    if len(p) > 1: kind.setdefault(p[1], p[0])
name = {h.upper(): n for n, h in re.findall(r'\{"([^"]+)", "[^"]+", "[^"]+", 0x([0-9A-F]+)ULL', (vise / "plugins/vise-menu/src/vehicle_catalog.hpp").read_text(encoding="utf8"))}
OK = {"dinghy": {"Boats", "Emergency & Military"}, "ski": {"Boats"}, "plane": {"Planes", "Emergency & Military"}, "heli": {"Helicopters", "Emergency & Military"}, "boat": {"Boats", "Emergency & Military"}, "truck": {"Emergency & Military", "Industrial & Utility"}}
GROUND = {"mule", "benson", "burrito", "speedo", "mesa"}  # any road vehicle will do, but it has to be that one
bad = 0
for key, h, rest in re.findall(r'(\w+) = \{ hash = "0x([0-9A-F]{16})"([^\n]*)', data):
    want = re.search(r'kind = "(\w+)"', rest)
    want = want[1] if want else re.sub(r"\d", "", key)
    n = name.get(h)
    if (n != want or not kind.get(n)) if want in GROUND else kind.get(n) not in OK[want]:
        print("CHECK", key, h, "is", n, "/", kind.get(n), "wanted", want)
        bad += 1
print(bad, "to check")
