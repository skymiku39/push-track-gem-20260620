"""產生礦坑解謎風格的 chiptune 背景音樂（可無縫循環）。A 小調、92 BPM、16 小節。"""
import sys
import wave

import numpy as np

SR = 44100
BPM = 92
BEAT = 60.0 / BPM
BARS = 16
TOTAL = int(round(BARS * 4 * BEAT * SR))
buf = np.zeros(TOTAL)

NOTE = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}


def freq(name: str) -> float:
    # 例如 "A3"、"G#4"
    pitch = NOTE[name[0]] + (1 if "#" in name else 0)
    octave = int(name[-1])
    return 440.0 * 2 ** ((pitch - 9) / 12 + (octave - 4))


def pulse(f, n, duty=0.5, vibrato=0.0):
    """用諧波相加做出有頻寬限制的脈衝波，避免混疊。"""
    t = np.arange(n) / SR
    phase = 2 * np.pi * f * t
    if vibrato:
        phase += vibrato * np.sin(2 * np.pi * 5.5 * t)
    out = np.zeros(n)
    k = 1
    while k * f < 9000:
        amp = 2 / (k * np.pi) * np.sin(k * np.pi * duty)
        out += amp * np.cos(k * phase)
        k += 1
    return out


def triangle(f, n):
    t = np.arange(n) / SR
    out = np.zeros(n)
    k = 1
    while k * f < 6000:
        out += ((-1) ** ((k - 1) // 2)) / (k * k) * np.sin(2 * np.pi * k * f * t)
        k += 2
    return out * 8 / np.pi**2


def envelope(n, attack=0.005, release=0.04, decay_to=1.0, decay_time=0.0):
    env = np.ones(n)
    a = min(n, int(attack * SR))
    r = min(n, int(release * SR))
    if decay_time > 0:
        env *= decay_to + (1 - decay_to) * np.exp(-np.arange(n) / (decay_time * SR))
    env[:a] *= np.linspace(0, 1, a)
    env[n - r:] *= np.linspace(1, 0, r)
    return env


def add(start_beat, sound, gain):
    """把聲音混進緩衝區；超過結尾的部分接回開頭，循環時才沒有接縫。"""
    start = int(round(start_beat * BEAT * SR)) % TOTAL
    idx = (start + np.arange(len(sound))) % TOTAL
    np.add.at(buf, idx, sound * gain)


def note(start_beat, length_beats, name, kind, gain, **kw):
    n = int(length_beats * BEAT * SR)
    f = freq(name)
    if kind == "tri":
        s = triangle(f, n) * envelope(n, 0.004, 0.03)
    elif kind == "arp":
        s = pulse(f, n, 0.25) * envelope(n, 0.003, 0.05, 0.25, 0.09)
    else:  # lead
        s = pulse(f, n, 0.5, kw.get("vibrato", 0.0)) * envelope(n, 0.01, 0.08, 0.6, 0.25)
    add(start_beat, s, gain)


rng = np.random.default_rng(20260620)


def hat(start_beat, gain=0.05):
    n = int(0.04 * SR)
    s = rng.standard_normal(n) * np.exp(-np.arange(n) / (0.008 * SR))
    s = np.diff(s, prepend=0.0)  # 簡單的高通
    add(start_beat, s, gain)


def kick(start_beat, gain=0.32):
    n = int(0.16 * SR)
    t = np.arange(n) / SR
    f = 45 + 110 * np.exp(-t / 0.03)
    s = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / 0.06)
    add(start_beat, s, gain)


def clink(start_beat, gain=0.06):
    """像鎬子敲石頭的金屬聲，放在反拍當點綴。"""
    n = int(0.12 * SR)
    t = np.arange(n) / SR
    s = (np.sin(2 * np.pi * 2637 * t) + 0.6 * np.sin(2 * np.pi * 3951 * t)) * np.exp(-t / 0.025)
    add(start_beat, s, gain)


# 和弦進行：每個和弦兩小節
CHORDS = [
    ("A2", ["A3", "C4", "E4"]),
    ("F2", ["A3", "C4", "F4"]),
    ("C3", ["G3", "C4", "E4"]),
    ("G2", ["G3", "B3", "D4"]),
    ("A2", ["A3", "C4", "E4"]),
    ("F2", ["A3", "C4", "F4"]),
    ("D3", ["A3", "D4", "F4"]),
    ("E2", ["G#3", "B3", "E4"]),
]

# 主旋律（起始拍, 長度, 音名），拍數以整首為基準；前 8 小節留白，後 8 小節才進來
MELODY_A = [  # 第 5～8 小節：短句，像在探路
    (16, 1.5, "E5"), (17.5, 0.5, "D5"), (18, 1, "C5"), (19, 1, "D5"),
    (20, 2, "E5"), (22.5, 0.5, "G5"), (23, 1, "E5"),
    (24, 1.5, "D5"), (25.5, 0.5, "C5"), (26, 1, "B4"), (27, 1, "C5"),
    (28, 3, "D5"),
]
MELODY_B = [  # 第 9～16 小節：完整旋律
    (32, 1, "A4"), (33, 1, "C5"), (34, 1, "E5"), (35, 1, "A5"),
    (36, 1.5, "G5"), (37.5, 0.5, "E5"), (38, 2, "C5"),
    (40, 1, "F5"), (41, 1, "E5"), (42, 1, "C5"), (43, 1, "A4"),
    (44, 1.5, "C5"), (45.5, 0.5, "D5"), (46, 2, "C5"),
    (48, 1, "D5"), (49, 1, "F5"), (50, 1, "A5"), (51, 1, "F5"),
    (52, 1.5, "E5"), (53.5, 0.5, "D5"), (54, 2, "F5"),
    (56, 1, "E5"), (57, 1, "G#5"), (58, 1, "B5"), (59, 1, "G#5"),
    (60, 2, "E5"), (62, 1, "D5"), (63, 1, "B4"),
]

for ci, (bass, chord) in enumerate(CHORDS):
    base = ci * 8
    for beat in range(8):
        b = base + beat
        # 低音：正拍根音，第 4、8 拍換高八度帶一點推進感
        bass_name = bass if beat % 4 != 3 else bass[:-1] + str(int(bass[-1]) + 1)
        note(b, 0.9, bass_name, "tri", 0.30)
        # 琶音：八分音符上行再折返
        pattern = [0, 1, 2, 1]
        for half in range(2):
            name = chord[pattern[(beat * 2 + half) % 4]]
            note(b + half * 0.5, 0.45, name, "arp", 0.10)
        # 打擊：前兩小節（整首的第 1～2 小節）只留 hat，讓循環接點比較安靜
        hat(b + 0.5)
        if ci > 0:
            if beat % 4 == 0:
                kick(b)
            if beat % 4 == 2:
                clink(b)

for start, length, name in MELODY_A:
    note(start, length, name, "lead", 0.10, vibrato=0.0)
for start, length, name in MELODY_B:
    note(start, length, name, "lead", 0.13, vibrato=0.05 if length >= 1.5 else 0.0)

# 簡單的回音，增加礦坑的空間感（同樣繞回開頭）
delay = int(0.75 * BEAT * SR)
buf = buf + 0.22 * np.roll(buf, delay) + 0.08 * np.roll(buf, delay * 2)

buf = buf / np.max(np.abs(buf)) * 10 ** (-4 / 20)  # 峰值 -4 dB
pcm = (buf * 32767).astype("<i2")
with wave.open(sys.argv[1], "wb") as w:
    w.setnchannels(1)
    w.setsampwidth(2)
    w.setframerate(SR)
    w.writeframes(pcm.tobytes())
print("frames", TOTAL, "seconds", TOTAL / SR)
