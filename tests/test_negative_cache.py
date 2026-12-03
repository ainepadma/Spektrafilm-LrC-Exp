"""Check the CMY tap against the real print pipeline and bound its working set."""

from dataclasses import replace
from pathlib import Path
import sys
import unittest
from unittest.mock import Mock, patch

import numpy as np

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from bridge import worker
worker.configure_runtime()
from bridge.negative_cache import NegativeCache
from bridge.recipe import Physical


class ReprintTest(unittest.TestCase):
    def test_dynamic_budget_for_camera_resolutions_and_unknown_memory(self):
        available = Mock(return_value=None)
        cache = NegativeCache(available_bytes=available)
        self.assertEqual(cache.max_bytes, 384 * 1024**2)
        engine = Mock()
        for megapixels in (24, 33):
            density_bytes = megapixels * 1_000_000 * 3 * 8
            available.return_value = 8 * density_bytes
            self.assertEqual(cache.max_bytes, density_bytes)
            available.return_value -= 1
            self.assertLess(cache.max_bytes, density_bytes)
            # An oversized frame takes the bypass before hashing or allocating.
            source = Mock(size=density_bytes // 8)
            cache.render(engine, source, "film", Physical(), "sRGB", "full", 1, 1, (0, 0))
            engine.process.assert_called_with(source, grain_seed=1, origin=(0, 0))
            engine.develop.assert_not_called()
        available.return_value = 48 * 1024**3
        self.assertEqual(cache.max_bytes, 1536 * 1024**2)
        available.return_value = 0
        self.assertEqual(cache.max_bytes, 0)
        fixed = NegativeCache(max_bytes=1024, available_bytes=Mock(side_effect=AssertionError))
        self.assertEqual(fixed.max_bytes, 1024)

    def test_evicts_before_develop_and_keeps_current_hit_under_pressure(self):
        rgb = np.zeros((8, 12, 3), np.float32)
        size = rgb.size * 8
        available = Mock(return_value=16 * size)
        cache = NegativeCache(available_bytes=available)
        engine = Mock()
        engine.print_density.side_effect = lambda d: d.copy()
        resident_on_develop = []

        def develop(image, **_kwargs):
            resident_on_develop.append([int(frame[0, 0, 0]) for frame in cache.frames.values()])
            return image.astype(np.float64)

        def reprint(i):
            cache.render(engine, rgb + i, "film", Physical(), "sRGB", "full", 1, 0, (0, 0))

        engine.develop.side_effect = develop
        reprint(1)
        available.return_value -= size
        reprint(2)
        available.return_value -= size
        self.assertEqual(cache.max_bytes, size * 2)
        reprint(1)  # Promote frame 1 so frame 2 is oldest.
        reprint(3)
        self.assertEqual(resident_on_develop, [[], [1], [1]])
        available.return_value = 6 * size
        self.assertEqual(cache.max_bytes, size)
        reprint(3)
        self.assertEqual(engine.develop.call_count, 3)
        self.assertEqual(len(cache.frames), 1)
        reprint(4)  # Available + the retained frame no longer fits a single negative.
        engine.process.assert_called_once()
        self.assertFalse(cache.frames)

    def test_input_decode_releases_old_negatives_only_if_necessary(self):
        worker.negative_cache.cache_clear()
        self.addCleanup(worker.negative_cache.cache_clear)
        # Stop at TIFF open so all sensor formats can share this check without
        # creating a camera-sized fixture.
        with patch("tifffile.TiffFile", side_effect=FileNotFoundError):
            with self.assertRaises(FileNotFoundError):
                worker.read_input("missing.tif")
            self.assertEqual(worker.negative_cache.cache_info().currsize, 0)
            cache = worker.negative_cache()
            held = np.zeros(100, np.uint8)
            cache.frames.update(first=held.copy(), second=held.copy())
            with patch.object(cache, "_available_bytes", return_value=1400):
                with self.assertRaises(FileNotFoundError):
                    worker.read_input("missing.tif")
            self.assertEqual(list(cache.frames), ["first", "second"])
            with patch.object(cache, "_available_bytes", return_value=600):
                with self.assertRaises(FileNotFoundError):
                    worker.read_input("missing.tif")
            self.assertEqual(list(cache.frames), ["second"])

    def test_two_papers_and_print_exposure_match_fresh_negatives(self):
        y, x = np.mgrid[0:40, 0:60]
        rgb = np.stack((x / 70, y / 50, (x + y) / 120), axis=-1).astype(np.float32)
        film = "kodak_portra_400"
        cache = NegativeCache()
        for i, (paper, print_ev) in enumerate([
            ("kodak_portra_endura", 0), ("fujifilm_crystal_archive_typeii", 0),
            ("fujifilm_crystal_archive_typeii", .65),
        ]):
            physical = Physical(grain_on=False, glare_on=False, print_ev=print_ev)
            engine = worker.simulator(film, paper, False, physical)
            with patch.object(engine, "develop", wraps=engine.develop) as develop:
                actual = cache.render(engine, rgb, film, physical, "sRGB", "full", 1, 7, (0, 0))
                self.assertEqual(develop.call_count, int(i == 0))
            expected = engine.process(rgb, grain_seed=7)
            np.testing.assert_allclose(actual, expected, rtol=0, atol=1e-12)
            if i:
                self.assertGreater(np.max(abs(previous - actual)), .01)
            previous = actual

    def test_input_film_settings_pixel_coordinates_and_bound(self):
        rgb = np.full((8, 8, 3), .25, np.float32)
        cache = NegativeCache(max_bytes=rgb.size * 8 * 2)
        engine = Mock()
        engine.develop.side_effect = lambda x, **kw: x.astype(np.float64)
        engine.print_density.side_effect = lambda x: x + 1
        settings = Physical()

        def reprint(image=rgb, physical=settings, film="film", mode="full", fraction=1,
                    seed=1, origin=(0, 0), src="sRGB"):
            return cache.render(engine, image, film, physical, src, mode, fraction, seed, origin)

        reprint()
        reprint(physical=replace(settings, yellow=.3, magenta=.2, preflash=.01, glare=2))
        self.assertEqual(engine.develop.call_count, 1)
        for i, edit in enumerate((
            {"seed": 2}, {"origin": (2, 3)}, {"mode": "preview"}, {"fraction": .5},
            {"film": "other"}, {"physical": replace(settings, halation=3)},
            {"physical": replace(settings, film_ev=1)}, {"image": rgb + .1},
            {"src": "ProPhoto RGB"}, {"image": rgb.reshape(4, 16, 3)},
        ), start=2):
            reprint(**edit)
            self.assertEqual(engine.develop.call_count, i)
        self.assertLessEqual(len(cache.frames), 2)
        engine.print_density.side_effect = ValueError("invalid paper settings")
        with self.assertRaises(ValueError):
            reprint(image=rgb + .5)
        engine.print_density.side_effect = lambda x: x + 1
        calls = engine.develop.call_count
        reprint(image=rgb + .5)
        self.assertEqual(engine.develop.call_count, calls + 1)
        reprint(image=np.zeros((24, 24, 3), np.float32))
        engine.process.assert_called_once()
        self.assertFalse(cache.frames)
