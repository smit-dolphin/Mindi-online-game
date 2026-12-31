"""Makes the short sounds in ui/sounds. Needs the numpy package."""
import wave
import numpy as np

RATE = 22050
rng = np.random.default_rng(7)


def save(name, sound, peak=0.6):
    sound = sound / np.abs(sound).max() * peak
    with wave.open(f"ui/sounds/{name}.wav", "wb") as f:
        f.setnchannels(1), f.setsampwidth(2), f.setframerate(RATE)
        f.writeframes((sound * 32767).astype("<i2").tobytes())


def clock(seconds):
    return np.arange(int(RATE * seconds)) / RATE


def bell(freq, seconds, decay):
    t = clock(seconds)
    return (np.sin(2 * np.pi * freq * t) + 0.35 * np.sin(2 * np.pi * freq * 2.76 * t)) * np.exp(-t * decay) * np.minimum(t * 400, 1)


def mix(seconds, *parts):
    out = np.zeros(int(RATE * seconds))
    for start, sound in parts:
        at = int(start * RATE)
        out[at:at + len(sound)] += sound[:len(out) - at]
    return out


t = clock(0.12)
noise = np.convolve(rng.normal(size=t.size), np.ones(5) / 5, "same")
save("card", noise * np.exp(-t * 45) * np.minimum(t * 300, 1) + 0.5 * np.sin(2 * np.pi * 150 * t) * np.exp(-t * 60), 0.5)
save("tap", bell(900, 0.06, 90), 0.25)
save("turn", mix(0.5, (0, bell(660, 0.4, 9)), (0.11, bell(880, 0.38, 9))), 0.45)
save("chips", mix(0.5, *[(i * 0.05 + rng.uniform(0, 0.015), bell(rng.uniform(2600, 3900), 0.12, 48)) for i in range(7)]), 0.4)
save("win", mix(1.3, *[(i * 0.12, bell(f, 0.9, 5)) for i, f in enumerate((523, 659, 784, 1047))]), 0.5)
save("lose", mix(0.9, (0, bell(392, 0.5, 7)), (0.2, bell(311, 0.6, 6))), 0.4)
