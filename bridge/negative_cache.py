"""Keep developed negatives for reprinting in one serial renderer process."""

from collections import OrderedDict
import ctypes
from dataclasses import replace
import hashlib
import sys

import numpy as np


class _MemoryStatus(ctypes.Structure):
    # Win32 MEMORYSTATUSEX. Use explicit widths regardless of the Python host.
    _fields_ = [
        ("length", ctypes.c_uint32), ("load", ctypes.c_uint32),
        ("total_physical", ctypes.c_uint64), ("available_physical", ctypes.c_uint64),
        ("total_page_file", ctypes.c_uint64), ("available_page_file", ctypes.c_uint64),
        ("total_virtual", ctypes.c_uint64), ("available_virtual", ctypes.c_uint64),
        ("available_extended_virtual", ctypes.c_uint64),
    ]


def available_physical_bytes():
    if sys.platform != "win32":
        return None
    status = _MemoryStatus()
    status.length = ctypes.sizeof(status)
    try:
        if ctypes.windll.kernel32.GlobalMemoryStatusEx(ctypes.byref(status)):
            return status.available_physical
    except (AttributeError, OSError):
        pass
    return None


class NegativeCache:
    def __init__(self, max_bytes=None, max_entries=2, available_bytes=available_physical_bytes):
        self._fixed_budget = max_bytes
        self._available_bytes = available_bytes
        self.max_entries = max_entries
        self.frames = OrderedDict()

    @property
    def max_bytes(self):
        if self._fixed_budget is not None:
            return self._fixed_budget
        available = self._available_bytes()
        if available is None:
            return 384 * 1024**2
        # Held negatives can be evicted. Count them back into available RAM so
        # storing a frame does not itself shrink the next reprint's allowance.
        held = sum(frame.nbytes for frame in self.frames.values())
        return min(1536 * 1024**2, (available + held) // 8)

    def _reserve(self, incoming, budget, slots=1):
        while self.frames and (len(self.frames) + slots > self.max_entries or
                               sum(f.nbytes for f in self.frames.values()) + incoming > budget):
            self.frames.popitem(last=False)

    def trim(self):
        if self.frames:
            self._reserve(0, self.max_bytes, slots=0)

    def render(self, simulator, rgb, film, physical, input_space, mode, frame_fraction,
               grain_seed, origin):
        # The pinned engine produces three float64 densities at input resolution.
        # Let a large export use the memory previously occupied by smaller proofs.
        budget = self.max_bytes
        estimated = rgb.size * 8
        if not self.max_entries or estimated > budget:
            self.frames.clear()
            return simulator.process(rgb, grain_seed=grain_seed, origin=origin)

        # Hash the actual input to filming, after the TIFF profile, orientation,
        # exposure, scene placement and draft resize. This also catches a changed
        # source at the same path or a recreated rendition of identical pixels.
        pixels = hashlib.sha256(np.ascontiguousarray(rgb).view(np.uint8)).digest()
        film_settings = replace(physical, print_ev=0, yellow=0, magenta=0, preflash=0,
                                glare_on=False, glare=0)
        key = (pixels, rgb.shape, rgb.dtype.str, input_space, film, film_settings,
               mode, frame_fraction, grain_seed, origin)
        density = self.frames.pop(key, None)
        self._reserve(estimated, budget)
        if density is None:
            density = simulator.develop(rgb, grain_seed=grain_seed, origin=origin)
        result = simulator.print_density(density)
        if result.shape != rgb.shape or not np.isfinite(result).all():
            raise ValueError("The engine returned an invalid reprint.")

        if density.nbytes <= budget:
            if density.nbytes > estimated:
                self._reserve(density.nbytes, budget)
            self.frames[key] = density
        return result
