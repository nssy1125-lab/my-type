# Keeps Whisper loaded and turns each recording into words.
# One JSON request per line on stdin, one JSON answer per line on stdout.
import json, sys, wave
import numpy as np
import mlx_whisper

MODEL = "mlx-community/whisper-large-v3-turbo"
# Whisper makes these up when it hears nothing
GHOSTS = ("字幕", "谢谢观看", "請不吝點贊", "订阅", "Thank you for watching", "明镜与点点")

def read(path):
    with wave.open(path) as w:
        a = np.frombuffer(w.readframes(w.getnframes()), dtype=np.int16)
    return a.astype(np.float32) / 32768.0

def hear(req):
    audio = read(req["file"])
    if audio.size < 16000 * 0.3:
        return ""
    rms = float(np.sqrt(np.mean(audio ** 2)))
    if req.get("whisper"):
        # whisper mode: quiet talking is turned up before listening
        if rms < 0.0008:
            return ""
        peak = float(np.max(np.abs(audio))) or 1.0
        audio = audio * min(30.0, 0.7 / peak)
    elif rms < 0.004:
        return ""
    r = mlx_whisper.transcribe(
        audio, path_or_hf_repo=MODEL, language=req.get("language") or None,
        initial_prompt=req.get("prompt") or None, condition_on_previous_text=False,
        temperature=0.0, no_speech_threshold=0.6)
    out = []
    for s in r["segments"]:
        t = s["text"].strip()
        if not t or s.get("no_speech_prob", 0) > 0.8 or any(g in t for g in GHOSTS):
            continue
        out.append(t)
    return " ".join(out).strip()

# warm up so the first real recording is quick
mlx_whisper.transcribe(np.zeros(16000, dtype=np.float32), path_or_hf_repo=MODEL, language="zh")
print(json.dumps({"ready": True}), flush=True)
for line in sys.stdin:
    try:
        print(json.dumps({"text": hear(json.loads(line))}, ensure_ascii=False), flush=True)
    except Exception as e:
        print(json.dumps({"error": str(e)}, ensure_ascii=False), flush=True)
