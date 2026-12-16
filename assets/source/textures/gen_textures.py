#!/usr/bin/env python3
"""Deterministic generator for NOEN's original PBR textures and signage.

Outputs to game/assets/runtime/textures/:
  <name>_albedo.jpg  (sRGB)          <name>_normal.png (OpenGL / +Y, linear)
  <name>_orm.jpg     (R=AO, G=roughness, B=metalness, linear)
Plus sign_*.png (RGBA albedo, emissive by material) and masks.

All content is original (procedural noise + local OFL fonts). Fixed seeds: same script -> same pixels.
Usage: python3 gen_textures.py <repo_root>
"""
import os
import sys
import json
import hashlib
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter

ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.abspath(os.path.join(os.path.dirname(__file__), "../../.."))
OUT = os.path.join(ROOT, "game/assets/runtime/textures")
FONTS = os.path.join(ROOT, "game/assets/runtime/fonts")
os.makedirs(OUT, exist_ok=True)
MANIFEST = {}


# ---------------------------------------------------------------- noise utilities (all tileable)
def norm(a):
    a = a - a.min()
    m = a.max()
    return a / m if m > 0 else a


def fractal(n, beta, seed, lo=0.0):
    """Tileable 1/f^beta noise via FFT filtering; lo removes frequencies below lo (cycles/texture)."""
    rng = np.random.default_rng(seed)
    w = rng.standard_normal((n, n))
    F = np.fft.fft2(w)
    fx = np.fft.fftfreq(n)[:, None] * n
    fy = np.fft.fftfreq(n)[None, :] * n
    f = np.sqrt(fx ** 2 + fy ** 2)
    f[0, 0] = 1.0
    F = F / f ** beta
    F[f < lo] = 0
    F[0, 0] = 0
    return norm(np.real(np.fft.ifft2(F)))


def speckle(n, density, seed, size=1):
    rng = np.random.default_rng(seed)
    m = (rng.random((n, n)) < density).astype(np.float32)
    if size > 1:
        img = Image.fromarray((m * 255).astype(np.uint8)).filter(ImageFilter.MaxFilter(size | 1))
        m = np.asarray(img, dtype=np.float32) / 255.0
    return m


def blur(a, r):
    # Wrap-padded 8-bit Gaussian blur keeps the result tileable.
    pad = int(r * 3) + 1
    t = np.pad(a, pad, mode="wrap")
    im = Image.fromarray((np.clip(t, 0, 1) * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(r))
    out = np.asarray(im, dtype=np.float32) / 255.0
    return out[pad:-pad, pad:-pad]


def streaks(n, seed, count=60, length=(0.1, 0.5), width=(1, 4)):
    """Vertical grime/rain streaks (downward), wrapped horizontally."""
    rng = np.random.default_rng(seed)
    m = np.zeros((n, n), np.float32)
    for _ in range(count):
        x = rng.integers(0, n)
        y0 = rng.integers(0, n)
        L = int(n * rng.uniform(*length))
        w = int(rng.integers(width[0], width[1] + 1))
        strength = rng.uniform(0.3, 1.0)
        ys = (y0 + np.arange(L)) % n
        fade = np.linspace(1.0, 0.0, L) ** 1.5 * strength
        for dx in range(-w, w + 1):
            xx = (x + dx) % n
            m[ys, xx] = np.maximum(m[ys, xx], fade * (1 - abs(dx) / (w + 1)))
    return blur(m, 1.2)


def height_to_normal(h, strength):
    dx = (np.roll(h, -1, axis=1) - np.roll(h, 1, axis=1)) * 0.5 * strength
    dy = (np.roll(h, -1, axis=0) - np.roll(h, 1, axis=0)) * 0.5 * strength
    nx, ny, nz = -dx, dy, np.ones_like(h)  # OpenGL convention: green = +Y (up in image)
    l = np.sqrt(nx ** 2 + ny ** 2 + nz ** 2)
    n = np.stack([nx / l, ny / l, nz / l], -1)
    return ((n * 0.5 + 0.5) * 255).astype(np.uint8)


def lerp(a, b, t):
    t = t[..., None] if np.ndim(t) == 2 else t
    return a + (b - a) * t


def col(hexstr):
    hexstr = hexstr.lstrip("#")
    return np.array([int(hexstr[i:i + 2], 16) / 255.0 for i in (0, 2, 4)], np.float32)


def srgb_save(path, rgb, quality=92):
    img = Image.fromarray((np.clip(rgb, 0, 1) * 255).astype(np.uint8))
    if path.endswith(".jpg"):
        img.save(path, quality=quality, subsampling=0, optimize=True)
    else:
        img.save(path, optimize=True)
    _record(path)


def _record(path):
    with open(path, "rb") as f:
        MANIFEST[os.path.relpath(path, ROOT)] = hashlib.sha256(f.read()).hexdigest()


def save_set(name, albedo, height, normal_strength, rough, metal=None, ao=None):
    n = albedo.shape[0]
    srgb_save(os.path.join(OUT, f"{name}_albedo.jpg"), albedo)
    Image.fromarray(height_to_normal(height, normal_strength)).save(os.path.join(OUT, f"{name}_normal.png"), optimize=True)
    _record(os.path.join(OUT, f"{name}_normal.png"))
    if ao is None:
        ao = np.clip(1.0 - (blur(height, 6) - height) * 1.5, 0.55, 1.0)
    if metal is None:
        metal = np.zeros((n, n), np.float32)
    orm = np.stack([ao, np.clip(rough, 0.02, 1.0), metal], -1)
    srgb_save(os.path.join(OUT, f"{name}_orm.jpg"), orm, quality=94)
    print("texture", name)


# ---------------------------------------------------------------- materials
def asphalt(n=2048):
    base = fractal(n, 1.6, 11)
    fine = fractal(n, 0.6, 12)
    agg = speckle(n, 0.018, 13, 3) * fractal(n, 0.2, 14)
    cracks_src = fractal(n, 2.2, 15, lo=3)
    cracks = np.clip(1.0 - np.abs(cracks_src - 0.5) * 60.0, 0, 1) * (fractal(n, 1.8, 16) > 0.55)
    oil = np.clip((fractal(n, 2.4, 17) - 0.68) * 5, 0, 1)
    patch = (fractal(n, 2.6, 18) > 0.72).astype(np.float32)
    patch = blur(patch, 2)
    c_dark, c_mid, c_light = col("#1d1f22"), col("#34373b"), col("#5a5c5e")
    alb = lerp(c_dark, c_mid, base * 0.7 + fine * 0.3)
    alb = lerp(alb, c_light, agg * 0.7)
    alb = lerp(alb, col("#16181a"), patch * 0.6)
    alb = lerp(alb, col("#0d0e0f"), cracks * 0.9)
    alb = lerp(alb, col("#121214"), oil * 0.5)
    h = base * 0.3 + fine * 0.25 + agg * 0.6 - cracks * 0.8 - patch * 0.05
    rough = 0.86 - agg * 0.12 + fine * 0.08 - oil * 0.25
    save_set("asphalt", alb, h, 6.0, rough)
    # Large-scale puddle mask (R) for the wet shader: low-frequency + edge detail. Tile = 8 m.
    pm = fractal(1024, 2.4, 19)
    pm = np.clip((pm - 0.56) * 6.0, 0, 1) * (0.75 + 0.25 * fractal(1024, 1.0, 20))
    srgb_save(os.path.join(OUT, "puddle_mask.png"), np.stack([pm, pm, pm], -1))


def pavement(n=2048):
    # 0.6 m slabs on a 2 m tile → 3.33 slabs per tile; use 4 slabs per tile (0.5 m) for clean tiling.
    slabs = 4
    yy, xx = np.mgrid[0:n, 0:n] / (n / slabs)
    fx, fy = xx % 1.0, yy % 1.0
    joint = np.minimum(np.minimum(fx, 1 - fx), np.minimum(fy, 1 - fy))
    joint_m = np.clip(1 - joint * 60, 0, 1)
    rng = np.random.default_rng(21)
    tone = rng.uniform(-0.06, 0.06, (slabs, slabs))
    tone_map = tone[(yy.astype(int)) % slabs, (xx.astype(int)) % slabs]
    base = fractal(n, 1.4, 22)
    fine = fractal(n, 0.5, 23)
    stain = np.clip((fractal(n, 2.2, 24) - 0.6) * 3, 0, 1)
    chips = speckle(n, 0.004, 25, 3)
    alb = lerp(col("#4b4c4b"), col("#6d6c68"), np.clip(base * 0.6 + fine * 0.4 + tone_map, 0, 1))
    alb = lerp(alb, col("#2b2a27"), stain * 0.55)
    alb = lerp(alb, col("#1a1a19"), joint_m * 0.85)
    h = fine * 0.3 + base * 0.2 - joint_m * 1.0 - chips * 0.3
    rough = 0.84 + fine * 0.1 - stain * 0.1
    save_set("pavement", alb, h, 5.0, rough)


def painted_concrete(name, paint_hex, seed, n=1024):
    base = fractal(n, 1.5, seed)
    fine = fractal(n, 0.7, seed + 1)
    cluster = fractal(n, 2.2, seed + 2)
    chip_field = fractal(n, 1.05, seed + 5)
    chips = np.clip((chip_field - 0.80 + (cluster - 0.5) * 0.22) * 30, 0, 1)
    st = streaks(n, seed + 3, count=90)
    mineral = np.clip((fractal(n, 2.0, seed + 4) - 0.65) * 4, 0, 1) * np.linspace(0.3, 1.0, n)[:, None]
    paint = col(paint_hex)
    paint_var = lerp(paint * 0.82, paint * 1.08, base)
    concrete = lerp(col("#5d5a55"), col("#878279"), fine)
    alb = lerp(paint_var, concrete, chips)
    alb = lerp(alb, col("#2c2924"), st * 0.55)
    alb = lerp(alb, col("#b9b3a2"), mineral * 0.25)
    h = fine * 0.35 + base * 0.15 + chips * -0.25 + st * -0.05
    rough = 0.78 + chips * 0.12 - st * 0.05 + fine * 0.06
    save_set(name, alb, h, 4.0, rough)


def corrugated(name, paint_hex, seed, n=1024):
    # 2 m tile, 76 mm pitch → ~26 ridges; use 26 for clean tiling. Ridges vary along U (vertical ribs).
    x = np.arange(n) / n
    ridge = 0.5 + 0.5 * np.sin(x * 2 * np.pi * 26)
    ridge = np.tile(ridge, (n, 1))
    base = fractal(n, 1.6, seed)
    rust_field = fractal(n, 1.8, seed + 1)
    st = streaks(n, seed + 2, count=140, length=(0.15, 0.7), width=(1, 3))
    rust = np.clip((rust_field - 0.70) * 5, 0, 1) * np.clip(fractal(n, 1.1, seed + 4) * 1.6, 0, 1)
    rust = np.clip(rust + st * 0.6 * (rust_field > 0.45), 0, 1)
    seams = np.zeros((n, n), np.float32)
    seams[: n // 128, :] = 1.0  # horizontal lap seam at tile edge
    paint = lerp(col(paint_hex) * 0.8, col(paint_hex) * 1.05, base)
    rust_c = lerp(col("#5a2f1a"), col("#8a4a24"), fractal(n, 0.8, seed + 3))
    alb = lerp(paint, rust_c, rust)
    alb = alb * (0.85 + 0.15 * ridge[..., None])
    alb = lerp(alb, col("#1c1a18"), seams * 0.6 + st * 0.25)
    h = ridge * 1.0 + base * 0.08 - rust * 0.05 - seams * 0.5
    rough = 0.55 + rust * 0.35 + base * 0.08
    metal = np.clip(0.55 - rust * 0.55, 0, 1) * 0.0  # painted: dielectric paint; bare spots handled by rust (dielectric)
    save_set(name, alb, h, 14.0, rough, metal)


def painted_metal(name, paint_hex, seed, n=1024, wear=0.7):
    base = fractal(n, 1.4, seed)
    cluster = fractal(n, 2.0, seed + 4)
    edge = np.clip((fractal(n, 1.0, seed + 1) - (wear + 0.12) + (cluster - 0.5) * 0.25) * 25, 0, 1)
    scratches = speckle(n, 0.002, seed + 2, 1)
    scratches = blur(np.maximum(scratches, np.roll(scratches, 3, 1)), 0.6)
    st = streaks(n, seed + 3, count=40, length=(0.05, 0.25), width=(1, 2))
    paint = lerp(col(paint_hex) * 0.85, col(paint_hex) * 1.05, base)
    bare = col("#6f6d69")
    alb = lerp(paint, bare, edge)
    alb = lerp(alb, col("#4a2a18"), st * 0.5)
    alb = lerp(alb, col("#9a9894"), scratches * 0.6)
    metal = np.clip(edge + scratches * 0.6, 0, 1)
    rough = 0.48 + base * 0.12 + st * 0.2 - edge * 0.12
    h = base * 0.08 - edge * 0.2
    save_set(name, alb, h, 3.0, rough, metal)


def rust_steel(n=1024):
    base = fractal(n, 1.2, 41)
    blot = fractal(n, 1.9, 42)
    fine = fractal(n, 0.4, 43)
    alb = lerp(col("#3b2416"), col("#7a3e1d"), base * 0.6 + fine * 0.4)
    alb = lerp(alb, col("#2a2a2a"), np.clip((blot - 0.6) * 3, 0, 1) * 0.6)
    h = fine * 0.5 + base * 0.3
    rough = 0.82 + fine * 0.12
    metal = np.clip((blot - 0.6) * 3, 0, 1) * 0.5
    save_set("rust_steel", alb, h, 6.0, rough, metal)


def brick(name, seed, n=1024, mortar_hex="#8f877a", brick_hexes=("#7c3426", "#8e402c", "#6a2c21", "#9b4a33")):
    # 2 m tile: brick 0.22 x 0.075 m (+10 mm joints) -> ~9 bricks x 24 courses; use 8 x 24.
    cols, rows = 8, 24
    yy, xx = np.mgrid[0:n, 0:n].astype(np.float32)
    row = (yy / (n / rows)).astype(int)
    xoff = (row % 2) * 0.5
    u = xx / (n / cols) + xoff
    bx = np.floor(u).astype(int) % cols
    fx, fy = u % 1.0, (yy / (n / rows)) % 1.0
    jx, jy = 0.045, 0.13
    mortar = ((fx < jx) | (fy < jy)).astype(np.float32)
    mortar = blur(mortar, 0.8)
    rng = np.random.default_rng(seed)
    palette = np.array([col(h) for h in brick_hexes])
    idx = rng.integers(0, len(palette), (rows, cols))
    tint = rng.uniform(0.82, 1.08, (rows, cols))
    bcol = palette[idx[row % rows, bx]] * tint[row % rows, bx][..., None]
    fine = fractal(n, 0.6, seed + 1)
    base = fractal(n, 1.5, seed + 2)
    soot = np.clip((fractal(n, 2.0, seed + 3) - 0.55) * 2.5, 0, 1)
    alb = bcol * (0.85 + 0.25 * fine[..., None])
    alb = lerp(alb, col(mortar_hex) * (0.8 + 0.3 * base[..., None]), mortar)
    alb = lerp(alb, col("#2a2220"), soot * 0.35)
    h = (1 - mortar) * (0.6 + fine * 0.3) + base * 0.1
    rough = 0.82 + mortar * 0.1 - fine * 0.05
    save_set(name, alb, h, 5.0, rough)


def wood(n=1024):
    yy, xx = np.mgrid[0:n, 0:n].astype(np.float32) / n
    warp = fractal(n, 1.8, 51) * 6.0
    grain = 0.5 + 0.5 * np.sin((yy * 38 + warp) * 2 * np.pi)
    grain = grain ** 3
    fine = fractal(n, 0.5, 52)
    planks = ((xx * 6) % 1.0 < 0.01).astype(np.float32)
    wear = np.clip((fractal(n, 1.6, 53) - 0.6) * 3, 0, 1)
    alb = lerp(col("#2e1a10"), col("#5a3520"), grain * 0.5 + fine * 0.3)
    alb = lerp(alb, col("#7a5236"), wear * 0.35)
    alb = lerp(alb, col("#120a06"), planks * 0.8)
    h = grain * 0.2 + fine * 0.2 - planks * 0.6
    rough = 0.38 + fine * 0.12 + wear * 0.25 - grain * 0.05
    save_set("wood_stained", alb, h, 3.0, rough)


def floor_tiles(n=1024):
    tiles = 10  # 0.2 m tiles on a 2 m tile
    yy, xx = np.mgrid[0:n, 0:n].astype(np.float32) / (n / tiles)
    fx, fy = xx % 1.0, yy % 1.0
    grout = blur(((fx < 0.04) | (fy < 0.04)).astype(np.float32), 0.8)
    rng = np.random.default_rng(61)
    checker = ((xx.astype(int) + yy.astype(int)) % 2).astype(np.float32)
    tone = rng.uniform(0.85, 1.1, (tiles, tiles))[yy.astype(int) % tiles, xx.astype(int) % tiles]
    wear = np.clip((fractal(n, 1.5, 62) - 0.45) * 2, 0, 1)
    fine = fractal(n, 0.6, 63)
    a = lerp(col("#7a3a26"), col("#2a2e30"), checker) * tone[..., None]
    a = lerp(a, col("#8b7f6c"), wear * 0.25)
    a = lerp(a, col("#3d3832"), grout)
    h = (1 - grout) * 0.8 + fine * 0.1 - wear * 0.1
    rough = 0.32 + wear * 0.35 + grout * 0.4 + fine * 0.05
    save_set("floor_tiles", a, h, 4.0, rough)


def plaster(n=1024):
    base = fractal(n, 1.7, 71)
    fine = fractal(n, 0.9, 72)
    cracks = np.clip(1 - np.abs(fractal(n, 2.2, 73, lo=2) - 0.5) * 80, 0, 1) * (fractal(n, 1.6, 74) > 0.6)
    lower = np.clip((np.linspace(0, 1, n)[:, None] - 0.7) * 3, 0, 1) * np.ones((1, n))
    alb = lerp(col("#9c8466"), col("#b89d79"), base * 0.6 + fine * 0.4)
    alb = lerp(alb, col("#5d4a36"), lower * 0.35 * fractal(n, 1.2, 75)[..., None].squeeze())
    alb = lerp(alb, col("#4a3c2e"), cracks * 0.6)
    h = fine * 0.4 + base * 0.2 - cracks * 0.4
    rough = 0.86 + fine * 0.08
    save_set("plaster_warm", alb, h, 3.5, rough)


def canvas(name, hex_a, hex_b, seed, n=1024):
    yy, xx = np.mgrid[0:n, 0:n].astype(np.float32)
    weave = 0.5 + 0.25 * np.sin(xx * 2 * np.pi / 4) + 0.25 * np.sin(yy * 2 * np.pi / 4)
    stripes = ((xx / (n / 8)).astype(int) % 2).astype(np.float32)
    base = fractal(n, 1.5, seed)
    dirt = np.clip((fractal(n, 1.9, seed + 1) - 0.5) * 2, 0, 1)
    patch = np.zeros((n, n), np.float32)
    prng = np.random.default_rng(seed + 2)
    for _ in range(5):
        x0, y0 = prng.integers(0, n, 2)
        pw, ph = prng.integers(n // 12, n // 5, 2)
        ys = (y0 + np.arange(ph)) % n
        xs = (x0 + np.arange(pw)) % n
        patch[np.ix_(ys, xs)] = 1.0
    a = lerp(col(hex_a), col(hex_b), stripes)
    a = a * (0.8 + 0.2 * base[..., None])
    a = lerp(a, col("#5b5a4e"), patch * 0.8)
    a = lerp(a, col("#2a2620"), dirt * 0.28)
    h = weave * 0.3 + patch * 0.2
    rough = 0.9 - dirt * 0.05
    save_set(name, a, h, 2.0, rough)


def epoxy_floor(n=1024):
    base = fractal(n, 1.6, 81)
    fine = fractal(n, 0.5, 82)
    scuffs = np.clip((fractal(n, 1.2, 83) - 0.55) * 3, 0, 1)
    alb = lerp(col("#3c4043"), col("#50555a"), base * 0.7 + fine * 0.3)
    alb = lerp(alb, col("#2a2b2c"), scuffs * 0.4)
    h = fine * 0.1
    rough = 0.42 + scuffs * 0.3 + fine * 0.05
    save_set("epoxy_floor", alb, h, 2.0, rough)


def civic_stone(n=1024):
    base = fractal(n, 1.5, 91)
    fine = fractal(n, 0.7, 92)
    blocks = 4
    yy, xx = np.mgrid[0:n, 0:n].astype(np.float32) / (n / blocks)
    joint = blur((((xx % 1.0) < 0.012) | ((yy % 1.0) < 0.02)).astype(np.float32), 0.8)
    alb = lerp(col("#9d907c"), col("#c2b59c"), base * 0.6 + fine * 0.4)
    alb = lerp(alb, col("#5b5247"), joint * 0.7)
    h = (1 - joint) * 0.5 + fine * 0.3
    rough = 0.8 + fine * 0.1
    save_set("civic_stone", alb, h, 3.0, rough)


def grime_mask(n=512):
    g = np.clip(fractal(n, 1.6, 101) * 0.6 + streaks(n, 102, count=40) * 0.6, 0, 1)
    srgb_save(os.path.join(OUT, "grime_mask.png"), np.stack([g, g, g], -1))


# ---------------------------------------------------------------- signage (original text + symbols)
def font(name, size):
    return ImageFont.truetype(os.path.join(FONTS, name), size)


def _stable(s):
    return int(hashlib.sha256(s.encode()).hexdigest(), 16) % 1000


def sign(name, w, h, bg, fg, lines, border=None, symbol=None, glow=False, plate_wear=True):
    """lines: list of (text, font_file, size, y, align)."""
    img = Image.new("RGBA", (w, h), bg)
    d = ImageDraw.Draw(img)
    if border:
        bw, bc = border
        d.rectangle([bw // 2, bw // 2, w - bw // 2 - 1, h - bw // 2 - 1], outline=bc, width=bw)
    if symbol:
        symbol(d, img)
    for text, fnt, size, y, align in lines:
        f = font(fnt, size)
        tw = d.textlength(text, font=f)
        x = (w - tw) / 2 if align == "c" else (40 if align == "l" else w - tw - 40)
        d.text((x, y), text, font=f, fill=fg)
    if plate_wear:
        arr = np.asarray(img).astype(np.float32) / 255.0
        n = fractal(max(w, h), 1.6, _stable(name))[:h, :w]
        st = streaks(max(w, h), _stable(name) + 7, count=25)[:h, :w]
        arr[..., :3] *= (0.86 + 0.14 * n[..., None]) * (1 - 0.35 * st[..., None])
        img = Image.fromarray((np.clip(arr, 0, 1) * 255).astype(np.uint8), "RGBA")
    p = os.path.join(OUT, f"sign_{name}.png")
    img.save(p, optimize=True)
    _record(p)
    print("sign", name)


def sym_bluenight(d, img):
    # Original mark: crescent above a cup, drawn with primitives.
    cx, cy, r = 150, 128, 70
    d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=(232, 210, 170, 255))
    d.ellipse([cx - r + 28, cy - r - 10, cx + r + 28, cy + r - 10], fill=(18, 36, 66, 255))
    d.rounded_rectangle([cx - 48, cy + 10, cx + 30, cy + 70], radius=10, outline=(232, 210, 170, 255), width=8)
    d.arc([cx + 18, cy + 18, cx + 58, cy + 56], -90, 90, fill=(232, 210, 170, 255), width=8)


def sym_hazard(d, img):
    w, h = img.size
    for i in range(-h, w, 48):
        d.polygon([(i, 0), (i + 24, 0), (i + 24 + h // 4, h // 4), (i + h // 4, h // 4)], fill=(222, 170, 40, 255))


def signage():
    sign("bluenight", 1024, 256, (18, 36, 66, 255), (240, 222, 186, 255),
         [("BLUENIGHT", "Inter-SemiBold.otf", 112, 38, "r"), ("CAFE  ·  OPEN LATE  ·  PUBLIC BOARD", "JetBrainsMono-Regular.ttf", 28, 186, "r")],
         border=(10, (200, 170, 120, 255)), symbol=sym_bluenight)
    sign("market", 1024, 192, (34, 40, 44, 255), (226, 216, 196, 255),
         [("VELA STREET MARKET", "Inter-SemiBold.otf", 80, 34, "c"), ("STALLS 1–24  ·  WATER POINT  ·  REPAIRS", "JetBrainsMono-Regular.ttf", 26, 140, "c")],
         border=(8, (120, 128, 132, 255)))
    sign("annex", 1024, 384, (210, 206, 196, 255), (28, 30, 32, 255),
         [("SERVICE ANNEX 7", "Inter-SemiBold.otf", 86, 92, "c"), ("AUTHORISED PERSONNEL ONLY", "Inter-SemiBold.otf", 52, 196, "c"),
          ("WaveOS RELAY NODE  VELA-07  ·  CCTV IN OPERATION", "JetBrainsMono-Regular.ttf", 28, 290, "c")],
         border=(14, (28, 30, 32, 255)), symbol=sym_hazard)
    sign("acid_rain", 768, 384, (222, 170, 40, 255), (24, 22, 18, 255),
         [("ACIDIC RAIN ADVISORY", "Inter-SemiBold.otf", 58, 60, "c"), ("COVER EXPOSED SKIN", "Inter-SemiBold.otf", 46, 160, "c"),
          ("RINSE EYES AT WATER POINT", "JetBrainsMono-Bold.ttf", 34, 260, "c")], border=(12, (24, 22, 18, 255)))
    sign("noodles", 768, 192, (120, 30, 24, 255), (246, 226, 190, 255),
         [("NOODLES & BROTH", "Inter-SemiBold.otf", 78, 40, "c"), ("HOT  ·  12 CR", "JetBrainsMono-Bold.ttf", 30, 136, "c")], border=(8, (246, 226, 190, 255)))
    sign("repairs", 768, 192, (22, 62, 64, 255), (220, 240, 236, 255),
         [("REPAIRS", "Inter-SemiBold.otf", 84, 24, "c"), ("DECKS · OPTICS · RADIOS", "JetBrainsMono-Bold.ttf", 34, 130, "c")], border=(8, (120, 190, 184, 255)))
    sign("produce", 768, 192, (54, 74, 36, 255), (236, 232, 200, 255),
         [("FRESH PRODUCE", "Inter-SemiBold.otf", 78, 40, "c"), ("GREENHOUSE GROWN", "JetBrainsMono-Bold.ttf", 30, 136, "c")], border=(8, (236, 232, 200, 255)))
    sign("water", 768, 192, (30, 54, 92, 255), (226, 236, 246, 255),
         [("WATER FILTERS", "Inter-SemiBold.otf", 78, 40, "c"), ("CARTRIDGES · REFILLS", "JetBrainsMono-Bold.ttf", 30, 136, "c")], border=(8, (226, 236, 246, 255)))
    sign("street_rennys", 768, 160, (24, 70, 48, 255), (236, 240, 232, 255),
         [("RENNYS PARK DRIVE  →", "Inter-SemiBold.otf", 56, 46, "c")], border=(8, (236, 240, 232, 255)))
    sign("street_festival", 768, 160, (24, 70, 48, 255), (236, 240, 232, 255),
         [("←  FESTIVAL PARK", "Inter-SemiBold.otf", 56, 46, "c")], border=(8, (236, 240, 232, 255)))
    sign("closed", 768, 256, (200, 196, 186, 255), (150, 24, 20, 255),
         [("MARKET CLOSED", "Inter-SemiBold.otf", 80, 40, "c"), ("BEYOND THIS POINT", "Inter-SemiBold.otf", 56, 140, "c")], border=(12, (150, 24, 20, 255)))
    sign("menu", 512, 768, (22, 24, 22, 255), (232, 226, 210, 255),
         [("BLUENIGHT", "Inter-SemiBold.otf", 64, 40, "c"), ("ROOIBOS ........ 6", "JetBrainsMono-Regular.ttf", 32, 170, "c"),
          ("COFFEE ......... 8", "JetBrainsMono-Regular.ttf", 32, 230, "c"), ("BROTH ......... 12", "JetBrainsMono-Regular.ttf", 32, 290, "c"),
          ("VETKOEK ........ 5", "JetBrainsMono-Regular.ttf", 32, 350, "c"), ("PUBLIC DIVE BOOTH", "Inter-SemiBold.otf", 36, 470, "c"),
          ("15 MIN ......... 15", "JetBrainsMono-Regular.ttf", 32, 530, "c"), ("BOARD IS OFFLINE —", "JetBrainsMono-Bold.ttf", 28, 640, "c"),
          ("ASK NALEDI", "JetBrainsMono-Bold.ttf", 28, 685, "c")], border=(10, (120, 110, 90, 255)), plate_wear=False)
    sign("isolator", 512, 256, (214, 210, 200, 255), (24, 24, 24, 255),
         [("MAGLOCK ISOLATOR", "Inter-SemiBold.otf", 46, 40, "c"), ("ANNEX 7 · SERVICE USE ONLY", "JetBrainsMono-Bold.ttf", 26, 120, "c"),
          ("UP = ON   DOWN = ISOLATED", "JetBrainsMono-Regular.ttf", 24, 180, "c")], border=(8, (24, 24, 24, 255)))
    sign("dive_booth", 768, 192, (16, 30, 34, 255), (120, 220, 210, 255),
         [("PUBLIC DIVE BOOTH", "Inter-SemiBold.otf", 64, 36, "c"), ("CIVIC EXCHANGE · 15 MIN", "JetBrainsMono-Bold.ttf", 30, 128, "c")], border=(6, (60, 140, 132, 255)))
    sign("notice_clinic", 512, 680, (226, 222, 210, 255), (30, 30, 30, 255),
         [("CLINIC QUEUE", "Inter-SemiBold.otf", 56, 40, "c"), ("PAPER LIST — DAY 2", "JetBrainsMono-Bold.ttf", 30, 120, "c"),
          ("Exchange is down.", "Inter-Regular.otf", 30, 220, "c"), ("Write your name", "Inter-Regular.otf", 30, 270, "c"),
          ("and block number.", "Inter-Regular.otf", 30, 320, "c"), ("— Vela St Clinic", "Inter-Regular.otf", 28, 560, "c")], plate_wear=False)
    sign("notice_cat", 512, 680, (236, 232, 200, 255), (30, 30, 30, 255),
         [("LOST", "Inter-SemiBold.otf", 110, 40, "c"), ("GREY CAT", "Inter-SemiBold.otf", 56, 180, "c"), ("answers to 'Tau'", "Inter-Regular.otf", 30, 270, "c"),
          ("ask at the noodle stall", "Inter-Regular.otf", 28, 500, "c")], plate_wear=False)
    sign("charter", 1024, 640, (74, 58, 38, 255), (226, 204, 150, 255),
         [("CHARTER OF THE CIVIC EXCHANGE", "Inter-SemiBold.otf", 52, 50, "c"), ("LANE A  CARRIES THE PUBLIC", "JetBrainsMono-Bold.ttf", 44, 210, "c"),
          ("LANE B  CARRIES THE PUBLIC", "JetBrainsMono-Bold.ttf", 44, 300, "c"), ("LANE C  CARRIES THE SERVICE", "JetBrainsMono-Bold.ttf", 44, 390, "c"),
          ("held in common for the people of Vela Street", "Inter-Regular.otf", 30, 520, "c")], border=(16, (150, 120, 70, 255)))
    sign("wave_logo", 512, 512, (0, 0, 0, 0), (120, 220, 210, 255), [("WaveOS", "Inter-SemiBold.otf", 84, 330, "c")],
         symbol=lambda d, img: [d.arc([96 + i * 30, 60 + i * 30, 416 - i * 30, 380 - i * 30], 200, 340, fill=(120, 220, 210, 255), width=14) for i in range(3)],
         plate_wear=False)


def runoff_sign():
    sign("runoff", 512, 288, (154, 134, 85, 255), (34, 29, 21, 255),
         [("ACID RUNOFF", "Inter-SemiBold.otf", 52, 36, "c"),
          ("KEEP GUTTER CLEAR", "JetBrainsMono-Bold.ttf", 28, 125, "c"),
          ("SERVICE ANNEX 7", "JetBrainsMono-Regular.ttf", 24, 208, "c")],
         border=(10, (37, 32, 24, 255)))


def main():
    asphalt()
    pavement()
    painted_concrete("concrete_slate", "#5e6870", 201)
    painted_concrete("concrete_rust", "#7d4632", 211)
    painted_concrete("concrete_teal", "#3f6b6a", 221)
    painted_concrete("concrete_ochre", "#a3824e", 231)
    corrugated("corrugated_grey", "#6b7378", 301)
    corrugated("corrugated_blue", "#3e5a72", 311)
    painted_metal("metal_dark", "#2e3236", 401)
    painted_metal("metal_yellow", "#c69a2a", 411, wear=0.62)
    painted_metal("metal_teal", "#2f5552", 421)
    rust_steel()
    brick("brick_red", 501)
    brick("brick_dark", 511, brick_hexes=("#4a2a24", "#5a3028", "#3d221d", "#62382c"), mortar_hex="#5a554d")
    wood()
    floor_tiles()
    plaster()
    canvas("canvas_red", "#8a2e22", "#c9b48c", 601)
    canvas("canvas_teal", "#2c5a58", "#b8b29a", 611)
    epoxy_floor()
    civic_stone()
    grime_mask()
    signage()
    runoff_sign()
    with open(os.path.join(ROOT, "assets/source/textures/textures_manifest.json"), "w") as f:
        json.dump(dict(sorted(MANIFEST.items())), f, indent=1)
    print("textures:", len(MANIFEST))


if __name__ == "__main__":
    main()
