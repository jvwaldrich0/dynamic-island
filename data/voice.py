"""Listens until a pause and writes down what was said. Nothing is saved: the sound stays in memory.

Run by VoiceInput (src/voiceinput.cpp) with the language and the names likely to be said as
arguments. It prints a line of JSON for each
change: {"level": 0-1}, {"writing": true}, then {"text": "..."} or {"problem": "..."}. A line on stdin
stops the listening at once.
"""
import json
import subprocess
import sys
import threading
import time

import numpy as np
from faster_whisper import WhisperModel
from faster_whisper.vad import VadOptions, get_speech_timestamps

RATE = 16000
PAUSE = 1.5  # seconds of silence that end it
WAIT = 8  # seconds for the first word
MOST = 60  # a forgotten microphone turns itself off
# The words nearest to now: enough to see a pause, and quick to look through.
WINDOW = 4


def say(**what):
    print(json.dumps(what), flush=True)


def load(device):
    return WhisperModel("large-v3-turbo", device=device, compute_type="int8_float16" if device == "cuda" else "int8")


def write(model, audio, lang, names):
    segments, _ = model.transcribe(audio, language=lang, vad_filter=True, condition_on_previous_text=False,
                                   hotwords=names or None)
    return " ".join(s.text.strip() for s in segments).strip()


def last_word(audio):
    """Seconds since someone spoke, looking only at the end of the sound; None without a voice in it."""
    end = audio[-WINDOW * RATE:]
    spoken = get_speech_timestamps(end, VadOptions(min_silence_duration_ms=300, speech_pad_ms=0, min_speech_duration_ms=150))
    return (len(end) - spoken[-1]["end"]) / RATE if spoken else None


def listen(stopped):
    recorder = subprocess.Popen(["pw-record", "-P", '{ application.name = "waldrich-island" }', "--raw", "--rate", str(RATE), "--channels", "1", "--format", "s16", "-"],
                                stdout=subprocess.PIPE)
    audio = np.zeros(0, np.float32)
    heard = False
    try:
        while not stopped.is_set() and len(audio) < MOST * RATE:
            piece = recorder.stdout.read(RATE // 10 * 2)
            if not piece:
                raise RuntimeError("The microphone can't be read.")
            new = np.frombuffer(piece[:len(piece) // 2 * 2], np.int16).astype(np.float32) / 32768
            audio = np.concatenate((audio, new))
            say(level=round(min(1.0, float(np.sqrt(np.mean(new ** 2))) * 8), 2))
            quiet = last_word(audio)
            heard = heard or quiet is not None
            if heard and (quiet is None or quiet >= PAUSE):
                break
            if not heard and len(audio) >= WAIT * RATE:
                break
    finally:
        recorder.terminate()
        recorder.wait()
    return audio if heard else None


def main():
    lang, names = sys.argv[1:3]
    stopped = threading.Event()
    threading.Thread(target=lambda: (sys.stdin.readline(), stopped.set()), daemon=True).start()

    # Loads while the person speaks, so it's usually ready when they finish.
    loaded = {}

    def prepare():
        try:
            loaded["model"] = load("cuda")
        except Exception as e:
            print(f"No graphics card ({e}); using the processor.", file=sys.stderr)
            loaded["model"] = load("cpu")

    loading = threading.Thread(target=prepare, daemon=True)
    loading.start()
    try:
        audio = listen(stopped)
        if audio is None:
            return say(text="")
        say(writing=True)
        loading.join()
        try:
            text = write(loaded["model"], audio, lang, names)
        except RuntimeError as e:  # a full graphics card only shows here
            print(f"The graphics card failed ({e}); using the processor.", file=sys.stderr)
            text = write(load("cpu"), audio, lang, names)
        say(text=text)
    except KeyError:
        say(problem="Whisper's model couldn't be loaded.")
    except Exception as e:
        say(problem=str(e))


main()
