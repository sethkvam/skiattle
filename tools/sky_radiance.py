"""How brightly Godot 4.7's PhysicalSkyMaterial lights the map, against the ProceduralSkyMaterial in
game/assets/environment.tres, at the game's sun (game/scripts/sun.gd: 27.81 deg up, from 206.63 deg on the
map grid). Both skies are the shader code of Godot's scene/resources/3d/sky_material.cpp (4.7-stable),
in numpy: linear RGB before exposure and tonemapping, colour uniforms sRGB -> linear (source_color), sun
energy 1, the procedural sky's sun of size 0 (only its glow).

    .tools/env/bin/python tools/sky_radiance.py [turbidity=3] [rayleigh=2] [mie=0.005]

It prints the two skies in a few directions and the cosine-weighted mean over the sky, which is what
lights an upward face (ambient light from the sky), and the energy multiplier that makes the physical
sky's equal the procedural sky's: game/scripts/settings.gd PHYSICAL_SKY.
"""
import math
import sys

import numpy as np

ELEVATION, GRID_AZIMUTH = 27.812, 206.63


def lin(c):
    c = np.asarray(c, float)
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def physical(eye, sun, rayleigh=2.0, rayleigh_color=(0.3, 0.405, 0.6), mie=0.005, g=0.8,
             mie_color=(0.69, 0.729, 0.812), turbidity=10.0, energy=1.0):
    rc, mc = lin(rayleigh_color), lin(mie_color)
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
    L = (sun_energy * ratio * (1 - ext)) ** 1.5
    L = L * (1.0 + ((sun_energy * ratio * ext) ** 0.5 - 1.0) * min(max((1.0 - zen_ang) ** 5, 0), 1))
    return L ** (1.0 / (1.2 + 1.2 * sun_fade))


def procedural(eye, sun, top=(0.3, 0.46, 0.7), horizon=(0.76, 0.82, 0.89), sky_curve=0.15, sun_angle_max=30.0,
               sun_curve=0.15):
    y = float(np.clip(eye[1], -1, 1))
    sky = lin(top) + (lin(horizon) - lin(top)) * min(max((1.0 - y) ** (0.6 / sky_curve), 0), 1)
    a = float(eye @ sun)
    amax = math.cos(math.radians(sun_angle_max))
    if a > amax:
        c2 = (1.0 - a) / (1.0 - amax)
        sky = sky + (np.ones(3) - sky) * min(max((1.0 - c2) ** (1.6 / sun_curve ** 1.4), 0), 1)
    return sky


def luminance(c):
    return 0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2]


def direction(elev_deg, az_deg):
    e, a = math.radians(elev_deg), math.radians(az_deg)
    return np.array([math.sin(a) * math.cos(e), math.sin(e), -math.cos(a) * math.cos(e)])


def main() -> None:
    kw = {k: float(v) for k, v in (a.split("=") for a in sys.argv[1:])}
    kw.setdefault("turbidity", 3.0)
    sun = direction(ELEVATION, GRID_AZIMUTH)
    for name, e, a in [("zenith", 90, 0), ("45 deg up, away from the sun", 45, GRID_AZIMUTH - 180),
                       ("45 deg up, toward it", 45, GRID_AZIMUTH), ("5 deg up, toward it", 5, GRID_AZIMUTH),
                       ("5 deg up, to the side", 5, GRID_AZIMUTH - 90), ("5 deg up, away", 5, GRID_AZIMUTH - 180)]:
        p, q = physical(direction(e, a), sun, **kw), procedural(direction(e, a), sun)
        print(f"{name:30s} physical {np.round(p, 3)}  procedural {np.round(q, 3)}")
    rng = np.random.default_rng(1)
    u, v = rng.random(20000), rng.random(20000)
    r, phi = np.sqrt(u), 2 * math.pi * v
    dirs = np.stack([r * np.cos(phi), np.sqrt(1 - u), r * np.sin(phi)], 1)  # cosine-weighted upper hemisphere
    yp = luminance(np.mean([physical(d, sun, **kw) for d in dirs], 0))
    yq = luminance(np.mean([procedural(d, sun) for d in dirs], 0))
    print(f"sky light on an upward face (luminance): physical {yp:.4f}, procedural {yq:.4f}; "
          f"energy multiplier to match: {yq / yp:.2f}")


if __name__ == "__main__":
    main()
