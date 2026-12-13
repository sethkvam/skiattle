"""Compare sky radiance between Godot 4.7 PhysicalSkyMaterial and ProceduralSkyMaterial.

Usage:
    .tools/env/bin/python tools/sky_radiance.py [turbidity=3] [rayleigh=2] [mie=0.005]

Evaluates both Godot 4.7 sky shaders (from scene/resources/3d/sky_material.cpp) in
linear RGB at Seattle's default sun angle (27.81 deg elevation, 206.63 deg grid
azimuth). Prints directional samples, cosine-weighted upper-hemisphere luminance, and
the energy multiplier needed for PhysicalSkyMaterial to match ProceduralSkyMaterial
(used in game/scripts/settings.gd PHYSICAL_SKY).
"""
import math
import sys

import numpy as np

ELEVATION, GRID_AZIMUTH = 27.812, 206.63


def srgb_to_linear(color):
    """Convert an sRGB color tuple or array to linear RGB."""
    color = np.asarray(color, float)
    return np.where(color <= 0.04045, color / 12.92, ((color + 0.055) / 1.055) ** 2.4)


def physical_sky(eye, sun, rayleigh=2.0, rayleigh_color=(0.3, 0.405, 0.6), mie=0.005, g=0.8,
                 mie_color=(0.69, 0.729, 0.812), turbidity=10.0, energy=1.0):
    """Evaluate Godot's PhysicalSkyMaterial linear RGB radiance along a view vector."""
    rc, mc = srgb_to_linear(rayleigh_color), srgb_to_linear(mie_color)
    zen_ang = float(np.clip(sun[1], -1, 1))
    sun_energy = max(0.0, 0.757 * zen_ang) * energy
    sun_fade = 1.0 - float(np.clip(1.0 - math.exp(sun[1]), 0, 1))
    rb = (rayleigh - (1.0 - sun_fade)) * rc * 0.0001
    mb = turbidity * mie * mc * 0.000434
    zen = max(0.0, eye[1])
    om = 1.0 / (zen + 0.15 * (3.885 + 54.5 * zen) ** -1.253)
    ext = np.exp(-(rb * 8.4e3 * om + mb * 1.25e3 * om))
    ct = float(eye @ sun)
    rp = (3.0 / (16.0 * math.pi)) * (1.0 + (ct * 0.5 + 0.5) ** 2)
    mp = 0.0795774715459 * (1 - g * g) / (1 + g * g - 2 * g * ct) ** 1.5
    ratio = (rb * rp + mb * mp) / (rb + mb)
    radiance = (sun_energy * ratio * (1 - ext)) ** 1.5
    radiance = radiance * (1.0 + ((sun_energy * ratio * ext) ** 0.5 - 1.0) * min(max((1.0 - zen_ang) ** 5, 0), 1))
    return radiance ** (1.0 / (1.2 + 1.2 * sun_fade))


def procedural_sky(eye, sun, top=(0.3, 0.46, 0.7), horizon=(0.76, 0.82, 0.89), sky_curve=0.15,
                   sun_angle_max=30.0, sun_curve=0.15):
    """Evaluate Godot's ProceduralSkyMaterial linear RGB radiance along a view vector."""
    y = float(np.clip(eye[1], -1, 1))
    sky = srgb_to_linear(top) + (srgb_to_linear(horizon) - srgb_to_linear(top)) * min(max((1.0 - y) ** (0.6 / sky_curve), 0), 1)
    a = float(eye @ sun)
    amax = math.cos(math.radians(sun_angle_max))
    if a > amax:
        c2 = (1.0 - a) / (1.0 - amax)
        sky = sky + (np.ones(3) - sky) * min(max((1.0 - c2) ** (1.6 / sun_curve ** 1.4), 0), 1)
    return sky


def luminance(color):
    """Return Rec. 709 relative luminance for a linear RGB triple."""
    return 0.2126 * color[0] + 0.7152 * color[1] + 0.0722 * color[2]


def direction(elev_deg, az_deg):
    """Return a unit Godot direction vector (+x east, +y up, -z north) from elevation and azimuth."""
    e, a = math.radians(elev_deg), math.radians(az_deg)
    return np.array([math.sin(a) * math.cos(e), math.sin(e), -math.cos(a) * math.cos(e)])


def main() -> None:
    """Sample both sky models across reference directions and print the luminance ratio."""
    kw = {k: float(v) for k, v in (a.split("=") for a in sys.argv[1:])}
    kw.setdefault("turbidity", 3.0)
    sun = direction(ELEVATION, GRID_AZIMUTH)
    for name, e, a in [("zenith", 90, 0), ("45 deg up, away from the sun", 45, GRID_AZIMUTH - 180),
                       ("45 deg up, toward it", 45, GRID_AZIMUTH), ("5 deg up, toward it", 5, GRID_AZIMUTH),
                       ("5 deg up, to the side", 5, GRID_AZIMUTH - 90), ("5 deg up, away", 5, GRID_AZIMUTH - 180)]:
        p, q = physical_sky(direction(e, a), sun, **kw), procedural_sky(direction(e, a), sun)
        print(f"{name:30s} physical {np.round(p, 3)}  procedural {np.round(q, 3)}")
    rng = np.random.default_rng(1)
    u, v = rng.random(20000), rng.random(20000)
    r, phi = np.sqrt(u), 2 * math.pi * v
    dirs = np.stack([r * np.cos(phi), np.sqrt(1 - u), r * np.sin(phi)], 1)  # Cosine-weighted upper hemisphere.
    yp = luminance(np.mean([physical_sky(d, sun, **kw) for d in dirs], 0))
    yq = luminance(np.mean([procedural_sky(d, sun) for d in dirs], 0))
    print(f"sky light on an upward face (luminance): physical {yp:.4f}, procedural {yq:.4f}; "
          f"energy multiplier to match: {yq / yp:.2f}")


if __name__ == "__main__":
    main()
