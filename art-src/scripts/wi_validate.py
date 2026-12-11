"""Validate Whiteout Idle's shipped art and authoring assets."""

import argparse
import json
import math
import re
import struct
import subprocess
import sys
import tempfile
from pathlib import Path

from PIL import Image, ImageCms, ImageDraw, PngImagePlugin

from wi_common import (
    ART, ASSET_ID, CATALOG, FIELDS, GROUPS, INFO, SOURCE,
    catalog_location, frames, imageset, manifest, write_json,
)
from wi_geometry import PROFILES, profile

APP_ICON = {
    'images': [
        dict({'filename': f'AppIcon-1024{suffix}.png', 'idiom': 'universal', 'platform': 'ios', 'size': '1024x1024'},
             **({'appearances': [{'appearance': 'luminosity', 'value': appearance}]} if appearance else {}))
        for suffix, appearance in (('', ''), ('-dark', 'dark'), ('-tinted', 'tinted'))
    ],
    **INFO,
}


def check_png(path, size, opaque_border=True, mode='RGBA', budget=None, sole_anchor=None):
    if budget and path.stat().st_size > budget:
        raise ValueError(f'exceeds {budget:,}-byte frame budget')
    with path.open('rb') as stream:
        header = stream.read(29)
    if header[:8] != b'\x89PNG\r\n\x1a\n' or header[24] != 8:
        raise ValueError('expected an 8-bit PNG')
    with Image.open(path) as image:
        image.load()
        if (mode and image.mode != mode) or image.size != size:
            raise ValueError(f'expected {mode or "PNG"} {size}, got {image.mode} {image.size}')
        srgb = 'srgb' in image.info
        if 'icc_profile' in image.info:
            from io import BytesIO
            icc = ImageCms.getProfileName(ImageCms.ImageCmsProfile(BytesIO(image.info['icc_profile'])))
            srgb = 'srgb' in icc.lower()
        if not srgb:
            raise ValueError('missing sRGB color metadata')
        if image.mode == 'RGBA':
            alpha = image.getchannel('A')
            if not alpha.getbbox():
                raise ValueError('all pixels are transparent')
            if opaque_border or sole_anchor is not None:
                opaque = alpha.point([0] * 255 + [255]).getbbox()
                if opaque:
                    x0, y0, x1, y1 = opaque
                    if opaque_border and (x0 < 2 or y0 < 2 or x1 > size[0] - 2 or y1 > size[1] - 2):
                        raise ValueError('opaque pixel within 2 px of an edge')
                if sole_anchor is not None:
                    target = round(size[1] * sole_anchor)
                    if not opaque or abs(size[1] - opaque[3] - target) > 1:
                        raise ValueError(f'opaque sole must be {target} ± 1 px above the cell bottom')


def check_audio(path, ffprobe):
    sfx = re.fullmatch(r'sfx_[a-z0-9]+(?:_[a-z0-9]+)*\.wav', path.name)
    loop = re.fullmatch(r'(amb|mus)_[a-z0-9]+(?:_[a-z0-9]+)*_loop\.m4a', path.name)
    if not (sfx or loop):
        raise ValueError('invalid audio filename')
    data = subprocess.run(
        [ffprobe, '-v', 'error', '-show_format', '-show_streams', '-of', 'json', str(path)],
        check=True, capture_output=True, text=True,
    )
    probe = json.loads(data.stdout)
    stream, = probe['streams']
    if stream['sample_rate'] != '44100':
        raise ValueError('audio must be 44.1 kHz')
    duration = float(probe['format']['duration'])
    if sfx:
        stinger = path.stem in ('sfx_region_secured', 'sfx_chapter_complete')
        limit = .08 if path.stem == 'sfx_pad_tick' else 4 if stinger else 1.5
        if stream['codec_name'] != 'pcm_s16le' or stream['channels'] != 1 or not 0 < duration <= limit:
            raise ValueError(f'expected mono PCM16 WAV, at most {limit:g} s')
        import wave
        with wave.open(str(path), 'rb') as audio:
            samples = [sample for sample, in struct.iter_unpack('<h', audio.readframes(audio.getnframes()))]
        peak = max(map(abs, samples))
        if not peak or abs(20 * math.log10(peak / 32768) + 3) > .1:
            raise ValueError('SFX peak must be -3 dBFS')
        if not any(samples[:442]) or abs(samples[-1]) > 32:
            raise ValueError('SFX has leading silence or an abrupt ending')
    elif stream['codec_name'] != 'aac' or stream['channels'] != 2 or not 30 <= duration <= 90:
        raise ValueError('expected stereo AAC, 30–90 s')
    elif not 144000 <= int(stream['bit_rate']) <= 176000:
        raise ValueError('AAC bitrate is outside the 160 kbps encoding tolerance')


def check_anchors(directory):
    results = []
    for category, geometry in PROFILES.items():
        with Image.open(directory / f'{category}.png') as source:
            image = source.convert('RGBA')
        expected = (geometry.width * geometry.scale / 2, geometry.height * geometry.scale * (1 - geometry.anchor))
        if image.size != (geometry.width * geometry.scale, geometry.height * geometry.scale):
            raise ValueError(f'{category}: unexpected anchor-test dimensions {image.size}')
        points = [(index % image.width + .5, index // image.width + .5, a)
                  for index, (r, g, b, a) in enumerate(image.get_flattened_data()) if g > 180 and r < 60 and b < 60 and a]
        if not points:
            raise ValueError(f'{category}: no green origin marker')
        weight = sum(a for _, _, a in points)
        actual = tuple(sum(point[axis] * point[2] for point in points) / weight for axis in (0, 1))
        if max(abs(measured - target) for measured, target in zip(actual, expected)) > 1:
            raise ValueError(f'{category}: anchor {actual} differs from {expected}')
        results.append((category, actual, expected))
    return results


def validate(art=ART, source=SOURCE, ffprobe='ffprobe'):
    errors = []
    catalog = art / CATALOG.name
    for path in [catalog, *(catalog / group for group in set(GROUPS.values()))]:
        metadata = path / 'Contents.json'
        try:
            if json.loads(metadata.read_text(encoding='utf-8')) != INFO:
                errors.append(f'{metadata}: invalid group metadata')
        except (OSError, ValueError) as error:
            errors.append(f'{metadata}: {error}')
    expected = set()
    expected_atlases = set()
    ids = set()
    try:
        rows = manifest(source)
    except (OSError, ValueError) as error:
        errors.append(str(error))
        rows = []
    for row in rows:
        asset_id = row['id']
        try:
            if not ASSET_ID.fullmatch(asset_id) or asset_id in ids or None in row or None in row.values():
                raise ValueError('invalid or duplicate manifest ID')
            ids.add(asset_id)
            if row['atlas'] and not re.fullmatch(r'[a-z0-9_]+', row['atlas']):
                raise ValueError('invalid atlas name')
            if row['anims'] and not row['atlas']:
                raise ValueError('animated assets require a sprite atlas')
            if row['status'] not in ('wip', 'pilot', 'final') or row['priority'] not in ('P0', 'P1', 'P2'):
                raise ValueError('invalid priority or status')
            geometry = profile(row['category'], (int(row['cell_w']), int(row['cell_h'])))
            if float(row['anchor_x']) != .5 or float(row['anchor_y']) != geometry.anchor:
                raise ValueError('manifest anchor differs from category anchor')
            base = catalog_location(catalog, asset_id, row['atlas'])
            if row['atlas']:
                expected_atlases.add(base)
            for name in frames(row):
                directory = base / f'{name}.imageset'
                if directory in expected:
                    raise ValueError(f'duplicate imageset {name}')
                expected.add(directory)
                try:
                    metadata = json.loads((directory / 'Contents.json').read_text(encoding='utf-8'))
                    if metadata != imageset(name, geometry.single):
                        raise ValueError('invalid imageset metadata')
                    for scale in [1] if geometry.single else [2, 3]:
                        file = directory / (f'{name}@{scale}x.png' if scale > 1 else f'{name}.png')
                        size = (geometry.width * scale, geometry.height * scale)
                        nine_slice = name.endswith('_9') or name == 'ui_banner_region'
                        check_png(file, size, not (geometry.single or nine_slice),
                                  budget=250_000 if scale == 3 else None,
                                  sole_anchor=geometry.anchor if row['category'] in ('character', 'enemy') else None)
                    pngs = {item.name for item in directory.iterdir() if item.suffix.lower() == '.png'}
                    references = {image['filename'] for image in metadata['images'] if 'filename' in image}
                    if pngs != references:
                        raise ValueError('unexpected PNG files in imageset')
                except (OSError, ValueError, TypeError) as error:
                    errors.append(f'{directory}: {error}')
        except (ValueError, KeyError, TypeError) as error:
            errors.append(f'{asset_id}: {error}')
    for directory in catalog.rglob('*.imageset'):
        if directory not in expected:
            errors.append(f'{directory}: missing manifest entry')
    for atlas in set(catalog.rglob('*.spriteatlas')) | expected_atlases:
        try:
            if atlas not in expected_atlases or json.loads((atlas / 'Contents.json').read_text(encoding='utf-8')) != INFO:
                raise ValueError('unexpected atlas or invalid metadata')
        except (OSError, ValueError) as error:
            errors.append(f'{atlas}: {error}')
    app_icon = catalog / 'AppIcon.appiconset'
    if app_icon.exists():
        try:
            if json.loads((app_icon / 'Contents.json').read_text(encoding='utf-8')) != APP_ICON:
                raise ValueError('invalid app icon metadata')
            for entry in APP_ICON['images']:
                path = app_icon / entry['filename']
                check_png(path, (1024, 1024), opaque_border=False, mode='RGB' if 'appearances' not in entry else None)
                if path.stem.endswith('-tinted'):
                    with Image.open(path) as img:
                        r, g, b = img.convert('RGB').split()
                        if r.tobytes() != g.tobytes() or r.tobytes() != b.tobytes():
                            raise ValueError('tinted icon must be grayscale')
        except (OSError, ValueError) as error:
            errors.append(f'{app_icon}: {error}')
    for path in (art / 'Audio').glob('*'):
        if path.is_file() and path.name != '.gitkeep':
            try:
                check_audio(path, ffprobe)
            except (OSError, ValueError, KeyError, subprocess.CalledProcessError) as error:
                errors.append(f'{path}: {error}')
    if sum(path.stat().st_size for path in art.rglob('*') if path.is_file()) > 60_000_000:
        errors.append('shipped art exceeds 60 MB')
    for path in (source / 'blender').rglob('*.blend'):
        if path.stat().st_size > 20_000_000:
            errors.append(f'{path}: Blender file exceeds 20 MB')
    anchors = source / 'reference' / 'anchor_tests'
    if anchors.exists():
        try:
            check_anchors(anchors)
        except (OSError, ValueError) as error:
            errors.append(f'{anchors}: {error}')
    return errors


def selftest():
    with tempfile.TemporaryDirectory(prefix='whiteout-validator-') as temp:
        source = Path(temp)
        art = source / 'Art'
        catalog = art / CATALOG.name
        for directory in [catalog, *(catalog / group for group in set(GROUPS.values()))]:
            write_json(directory / 'Contents.json', INFO)
        (source / 'manifest.csv').write_text(','.join(FIELDS) + '\n', encoding='utf-8')
        assert not validate(art, source)
        write_json(catalog / 'Contents.json', {})
        assert validate(art, source)
        path = source / 'test.png'
        image = Image.new('RGBA', (12, 12))
        srgb = PngImagePlugin.PngInfo()
        srgb.add(b'sRGB', b'\0')
        for bounds, valid in [((3, 3, 8, 8), True), ((0, 0, 2, 2), False), (None, False)]:
            image.paste((0, 0, 0, 0), (0, 0, *image.size))
            if bounds:
                ImageDraw.Draw(image).rectangle(bounds, fill='red')
            image.save(path, pnginfo=srgb)
            passed = True
            try:
                check_png(path, image.size)
            except ValueError:
                passed = False
            assert passed == valid
    print('Validator self-test passed.')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--selftest', action='store_true')
    parser.add_argument('--ffprobe', default='ffprobe')
    args = parser.parse_args()
    if args.selftest:
        selftest()
    errors = validate(ffprobe=args.ffprobe)
    for error in errors:
        print(error, file=sys.stderr)
    if not errors:
        print('Art validation passed.')
    sys.exit(bool(errors))


if __name__ == '__main__':
    main()
