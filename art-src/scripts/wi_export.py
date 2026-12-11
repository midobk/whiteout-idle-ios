"""Build Xcode imagesets and update the manifest from rendered @3x sprites."""

import argparse
import csv
import re
from io import BytesIO

from PIL import Image, ImageChops, ImageFilter, PngImagePlugin

from wi_common import ASSET_ID, CATALOG, FIELDS, INFO, SOURCE, catalog_location, frames, imageset, manifest, write_json
from wi_geometry import PROFILES, cell_arg, profile


FRAME_BUDGET = 250_000


def encode_png(image):
    # Cycles can leave arbitrary RGB under fully transparent pixels.
    # Canonicalize those bytes without changing any visible pixel or alpha.
    mask = image.getchannel('A').point([0] + [255] * 255)
    clean = Image.new('RGBA', image.size)
    clean.paste(image, mask=mask)
    srgb = PngImagePlugin.PngInfo()
    srgb.add(b'sRGB', b'\x00')
    with BytesIO() as stream:
        clean.save(stream, format='PNG', pnginfo=srgb, optimize=True)
        return stream.getvalue()


def finish_shadow(image, reduce_noise=False):
    """Keep the rendered catcher shape, tapering it into the transparent cell."""
    alpha = image.getchannel('A')
    model = alpha.point(lambda value: 255 if value >= 230 else 0)
    model = model.filter(ImageFilter.MaxFilter(9)).filter(ImageFilter.GaussianBlur(1.25))
    width, height = image.size
    feather = max(1, round(min(width, height) * .094))

    def ramp(size):
        return bytes(round(255 * min(1, i / feather, (size - 1 - i) / feather) ** 2) for i in range(size))

    x = Image.frombytes('L', (width, 1), ramp(width)).resize(image.size)
    y = Image.frombytes('L', (1, height), ramp(height)).resize(image.size)
    fade = ImageChops.multiply(x, y)
    shadow = Image.new('RGBA', image.size, '#1E2A3A')
    if reduce_noise:
        matte = alpha.filter(ImageFilter.GaussianBlur(1.2))
        opacity = matte.point(lambda value: 0 if value < 4 else min(104, round(value * .72 / 4) * 4))
    else:
        opacity = alpha.point(lambda value: min(104, round(value * .72)))
    shadow.putalpha(ImageChops.multiply(opacity, fade))
    return Image.composite(image, shadow, model)


def encode_pair(image, pair_budget):
    alpha = image.getchannel('A')
    rgb = image.convert('RGB')
    size_2x = (image.width * 2 // 3, image.height * 2 // 3)
    for step in (1, 2, 4, 6, 8, 10, 12, 16):
        candidate = image
        if step > 1:
            lut = [min(255, round(value / step) * step) for value in range(256)]
            candidate = rgb.point(lut * 3).convert('RGBA')
            candidate.putalpha(alpha)
        high = encode_png(candidate)
        if len(high) > FRAME_BUDGET:
            continue
        low = encode_png(candidate.resize(size_2x, Image.Resampling.LANCZOS))
        if pair_budget is None or len(high) + len(low) <= pair_budget:
            return high, low
    raise ValueError('frame exceeds the PNG size budget after color optimization')


def anchor_soles(image, anchor):
    alpha = image.getchannel('A')
    opaque_only = [0] * 255 + [255]
    opaque = alpha.point(opaque_only).getbbox()
    if opaque is None:
        raise ValueError('sole alignment requires an opaque silhouette')
    _, top, _, bottom = alpha.getbbox()
    size_2x = (image.width * 2 // 3, image.height * 2 // 3)
    target_3x = round(image.height * anchor)
    target_2x = round(size_2x[1] * anchor)
    for target in (target_3x, target_3x - 1, target_3x + 1):
        offset = image.height - target - opaque[3]
        if top + offset < 0 or bottom + offset > image.height:
            continue
        if opaque[1] + offset < 2 or target < 2:
            continue
        aligned_alpha = Image.new('L', image.size)
        aligned_alpha.paste(alpha, (0, offset))
        scaled = aligned_alpha.resize(size_2x, Image.Resampling.LANCZOS)
        opaque_2x = scaled.point(opaque_only).getbbox()
        if opaque_2x:
            bottom_2x = size_2x[1] - opaque_2x[3]
            if opaque_2x[1] >= 2 and bottom_2x >= 2 and abs(bottom_2x - target_2x) <= 1:
                aligned = Image.new('RGBA', image.size)
                aligned.paste(image, (0, offset))
                return aligned
    raise ValueError('sole alignment cannot meet both anchor tolerances and clipping guards')


def export(args):
    rows = manifest()
    row = next((row.copy() for row in rows if row['id'] == args.id), {})
    for key in ('category', 'atlas', 'dirs', 'anims', 'replaces', 'priority', 'status', 'drop', 'notes'):
        if (value := getattr(args, key)) is not None:
            row[key] = value
        else:
            row.setdefault(key, '')
    if not ASSET_ID.fullmatch(args.id) or (row['atlas'] and not re.fullmatch(r'[a-z0-9_]+', row['atlas'])):
        raise ValueError('invalid asset id or atlas')
    if not all(row[key] for key in ('category', 'replaces', 'priority', 'status', 'drop')):
        raise ValueError('category, replaces, priority, status, and drop are required for new assets')
    cell = args.cell
    if cell is None and 'cell_w' in row:
        cell = (int(row['cell_w']), int(row['cell_h']))
    geometry = profile(row['category'], cell)
    if args.max_pair_bytes is not None and (args.max_pair_bytes <= 0 or geometry.single):
        raise ValueError('--max-pair-bytes requires a positive limit and @2x/@3x output')
    if args.anchor_soles and row['category'] not in ('character', 'enemy'):
        raise ValueError('--anchor-soles requires a character or enemy sprite')
    row.update(id=args.id, cell_w=geometry.width, cell_h=geometry.height, anchor_x=.5, anchor_y=geometry.anchor)
    if row['anims'] and not row['atlas']:
        raise ValueError('animated assets require a sprite atlas')
    base = catalog_location(CATALOG, args.id, row['atlas'])
    names = frames(row)
    size = (geometry.width * geometry.scale, geometry.height * geometry.scale)
    inputs = []
    for name in names:
        suffix = '.png' if geometry.single else '@3x.png'
        path = SOURCE / 'renders' / args.id / f'{name}{suffix}'
        with Image.open(path) as image:
            if image.mode != 'RGBA' or image.size != size:
                raise ValueError(f'{path}: expected RGBA at {size}')
            inputs.append((name, anchor_soles(image, geometry.anchor) if args.anchor_soles else image.copy()))
    if row['atlas']:
        write_json(base / 'Contents.json', INFO)
    for name, image in inputs:
        imageset_path = base / f'{name}.imageset'
        write_json(imageset_path / 'Contents.json', imageset(name, geometry.single))
        if geometry.single:
            (imageset_path / f'{name}.png').write_bytes(encode_png(image))
        else:
            if geometry.shadow:
                image = finish_shadow(image, reduce_noise=args.max_pair_bytes is not None)
            high, low = encode_pair(image, args.max_pair_bytes)
            (imageset_path / f'{name}@3x.png').write_bytes(high)
            (imageset_path / f'{name}@2x.png').write_bytes(low)
    rows = sorted([current for current in rows if current['id'] != args.id] + [row], key=lambda item: item['id'])
    csv_path = SOURCE / 'manifest.csv'
    draft = csv_path.with_suffix('.tmp')
    with draft.open('w', newline='', encoding='utf-8') as stream:
        writer = csv.DictWriter(stream, FIELDS, lineterminator='\n')
        writer.writeheader()
        writer.writerows(rows)
    draft.replace(csv_path)
    print(f'Exported {len(names)} imagesets for {args.id}.')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--id', required=True)
    parser.add_argument('--category', choices=PROFILES)
    parser.add_argument('--cell', type=cell_arg)
    parser.add_argument('--atlas')
    parser.add_argument('--dirs')
    parser.add_argument('--anims', help='name:frames:fps[:impact], separated by semicolons')
    parser.add_argument('--anchor-soles', action='store_true', help='Align each frame’s opaque ground contact to the anchor')
    parser.add_argument('--max-pair-bytes', type=int, help='Optional combined PNG byte budget per frame')
    parser.add_argument('--replaces')
    parser.add_argument('--priority', choices=('P0', 'P1', 'P2'))
    parser.add_argument('--status', choices=('wip', 'pilot', 'final'))
    parser.add_argument('--drop')
    parser.add_argument('--notes')
    try:
        export(parser.parse_args())
    except (OSError, ValueError) as error:
        parser.exit(1, f'{error}\n')


if __name__ == '__main__':
    main()
