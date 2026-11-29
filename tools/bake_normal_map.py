#!/usr/bin/env python3
"""bake_normal_map.py -- write a tangent-space normal map (.png) from a
height function (Lesson 20).

How this file relates to the others:
  game/shaders/detail/detail_noise.gdshaderinc  the same hash, gradient
                                                noise and fBm, evaluated per
                                                pixel on the GPU
  game/src/render/normal_detail.gd              the same functions in
                                                GDScript; the test
                                                tests/test_20_normal_detail.gd
                                                decodes pixels of the PNG this
                                                script writes and compares them
                                                with NormalDetail
  game/assets/textures/                         where the PNGs go; materials in
                                                game/data/ reference them
Change all three copies of a formula together.

Patterns:
  fbm    the rock detail: periodic fBm of gradient noise, analytic gradient.
         With --period P the first octave repeats every P cells, so the image
         tiles without a seam; the tile is P * scale meters wide.
  domes  a grid of spherical caps: a test pattern whose bumps make a wrong
         green channel visible (Lesson 20, the swatches in the scene).

Encoding (Godot's NORMAL_MAP convention, measured in Lesson 20 section 3.2):
  red   = 0.5 + 0.5 * (normal component toward +u, to the right)
  green = 0.5 + 0.5 * (normal component toward the TOP of the image)
  blue  = 0.5 + 0.5 * (normal component out of the surface)
  --convention directx flips green (DirectX-style maps point it down).

Standard library only: the PNG is written with zlib and struct.

Usage:
  python3 tools/bake_normal_map.py                       (the scene's map)
  python3 tools/bake_normal_map.py --pattern domes --size 128 \
      --output game/assets/textures/tex_dome_test_normal.png
  python3 tools/bake_normal_map.py --help
"""

import argparse
import math
import struct
import time
import zlib

MASK_32 = 0xFFFFFFFF


# ---------------------------------------------------------------- noise ----
# Step 1: the hash. Python integers never overflow, so each multiplication
# is followed by a mask that keeps the low 32 bits, which is what a GPU's
# uint multiplication keeps.

def lowbias32(x):
    x &= MASK_32
    x ^= x >> 16
    x = (x * 0x7FEB352D) & MASK_32
    x ^= x >> 15
    x = (x * 0x846CA68B) & MASK_32
    x ^= x >> 16
    return x


def corner_gradient(cx, cy, seed, period):
    # Step 2: wrap the corner into the period (Python's % is already the
    # mathematical modulo for negative numbers), hash it, turn the hash
    # into an angle, and the angle into a unit vector.
    if period > 0:
        cx %= period
        cy %= period
    h = lowbias32((cx & MASK_32) ^ lowbias32((cy & MASK_32) ^ lowbias32(seed)))
    angle = h * (2.0 * math.pi / 4294967296.0)
    return math.cos(angle), math.sin(angle)


def gradient_noise(x, y, seed, period):
    # Step 3: one octave. Returns (n, dn/dx, dn/dy) in lattice units.
    # The derivation is in detail_noise.gdshaderinc (detail_gradient_noise).
    ix = math.floor(x)
    iy = math.floor(y)
    fx = x - ix
    fy = y - iy
    ux = fx * fx * fx * (fx * (fx * 6.0 - 15.0) + 10.0)
    uy = fy * fy * fy * (fy * (fy * 6.0 - 15.0) + 10.0)
    dux = 30.0 * fx * fx * (fx * (fx - 2.0) + 1.0)
    duy = 30.0 * fy * fy * (fy * (fy - 2.0) + 1.0)
    gax, gay = corner_gradient(ix, iy, seed, period)
    gbx, gby = corner_gradient(ix + 1, iy, seed, period)
    gcx, gcy = corner_gradient(ix, iy + 1, seed, period)
    gdx, gdy = corner_gradient(ix + 1, iy + 1, seed, period)
    va = gax * fx + gay * fy
    vb = gbx * (fx - 1.0) + gby * fy
    vc = gcx * fx + gcy * (fy - 1.0)
    vd = gdx * (fx - 1.0) + gdy * (fy - 1.0)
    k = va - vb - vc + vd
    value = va + ux * (vb - va) + uy * (vc - va) + ux * uy * k
    dx = gax + ux * (gbx - gax) + uy * (gcx - gax) + ux * uy * (gax - gbx - gcx + gdx) + dux * (uy * k + (vb - va))
    dy = gay + ux * (gby - gay) + uy * (gcy - gay) + ux * uy * (gay - gby - gcy + gdy) + duy * (ux * k + (vc - va))
    return value, dx, dy


def fbm_gradient(qx, qy, height, scale, octaves, gain, period):
    # Step 4: the octave sum. q is in meters. The chain rule divides each
    # octave's lattice gradient by its wavelength.
    gx = 0.0
    gy = 0.0
    amplitude = height
    wavelength = scale
    for octave in range(octaves):
        _, dx, dy = gradient_noise(qx / wavelength, qy / wavelength, octave, period)
        gx += amplitude * dx / wavelength
        gy += amplitude * dy / wavelength
        amplitude *= gain
        wavelength *= 0.5
        period *= 2
    return gx, gy


# --------------------------------------------------------------- patterns ----

def fbm_pixel(i, j, size, args):
    # Step 5: the pixel's center in plane meters. Column i runs along +u
    # (plane axis a), row j along +v (plane axis b), downward in the image.
    tile = args.period * args.scale
    qa = (i + 0.5) / size * tile
    qb = (j + 0.5) / size * tile
    ga, gb = fbm_gradient(qa, qb, args.height, args.scale, args.octaves, args.gain, args.period)
    # The bump's normal in (a, b, out) coordinates: (-dh/da, -dh/db, 1).
    return normalize(-ga, -gb, 1.0)


def dome_pixel(i, j, size, args):
    # Step 5 for the test pattern: caps of a sphere of radius R = 1.4 r
    # over discs of radius r = 0.4 cell, so the rim of each cap is tilted
    # asin(1 / 1.4) = 45.6 degrees. Outside the discs the surface is flat.
    cells = args.domes
    cell = size / cells
    x = (i + 0.5) / cell
    y = (j + 0.5) / cell
    da = (x - math.floor(x) - 0.5) * cell
    db = (y - math.floor(y) - 0.5) * cell
    r = 0.4 * cell
    big = 1.4 * r
    d2 = da * da + db * db
    if d2 >= r * r:
        return 0.0, 0.0, 1.0
    up = math.sqrt(big * big - d2)
    # The sphere's outward normal is (point - center) / R; its out-of-plane
    # part is up / R.
    return da / big, db / big, up / big


def normalize(x, y, z):
    length = math.sqrt(x * x + y * y + z * z)
    return x / length, y / length, z / length


def encode(n, convention):
    # Step 6: (a, b, out) -> (red, green, blue). Green points to the top of
    # the image, which is -b, unless the DirectX convention is asked for.
    na, nb, nc = n
    green = -nb if convention == "opengl" else nb
    return tuple(max(0, min(255, int(round((c * 0.5 + 0.5) * 255.0)))) for c in (na, green, nc))


# -------------------------------------------------------------------- PNG ----
# Step 7: a PNG is a signature followed by chunks. Each chunk is
# length (4 bytes, big-endian), type (4 ASCII letters), data, and the CRC-32
# of type + data. IHDR gives the size and pixel format; IDAT holds the
# zlib-compressed rows, each row prefixed by a filter byte (0 = none);
# IEND closes the file.

def png_chunk(kind, data):
    return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data) & MASK_32)


def write_png(path, size, rows):
    header = struct.pack(">IIBBBBB", size, size, 8, 2, 0, 0, 0)  # 8-bit RGB
    raw = b"".join(b"\x00" + bytes(row) for row in rows)
    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n")
        f.write(png_chunk(b"IHDR", header))
        f.write(png_chunk(b"IDAT", zlib.compress(raw, 9)))
        f.write(png_chunk(b"IEND", b""))


# ------------------------------------------------------------------- main ----

def main():
    parser = argparse.ArgumentParser(description="Bake a tangent-space normal map from a height function.")
    parser.add_argument("--pattern", choices=["fbm", "domes"], default="fbm")
    parser.add_argument("--size", type=int, default=512, help="pixels per side")
    parser.add_argument("--height", type=float, default=0.05, help="first-octave height, meters (fbm)")
    parser.add_argument("--scale", type=float, default=0.8, help="first-octave wavelength, meters (fbm)")
    parser.add_argument("--octaves", type=int, default=6, help="octaves (fbm)")
    parser.add_argument("--gain", type=float, default=0.6, help="amplitude ratio between octaves (fbm)")
    parser.add_argument("--period", type=int, default=4, help="cells of the first octave per tile (fbm)")
    parser.add_argument("--domes", type=int, default=4, help="domes per side (domes)")
    parser.add_argument("--convention", choices=["opengl", "directx"], default="opengl")
    parser.add_argument("--output", default="game/assets/textures/tex_granite_detail_normal.png")
    args = parser.parse_args()

    started = time.time()
    pixel = fbm_pixel if args.pattern == "fbm" else dome_pixel
    rows = []
    largest_tilt = 0.0
    for j in range(args.size):
        row = []
        for i in range(args.size):
            n = pixel(i, j, args.size, args)
            largest_tilt = max(largest_tilt, math.degrees(math.acos(max(-1.0, min(1.0, n[2])))))
            row.extend(encode(n, args.convention))
        rows.append(row)
    write_png(args.output, args.size, rows)
    print("%s: %d x %d, %s, largest tilt %.1f degrees, %.1f s" % (
        args.output, args.size, args.size, args.pattern, largest_tilt, time.time() - started))
    if args.pattern == "fbm":
        print("tile %.3f m, %.2f mm per pixel, finest octave %.4f m = %.1f pixels" % (
            args.period * args.scale,
            1000.0 * args.period * args.scale / args.size,
            args.scale / 2 ** (args.octaves - 1),
            args.scale / 2 ** (args.octaves - 1) / (args.period * args.scale / args.size)))


if __name__ == "__main__":
    main()
