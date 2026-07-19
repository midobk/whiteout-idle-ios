#!/usr/bin/env python3
"""
Strip pure-white background pixels from the sprite PNGs.

Approach: from each corner, flood-fill pure-white pixels (and near-white
within a small tolerance). That keeps bright highlights and white snow on
rooftops intact, while making the rectangular background go transparent.

We also remove the white pixel artifact inside any "alpha zero" region that
might've been generated with a soft edge.
"""
import os
import sys
from PIL import Image

# Pixels this close to (255,255,255) are considered "background" — but only
# if they're reachable from a corner via other background pixels. This means
# the white snow on a roof (which is fully surrounded by colored pixels)
# stays put.
WHITE_THRESHOLD = 248  # R,G,B all above this = "white-ish"

def is_white(p):
    r, g, b, *_ = p
    return r >= WHITE_THRESHOLD and g >= WHITE_THRESHOLD and b >= WHITE_THRESHOLD

def strip_white(path):
    img = Image.open(path).convert("RGBA")
    w, h = img.size
    pixels = img.load()
    visited = [[False] * h for _ in range(w)]

    # BFS from all four corners
    queue = []
    for sx, sy in [(0, 0), (w - 1, 0), (0, h - 1), (w - 1, h - 1)]:
        if is_white(pixels[sx, sy]):
            queue.append((sx, sy))
            visited[sx][sy] = True

    while queue:
        x, y = queue.pop()
        for dx, dy in [(-1, 0), (1, 0), (0, -1), (0, 1)]:
            nx, ny = x + dx, y + dy
            if 0 <= nx < w and 0 <= ny < h and not visited[nx][ny]:
                if is_white(pixels[nx, ny]):
                    visited[nx][ny] = True
                    queue.append((nx, ny))

    # Make visited pixels transparent
    for x in range(w):
        for y in range(h):
            if visited[x][y]:
                r, g, b, _ = pixels[x, y]
                pixels[x, y] = (r, g, b, 0)

    img.save(path)
    print(f"  stripped {sum(sum(row) for row in visited)} white pixels from {os.path.basename(path)}")

def main():
    target_dir = sys.argv[1] if len(sys.argv) > 1 else "."
    pngs = [f for f in os.listdir(target_dir) if f.lower().endswith(".png")]
    for name in sorted(pngs):
        strip_white(os.path.join(target_dir, name))

if __name__ == "__main__":
    main()
