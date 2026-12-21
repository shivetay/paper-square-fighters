#!/usr/bin/env python3
"""Generuje efekty dźwiękowe gry do client/assets/sounds/.

Dźwięki są syntetyczne (sinusy i szum z ziarnem), więc bez plików z zewnątrz i bez licencji.
Wynik jest deterministyczny: ten sam skrypt daje te same bajty. Docelowe dźwięki właściciel
może podmienić później, zachowując nazwy plików.

Użycie: python tools/sounds.py            (zapisuje pliki)
        python tools/sounds.py check      (sprawdza, czy pliki w repo są aktualne)
"""
from __future__ import annotations

import io
import math
import random
import struct
import sys
import wave
from pathlib import Path
from typing import Callable

RATE = 22050
OUT = Path(__file__).resolve().parent.parent / "client" / "assets" / "sounds"

Signal = Callable[[float], float]


def _render(seconds: float, signal: Signal, peak: float = 0.8) -> list[float]:
    n = int(seconds * RATE)
    data = [signal(i / RATE) for i in range(n)]
    top = max(abs(x) for x in data) or 1.0
    # Krótkie wygaszenie na końcu, żeby nie trzaskało.
    fade = int(0.004 * RATE)
    for i in range(fade):
        data[n - 1 - i] *= i / fade
    return [x / top * peak for x in data]


def _noise(seed: int) -> Callable[[], float]:
    r = random.Random(seed)
    return lambda: r.uniform(-1.0, 1.0)


def _lowpassed(seed: int, alpha: float) -> Signal:
    """Szum przepuszczony przez prosty filtr dolnoprzepustowy (ołówek, długopis)."""
    noise = _noise(seed)
    state = [0.0]

    def sig(_: float) -> float:
        state[0] += alpha * (noise() - state[0])
        return state[0]

    return sig


def _tone(freq: float, t: float) -> float:
    return math.sin(2 * math.pi * freq * t) + 0.3 * math.sin(4 * math.pi * freq * t)


def _notes(notes: list[tuple[float, float, float]], decay: float) -> Signal:
    """Nuty (częstotliwość, początek, długość) z wybrzmieniem jak dzwonek."""

    def sig(t: float) -> float:
        out = 0.0
        for freq, start, length in notes:
            dt = t - start
            if 0 <= dt < length:
                attack = min(1.0, dt / 0.005)
                out += _tone(freq, dt) * attack * math.exp(-dt / decay)
        return out

    return sig


def tap() -> list[float]:
    """Stuknięcie ołówkiem o kartkę."""
    noise = _lowpassed(1, 0.5)
    return _render(0.05, lambda t: (noise(t) + 0.6 * math.sin(2 * math.pi * 1800 * t)) * math.exp(-t / 0.008))


def frenzy_tap() -> list[float]:
    """Krótszy, cichszy tik do szybkiego tapowania w Szale."""
    noise = _lowpassed(2, 0.7)
    return _render(0.03, lambda t: (noise(t) + 0.5 * math.sin(2 * math.pi * 2400 * t)) * math.exp(-t / 0.005), 0.5)


def perfect() -> list[float]:
    """Dwa jasne dźwięki dzwonka: PERFECT!"""
    return _render(0.45, _notes([(1318.5, 0.0, 0.45), (1975.5, 0.07, 0.38)], 0.12))


def pen() -> list[float]:
    """Kreskowanie długopisem: szum w rytm pociągnięć."""
    noise = _lowpassed(3, 0.25)
    return _render(0.32, lambda t: noise(t) * (0.5 + 0.5 * math.sin(2 * math.pi * 14 * t)) ** 2 * math.exp(-t / 0.2), 0.55)


def tick() -> list[float]:
    """Odliczanie 3, 2, 1: stuk jak drewienko."""
    return _render(0.08, lambda t: math.sin(2 * math.pi * 900 * t) * math.exp(-t / 0.015), 0.6)


def start() -> list[float]:
    """START!: szybko rosnący ton."""

    def sig(t: float) -> float:
        phase = 2 * math.pi * (400 * t + 0.5 * (1200 - 400) / 0.25 * t * t)
        return math.sin(phase) * min(1.0, t / 0.01) * math.exp(-max(0.0, t - 0.18) / 0.05)

    return _render(0.3, sig, 0.7)


def win() -> list[float]:
    """Wygrana: rosnące arpeggio."""
    return _render(0.8, _notes([(523.3, 0.0, 0.3), (659.3, 0.1, 0.3), (784.0, 0.2, 0.3), (1046.5, 0.3, 0.5)], 0.18))


def lose() -> list[float]:
    """Przegrana: opadające dźwięki."""
    return _render(0.8, _notes([(392.0, 0.0, 0.35), (329.6, 0.18, 0.35), (261.6, 0.36, 0.44)], 0.2), 0.6)


def draw() -> list[float]:
    """Remis: dwa takie same dźwięki."""
    return _render(0.5, _notes([(659.3, 0.0, 0.2), (659.3, 0.2, 0.3)], 0.12), 0.6)


SOUNDS: dict[str, Callable[[], list[float]]] = {
    "tap": tap,
    "frenzy_tap": frenzy_tap,
    "perfect": perfect,
    "pen": pen,
    "tick": tick,
    "start": start,
    "win": win,
    "lose": lose,
    "draw": draw,
}


def to_wav(samples: list[float]) -> bytes:
    buf = io.BytesIO()
    with wave.open(buf, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(b"".join(struct.pack("<h", round(max(-1.0, min(1.0, x)) * 32767)) for x in samples))
    return buf.getvalue()


def build() -> dict[str, bytes]:
    return {f"{name}.wav": to_wav(make()) for name, make in SOUNDS.items()}


def main(argv: list[str]) -> int:
    files = build()
    if argv[1:] == ["check"]:
        stale = [name for name, data in files.items() if not (OUT / name).is_file() or (OUT / name).read_bytes() != data]
        if stale:
            print("Nieaktualne dźwięki (uruchom python tools/sounds.py):", ", ".join(stale))
            return 1
        print(f"Dźwięki aktualne ({len(files)})")
        return 0
    OUT.mkdir(parents=True, exist_ok=True)
    for name, data in files.items():
        (OUT / name).write_bytes(data)
    print(f"Zapisano {len(files)} dźwięków do {OUT}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
