#!/usr/bin/env python3
"""Offline synthesis of every NOEN v0.1 sound (original, no samples, no network, no AI services).

Deterministic (fixed seeds). Writes 16-bit mono WAV files to game/assets/runtime/audio/.
Ambience beds are built from FFT-shaped noise, which is periodic by construction, and from
partials whose frequencies complete whole cycles over the loop, so every loop is seamless.

Usage: python3 assets/source/audio/gen_audio.py [out_dir]
"""
import os
import sys
import wave

import numpy as np

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))
OUT = sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, "game", "assets", "runtime", "audio")
SR_AMB = 24000
SR_SFX = 44100
written = []


def write(name, x, sr):
    x = np.asarray(x, dtype=np.float64)
    peak = np.max(np.abs(x)) if x.size else 0.0
    if peak > 0.98:
        x = x * (0.98 / peak)
    pcm = np.clip(np.round(x * 32767.0), -32768, 32767).astype("<i2")
    path = os.path.join(OUT, name + ".wav")
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(sr)
        w.writeframes(pcm.tobytes())
    written.append((name, len(x) / sr, float(np.sqrt(np.mean(x ** 2))) if x.size else 0.0))


def shaped_noise(n, sr, curve, rng):
    """Periodic noise with magnitude response curve(freq_hz) (FFT domain, so it loops seamlessly)."""
    spec = np.fft.rfft(rng.standard_normal(n))
    f = np.fft.rfftfreq(n, 1.0 / sr)
    spec *= curve(np.maximum(f, 1.0))
    y = np.fft.irfft(spec, n)
    return y / (np.std(y) + 1e-12)


def band(lo, hi, slope=2.0):
    def c(f):
        return 1.0 / (1.0 + (lo / f) ** (2 * slope)) / (1.0 + (f / hi) ** (2 * slope))
    return c


def env_exp(n, sr, attack, decay):
    t = np.arange(n) / sr
    a = np.clip(t / max(attack, 1e-4), 0.0, 1.0)
    return a * np.exp(-t / max(decay, 1e-4))


def place_periodic(buf, ev, pos):
    """Add event ev into buf at pos, wrapping around the loop end."""
    n = len(buf)
    for i in range(0, len(ev), n):
        seg = ev[i:i + n]
        p = (pos + i) % n
        k = min(len(seg), n - p)
        buf[p:p + k] += seg[:k]
        if k < len(seg):
            buf[:len(seg) - k] += seg[k:]


def ping(sr, freqs, decay, dur, rng, amp=1.0):
    n = int(dur * sr)
    t = np.arange(n) / sr
    y = np.zeros(n)
    for i, f in enumerate(freqs):
        y += np.sin(2 * np.pi * f * t + rng.uniform(0, 6.28)) * np.exp(-t / (decay / (1 + 0.6 * i))) / (1 + i)
    return y * amp * np.clip(t / 0.002, 0, 1)


def lp_noise_burst(sr, dur, lo, hi, attack, decay, rng):
    n = int(dur * sr)
    y = shaped_noise(max(n, 64), sr, band(lo, hi), rng)[:n]
    return y * env_exp(n, sr, attack, decay)


# ------------------------------------------------------------------------------------- ambience
def amb_rain_street():
    rng = np.random.default_rng(101)
    sr, L = SR_AMB, 16.0
    n = int(sr * L)
    hiss = shaped_noise(n, sr, lambda f: band(900, 9000, 1.0)(f) * (1000.0 / f) ** 0.35, rng) * 0.16
    body = shaped_noise(n, sr, band(80, 700, 1.5), rng) * 0.07
    y = hiss + body
    # Drops on hard surfaces and a few on metal awnings / gutters.
    for _ in range(int(L * 55)):
        ev = ping(sr, [rng.uniform(1800, 5200)], rng.uniform(0.004, 0.012), 0.05, rng, rng.uniform(0.02, 0.07))
        place_periodic(y, ev, int(rng.integers(0, n)))
    for _ in range(int(L * 1.5)):
        ev = ping(sr, [rng.uniform(600, 1300), rng.uniform(1900, 2600)], 0.06, 0.25, rng, rng.uniform(0.04, 0.09))
        place_periodic(y, ev, int(rng.integers(0, n)))
    write("amb_rain_street", y * 0.9, sr)


def amb_rain_interior():
    rng = np.random.default_rng(102)
    sr, L = SR_AMB, 16.0
    n = int(sr * L)
    y = shaped_noise(n, sr, lambda f: band(60, 520, 1.5)(f), rng) * 0.11
    for _ in range(int(L * 30)):
        ev = lp_noise_burst(sr, 0.04, 150, 900, 0.001, 0.012, rng) * rng.uniform(0.02, 0.06)
        place_periodic(y, ev, int(rng.integers(0, n)))
    write("amb_rain_interior", y, sr)


def amb_cafe():
    rng = np.random.default_rng(103)
    sr, L = SR_AMB, 20.0
    n = int(sr * L)
    t = np.arange(n) / sr
    room = shaped_noise(n, sr, band(40, 320, 1.2), rng) * 0.05
    fridge = (np.sin(2 * np.pi * 120.0 * t) * 0.012 + np.sin(2 * np.pi * 240.0 * t) * 0.004)
    # Distant conversation texture: band-limited noise with syllable-rate modulation (no speech content).
    murmur = np.zeros(n)
    for k in range(3):
        carrier = shaped_noise(n, sr, band(220 + 60 * k, 950 + 80 * k, 2.0), rng)
        rate = [3.0, 4.15, 5.05][k]  # whole cycles over 20 s keep the loop seamless
        phase = rng.uniform(0, 6.28)
        mod = 0.5 + 0.5 * np.sin(2 * np.pi * rate * t + phase) * np.sin(2 * np.pi * 0.25 * (k + 1) * t + phase)
        murmur += carrier * np.clip(mod, 0, 1) ** 2 * 0.022
    y = room + fridge + murmur
    # Cups, spoons and the brewing station (inharmonic decays).
    for _ in range(int(L * 0.9)):
        f0 = rng.uniform(2200, 4200)
        ev = ping(sr, [f0, f0 * 2.76, f0 * 5.4], rng.uniform(0.05, 0.12), 0.4, rng, rng.uniform(0.03, 0.07))
        place_periodic(y, ev, int(rng.integers(0, n)))
    for _ in range(2):
        hiss = lp_noise_burst(sr, 1.6, 1500, 7000, 0.15, 0.5, rng) * 0.03
        place_periodic(y, hiss, int(rng.integers(0, n)))
    write("amb_cafe", y, sr)


def amb_annex():
    rng = np.random.default_rng(104)
    sr, L = SR_AMB, 12.0
    n = int(sr * L)
    t = np.arange(n) / sr
    hum = sum(np.sin(2 * np.pi * f * t) * a for f, a in [(50.0, 0.05), (100.0, 0.035), (150.0, 0.012), (200.0, 0.006)])
    air = shaped_noise(n, sr, band(180, 1400, 1.2), rng) * 0.06
    flutter = 1.0 + 0.15 * np.sin(2 * np.pi * (1.0 / 3.0) * t)  # duct flutter, 4 whole cycles per loop
    relay = np.zeros(n)
    for _ in range(5):
        ev = ping(sr, [rng.uniform(900, 1500)], 0.01, 0.06, rng, 0.03)
        place_periodic(relay, ev, int(rng.integers(0, n)))
    write("amb_annex", hum + air * flutter + relay, sr)


def amb_domain():
    rng = np.random.default_rng(105)
    sr, L = SR_AMB, 24.0
    n = int(sr * L)
    t = np.arange(n) / sr

    def q(f):  # snap to whole cycles over the loop
        return round(f * L) / L

    drone = np.zeros(n)
    for f, a in [(55.0, 0.06), (55.4, 0.05), (82.5, 0.035), (110.0, 0.03), (164.8, 0.018), (220.4, 0.01)]:
        drone += np.sin(2 * np.pi * q(f) * t + rng.uniform(0, 6.28)) * a
    shimmer = np.zeros(n)
    for f in [1318.5, 1567.98, 1975.5, 2637.0]:
        lfo = 0.5 + 0.5 * np.sin(2 * np.pi * q(rng.uniform(0.08, 0.2)) * t + rng.uniform(0, 6.28))
        shimmer += np.sin(2 * np.pi * q(f) * t) * lfo ** 3 * 0.006
    water = shaped_noise(n, sr, band(40, 260, 1.5), rng) * 0.035
    write("amb_domain", drone + shimmer + water, sr)


# ------------------------------------------------------------------------------------- one-shots
def sfx_rail_distant():
    rng = np.random.default_rng(201)
    sr, dur = SR_AMB, 7.0
    n = int(sr * dur)
    t = np.arange(n) / sr
    rumble = shaped_noise(n, sr, band(25, 180, 1.5), rng)
    envl = np.sin(np.pi * np.clip(t / dur, 0, 1)) ** 1.5
    clack = np.zeros(n)
    for k in np.arange(0.6, dur - 0.6, 0.36):
        ev = lp_noise_burst(sr, 0.08, 60, 420, 0.002, 0.02, rng) * 0.5
        p = int(k * sr)
        clack[p:p + len(ev)] += ev[: max(0, n - p)]
    write("sfx_rail_distant", (rumble * 0.12 + clack * 0.08) * envl, sr)


def footsteps():
    rng = np.random.default_rng(301)
    sr = SR_SFX
    for i in range(4):
        heel = lp_noise_burst(sr, 0.09, 90, 1400 + 200 * i, 0.001, 0.018, rng)
        toe = lp_noise_burst(sr, 0.07, 150, 2200, 0.001, 0.012, rng) * 0.55
        y = np.zeros(int(0.2 * sr))
        y[: len(heel)] += heel
        p = int(rng.uniform(0.045, 0.07) * sr)
        y[p:p + len(toe)] += toe
        write("step_concrete_%d" % i, y * 0.55, sr)
        splash = lp_noise_burst(sr, 0.18, 2500, 9000, 0.004, 0.05, rng) * 0.35
        w = y.copy()
        w[: len(splash)] += splash
        write("step_wet_%d" % i, w * 0.55, sr)
        clang = ping(sr, [rng.uniform(330, 420), rng.uniform(700, 780), rng.uniform(1080, 1200)], 0.12, 0.3, rng, 0.5)
        m = np.zeros(int(0.3 * sr))
        m[: len(heel)] += heel * 0.6
        m[: len(clang)] += clang
        write("step_metal_%d" % i, m * 0.5, sr)
        tile = lp_noise_burst(sr, 0.06, 900, 5000, 0.0005, 0.009, rng)
        tl = np.zeros(int(0.14 * sr))
        tl[: len(tile)] += tile
        tl[p:p + len(tile)] += tile[: len(tl) - p] * 0.4
        write("step_tile_%d" % i, tl * 0.45, sr)


def tone(sr, f, dur, decay, amp=1.0, harm=(1.0, 0.25, 0.08)):
    n = int(dur * sr)
    t = np.arange(n) / sr
    y = sum(np.sin(2 * np.pi * f * (k + 1) * t) * a for k, a in enumerate(harm))
    return y * np.clip(t / 0.004, 0, 1) * np.exp(-t / decay) * amp


def seq(sr, parts):
    total = max(int((st + len(p) / sr) * sr) for st, p in parts)
    y = np.zeros(total + 1)
    for st, p in parts:
        i = int(st * sr)
        y[i:i + len(p)] += p
    return y


def ui_sounds():
    sr = SR_SFX
    write("ui_tick", tone(sr, 1760, 0.05, 0.012, 0.35), sr)
    write("ui_confirm", seq(sr, [(0, tone(sr, 880, 0.12, 0.05, 0.4)), (0.07, tone(sr, 1318.5, 0.2, 0.08, 0.4))]), sr)
    write("ui_deny", seq(sr, [(0, tone(sr, 392, 0.14, 0.06, 0.4, (1, 0.5, 0.3))), (0.1, tone(sr, 311, 0.2, 0.08, 0.4, (1, 0.5, 0.3)))]), sr)
    write("ui_notify", tone(sr, 1046.5, 0.5, 0.16, 0.35, (1.0, 0.18, 0.05, 0.03)), sr)
    write("ui_objective", seq(sr, [(0, tone(sr, 659.3, 0.3, 0.12, 0.35)), (0.09, tone(sr, 880, 0.3, 0.12, 0.35)), (0.18, tone(sr, 1174.7, 0.6, 0.22, 0.35))]), sr)
    write("ui_warning", seq(sr, [(0, tone(sr, 587.3, 0.25, 0.09, 0.4, (1, 0.4))), (0.16, tone(sr, 587.3, 0.25, 0.09, 0.4, (1, 0.4)))]), sr)


def device_sounds():
    rng = np.random.default_rng(401)
    sr = SR_SFX
    # Door: maglock release clunk + hinge/servo sweep.
    n = int(0.7 * sr)
    t = np.arange(n) / sr
    sweep = np.sin(2 * np.pi * np.cumsum(180 + 220 * np.clip(t / 0.5, 0, 1)) / sr) * 0.08 * np.sin(np.pi * np.clip(t / 0.6, 0, 1))
    clunk = lp_noise_burst(sr, 0.12, 50, 700, 0.001, 0.03, rng) * 0.6
    sweep[: len(clunk)] += clunk
    write("sfx_door_open", sweep, sr)
    buzz_t = np.arange(int(0.16 * sr)) / sr
    buzz = np.sign(np.sin(2 * np.pi * 120 * buzz_t)) * 0.12 * np.clip(buzz_t / 0.005, 0, 1) * np.clip((0.16 - buzz_t) / 0.02, 0, 1)
    write("sfx_door_locked", seq(sr, [(0, buzz), (0.22, buzz)]), sr)
    # Breaker: heavy throw, contact snap, hum dying away.
    thump = lp_noise_burst(sr, 0.25, 40, 300, 0.002, 0.06, rng) * 0.8
    snap = lp_noise_burst(sr, 0.05, 2000, 8000, 0.0005, 0.008, rng) * 0.4
    ht = np.arange(int(1.2 * sr)) / sr
    hum = (np.sin(2 * np.pi * 50 * ht) + 0.4 * np.sin(2 * np.pi * 100 * ht)) * 0.12 * np.exp(-ht / 0.35)
    write("sfx_breaker", seq(sr, [(0, thump), (0.01, snap), (0.0, hum)]), sr)
    # Domain lever: glassy chime with a soft click.
    write("sfx_lever", seq(sr, [(0, lp_noise_burst(sr, 0.03, 1500, 6000, 0.0005, 0.006, rng) * 0.3),
                                (0.02, ping(sr, [987.8, 1975.5, 2963.3], 0.35, 0.9, rng, 0.35))]), sr)
    # Optic scan: rising sweep with shimmer.
    n = int(0.8 * sr)
    t = np.arange(n) / sr
    f = 380 + 2200 * (t / 0.8) ** 1.6
    scan = np.sin(2 * np.pi * np.cumsum(f) / sr) * 0.12 * np.sin(np.pi * t / 0.8) ** 0.8
    scan += np.sin(2 * np.pi * np.cumsum(f * 1.5) / sr) * 0.04 * np.sin(np.pi * t / 0.8)
    write("sfx_scan", scan, sr)
    # Alarm: soft two-tone (not a siren), loopable 1.2 s.
    a = np.concatenate([tone(sr, 659.3, 0.6, 0.35, 0.25, (1, 0.3)), tone(sr, 880, 0.6, 0.35, 0.25, (1, 0.3))])
    write("sfx_alarm", a, sr)
    # Jack in / out: filtered sweep + whoosh.
    for name, up in [("sfx_jack_in", False), ("sfx_jack_out", True)]:
        n = int(1.6 * sr)
        t = np.arange(n) / sr
        fr = (200 + 1400 * (t / 1.6)) if up else (1600 - 1400 * (t / 1.6))
        y = np.sin(2 * np.pi * np.cumsum(fr) / sr) * 0.08
        y += shaped_noise(n, sr, band(300, 3000, 1.0), rng) * 0.06
        write(name, y * np.sin(np.pi * t / 1.6) ** 1.2, sr)
    # Relay restored: power-up hum and a confirming chime.
    n = int(1.8 * sr)
    t = np.arange(n) / sr
    pu = np.sin(2 * np.pi * np.cumsum(60 + 60 * np.clip(t / 1.0, 0, 1)) / sr) * 0.12 * np.clip(t / 0.3, 0, 1) * np.exp(-np.clip(t - 1.0, 0, None) / 0.3)
    write("sfx_relay_restored", seq(sr, [(0, pu), (0.9, tone(sr, 1318.5, 0.8, 0.3, 0.3)), (1.05, tone(sr, 1760, 0.7, 0.3, 0.25))]), sr)


def main():
    os.makedirs(OUT, exist_ok=True)
    amb_rain_street()
    amb_rain_interior()
    amb_cafe()
    amb_annex()
    amb_domain()
    sfx_rail_distant()
    footsteps()
    ui_sounds()
    device_sounds()
    for name, dur, rms in written:
        print("%-22s %6.2fs  rms %.3f" % (name, dur, rms))
    print("wrote %d files to %s" % (len(written), OUT))


if __name__ == "__main__":
    main()
