"""Procedural generator for Elemental Arena's reusable stylized combat VFX meshes.

Standard-library Python 3 only. Writes Wavefront OBJ files (positions, UVs, normals) that Roblox
Studio's 3D Importer and Blender can open. Output is deterministic: no randomness.

Conventions (docs/ASSET_PIPELINE.md): units are studs, +Y is up, -Z is forward (Roblox LookVector),
the pivot is the origin. U runs along a mesh's length or around it, V across it, both in 0..1, so a
flame texture can scroll along U or V.

    python art/vfx/generate_meshes.py                 # write meshes to art/vfx/meshes/
    python art/vfx/generate_meshes.py --check         # validate the OBJ files on disk
    python art/vfx/generate_meshes.py --out DIR --check
"""

import argparse
import math
import os
import sys

MAX_TRIANGLES = 2000
TAU = 2.0 * math.pi


# --- vector helpers --------------------------------------------------------------------------


def sub(a, b):
    return (a[0] - b[0], a[1] - b[1], a[2] - b[2])


def cross(a, b):
    return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])


def dot(a, b):
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]


def length(a):
    return math.sqrt(dot(a, a))


def normalize(a):
    n = length(a)
    return (a[0] / n, a[1] / n, a[2] / n)


# --- mesh building ---------------------------------------------------------------------------


class Mesh:
    """Triangle mesh with one position, UV and smoothing group per vertex."""

    def __init__(self):
        self.positions = []
        self.uvs = []
        self.groups = []
        self.triangles = []

    def vertex(self, p, uv, group=0):
        self.positions.append(p)
        self.uvs.append(uv)
        self.groups.append(group)
        return len(self.positions) - 1

    def grid(self, rows, group=0):
        """Add rows of (position, uv) points; quads join row i to row i+1, point j to j+1.

        Which side is the front depends on the row and point directions; --check verifies each
        mesh faces the way its MESHES entry says.
        """
        ids = [[self.vertex(p, uv, group) for p, uv in row] for row in rows]
        for i in range(len(ids) - 1):
            for j in range(len(ids[i]) - 1):
                a, b, c, d = ids[i][j], ids[i + 1][j], ids[i + 1][j + 1], ids[i][j + 1]
                self.triangles.append((a, b, c))
                self.triangles.append((a, c, d))
        return ids

    def fan(self, ring_ids, tip, uv_v, group=0, flip=False):
        """Close a ring to a single point. One tip vertex per wedge keeps each wedge's own U, and
        its own normal: a smooth normal at a sharp, curled tip can face away from some wedges.
        Use flip=True to close a grid's last row and flip=False to close its first row, so the
        wedges wind the same way as the grid."""
        for j in range(len(ring_ids) - 1):
            u = (self.uvs[ring_ids[j]][0] + self.uvs[ring_ids[j + 1]][0]) / 2
            t = self.vertex(tip, (u, uv_v), (group, "tip", j))
            a, b = ring_ids[j], ring_ids[j + 1]
            self.triangles.append((a, t, b) if flip else (a, b, t))

    def normals(self):
        """Area-weighted smooth normals, welded by position within a smoothing group so UV seams
        and duplicated tip vertices do not show as shading seams."""
        acc = {}
        keys = []
        for p, g in zip(self.positions, self.groups):
            key = (round(p[0], 5), round(p[1], 5), round(p[2], 5), g)
            keys.append(key)
            acc.setdefault(key, (0.0, 0.0, 0.0))
        for a, b, c in self.triangles:
            n = cross(sub(self.positions[b], self.positions[a]), sub(self.positions[c], self.positions[a]))
            for i in (a, b, c):
                s = acc[keys[i]]
                acc[keys[i]] = (s[0] + n[0], s[1] + n[1], s[2] + n[2])
        return [normalize(acc[k]) for k in keys]


def ring(center, axis_a, axis_b, radius_fn, segments, v):
    """Points around a closed loop (last point duplicates the first, for the UV seam)."""
    pts = []
    for j in range(segments):
        th = TAU * j / segments
        r = radius_fn(th)
        c, s = math.cos(th), math.sin(th)
        p = tuple(center[k] + r * (c * axis_a[k] + s * axis_b[k]) for k in range(3))
        pts.append((p, (j / segments, v)))
    # Exact copy, so float noise at 2*pi cannot split the seam.
    pts.append((pts[0][0], (1.0, v)))
    return pts


def revolve(profile, segments, v_values):
    """Surface of revolution around +Y. profile: [(radius, height)], ordered so the front face
    (normal) points up and outward when the profile runs outward from the axis."""
    rows = []
    for (r, y), v in zip(profile, v_values):
        row = []
        for j in range(segments):
            th = -TAU * j / segments
            row.append(((r * math.cos(th), y, r * math.sin(th)), (j / segments, v)))
        row.append((row[0][0], (1.0, v)))
        rows.append(row)
    return rows


# --- the meshes ------------------------------------------------------------------------------


def flame_arc():
    """Swing trail: a 120 degree crescent ribbon in the horizontal plane, centered on -Z (forward),
    widest in the middle and tapering at both ends, slightly cupped. Single-sided, faces up.
    U along the swing (0 = start, 1 = end), V across (0 = inner edge, 1 = outer edge)."""
    mesh = Mesh()
    along, across = 48, 4
    radius, span = 4.0, math.radians(120)
    rows = []
    for i in range(along + 1):
        t = i / along
        # Swing runs from the right (+X) across forward (-Z) to the left (-X).
        ang = -math.pi / 2 + (t - 0.5) * span
        width = 0.08 + 1.4 * math.sin(math.pi * t) ** 1.5
        row = []
        for j in range(across + 1):
            s = j / across
            r = radius - width / 2 + width * s
            y = 0.25 * width * (s - 0.5) ** 2  # cup: edges lift a little
            row.append(((r * math.cos(ang), y, r * math.sin(ang)), (t, s)))
        rows.append(row)
    mesh.grid(rows)
    return mesh


def energy_trail():
    """Dash trail: a tube that starts open at the origin (the fighter) and tapers to a point 8 studs
    behind (+Z), with a gentle sideways bend. U around the tube, V along it (0 = head, 1 = tip)."""
    mesh = Mesh()
    along, around = 32, 12
    length_studs = 8.0

    def center(t):
        return (0.6 * math.sin(math.pi * t), 0.0, length_studs * t)

    rings = []
    for i in range(along):
        t = i / along
        c = center(t)
        tangent = normalize(sub(center(t + 1e-4), center(t - 1e-4)))
        side = normalize(cross((0.0, 1.0, 0.0), tangent))
        up = cross(tangent, side)
        radius = 0.6 * (1 - t) ** 0.8
        rings.append(ring(c, side, up, lambda th, r=radius: r, around, t))
    # Reversed so the tube faces outward.
    ids = mesh.grid([list(reversed(r)) for r in rings])
    mesh.fan(ids[-1], center(1.0), 1.0, flip=True)
    return mesh


def impact_ring():
    """Hit shock ring: a flat annulus on the ground plane (radius 1.5 to 3.0) with a raised inner
    lip 0.25 studs high. Single-sided, faces up. U around, V outward (0 = inner, 1 = outer)."""
    mesh = Mesh()
    profile = [(1.5, 0.0), (1.6, 0.25), (1.9, 0.18), (2.4, 0.06), (3.0, 0.0)]
    v = [i / (len(profile) - 1) for i in range(len(profile))]
    mesh.grid(revolve(profile, 48, v))
    return mesh


def shockwave():
    """Roar release: an open, shallow dome shell, 6 studs radius at the rim, 1.5 studs high, with a
    small opening at the top. Single-sided, faces up and out. U around, V from top (0) to rim (1)."""
    mesh = Mesh()
    rim, height, steps = 6.0, 1.5, 9
    profile = []
    for i in range(steps + 1):
        r = 0.4 + (rim - 0.4) * i / steps
        profile.append((r, height * (1 - (r / rim) ** 2)))
    v = [i / steps for i in range(steps + 1)]
    mesh.grid(revolve(profile, 48, v))
    return mesh


def flame_tongue():
    """Hand imbuement: a closed, three-lobed teardrop spike 2 studs tall along +Y, twisting half a
    turn and curling slightly forward toward the tip. Base cap at the origin.
    U around, V up (0 = base, 1 = tip); the cap is in its own smoothing group."""
    mesh = Mesh()
    along, around = 24, 18
    height = 2.0

    def spine(t):
        return (0.0, height * t, -0.25 * t * t)

    rings = []
    for i in range(along):
        t = i / along
        base_r = 0.3 * (1 - t) * (0.55 + 0.9 * t) / 0.55
        twist = math.pi * t
        lobes = lambda th, r=base_r, tw=twist: r * (1 + 0.3 * math.cos(3 * (th + tw)))
        rings.append(ring(spine(t), (1.0, 0.0, 0.0), (0.0, 0.0, 1.0), lobes, around, t))
    ids = mesh.grid(rings)
    mesh.fan(ids[-1], spine(1.0), 1.0, flip=True)
    cap = [mesh.vertex(mesh.positions[k], (mesh.uvs[k][0], 0.0), group=1) for k in ids[0]]
    mesh.fan(cap, spine(0.0), 0.0, group=1)
    return mesh


def flame_trail():
    """Dash or rush trail: a thin closed blade of flame that starts at the origin (the fighter) and
    tapers to a point 6 studs toward -Z (the way the fighter came from). 1.2 studs wide and 0.56
    thick at the head, an S-curve to the sides, flickering notches along both edges (the two edges
    are out of step). The head end is open. U around the blade, V along it (0 = head, 1 = tip)."""
    mesh = Mesh()
    along, around = 34, 8
    length_studs = 6.0

    def center(t):
        return (0.45 * math.sin(TAU * t), 0.12 * math.sin(math.pi * t), -length_studs * t)

    def notch(t, phase):
        # Teeth that point at the tip (slow rise, quick drop, never a vertical step); none at the
        # head, so the head stays 1.2 wide.
        u = (5 * t + phase) % 1.0
        return (u / 0.7 if u < 0.7 else (1 - u) / 0.3) * min(1.0, t * 8)

    def edge(th, t):
        return 1 - 0.35 * abs(math.cos(th)) * notch(t, 0.0 if math.cos(th) >= 0 else 0.5)

    rings = []
    for i in range(along):
        t = i / along
        tangent = normalize(sub(center(t + 1e-4), center(t - 1e-4)))
        side = normalize(cross((0.0, 1.0, 0.0), tangent))
        up = cross(tangent, side)
        half_w = 0.6 * (1 - t) ** 0.85
        half_h = 0.28 * (1 - t) ** 0.6
        axis_a = tuple(half_w * c for c in side)
        axis_b = tuple(half_h * c for c in up)
        rings.append(ring(center(t), axis_a, axis_b, lambda th, t=t: edge(th, t), around, t))
    ids = mesh.grid([list(reversed(r)) for r in rings])
    mesh.fan(ids[-1], center(1.0), 1.0, flip=True)
    return mesh


def charge_aura():
    """Charge aura: an open-ended shell like a rising flame cylinder around a standing humanoid,
    2 studs radius at the base (with a slight flare) narrowing to 1.1 at the top, 5 studs tall,
    twisting a quarter turn on the way up. The top rim has 9 flame tongues; no caps. Single-sided,
    faces out. U around, V up (0 = base, 1 = tongue tips)."""
    mesh = Mesh()
    around, tongues, rows_n = 36, 9, 9
    height = 5.0
    per_tongue = around // tongues
    rows = []
    for i in range(rows_n):
        t = i / (rows_n - 1)
        row = []
        for j in range(around):
            # Triangle wave over the rim: 0 at a tongue tip, 1 in the valley between two tongues.
            u = (j % per_tongue) / per_tongue
            valley = abs(2 * u - 1)
            top = height * (1 - 0.22 * valley)
            y = top * t
            th = TAU * j / around + 0.5 * t
            r = 2.0 * (1 - 0.45 * y / height) + 0.15 * (1 - y / height) ** 6
            row.append(((r * math.cos(th), y, r * math.sin(th)), (j / around, t)))
        row.append((row[0][0], (1.0, t)))
        rows.append(row)
    mesh.grid(rows)
    return mesh


# name -> (builder, facing). "up": front faces point up (mean normal Y > 0.5). "out": front faces
# point away from the mesh's centroid (mean of normal . direction from centroid > 0.2).
MESHES = {
    "flame_arc": (flame_arc, "up"),
    "energy_trail": (energy_trail, "out"),
    "impact_ring": (impact_ring, "up"),
    "shockwave": (shockwave, "out"),
    "flame_tongue": (flame_tongue, "out"),
    "flame_trail": (flame_trail, "out"),
    "charge_aura": (charge_aura, "out"),
}


# --- OBJ write / read / check ----------------------------------------------------------------


def fmt(x):
    s = f"{x:.5f}"
    return "0.00000" if s == "-0.00000" else s


def write_obj(path, name, mesh):
    normals = mesh.normals()
    lines = [
        f"# Elemental Arena VFX mesh '{name}', generated by art/vfx/generate_meshes.py. Do not edit.",
        "# Units: studs. +Y up, -Z forward. Pivot at origin.",
        f"o {name}",
    ]
    lines += ["v " + " ".join(fmt(c) for c in p) for p in mesh.positions]
    lines += ["vt " + " ".join(fmt(c) for c in uv) for uv in mesh.uvs]
    lines += ["vn " + " ".join(fmt(c) for c in n) for n in normals]
    lines += [
        "f " + " ".join(f"{i + 1}/{i + 1}/{i + 1}" for i in tri) for tri in mesh.triangles
    ]
    with open(path, "w", newline="\n") as f:
        f.write("\n".join(lines) + "\n")


def read_obj(path):
    v, vt, vn, faces = [], [], [], []
    with open(path) as f:
        for line in f:
            parts = line.split()
            if not parts:
                continue
            if parts[0] == "v":
                v.append(tuple(float(x) for x in parts[1:4]))
            elif parts[0] == "vt":
                vt.append(tuple(float(x) for x in parts[1:3]))
            elif parts[0] == "vn":
                vn.append(tuple(float(x) for x in parts[1:4]))
            elif parts[0] == "f":
                faces.append([tuple(int(x) - 1 for x in c.split("/")) for c in parts[1:]])
    return v, vt, vn, faces


def check_obj(path, facing):
    """Return (ok, summary). Checks: triangles only and under budget, indices in range, no
    degenerate triangles, UVs in 0..1, unit normals that agree with the winding, no directed
    edge used twice (consistent winding, no edge shared by more than two triangles), and the
    front faces pointing the expected way."""
    v, vt, vn, faces = read_obj(path)
    errors = []
    if not faces:
        errors.append("no faces")
    if len(faces) > MAX_TRIANGLES:
        errors.append(f"{len(faces)} triangles > {MAX_TRIANGLES}")
    edges = set()
    open_edges = 0
    for n, face in enumerate(faces):
        if len(face) != 3:
            errors.append(f"face {n} is not a triangle")
            continue
        if any(not (0 <= c[0] < len(v) and 0 <= c[1] < len(vt) and 0 <= c[2] < len(vn)) for c in face):
            errors.append(f"face {n} index out of range")
            continue
        a, b, c = (v[x[0]] for x in face)
        fn = cross(sub(b, a), sub(c, a))
        if length(fn) / 2 < 1e-6:
            errors.append(f"face {n} is degenerate")
            continue
        if any(dot(fn, vn[x[2]]) <= 0 for x in face):
            errors.append(f"face {n} winding disagrees with its vertex normals")
        keys = [v[x[0]] for x in face]
        for i in range(3):
            e = (keys[i], keys[(i + 1) % 3])
            if e in edges:
                errors.append(f"face {n} repeats a directed edge")
            edges.add(e)
    for e in edges:
        if (e[1], e[0]) not in edges:
            open_edges += 1
    if any(not (0.0 <= x <= 1.0) for uv in vt for x in uv):
        errors.append("UV outside 0..1")
    if any(abs(length(n) - 1.0) > 1e-3 for n in vn):
        errors.append("normal not unit length")
    elif v and len(v) == len(vn):
        centroid = tuple(sum(p[k] for p in v) / len(v) for k in range(3))
        if facing == "up":
            score = sum(n[1] for n in vn) / len(vn)
            ok = score > 0.5
        else:
            score = sum(dot(n, normalize(sub(p, centroid))) for n, p in zip(vn, v)) / len(vn)
            ok = score > 0.2
        if not ok:
            errors.append(f"faces the wrong way ({facing} score {score:.2f})")
    name = os.path.splitext(os.path.basename(path))[0]
    size = os.path.getsize(path)
    status = "OK" if not errors else "FAIL: " + "; ".join(errors[:3])
    summary = (
        f"{name}: {len(faces)} tris, {len(v)} verts, {open_edges} open edges, "
        f"{size / 1024:.1f} KB, {status}"
    )
    return not errors, summary


def main():
    here = os.path.dirname(os.path.abspath(__file__))
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--out", default=os.path.join(here, "meshes"), help="output folder")
    parser.add_argument("--check", action="store_true", help="validate the OBJ files in --out")
    args = parser.parse_args()

    if args.check:
        all_ok = True
        for name in MESHES:
            path = os.path.join(args.out, name + ".obj")
            if not os.path.exists(path):
                print(f"{name}: FAIL: missing {path}")
                all_ok = False
                continue
            ok, summary = check_obj(path, MESHES[name][1])
            print(summary)
            all_ok = all_ok and ok
        return 0 if all_ok else 1

    os.makedirs(args.out, exist_ok=True)
    for name, (build, _) in MESHES.items():
        mesh = build()
        write_obj(os.path.join(args.out, name + ".obj"), name, mesh)
        print(f"wrote {name}.obj ({len(mesh.triangles)} tris, {len(mesh.positions)} verts)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
