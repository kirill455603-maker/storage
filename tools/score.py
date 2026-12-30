"""Render the original instrumental loop for Warehouse Shift (NumPy + FFmpeg)."""
from pathlib import Path
import subprocess
import numpy as np

RATE = 32000
BEAT = 0.6
N = round(24 * 4 * BEAT * RATE)
mix = np.zeros((N, 2))
random = np.random.default_rng(713)
# Bass and upper voicings, one measure each.
harmony = [
    (38, 53, 57, 60, 64), (43, 53, 57, 59, 64), (36, 52, 55, 59, 62),
    (40, 52, 55, 60, 62), (41, 52, 57, 60, 67), (45, 55, 59, 60, 64),
    (46, 53, 57, 62, 65), (43, 53, 57, 60, 62),
    (41, 53, 57, 60, 64), (40, 52, 55, 59, 62), (38, 53, 57, 60, 64),
    (45, 52, 55, 59, 60), (43, 53, 57, 59, 64), (36, 52, 55, 59, 62),
    (41, 52, 57, 60, 64), (40, 52, 55, 59, 62),
] + [(38, 53, 57, 60, 64), (43, 53, 57, 59, 64), (36, 52, 55, 59, 62),
     (40, 52, 55, 60, 62), (41, 52, 57, 60, 67), (40, 52, 55, 59, 62),
     (45, 55, 59, 60, 64), (45, 55, 58, 61, 64)]
# Hand-scored eighth-note positions. Zero leaves space for the keys.
lead = [
    [0, 0, 69, 72, 0, 76, 0, 0], [74, 0, 0, 71, 0, 69, 67, 0],
    [0, 64, 0, 0, 74, 0, 71, 0], [0, 0, 0, 67, 0, 0, 0, 0],
    [0, 69, 72, 0, 79, 0, 0, 76], [0, 0, 72, 0, 71, 0, 0, 0],
    [65, 0, 0, 69, 0, 74, 0, 72], [0, 69, 0, 0, 0, 0, 0, 0],
    [], [], [0, 0, 0, 65, 69, 0, 64, 0], [],
    [0, 0, 67, 0, 71, 0, 0, 76], [0, 0, 0, 74, 0, 0, 0, 0],
    [0, 0, 72, 0, 0, 64, 0, 69], [67, 0, 0, 0, 0, 0, 0, 0],
    [0, 0, 69, 72, 0, 76, 0, 77], [0, 74, 0, 71, 0, 0, 67, 0],
    [0, 64, 0, 0, 74, 0, 71, 0], [0, 0, 0, 67, 72, 0, 0, 0],
    [0, 69, 0, 72, 0, 79, 76, 0], [0, 0, 0, 71, 0, 0, 67, 0],
    [0, 0, 64, 0, 0, 72, 0, 71], [0, 0, 70, 0, 0, 0, 0, 0],
]


def mix_in(beat, wave, pan=0):
    start = round(beat * BEAT * RATE) % N
    samples = wave[:, None] * np.array([1 - pan, 1 + pan])
    size = min(len(samples), N - start)
    mix[start:start + size] += samples[:size]
    mix[:len(samples) - size] += samples[size:]


def tone(beat, midi, level, length, pan=0, voice='keys'):
    t = np.arange(round(length * RATE)) / RATE
    p = 2 * np.pi * 440 * 2 ** ((midi - 69) / 12) * t
    if voice == 'mallet':
        signal = np.sin(p) + 0.4 * np.exp(-14*t) * np.sin(3.96*p)
    elif voice == 'bass':
        signal = np.sin(p) + 0.34*np.sin(2*p) + 0.11*np.sin(3*p)
    else:
        signal = np.sin(p + 0.42*np.sin(2*p)*np.exp(-3*t)) + 0.14*np.sin(1.004*p)
    env = np.minimum(t / 0.008, 1) * np.exp(-4.3*t/length) * np.minimum(1, (length-t)/0.07)
    mix_in(beat, signal * env * level, pan)


for bar, (root, *keys) in enumerate(harmony):
    b = bar * 4
    for j, pitch in enumerate(keys):
        tone(b + j*0.024, pitch, 0.078, 2.56, (j-1.5)*0.22)
        if bar % 4 != 3:
            tone(b + 2.56 + j*0.018, pitch, 0.046, 0.95, (1.5-j)*0.18)
    tone(b, root, 0.21, 1.7, voice='bass')
    tone(b + 2.06, root + (7 if bar % 2 == 0 else 12), 0.12, 1.1, voice='bass')
    for j, pitch in enumerate(lead[bar]):
        if pitch:
            tone(b + j*0.5 + 0.055*(j%2), pitch, 0.114, 1.24, 0.12, 'mallet')
    for j in range(8):
        at = b + j*0.5 + 0.055*(j%2)
        t = np.arange(6000)/RATE
        if j in (0, 4) and bar not in (7, 15, 23):
            mix_in(at, 0.15*np.sin(2*np.pi*(56*t+1.6*(1-np.exp(-53*t))))*np.exp(-25*t))
        if j % 2 or j in (2, 6):
            noise = np.diff(random.normal(size=len(t)+1))
            mix_in(at, 0.014*noise*np.exp(-56*t)*np.minimum(400*t, 1), -0.3)
        if j in (2, 6):
            mix_in(at, 0.045*np.sin(2*np.pi*742*t)*np.exp(-71*t), 0.4)

for seconds, gain in [(0.117, 0.12), (0.454, 0.1), (0.86, 0.045)]:
    mix += np.roll(mix[:, ::-1], round(seconds * RATE), axis=0)*gain
mix = np.tanh(mix * 1.65)
out = Path(__file__).resolve().parents[1] / "game" / "morning.ogg"
subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-f", "f32le", "-ar", str(RATE),
                "-ac", "2", "-i", "-", "-c:a", "libvorbis", "-q:a", "3", str(out)],
               input=mix.astype("<f4").tobytes(), check=True)
