#!/usr/bin/env python3
"""speak.py v2: say every phrase in the voice of a reference recording, several takes per phrase,
and keep the take that Whisper understands best (closest to the written text).
Use only your own voice, or the voice of someone who clearly agreed (and agreed to publishing).
phrases file: one line per sound, TAB separated:  name<TAB>text
"""
import os
import sys
from pathlib import Path as _P

_HERE = _P(__file__).resolve().parent
os.environ.setdefault("HF_HOME", str(_HERE / "hf-cache"))
os.environ.setdefault("HF_TOKEN_PATH", str(_P.home() / ".cache" / "huggingface" / "token"))
if "--offline" in sys.argv:
    os.environ["HF_HUB_OFFLINE"] = "1"

import argparse
import difflib
import re
from pathlib import Path

import torch
import torchaudio as ta
from chatterbox.tts import ChatterboxTTS


def norm_words(t):
    return re.sub(r"[^a-z0-9' ]+", " ", t.lower()).split()


def score(target, heard):
    return difflib.SequenceMatcher(None, norm_words(target), norm_words(heard)).ratio()


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--ref", required=True, help="reference recording (wav), 10-15 seconds, not clipped")
    p.add_argument("--phrases", required=True, help="TSV file: name<TAB>text")
    p.add_argument("--out", required=True, help="output folder for the wav files")
    p.add_argument("--exaggeration", type=float, default=0.35, help="expressiveness, 0.25 calm to 1.0 dramatic")
    p.add_argument("--cfg", type=float, default=0.3, help="lower = slower and more deliberate pace")
    p.add_argument("--temperature", type=float, default=0.6, help="lower = more stable and clearer")
    p.add_argument("--takes", type=int, default=4, help="takes per phrase; the clearest one is kept")
    p.add_argument("--seed", type=int, default=1234)
    p.add_argument("--asr", default="openai/whisper-base.en", help="Whisper model used to judge clarity ('' = off)")
    p.add_argument("--offline", action="store_true", help="do not contact Hugging Face (models must be cached)")
    p.add_argument("--only", default="", help="comma separated names to generate (default: all)")
    a = p.parse_args()

    ref = Path(a.ref)
    if not ref.is_file():
        sys.exit(f"reference recording not found: {ref}")

    only = {n.strip() for n in a.only.split(",") if n.strip()}
    rows = []
    for line in Path(a.phrases).read_text(encoding="utf-8").splitlines():
        if not line.strip() or line.startswith("#"):
            continue
        name, _, text = line.partition("\t")
        if name and text and (not only or name in only):
            rows.append((name.strip(), text.strip()))
    if not rows:
        sys.exit("no phrases to generate")

    out = Path(a.out)
    out.mkdir(parents=True, exist_ok=True)

    device = "cuda" if torch.cuda.is_available() else "cpu"
    print(f"device: {device}")
    model = ChatterboxTTS.from_pretrained(device=device)

    asr = None
    if a.asr and a.takes > 1:
        try:
            from transformers import pipeline
            asr = pipeline("automatic-speech-recognition", model=a.asr, device=0 if device == "cuda" else -1)
        except Exception as e:  # keep working without the judge
            print(f"WARNING: could not load {a.asr} ({e}); using the first take only")

    def transcribe(wav):
        audio = wav.squeeze(0).numpy().astype("float32")
        return asr({"raw": audio, "sampling_rate": model.sr})["text"]

    for name, text in rows:
        print(f"{name}: {text}")
        best = None
        takes = a.takes if asr is not None else 1
        for i in range(takes):
            torch.manual_seed(a.seed + i)
            wav = model.generate(
                text,
                audio_prompt_path=str(ref),
                exaggeration=a.exaggeration,
                cfg_weight=a.cfg,
                temperature=a.temperature,
            ).cpu()
            if asr is None:
                best = (0.0, wav)
                break
            heard = transcribe(wav).strip()
            sc = score(text, heard)
            print(f"  take {i + 1}: score {sc:.2f}  heard: {heard}")
            if best is None or sc > best[0]:
                best = (sc, wav)
            if sc >= 0.999:
                break
        ta.save(str(out / f"{name}.wav"), best[1], model.sr)
        print(f"  -> kept score {best[0]:.2f}")
    print(f"done: {len(rows)} files in {out}")


if __name__ == "__main__":
    main()
