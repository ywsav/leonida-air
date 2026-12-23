"""Records the radio voices. Not needed to build the mod: the finished files are in scripts/LeonidaAir/voice.

Voices: Kokoro 82M (Apache 2.0) through kokoro-onnx. Give it the folder with kokoro-v1.0.onnx and voices-v1.0.bin.
Nobody from the game is imitated, and Jason and Lucia have no voice here on purpose."""
import re, subprocess, sys
from pathlib import Path
ROOT = Path(__file__).parent.parent
OUT = ROOT / "scripts/LeonidaAir/voice"
data = (ROOT / "scripts/lib/FlightData.luau").read_text(encoding="utf8")
O, C, G, T, DI = "Overlord", "Crew chief", "Ground", "Tower", "Dispatch"
VOICE = {O: ("am_michael", 1.08), C: ("am_echo", 1.12), G: ("am_eric", 1.05), T: ("af_sarah", 1.08), DI: ("af_bella", 1.05),
         "Viper 2": ("am_adam", 1.12), "Viper 3": ("am_liam", 1.12), "Viper 4": ("af_nova", 1.12), "Viper 5": ("am_puck", 1.12)}
FAST = ("Missile", "You're hit", "You're taking", "Bandit behind")
lines = [(C, "Move, move! Your unit's already rolling!"), (C, "Weapons are hot. Bring everybody home."),
 (G, "Weapons are hot. Overlord has the targets on your map."), (G, "Weapons are hot. Radio check, Overlord is listening."),
 (T, "Cleared for takeoff. Good hunting."), (T, "Cleared for takeoff. Make it count."), (DI, "They're still up there. Finish it.")]
fields = data[data.index("D.fields = {"):data.index("D.roofs = {")]
lines += [(DI, f"Head for {n}. Stay above the trees.") for n in re.findall(r'id = "\w+", name = "([^"]+)"', fields)]
sky = data[data.index("D.sky = {"):data.index("-- Seek and Destroy. What")]
lines += [(O, t) for t in re.findall(r'(?:brief|won) = "([^"]+)"', sky)]
low = "Everybody break off and land. We'll fill you up and send you back."
lines += [(O, t) for t in ["Splash one! Great kill.", "Good kill. That's one less.", "He's going down!", "He slipped it. Get behind him and try again.",
 "Missile on you! Break, turn hard!", "You're taking hits! Break off, turn hard!", "Your wing is breaking off. Good flying today.",
 "Its escort is gone. Fly beside the airliner and show them who's in charge.", "You're low on fuel. " + low, "You've been up there long enough. " + low,
 "Fuel and missiles are coming. Go back up, or call it a day and take your share of the pay.", "Bandit behind you! Break left!", "Bandit behind you! Break right!",
 "Eyes on the target. Hit one and the rest may go with it.", "You're hit! Get that launcher before it fires again.", "Missile launch! Turn hard or get below 150 ft!",
 "Missile launch! Turn hard or get below 45 m!", "They cleared out before we got here. Moving on.", "Nothing left down there. Good work."]]
lines += [(O, "More of them inbound. 1 bandit.")] + [(O, f"More of them inbound. {n} bandits.") for n in range(2, 6)]
lines += [(O, f"Eyes on. {n} targets in the area. Come around as often as you need.") for n in range(4, 7)]
lines += [(O, f"Beautiful. One shot, {n} of them.") for n in range(3, 13)]
for n in range(2, 6):
    v = f"Viper {n}"
    lines += [(v, "Got him!"), (v, "Splash one."), (v, "That's a kill."), (v, f"{v}, on your wing."), (O, f"{v} is hit. He's out, he's safe. Stay on it.")]

def name(who, text): return re.sub(r"[^a-z0-9]+", "_", (who + " " + text).lower()).strip("_")[:60]
def spoken(t):
    for a, b in {"150 ft": "one fifty feet", "45 m!": "forty five meters!", "H J Edwards": "H. J. Edwards", "Splash one": "Splash one"}.items(): t = t.replace(a, b)
    return re.sub(r"\b(\d+)\b", lambda m: ["zero","one","two","three","four","five","six","seven","eight","nine","ten","eleven","twelve"][int(m[1])], t)

if __name__ == "__main__":
    import soundfile
    from kokoro_onnx import Kokoro
    k = Kokoro(f"{sys.argv[1]}/kokoro-v1.0.onnx", f"{sys.argv[1]}/voices-v1.0.bin")
    OUT.mkdir(parents=True, exist_ok=True)
    seen, table = {}, []
    for who, text in lines:
        n = name(who, text)
        assert n not in seen, n
        seen[n] = 1
        table.append((who, text, n))
        out = OUT / (n + ".opus")
        if out.exists() and "--all" not in sys.argv: continue
        voice, speed = VOICE[who]
        a, rate = k.create(spoken(text), voice=voice, speed=speed * (1.12 if text.startswith(FAST) else 1), lang="en-us")
        soundfile.write("/tmp/line.wav", a, rate)
        # a radio: narrow, squeezed, a little rough, with a short hiss under it and a click at each end
        length = len(a) / rate + 0.16
        f = (f"[0:a]silenceremove=1:0:-45dB,adelay=70,apad=pad_dur=0.09,highpass=f=380:p=2,lowpass=f=3100:p=2,acompressor=threshold=-22dB:ratio=6:attack=3:release=60:makeup=5,"
             f"volume=1.7,asoftclip=type=tanh[v];anoisesrc=color=white:amplitude=0.022:duration={length:.2f},highpass=f=700,lowpass=f=3300[n];"
             f"anoisesrc=color=white:amplitude=0.25:duration=0.03,highpass=f=900,lowpass=f=3000[c];"
             f"[v][n][c]amix=inputs=3:duration=shortest:normalize=0:weights=1 1 1,loudnorm=I=-17:TP=-2:LRA=7,aresample=24000[o]")
        f = f.replace("duration=shortest", "duration=first")
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", "/tmp/line.wav", "-filter_complex", f, "-map", "[o]", "-ac", "1", "-c:a", "libopus", "-b:a", "20k", "-application", "voip", str(out)], check=True)
    for p in OUT.glob("*.opus"):
        if p.stem not in seen: p.unlink()
    q = lambda s: '"' + s.replace('"', '\\"') + '"'
    body = "".join(f"\t[{q(w + ': ' + t)}] = {q(n)},\n" for w, t, n in table)
    (ROOT / "scripts/lib/FlightLines.luau").write_text("--!nonstrict\n-- Copyright (c) 2026 ywsav. All rights reserved. Not open source, do not reuse or re-upload: see LICENSE.txt.\n"
        "-- Which recording belongs to which radio call. Written by tools/voices.py, don't edit by hand.\nreturn {\n" + body + "}\n", encoding="utf8")
    print(len(table), "lines")
