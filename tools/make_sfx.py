"""合成原本借用其他音檔的四個音效：撞碎石頭、放下鐵軌、拆下鐵軌、開關。

用法：uv run --with numpy tools/make_sfx.py Assets/Audio/sfx
輸出 44.1 kHz、16-bit、單聲道的 WAV，峰值 -3 dB。產生後要匯入才載得到（見 CLAUDE.md）。
音效匯流排有 3.2 kHz 的低通濾波（audio_manager.gd），所以主要的能量都放在 3 kHz 以下。
"""
import sys
import wave
from pathlib import Path

import numpy as np

SR = 44100
PEAK = 10 ** (-3 / 20)
rng = np.random.default_rng(20260616)


def t_axis(seconds: float) -> np.ndarray:
    return np.arange(int(seconds * SR)) / SR


def env(t: np.ndarray, attack: float, decay: float) -> np.ndarray:
    """很短的起音，接指數衰減（decay 是衰減到 1/e 的秒數）。"""
    a = np.clip(t / max(attack, 1e-4), 0, 1)
    return a * np.exp(-np.maximum(t - attack, 0) / decay)


def lowpass(x: np.ndarray, cutoff: float) -> np.ndarray:
    """一階低通，讓雜訊不要太刺。"""
    alpha = 1 - np.exp(-2 * np.pi * cutoff / SR)
    y = np.zeros_like(x)
    acc = 0.0
    for i, v in enumerate(x):
        acc += alpha * (v - acc)
        y[i] = acc
    return y


def partials(t, freqs, amps, decays, detune=0.0):
    out = np.zeros_like(t)
    for f, a, d in zip(freqs, amps, decays):
        out += a * np.sin(2 * np.pi * f * (1 + detune) * t) * env(t, 0.002, d)
    return out


def rock_break() -> np.ndarray:
    """石頭碎掉：低沉的悶響，加上碎石散落的顆粒聲。"""
    t = t_axis(0.55)
    thump_f = 95 * np.exp(-t * 6) + 45
    thump = np.sin(2 * np.pi * np.cumsum(thump_f) / SR) * env(t, 0.003, 0.09)
    crack = lowpass(rng.standard_normal(len(t)), 2200) * env(t, 0.001, 0.05) * 2.2
    grains = np.zeros_like(t)
    for _ in range(26):
        start = int(rng.uniform(0.02, 0.42) * SR)
        length = int(rng.uniform(0.008, 0.025) * SR)
        if start + length >= len(t):
            continue
        g = rng.standard_normal(length) * np.hanning(length)
        grains[start:start + length] += g * rng.uniform(0.15, 0.5) * np.exp(-start / SR * 5)
    grains = lowpass(grains, 2600)
    return thump * 0.8 + crack * 1.0 + grains * 1.3


def rail_place() -> np.ndarray:
    """放下鐵軌：金屬零件落地的「鏘」，帶一點木頭枕木的悶聲。"""
    t = t_axis(0.32)
    metal = partials(t, [740, 1185, 1730, 2410], [1.0, 0.6, 0.35, 0.2], [0.09, 0.07, 0.05, 0.035])
    wood = np.sin(2 * np.pi * 180 * t) * env(t, 0.002, 0.03) * 0.8
    click = lowpass(rng.standard_normal(len(t)), 2800) * env(t, 0.0005, 0.006) * 1.2
    # 落地後再輕輕彈一下
    bounce = np.zeros_like(t)
    off = int(0.07 * SR)
    bounce[off:] = partials(t[:-off], [760, 1210], [0.35, 0.2], [0.05, 0.04])
    return metal * 0.55 + wood + click + bounce * 0.5


def rail_remove() -> np.ndarray:
    """拆下鐵軌：撬起來的短促金屬聲，音高往上滑，比放下輕。"""
    t = t_axis(0.22)
    sweep = 620 + 520 * np.clip(t / 0.12, 0, 1)
    phase = 2 * np.pi * np.cumsum(sweep) / SR
    tone = (np.sin(phase) + 0.4 * np.sin(1.6 * phase)) * env(t, 0.004, 0.06)
    scrape = lowpass(rng.standard_normal(len(t)), 1800) * env(t, 0.002, 0.03) * 0.8
    return tone * 0.6 + scrape


def switch() -> np.ndarray:
    """開關被壓下：機械的「喀」一聲，接兩個上行的提示音。"""
    t = t_axis(0.42)
    click = lowpass(rng.standard_normal(len(t)), 2500) * env(t, 0.0005, 0.004) * 1.5
    clunk = np.sin(2 * np.pi * 240 * t) * env(t, 0.001, 0.025) * 0.7
    chime = np.zeros_like(t)
    for start, f in [(0.05, 880.0), (0.13, 1318.5)]:
        off = int(start * SR)
        tt = t[:-off]
        chime[off:] += (np.sin(2 * np.pi * f * tt) + 0.25 * np.sin(2 * np.pi * 2 * f * tt)) * env(tt, 0.004, 0.09)
    return click + clunk + chime * 0.45


def write(path: Path, x: np.ndarray) -> None:
    # 去掉開頭的靜音、結尾淡出，峰值調到 -3 dB
    nz = np.flatnonzero(np.abs(x) > 1e-4)
    x = x[nz[0]:] if len(nz) else x
    fade = min(len(x), int(0.01 * SR))
    x[-fade:] *= np.linspace(1, 0, fade)
    x = x / np.max(np.abs(x)) * PEAK
    data = (x * 32767).astype("<i2")
    with wave.open(str(path), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data.tobytes())
    print(f"{path}：{len(x) / SR:.2f} 秒")


def main() -> None:
    out = Path(sys.argv[1] if len(sys.argv) > 1 else "Assets/Audio/sfx")
    out.mkdir(parents=True, exist_ok=True)
    for name, fn in [("rock_break", rock_break), ("rail_place", rail_place),
                     ("rail_remove", rail_remove), ("switch", switch)]:
        write(out / f"{name}.wav", fn())


if __name__ == "__main__":
    main()
