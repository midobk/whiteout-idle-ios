#!/usr/bin/env python3
"""
Synthesize the in-game sound effects as small WAV files. We avoid any
external sound library — just stdlib `wave` + `struct` + `math`.

Effects produced:
  - tap.wav        short bright blip (UI button tap)
  - footstep.wav   short soft thud
  - delivery.wav   small upward pip (worker → furnace)
  - fireWhoosh.wav whoosh + low rumble for furnace feed
  - crackle.wav    loopable fire crackle (1s of brown noise + pops)
  - upgrade.wav    cheerful two-note ding
"""
import wave, struct, math, random, os

SAMPLE_RATE = 22050
OUT_DIR = "whiteout Idle"

def open_wav(name):
    path = os.path.join(OUT_DIR, name)
    f = wave.open(path, "w")
    f.setnchannels(1)
    f.setsampwidth(2)  # 16-bit
    f.setframerate(SAMPLE_RATE)
    return f, path

def write_samples(f, samples):
    for s in samples:
        s = max(-1.0, min(1.0, s))
        f.writeframes(struct.pack("<h", int(s * 32000)))

def envelope(i, total, attack=0.02, release=0.10):
    """Simple AD envelope. Returns amplitude at frame i out of total frames."""
    t = i / total
    a = min(1.0, t / max(0.0001, attack))
    r = max(0.0, 1.0 - max(0.0, (t - (1.0 - release)) / max(0.0001, release)))
    return a * r

# 1. tap — short 880Hz blip
def make_tap():
    f, path = open_wav("tap.wav")
    dur = 0.08
    n = int(SAMPLE_RATE * dur)
    samples = []
    for i in range(n):
        t = i / SAMPLE_RATE
        env = envelope(i, n, attack=0.005, release=0.06)
        s = math.sin(2 * math.pi * 880 * t) * env
        samples.append(s)
    write_samples(f, samples)
    f.close()
    print("wrote", path)

# 2. footstep — soft thud, low frequency
def make_footstep():
    f, path = open_wav("footstep.wav")
    dur = 0.15
    n = int(SAMPLE_RATE * dur)
    samples = []
    for i in range(n):
        t = i / SAMPLE_RATE
        env = envelope(i, n, attack=0.005, release=0.14)
        # Low rumble
        s = (math.sin(2 * math.pi * 90 * t) * 0.5
             + math.sin(2 * math.pi * 140 * t) * 0.3
             + (random.random() - 0.5) * 0.4) * env
        samples.append(s)
    write_samples(f, samples)
    f.close()
    print("wrote", path)

# 3. delivery — quick two-note pip
def make_delivery():
    f, path = open_wav("delivery.wav")
    dur = 0.18
    n = int(SAMPLE_RATE * dur)
    samples = []
    for i in range(n):
        t = i / SAMPLE_RATE
        # Two quick notes: C6 then E6
        freq = 1046.5 if t < 0.09 else 1318.5
        env = envelope(i, n, attack=0.01, release=0.08)
        s = math.sin(2 * math.pi * freq * t) * env * 0.6
        samples.append(s)
    write_samples(f, samples)
    f.close()
    print("wrote", path)

# 4. fireWhoosh — noise burst with low rumble
def make_fireWhoosh():
    f, path = open_wav("fireWhoosh.wav")
    dur = 0.7
    n = int(SAMPLE_RATE * dur)
    samples = []
    for i in range(n):
        t = i / SAMPLE_RATE
        # Envelope: quick attack, slow decay
        attack = 0.05
        release = 0.55
        env = envelope(i, n, attack=attack, release=release)
        # Mix: brown noise (integrated white) + low rumble
        noise = (random.random() - 0.5) * 0.5
        rumble = math.sin(2 * math.pi * 60 * t) * 0.4
        # Rising filter (more noise at start, rumble later)
        s = (noise + rumble) * env
        samples.append(s)
    write_samples(f, samples)
    f.close()
    print("wrote", path)

# 5. crackle — loopable, brown noise with random pops
def make_crackle():
    f, path = open_wav("crackle.wav")
    dur = 1.2
    n = int(SAMPLE_RATE * dur)
    # Pre-decide pop times
    pops = sorted(random.uniform(0, dur) for _ in range(8))
    pop_idx = 0
    samples = []
    last_noise = 0.0
    for i in range(n):
        t = i / SAMPLE_RATE
        # Brown noise (low-pass) for base crackle
        white = (random.random() - 0.5)
        last_noise = last_noise * 0.95 + white * 0.05
        s = last_noise * 0.5
        # Pops
        while pop_idx < len(pops) and abs(t - pops[pop_idx]) < 0.005:
            # Add a sharp pop
            pop_env = max(0, 1.0 - abs(t - pops[pop_idx]) / 0.005)
            s += (random.random() - 0.5) * pop_env * 0.6
            pop_idx += 1
        samples.append(s * 0.5)
    write_samples(f, samples)
    f.close()
    print("wrote", path)

# 6. upgrade — cheerful two-note ding
def make_upgrade():
    f, path = open_wav("upgrade.wav")
    dur = 0.5
    n = int(SAMPLE_RATE * dur)
    samples = []
    for i in range(n):
        t = i / SAMPLE_RATE
        # C5 then G5
        freq = 523.25 if t < 0.18 else 783.99
        env = envelope(i, n, attack=0.005, release=0.35)
        s = (math.sin(2 * math.pi * freq * t) * 0.5
             + math.sin(2 * math.pi * freq * 2 * t) * 0.2) * env
        samples.append(s)
    write_samples(f, samples)
    f.close()
    print("wrote", path)

if __name__ == "__main__":
    random.seed(42)
    make_tap()
    make_footstep()
    make_delivery()
    make_fireWhoosh()
    make_crackle()
    make_upgrade()
    print("done")
