"""Run with the installed profile, VISE v0.9.5 source root scripts directory and vi-natives root."""
import json, re, sys
from pathlib import Path
profile, repo, root = map(Path, sys.argv[1:4])
P = {v['name']:v for v in json.loads(profile.read_text(encoding="utf8"))["natives"]}
docs = repo / "docs"
db = {}
for f in [*sorted((docs/"re-shards").glob("*.md")), docs/"natives-verified-1.0.2.1.md"]:
    for row in f.read_text(encoding="utf8").splitlines():
        parts = [s.strip(" "+chr(96)) for s in row.split("|")]
        if len(parts)<6: continue
        if parts[1].startswith("0x"): parts[1:4]=[parts[3],parts[1],parts[2]]
        if parts[2].startswith("0x") and "->" in parts[4] and " " not in parts[4]:
            db.setdefault((parts[2].upper(),parts[3].upper()),set()).add(parts[4])
# These handlers are absent from the rendered VISE tables. Confirm prototypes by hash and RVA.
extra = {
 "ITEMSETS/CreateItemset": ("ScrHandle CREATE_ITEMSET(BOOL p0);","b->i32"),
 "ITEMSETS/DestroyItemset": ("void DESTROY_ITEMSET(ScrHandle itemset);","i32->"),
 "ITEMSETS/GetItemsetSize": ("int GET_ITEMSET_SIZE(ScrHandle p0);","i32->i32"),
 "ITEMSETS/GetIndexedItemInItemset": ("ScrHandle GET_INDEXED_ITEM_IN_ITEMSET(int p0, ScrHandle p1);","i32,i32->i32"),
 "ITEMSETS/IsItemsetValid": ("BOOL IS_ITEMSET_VALID(ScrHandle p0);","i32->b"),
 "TASK/TaskHeliChase": ("void TASK_HELI_CHASE(Ped p0, Entity p1, Vector3 p2);","h,h,v3->"),
}
for path,(prototype,sig) in extra.items():
    body=(Path(sys.argv[4])/"natives"/(path+".md")).read_text(encoding="utf8")
    if prototype in body:
        db[(re.search(r"// (0x\w+)",body)[1].upper(),re.search(r'"rva": "(0x\w+)"',body)[1].upper())]={sig}
sdk = (repo/"sdk/luau/vise.d.luau").read_text(encoding="utf8")
# Use the release's own validator table for built-in VISE extensions.
# Outfit calls: the signatures VISE's cookbook uses in its game-tested examples.
book = (repo/"docs/luau-cookbook.md").read_text(encoding="utf8")
validator = (repo/"scripts/validate-luau-scripts.py").read_text(encoding="utf8")
ext = dict(re.findall(r'"(VISE::[A-Z0-9_]+)": "([^"]*->[^"]*)"',validator))
index = {v['h'].upper():v for v in json.loads((repo/"site/data/natives-index.json").read_text(encoding="utf8"))['natives']}
s = "\n".join(f.read_text(encoding="utf8") for f in root.rglob("*.luau"))
names = set(re.findall(r'"([A-Z0-9_]+::[A-Z0-9_]+)"',s))
errors = 0
for forbidden in ("_START_GPS_ROUTE", "gps_slot", "GET_CLOSEST_VEHICLE"):
    if re.search(r"(?<![A-Za-z0-9_])"+forbidden+r"(?![A-Za-z0-9_])",re.sub(r"--[^\n]*","",s)):
        print("Forbidden call",forbidden)
        errors+=1
for n in sorted(names):
    sigs = set(re.findall('"'+n+r'"\s*(?:or "[^"]+")?,\s*"([^"]*->[^"]*)"',s))
    if n in ext:
        ref = {ext[n]} if '"'+n+'"' in sdk else set()
    else:
        p = P.get(n,{})
        h = p.get('hash','').upper()
        ref = db.get((h,p.get('rva','').upper()),set())
        if "--notes" in sys.argv and index.get(h,{}).get("w"):
            print('NOTE',n,index[h]['w'].get('nt','')[:145])
    if n.startswith(("MISC::_","INVENTORY::_APPLY")) and "OUTFIT" in n+("OUTFIT" if "APPLY" in n else ""):
        ref = ref | {g for g in re.findall('"'+n+r'"(?:\)?,|,)\s*"([^"]*->[^"]*)"',book)}
    if not sigs or not all(sig.replace('buf','u64') in ref for sig in sigs):
        print("CHECK",n,sigs,ref)
        errors+=1
    if '--list' in sys.argv: print(n,','.join(sigs))
print(len(names),"distinct names,",len(names-set(ext)),"game natives,",len(names&set(ext)),"extensions,",errors,"unresolved")
sys.exit(int(errors>0))
