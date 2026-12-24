#!/usr/bin/env python3
"""Record the cutscene lines of tools/voice_cast.json with ElevenLabs into assets/audio/voice/<id>.ogg.

ELEVENLABS_API_KEY=... python3 tools/make_voices.py [--dry] [--raw DIR] [line ids...]
Lines that already have an .ogg are skipped, so it can be run again after an error without paying twice.
The untouched mp3 files are kept in DIR (default /tmp/purushottama_voice) and reused."""
import json, os, shutil, subprocess, sys, time, urllib.error, urllib.request
from concurrent.futures import ThreadPoolExecutor
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets/audio/voice")
API = "https://api.elevenlabs.io/v1"
args = sys.argv[1:]
dry = "--dry" in args
RAW = args[args.index("--raw") + 1] if "--raw" in args else "/tmp/purushottama_voice"
ids = [a for a in args if not a.startswith("--") and a != RAW]
D = json.load(open(os.path.join(ROOT, "tools/voice_cast.json")))
stop = []

def call(path, body=None):
    r = urllib.request.Request(API + path, json.dumps(body).encode() if body else None,
        {"xi-api-key": os.environ["ELEVENLABS_API_KEY"], "Content-Type": "application/json"})
    return urllib.request.urlopen(r, timeout=60).read()

def text(k):
    l = D["lines"][k]
    return (D["cast"][l["speaker"]].get("tag", "") + " " + l["text"]).strip()

def one(k):
    c = D["cast"][D["lines"][k]["speaker"]]
    mp3 = os.path.join(RAW, k + ".mp3")
    if not os.path.exists(mp3):
        for n in range(8):
            if stop:
                return k, "not sent"
            try:
                data = call("/text-to-speech/%s?output_format=mp3_44100_128" % c["voice_id"], {"text": text(k), "model_id": "eleven_v4"})
                open(mp3 + ".part", "wb").write(data)
                os.replace(mp3 + ".part", mp3)
                break
            except (TimeoutError, urllib.error.URLError) as e:
                if not isinstance(e, urllib.error.HTTPError):
                    return k, "no answer: %s" % e
                msg = e.read().decode(errors="replace")[:300]
                if e.code == 429 and n < 7:
                    time.sleep(2 * (n + 1))
                    continue
                if e.code in (401, 402, 403):
                    stop.append(k)
                return k, "%d %s" % (e.code, msg)
    p = c.get("pitch", 1)
    trim = "silenceremove=start_periods=1:start_threshold=-50dB:start_silence=0.05" + (",rubberband=pitch=%g" % p if p != 1 else "")
    # two steps on purpose: trimming and loudnorm in one filter chain hangs ffmpeg on some files
    for a, f, b, codec in ((mp3, trim, mp3 + ".wav", ["-c:a", "pcm_s16le"]), (mp3 + ".wav", "loudnorm=I=-17:TP=-2", mp3 + ".ogg", ["-c:a", "libvorbis", "-q:a", "5"])):
        subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-y", "-i", a, "-af", f, "-ac", "1", "-ar", "44100", *codec, b], check=True, timeout=30)
    os.remove(mp3 + ".wav")
    shutil.move(mp3 + ".ogg", os.path.join(OUT, k + ".ogg"))  # whole files only, even if the run is cut short
    return k, ""

os.makedirs(RAW, exist_ok=True)
todo = [k for k in (ids or D["lines"]) if not os.path.exists(os.path.join(OUT, k + ".ogg"))]
print(len(todo), "lines,", sum(len(text(k)) for k in todo), "characters")
if not dry:
    with ThreadPoolExecutor(6) as ex:
        bad = [(k, e) for k, e in ex.map(one, todo) if e]
    print(len(todo) - len(bad), "recorded,", len(bad), "failed")
    for k, e in bad[:6]:
        print(" ", k, e)
    sys.exit(bool(bad))
