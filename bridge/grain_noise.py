"""Independent, reproducible emulsion samples on the oriented photograph's pixel grid."""

import hashlib
import math

import numpy as np
from numba import njit, prange


def photo_seed(key):
    if not key:
        return 0
    return int.from_bytes(hashlib.blake2s(key.encode("utf-8"), digest_size=4).digest(), "little")


# SplitMix64's integer finalizer supplies independent streams without setting
# a process-wide RNG or walking the cropped-out part of each scan line.
@njit(inline="always")
def _mix(value):
    value = (value ^ (value >> np.uint64(30))) * np.uint64(0xbf58476d1ce4e5b9)
    value = (value ^ (value >> np.uint64(27))) * np.uint64(0x94d049bb133111eb)
    return value ^ (value >> np.uint64(31))


@njit(inline="always")
def pixel_stream(x, y, seed, channel, layer):
    xy = (np.uint64(y) << np.uint64(32)) | np.uint64(x)
    stream = (np.uint64(seed) << np.uint64(32)) | np.uint64(channel * 8 + layer)
    return _mix(xy ^ _mix(stream))


@njit(inline="always")
def _uniform(state):
    state += np.uint64(0x9e3779b97f4a7c15)
    # Open interval, including when all 52 high bits are ones.
    return state, (float(_mix(state) >> np.uint64(12)) + 0.5) * (2.0 ** -52)


@njit(inline="always")
def _normal(state):
    state, u = _uniform(state)
    _, v = _uniform(state)
    return math.sqrt(-2 * math.log(u)) * math.cos(2 * math.pi * v)


@njit(cache=True)
def poisson_count(rate, state):
    """Inversion at low means, Hörmann PTRS transformed rejection otherwise."""
    if rate < 10:
        threshold = math.exp(-rate)
        count = 0
        state, product = _uniform(state)
        while product > threshold:
            count += 1
            state, u = _uniform(state)
            product *= u
        return float(count)
    if rate > 1e18:
        return rate + math.sqrt(rate) * _normal(state)

    root = math.sqrt(rate)
    b = 0.931 + 2.53 * root
    a = -0.059 + 0.02483 * b
    inverse_alpha = 1.1239 + 1.1328 / (b - 3.4)
    quick = 0.9277 - 3.6224 / (b - 2)
    while True:
        state, u = _uniform(state)
        state, v = _uniform(state)
        u -= 0.5
        us = 0.5 - abs(u)
        k = math.floor((2 * a / us + b) * u + rate + 0.43)
        if us >= 0.07 and v <= quick:
            return float(k)
        if k < 0 or (us < 0.013 and v > us):
            continue
        if k < 64:
            log_mass = k * math.log(rate) - rate - math.lgamma(k + 1.0)
        else:
            # Stable Stirling log mass for nearly equal, very large k and rate.
            delta = rate - k
            log_mass = (k * math.log1p(delta / k) - delta - 0.5 * math.log(2 * math.pi * k)
                        - 1.0/(12.0*k) + 1.0/(360.0*k*k*k))
        if math.log(v * inverse_alpha / (a / (us * us) + b)) <= log_mass:
            return float(k)


@njit(inline="always")
def sample_density(probability, maximum, particles, uniformity, state):
    probability = min(max(probability, 1e-6), 1 - 1e-6)
    saturation = 1 - probability * uniformity * (1 - 1e-6)
    # Poisson-distributed available grains thinned by development probability.
    count = poisson_count(particles * probability / saturation, state)
    return count * (maximum / particles) * saturation


@njit(parallel=True, cache=True)
def single_layer(density, minimum, maximum, particles, uniformity, seed, x0, y0):
    sampled = np.empty_like(density)
    for y in prange(density.shape[0]):
        for x in range(density.shape[1]):
            for c in range(3):
                probability = (density[y, x, c] + minimum[c]) / maximum[c]
                state = pixel_stream(x0 + x, y0 + y, seed, c, 0)
                sampled[y, x, c] = sample_density(probability, maximum[c], particles[c], uniformity[c], state) - minimum[c]
    return sampled


@njit(parallel=True, cache=True)
def clumping_field(shape, sigma, seed, x0, y0):
    # Lognormal clumping with mean one, independent of the silver particles.
    log_variance = math.log1p(sigma * sigma)
    field = np.empty(shape, dtype=np.float64)
    for y in prange(shape[0]):
        for x in range(shape[1]):
            for c in range(shape[2]):
                state = pixel_stream(x0 + x, y0 + y, seed, c, 3)
                field[y, x, c] = math.exp(math.sqrt(log_variance) * _normal(state) - log_variance / 2)
    return field
