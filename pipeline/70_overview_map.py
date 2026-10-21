"""Overview map rendered from the *exported* engine heightmap and manifest.

Courses are drawn from their Godot coordinates, buildings from the hillshaded
heights, so axis flips or offsets in the export would show up as courses that
miss their hills.
"""
import json
import os

os.environ["OPENCV_IO_ENABLE_OPENEXR"] = "1"
import cv2  # noqa: E402
import matplotlib  # noqa: E402

matplotlib.use("Agg")
import matplotlib.pyplot as plt  # noqa: E402
import numpy as np  # noqa: E402

from config import OUT  # noqa: E402

STEP = 4  # every 4th vertex = 8 m


def main():
    m = json.loads((OUT / "engine" / "manifest.json").read_text())
    h = cv2.imread(m["heights"], cv2.IMREAD_UNCHANGED)[::STEP, ::STEP].astype(float)
    sp = m["vertex_spacing"] * STEP
    gy, gx = np.gradient(h, sp)
    az, alt = np.radians(315), np.radians(40)
    slope = np.arctan(np.hypot(gx, gy))
    aspect = np.arctan2(-gx, gy)
    shade = np.sin(alt) * np.cos(slope) + np.cos(alt) * np.sin(slope) * np.cos(az - aspect)
    x0, _, z0 = m["import_position"]
    extent = [x0, x0 + h.shape[1] * sp, z0 + h.shape[0] * sp, z0]

    fig, ax = plt.subplots(figsize=(10, 14), dpi=130)
    ax.imshow(shade, cmap="gray", extent=extent, vmin=-0.2, vmax=1.1)
    water = np.ma.masked_where(h > 1.31, h)
    ax.imshow(water, cmap="Blues_r", extent=extent, alpha=0.6, vmin=-30, vmax=5)
    colors = plt.cm.autumn(np.linspace(0, 1, len(m["courses"])))
    for c, col in zip(m["courses"], colors):
        p = np.array(c["points"])
        ax.plot(p[:, 0], p[:, 2], color=col, lw=2.2)
        ax.plot(p[0, 0], p[0, 2], "o", color=col, ms=6, mec="k")
        ax.annotate(f'{c["name"].replace(" fall line", "")}\n{c["drop_m"]:.0f} m / {c["length_m"]/1000:.1f} km',
                    (p[0, 0], p[0, 2]), xytext=(6, -4), textcoords="offset points", fontsize=7,
                    color="k", bbox=dict(fc="white", ec="none", alpha=0.75, pad=1))
    ax.set_xlabel("Godot x (m east of origin)")
    ax.set_ylabel("Godot z (m south of origin)")
    ax.set_title(f"Seattle terrain as exported to Terrain3D (vertical exaggeration {m['exaggeration']:g}x; "
                 "hillshade from engine heights)", fontsize=9)
    fig.tight_layout()
    fig.savefig(OUT / "overview_courses.png")
    print("wrote", OUT / "overview_courses.png")


if __name__ == "__main__":
    main()
