#!/usr/bin/env python3
"""
Lightweight 14-band real-time PipeWire audio spectrum analyzer for black-metal-shell.
Uses `parec -d @DEFAULT_MONITOR@` + pure-Python Goertzel filterbank (zero external deps).
Outputs comma-separated normalized levels (0.00..1.00) at ~30fps, going silent on idle.
"""

import math
import signal
import struct
import subprocess
import sys

SAMPLE_RATE = 16000
FRAME_SAMPLES = 512          # 32ms per frame (~31.25 fps)
FRAME_BYTES = FRAME_SAMPLES * 2
FREQS = [
    55, 85, 130, 195, 290, 430, 640,
    950, 1400, 2050, 3000, 4200, 5600, 7000
]
NUM_BANDS = len(FREQS)

# Precompute Hann window and Goertzel coefficients
WINDOW = [0.5 * (1.0 - math.cos(2.0 * math.pi * i / (FRAME_SAMPLES - 1))) for i in range(FRAME_SAMPLES)]
COEFFS = [2.0 * math.cos(2.0 * math.pi * f / SAMPLE_RATE) for f in FREQS]

# Gentle perceptual high-frequency boost so treble bars dance evenly with bass
BAND_GAIN = [0.85 + 0.08 * i for i in range(NUM_BANDS)]

proc = None


def cleanup(*_):
    global proc
    if proc is not None and proc.poll() is None:
        try:
            proc.terminate()
            proc.wait(timeout=1)
        except Exception:
            try:
                proc.kill()
            except Exception:
                pass
    sys.exit(0)


signal.signal(signal.SIGTERM, cleanup)
signal.signal(signal.SIGINT, cleanup)


def main():
    global proc
    cmd = [
        "parec",
        "--raw",
        "-d", "@DEFAULT_MONITOR@",
        "--format=s16le",
        f"--rate={SAMPLE_RATE}",
        "--channels=1",
        "--latency-msec=30",
        "--client-name=black-metal-visualizer",
    ]
    proc = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    assert proc.stdout is not None

    smooth = [0.0] * NUM_BANDS
    peak_env = 0.08
    was_silent = True
    unpack_fmt = f"<{FRAME_SAMPLES}h"

    while True:
        buf = proc.stdout.read(FRAME_BYTES)
        if not buf or len(buf) < FRAME_BYTES:
            break

        raw = struct.unpack(unpack_fmt, buf)

        # Quick RMS silence gate before running Goertzel
        energy = 0.0
        samples = [0.0] * FRAME_SAMPLES
        inv_norm = 1.0 / 32768.0
        for i in range(FRAME_SAMPLES):
            v = raw[i] * inv_norm
            energy += v * v
            samples[i] = v * WINDOW[i]

        rms = math.sqrt(energy / FRAME_SAMPLES)
        if rms < 0.0008:
            # Decay smoothly to zero, then stop emitting until audio resumes
            still_moving = False
            for b in range(NUM_BANDS):
                if smooth[b] > 0.01:
                    smooth[b] *= 0.72
                    if smooth[b] < 0.01:
                        smooth[b] = 0.0
                    still_moving = True
            if still_moving or not was_silent:
                sys.stdout.write(",".join(f"{x:.2f}" for x in smooth) + "\n")
                sys.stdout.flush()
                was_silent = not still_moving
            peak_env = max(0.06, peak_env * 0.992)
            continue

        was_silent = False
        mags = [0.0] * NUM_BANDS
        frame_max = 0.0

        for b in range(NUM_BANDS):
            coeff = COEFFS[b]
            s_prev = 0.0
            s_prev2 = 0.0
            for x in samples:
                s = x + coeff * s_prev - s_prev2
                s_prev2 = s_prev
                s_prev = s
            power = s_prev2 * s_prev2 + s_prev * s_prev - coeff * s_prev * s_prev2
            mag = math.sqrt(max(0.0, power)) / (FRAME_SAMPLES * 0.5)
            val = math.log1p(mag * 18.0 * BAND_GAIN[b])
            mags[b] = val
            if val > frame_max:
                frame_max = val

        # Adaptive auto-gain envelope
        if frame_max > peak_env:
            peak_env = peak_env * 0.55 + frame_max * 0.45
        else:
            peak_env = max(0.08, peak_env * 0.994)

        inv_peak = 1.0 / max(0.08, peak_env)
        for b in range(NUM_BANDS):
            norm = min(1.0, max(0.0, mags[b] * inv_peak))
            # Fast attack, smooth decay
            if norm > smooth[b]:
                smooth[b] = smooth[b] * 0.30 + norm * 0.70
            else:
                smooth[b] = smooth[b] * 0.76 + norm * 0.24

        sys.stdout.write(",".join(f"{x:.2f}" for x in smooth) + "\n")
        sys.stdout.flush()

    cleanup()


if __name__ == "__main__":
    main()
