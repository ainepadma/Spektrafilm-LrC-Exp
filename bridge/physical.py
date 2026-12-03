"""Full film pipeline with exact Poisson thinning for multilayer emulsion grain."""

from dataclasses import replace

import numpy as np
from numba import njit, prange
from spektrafilm.runtime.pipeline import SimulationPipeline
from spektrafilm.utils.fast_gaussian_filter import fast_gaussian_filter
from bridge.grain_noise import clumping_field, pixel_stream, sample_density, single_layer


@njit(cache=True, parallel=True)
def particle_planes(density, exposure_axis, curves, minimum, maximum, particles,
                    uniformity, positive, channel, seed=0, x0=0, y0=0):
    """Interpolate layer densities and sample developed particles in a single pass."""
    height, width = density.shape
    planes = np.empty((3, height, width), dtype=np.float64)
    for row in prange(height):
        for col in range(width):
            value = -density[row, col] if positive else density[row, col]
            if value <= exposure_axis[0]:
                lo = hi = 0
                fraction = 0.0
            elif value >= exposure_axis[-1]:
                lo = hi = len(exposure_axis) - 1
                fraction = 0.0
            else:
                hi = np.searchsorted(exposure_axis, value, side="right")
                lo = hi - 1
                fraction = (value - exposure_axis[lo]) / (exposure_axis[hi] - exposure_axis[lo])
            for layer in range(3):
                layer_density = curves[lo, layer] + fraction * (curves[hi, layer] - curves[lo, layer])
                probability = (layer_density + minimum[layer]) / maximum[layer]
                stream = pixel_stream(x0 + col, y0 + row, seed, channel, layer)
                planes[layer, row, col] = sample_density(
                    probability, maximum[layer], particles[layer], uniformity, stream)
    return planes


class PhysicalSimulator:
    def __init__(self, params, pipeline_factory=SimulationPipeline):
        self.params = params
        self.grain = params.film_render.grain
        # Run the engine's own couplers and develop curve, then insert sampled
        # silver density at its public CMY film tap before printing and scanning.
        film_render = replace(params.film_render, grain=replace(self.grain, active=False))
        self.pipeline = pipeline_factory(replace(params, film_render=film_render))
        film = params.film.data
        self.curves = film.density_curves - np.nanmin(film.density_curves, axis=0)
        self.layers = film.density_curves_layers

    def develop(self, image, grain_seed=0, origin=(0, 0)):
        density = self.pipeline.process(image, collect="cmy_film")
        if not self.grain.active:
            return density
        pitch = self.params.camera.film_format_mm * 1000 / (max(image.shape[:2]) * self.params.io.upscale_factor)
        if self.grain.sublayers_active:
            return self.multilayer_grain(density, pitch, grain_seed, origin)
        grain = self.grain
        minimum = np.asarray(grain.density_min)
        maximum = np.nanmax(self.curves, axis=0) + minimum
        particles = pitch**2 / (grain.particle_area_um2 * np.asarray(grain.particle_scale))
        # Averaging N independent, equal sublayers gives the same thinned
        # Poisson count with the full particle population.
        image = single_layer(density, minimum, maximum, particles,
                             np.asarray(grain.uniformity), grain_seed, *origin)
        return fast_gaussian_filter(image, grain.blur) if grain.blur > .4 else image

    def print_density(self, density):
        # A fresh paper pipeline can receive density without preprocessing RGB.
        self.pipeline._resize_service.pixel_size_um = self.params.camera.film_format_mm * 1000 / max(density.shape[:2])
        return self.pipeline.process(density, inject="cmy_film")

    def process(self, image, grain_seed=0, origin=(0, 0)):
        return self.print_density(self.develop(image, grain_seed, origin))

    def multilayer_grain(self, density, pitch, grain_seed=0, origin=(0, 0)):
        grain = self.grain
        maximum = np.nanmax(self.layers, axis=0)
        fractions = maximum / maximum.sum(axis=0)
        minimum = fractions * np.asarray(grain.density_min)
        maximum = maximum + minimum
        area = (grain.particle_area_um2 * np.asarray(grain.particle_scale_layers)[:, None]
                * np.asarray(grain.particle_scale)[None, :])
        particles = pitch**2 * fractions / area
        positive = self.params.film.is_positive
        image = np.zeros_like(density)
        for channel in range(3):
            axis = self.curves[:, channel]
            planes = particle_planes(
                density[..., channel], -axis if positive else axis, self.layers[..., channel],
                minimum[:, channel], maximum[:, channel], particles[:, channel],
                grain.uniformity[channel], positive, channel, grain_seed, *origin,
            )
            for layer, plane in enumerate(planes):
                sigma = grain.blur_dye_clouds_um * np.sqrt(maximum[layer, channel] / particles[layer, channel])
                # Upstream's default truncate=3 kernel is the identity when
                # its rounded radius is zero.
                image[..., channel] += fast_gaussian_filter(plane, sigma) if 3 * sigma >= .5 else plane
            del plane, planes
        spread, strength = grain.micro_structure
        sigma = strength * .001 / pitch
        if sigma > .05:
            field = clumping_field(image.shape, sigma, grain_seed, *origin)
            blur = spread / pitch
            image *= fast_gaussian_filter(field, blur) if blur > .4 else field
        image -= grain.density_min
        return fast_gaussian_filter(image, grain.blur) if grain.blur > 0 else image
