"""Testy generatora dźwięków: python -m unittest discover -s tools -p "test_*.py"."""
from __future__ import annotations

import io
import sys
import unittest
import wave
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import sounds  # noqa: E402


class SoundsTest(unittest.TestCase):
    def test_deterministic(self) -> None:
        self.assertEqual(sounds.build(), sounds.build())

    def test_short_mono_wav(self) -> None:
        for name, data in sounds.build().items():
            with wave.open(io.BytesIO(data)) as w:
                self.assertEqual((w.getnchannels(), w.getsampwidth(), w.getframerate()), (1, 2, sounds.RATE), name)
                self.assertLess(w.getnframes() / w.getframerate(), 1.0, name)

    def test_repo_assets_are_current(self) -> None:
        for name, data in sounds.build().items():
            self.assertEqual((sounds.OUT / name).read_bytes(), data, f"{name}: uruchom python tools/sounds.py")


if __name__ == "__main__":
    unittest.main()
