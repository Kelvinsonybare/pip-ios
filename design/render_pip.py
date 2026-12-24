"""Renders Pip's layers. The app moves the layers; nothing here is animated.

    pip install bpy pillow numpy
    python render_pip.py OUT_DIR [--scale 1.0] [--samples 96] [--only body,arm]

Layers share one camera, so they line up when stacked:
  body   body, feet, tuft and eyeballs
  lids   the eye area without eyeballs; the app slides it over the eyes to blink
  arm    the left arm, raised; the app mirrors it for the right
"""
import argparse
import math
import sys

import bpy
import numpy as np

args = argparse.ArgumentParser()
args.add_argument("out")
args.add_argument("--scale", type=float, default=1.0)
args.add_argument("--samples", type=int, default=96)
args.add_argument("--density", type=float, default=1.0)
args.add_argument("--only", default="body,lids,arm")
args = args.parse_args()

W, H = 1600, 1800          # pixels at scale 1
VIEW_H = 2.95              # world units covered by the image height
VIEW_Z = 0.10              # world height at the image centre
rng = np.random.default_rng(7)

# (x, z, half-width, half-height) as seen from the front
EYES = [(-0.40, 0.27, 0.265, 0.25), (0.40, 0.27, 0.265, 0.25)]

# Left, bottom, width, height of the lids layer; PipArt.lids in the app.
LIDS = (-0.75, -0.08, 1.50, 0.70)


def body_radius(z):
    """Seed-shaped: full and low, narrowing towards the top."""
    z = np.clip(z, -1, 1)
    return 0.93 * (1 - np.abs(z) ** 2.5) ** 0.5 * (1 - 0.20 * z)


def body_surface(n):
    z = rng.uniform(-1, 1, n)
    a = rng.uniform(math.pi, 2 * math.pi, n)  # front half only
    r = body_radius(z)
    p = np.stack([r * np.cos(a), 0.82 * r * np.sin(a), z], 1)
    e = 1e-3
    dr = (body_radius(np.clip(z + e, -1, 1)) - body_radius(np.clip(z - e, -1, 1))) / (2 * e)
    dr = np.clip(dr, -8, 8)
    n_ = np.stack([np.cos(a), np.sin(a) / 0.82, -dr], 1)
    n_ /= np.linalg.norm(n_, axis=1, keepdims=True)
    # Thin out where the parametrisation bunches strands together.
    keep = rng.uniform(0, 1, n) < np.clip(r * np.sqrt(1 + dr ** 2) / 1.6, 0.03, 1)
    return p[keep], n_[keep]


def tube_surface(path, radii, n):
    """A soft tube with a rounded end through `path`."""
    path, radii = np.array(path, float), np.array(radii, float)
    t = rng.uniform(0, 1, n)
    grid = np.linspace(0, 1, len(path))
    fine = np.linspace(0, 1, 200)
    # Smooth the polyline.
    c = np.stack([np.interp(fine, grid, path[:, k]) for k in range(3)], 1)
    r = np.interp(fine, grid, radii)
    k = np.hanning(41); k /= k.sum()
    pad = lambda v: np.convolve(np.pad(v, 20, mode="reflect", reflect_type="odd"), k, "valid")
    c = np.stack([pad(c[:, j]) for j in range(3)], 1)
    r = np.convolve(np.pad(r, 20, mode="edge"), k, "valid")
    s = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(c, axis=0), axis=1))])
    s /= s[-1]
    C = np.stack([np.interp(t, s, c[:, j]) for j in range(3)], 1)
    R = np.interp(t, s, r)
    d = np.gradient(c, s, axis=0)
    D = np.stack([np.interp(t, s, d[:, j]) for j in range(3)], 1)
    D /= np.linalg.norm(D, axis=1, keepdims=True)
    u = np.cross(D, [0, 1, 0.001]); u /= np.linalg.norm(u, axis=1, keepdims=True)
    v = np.cross(D, u)
    a = rng.uniform(0, 2 * math.pi, n)[:, None]
    N = np.cos(a) * u + np.sin(a) * v
    # Cap the far end with a hemisphere.
    cap = rng.uniform(0, 1, n) < 0.28
    m = cap.sum()
    q = rng.normal(size=(m, 3)); q /= np.linalg.norm(q, axis=1, keepdims=True)
    end = d[-1] / np.linalg.norm(d[-1])
    q *= np.sign(q @ end)[:, None]
    N[cap], C[cap], R[cap], D[cap] = q, c[-1], r[-1], end
    return C + N * R[:, None], N, D, (c, r)


def noise(p, f, seed):
    g = np.random.default_rng(seed)
    out = np.zeros((len(p), 3))
    for _ in range(5):
        k = g.normal(size=(3, 3)) * f
        out += np.sin(p @ k + g.uniform(0, 6.28, 3))
    return out / 3


LIGHT, MID, DEEP = (np.array(c) for c in ([0.42, 0.60, 1.0], [0.16, 0.31, 0.92], [0.05, 0.10, 0.62]))


def tint(z, lo=-1.05, hi=0.85):
    t = np.clip((z - lo) / (hi - lo), 0, 1)[:, None]
    return np.where(t < 0.5, DEEP + (MID - DEEP) * t * 2, MID + (LIGHT - MID) * (t - 0.5) * 2)


def add_fur(name, p, n, comb, length, colour, material, width=0.0032):
    count = len(p)
    steps = 6
    length = length * rng.uniform(0.6, 1.2, count)
    clump = noise(p, 9, 1) * 0.20 + noise(p, 26, 2) * 0.22
    # Lying fairly flat: strands that point at the camera show dark roots.
    d = n * 0.34 + comb / (np.linalg.norm(comb, axis=1, keepdims=True) + 0.15) * 0.8 + clump + rng.normal(size=p.shape) * 0.16
    d /= np.linalg.norm(d, axis=1, keepdims=True)
    pts = np.empty((count, steps, 3))
    pts[:, 0] = p - n * 0.004
    for i in range(1, steps):
        pts[:, i] = pts[:, i - 1] + d * (length / (steps - 1))[:, None]
        d = d + comb * 0.10 - n * 0.05
        d /= np.linalg.norm(d, axis=1, keepdims=True)
    data = bpy.data.hair_curves.new(name)
    data.add_curves([steps] * count)
    data.attributes["position"].data.foreach_set("vector", pts.astype(np.float32).ravel())
    taper = np.linspace(1, 0.12, steps)
    rad = (width * 0.5 * rng.uniform(0.7, 1.3, count))[:, None] * taper
    a = data.attributes.get("radius") or data.attributes.new("radius", "FLOAT", "POINT")
    a.data.foreach_set("value", rad.astype(np.float32).ravel())
    shade = np.linspace(0.85, 1.2, steps)[None, :, None]
    c = colour[:, None, :] * shade * rng.uniform(0.85, 1.15, count)[:, None, None]
    c = np.concatenate([c, np.ones((count, steps, 1))], 2)
    data.attributes.new("tint", "FLOAT_COLOR", "POINT").data.foreach_set(
        "color", c.astype(np.float32).ravel())
    data.materials.append(material)
    o = bpy.data.objects.new(name, data)
    bpy.context.scene.collection.objects.link(o)
    return o


def mesh_from_grid(name, rings, material, holes=()):
    """Skin under the fur, from a list of rings of points."""
    k = len(rings[0])
    v = np.concatenate(rings)
    f = [(i * k + j, i * k + (j + 1) % k, (i + 1) * k + (j + 1) % k, (i + 1) * k + j)
         for i in range(len(rings) - 1) for j in range(k)]
    for x, z, a, b in holes:  # or the skin would poke through the eyeballs
        f = [q for q in f if (c := v[list(q)].mean(0))[1] > 0
             or ((c[0] - x) / a) ** 2 + ((c[2] - z) / b) ** 2 > 1]
    m = bpy.data.meshes.new(name)
    m.from_pydata(v.tolist(), [], f)
    m.polygons.foreach_set("use_smooth", [True] * len(f))
    m.materials.append(material)
    o = bpy.data.objects.new(name, m)
    bpy.context.scene.collection.objects.link(o)
    return o


def tube_skin(name, path, material):
    c, r = path
    d = np.gradient(c, axis=0); d /= np.linalg.norm(d, axis=1, keepdims=True)
    a = np.linspace(0, 2 * math.pi, 32, endpoint=False)
    rings = []
    for i in range(0, len(c), 5):
        u = np.cross(d[i], [0, 1, 0.001]); u /= np.linalg.norm(u)
        v = np.cross(d[i], u)
        rings.append(c[i] + r[i] * (np.cos(a)[:, None] * u + np.sin(a)[:, None] * v))
    for b in np.linspace(0, math.pi / 2, 9)[1:]:
        u = np.cross(d[-1], [0, 1, 0.001]); u /= np.linalg.norm(u)
        v = np.cross(d[-1], u)
        rings.append(c[-1] + d[-1] * r[-1] * math.sin(b)
                     + r[-1] * max(math.cos(b), 1e-3) * (np.cos(a)[:, None] * u + np.sin(a)[:, None] * v))
    return mesh_from_grid(name, rings, material)


def principled(name, colour=None, attribute=None, **inputs):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    if attribute:
        a = m.node_tree.nodes.new("ShaderNodeAttribute")
        a.attribute_name = attribute
        m.node_tree.links.new(a.outputs["Color"], b.inputs["Base Color"])
    else:
        b.inputs["Base Color"].default_value = (*colour, 1)
    for key, value in inputs.items():
        b.inputs[key.replace("_", " ")].default_value = value
    return m


def area(name, location, target, size, power, colour=(1, 1, 1)):
    l = bpy.data.lights.new(name, "AREA")
    l.size, l.energy, l.color = size, power, colour
    o = bpy.data.objects.new(name, l)
    o.location = location
    from mathutils import Vector
    o.rotation_euler = (Vector(target) - Vector(location)).to_track_quat("-Z", "Y").to_euler()
    bpy.context.scene.collection.objects.link(o)


bpy.ops.wm.read_factory_settings(use_empty=True)
S = bpy.context.scene
S.render.engine = "CYCLES"
S.cycles.device = "CPU"
S.cycles.samples = args.samples
S.cycles.use_adaptive_sampling = True
S.cycles.adaptive_threshold = 0.03
S.cycles.max_bounces = 5
S.cycles.use_denoising = True
S.render.film_transparent = True
S.render.resolution_x, S.render.resolution_y = int(W * args.scale), int(H * args.scale)
S.render.image_settings.file_format = "PNG"
S.render.image_settings.color_mode = "RGBA"
S.view_settings.view_transform = "Standard"
world = bpy.data.worlds.new("w"); S.world = world
world.use_nodes = True
bg = world.node_tree.nodes.get("Background") or world.node_tree.nodes.new("ShaderNodeBackground")
bg.inputs[0].default_value = (0.80, 0.88, 1, 1)
bg.inputs[1].default_value = 0.55

cam = bpy.data.cameras.new("cam")
cam.type = "ORTHO"
cam.ortho_scale = max(VIEW_H, VIEW_H * W / H)
co = bpy.data.objects.new("cam", cam)
co.location, co.rotation_euler = (0, -10, VIEW_Z), (math.pi / 2, 0, 0)
S.collection.objects.link(co); S.camera = co

area("key", (-2.6, -4.2, 4.4), (0, 0, 0.2), 2.6, 390, (1, 0.97, 0.93))
area("fill", (4.0, -4.0, 1.0), (0, 0, 0), 4, 70, (0.75, 0.85, 1))
area("rim", (1.6, 3.2, 3.6), (0, 0, 0.4), 2.5, 330, (0.8, 0.9, 1))

FUR = principled("fur", attribute="tint", Roughness=0.62, Specular_IOR_Level=0.25)
SKIN = principled("skin", (0.05, 0.10, 0.55), Roughness=1)
SKIN_LOW = principled("skin low", (0.03, 0.06, 0.42), Roughness=1)
WHITE = principled("eye", (0.93, 0.94, 0.96), Roughness=0.18)

DOWN = np.array([0, 0, -1.0])


def tangent(v, n):
    t = v - (v * n).sum(1, keepdims=True) * n
    return t


def build_body(with_eyes):
    objects = []
    p, n = body_surface(int(620_000 * args.density))
    comb = tangent(np.broadcast_to(DOWN, p.shape), n)
    length = np.full(len(p), 0.075)
    if with_eyes:
        keep = np.ones(len(p), bool)
        for x, z, a, b in EYES:
            dx, dz = (p[:, 0] - x) / a, (p[:, 2] - z) / b
            dist = np.sqrt(dx ** 2 + dz ** 2)
            keep &= dist > 0.94
            # Fur parts around the eye, so only a few strands cross its edge.
            # Below the eye it leans up over the edge, which is what makes the eye
            # look set into the coat instead of stuck onto it.
            near = np.clip(1.6 - dist, 0, 0.6)[:, None] / 0.6
            out = np.stack([dx, np.zeros_like(dx), np.where(dz < 0, -dz * 0.35, dz)], 1)
            out /= np.linalg.norm(out, axis=1, keepdims=True) + 1e-6
            comb = comb * (1 - near) + tangent(out, n) * near * 0.55
            length *= 1 - 0.40 * near[:, 0]
        p, n, comb, length = p[keep], n[keep], comb[keep], length[keep]
    objects.append(add_fur("fur", p, n, comb, length, tint(p[:, 2]), FUR))

    zs = np.sin(np.linspace(-math.pi / 2, math.pi / 2, 80))
    a = np.linspace(0, 2 * math.pi, 96, endpoint=False)
    objects.append(mesh_from_grid("skin", [
        np.stack([body_radius(z) * np.cos(a), 0.82 * body_radius(z) * np.sin(a), np.full(96, z)], 1)
        for z in zs], SKIN, EYES if with_eyes else ()))

    # Feet
    for s in (-1, 1):
        path = [(s * 0.36, -0.02, -0.78), (s * 0.37, -0.06, -1.0), (s * 0.39, -0.14, -1.07)]
        p, n, d, skin = tube_surface(path, [0.23, 0.235, 0.21], int(60_000 * args.density))
        ok = p[:, 2] > -1.27
        p, n, d = p[ok], n[ok], d[ok]
        objects.append(add_fur("foot", p, n, tangent(d, n), 0.06, tint(p[:, 2] + 0.15), FUR))
        objects.append(tube_skin("foot skin", skin, SKIN_LOW))

    # Tuft: three soft locks curling to one side
    for path, radii in [
        ([(0.0, 0.0, 0.93), (-0.03, -0.02, 1.13), (0.05, -0.03, 1.30), (0.20, -0.04, 1.33)], [0.13, 0.115, 0.075, 0.025]),
        ([(-0.07, 0.0, 0.93), (-0.16, -0.02, 1.07), (-0.17, -0.02, 1.20), (-0.09, -0.03, 1.27)], [0.10, 0.085, 0.055, 0.02]),
        ([(0.08, 0.0, 0.93), (0.15, -0.02, 1.03), (0.25, -0.02, 1.09), (0.34, -0.03, 1.06)], [0.10, 0.08, 0.05, 0.02]),
    ]:
        p, n, d, skin = tube_surface(path, radii, int(42_000 * args.density))
        objects.append(add_fur("tuft", p, n, tangent(d, n) + d * 0.5, 0.085, tint(p[:, 2] + 0.05), FUR))
        objects.append(tube_skin("tuft skin", skin, SKIN))

    if with_eyes:
        for x, z, a_, b_ in EYES:
            # Sit the eyeball so that its middle is just proud of the fur.
            r = body_radius(np.array(z))
            y = -0.82 * math.sqrt(max(r ** 2 - x ** 2, 0))
            bpy.ops.mesh.primitive_uv_sphere_add(segments=96, ring_count=48, location=(x, y + 0.035, z))
            o = bpy.context.object
            o.scale = (a_ * 1.09, 0.13, b_ * 1.09)
            o.rotation_euler = (0, 0, math.atan2(x * 0.82 ** 2, -y) * 0.75)
            bpy.ops.object.shade_smooth()
            o.data.materials.append(WHITE)
            objects.append(o)
    return objects


def build_arm():
    # Raised in a wave: shoulder tucked behind the body, paw up and out.
    path = [(-0.62, 0.10, -0.12), (-0.88, 0.06, 0.00), (-1.03, 0.02, 0.18), (-1.08, 0.0, 0.36)]
    p, n, d, skin = tube_surface(path, [0.16, 0.175, 0.175, 0.17], int(120_000 * args.density))
    colour = tint(p[:, 2] * 0.9 + 0.10)
    return [add_fur("arm", p, n, tangent(d, n), 0.065, colour, FUR), tube_skin("arm skin", skin, SKIN)]


def render(name, build):
    global rng
    rng = np.random.default_rng(7)  # so body and lids grow the same coat
    objects = build()
    S.render.use_border = S.render.use_crop_to_border = name == "lids"
    if name == "lids":
        x, z, w, h = LIDS
        view_w = VIEW_H * W / H
        S.render.border_min_x, S.render.border_max_x = 0.5 + x / view_w, 0.5 + (x + w) / view_w
        S.render.border_min_y = 0.5 + (z - VIEW_Z) / VIEW_H
        S.render.border_max_y = 0.5 + (z + h - VIEW_Z) / VIEW_H
    S.render.filepath = f"{args.out}/{name}.png"
    bpy.ops.render.render(write_still=True)
    for o in objects:
        bpy.data.objects.remove(o, do_unlink=True)


for layer in args.only.split(","):
    render(layer, {"body": lambda: build_body(True), "lids": lambda: build_body(False), "arm": build_arm}[layer])
