"""Build Xcode imagesets and update the manifest from rendered @3x sprites."""

import argparse
import csv
import re

from PIL import Image, PngImagePlugin

from wi_common import ASSET_ID, CATALOG, FIELDS, INFO, SOURCE, catalog_location, frames, imageset, manifest, write_json
from wi_geometry import PROFILES, cell_arg, profile


def save_png(image, destination):
    srgb = PngImagePlugin.PngInfo()
    srgb.add(b'sRGB', b'\x00')
    image.save(destination, pnginfo=srgb, optimize=True)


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
            inputs.append((name, image.copy()))
    if row['atlas']:
        write_json(base / 'Contents.json', INFO)
    for name, image in inputs:
        imageset_path = base / f'{name}.imageset'
        write_json(imageset_path / 'Contents.json', imageset(name, geometry.single))
        if geometry.single:
            save_png(image, imageset_path / f'{name}.png')
        else:
            save_png(image, imageset_path / f'{name}@3x.png')
            resized = image.resize((geometry.width * 2, geometry.height * 2), Image.Resampling.LANCZOS)
            save_png(resized, imageset_path / f'{name}@2x.png')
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
