"""Shared paths and catalog conventions for the Whiteout Idle art pipeline."""

import csv
import json
import re
from pathlib import Path

SOURCE = Path(__file__).resolve().parents[1]
ART = SOURCE.parent / 'whiteout Idle' / 'Art'
CATALOG = ART / 'Art.xcassets'
INFO = {'info': {'author': 'xcode', 'version': 1}}
FIELDS = 'id category atlas cell_w cell_h anchor_x anchor_y dirs anims replaces priority status drop notes'.split()
GROUPS = dict(chr='Characters', enm='Enemies', bld='Buildings', prp='Props',
              res='Resources', exp='Expedition', gnd='Ground', fx='FX',
              ui='UI', ico='UI', iap='UI', por='UI')
ASSET_ID = re.compile(r'(chr|enm|bld|prp|res|gnd|exp|fx|ui|ico|iap|por)_[a-z0-9]+(?:_[a-z0-9]+)*')


def manifest(source=SOURCE):
    with (source / 'manifest.csv').open(newline='', encoding='utf-8') as stream:
        reader = csv.DictReader(stream)
        if reader.fieldnames != FIELDS:
            raise ValueError('manifest.csv has an invalid header')
        return list(reader)


def catalog_location(catalog, asset_id, atlas):
    group = catalog / GROUPS[asset_id.split('_')[0]]
    if atlas == 'prp_camp':
        group = catalog / 'Props'
    return group / f'{atlas}.spriteatlas' if atlas else group


def imageset(name, single=False):
    images = [{'filename': f'{name}.png', 'idiom': 'universal'}] if single else [
        {'idiom': 'universal', 'scale': '1x'},
        {'filename': f'{name}@2x.png', 'idiom': 'universal', 'scale': '2x'},
        {'filename': f'{name}@3x.png', 'idiom': 'universal', 'scale': '3x'},
    ]
    return {'images': images, **INFO}


def write_json(path, value):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(value, separators=(',', ':')) + '\n', encoding='utf-8', newline='\n')


def animation_stem(asset, action, direction, index):
    if not direction and asset.endswith(f'_{action}'):
        return f'{asset}_{index:02}'
    base = '_'.join(part for part in (asset, action, direction) if part)
    return f'{base}_{index:02}'


def frames(row):
    if not row['anims']:
        return [row['id']]
    names = []
    for anim in row['anims'].split(';'):
        name, count, fps, *impact = anim.split(':')
        if not re.fullmatch(r'[a-z0-9]+', name) or not 1 <= int(count) <= 100 or not float(fps) > 0:
            raise ValueError(f'invalid animation {anim}')
        if len(impact) > 1 or (impact and not 0 <= int(impact[0]) < int(count)):
            raise ValueError(f'invalid impact frame for {anim}')
        directions = ['fr'] if row['id'].startswith('enm_') and name == 'die' else row['dirs'].split(',')
        if any(direction not in ('', 'fr', 'bk') for direction in directions):
            raise ValueError(f'invalid directions for {row["id"]}')
        for direction in directions:
            names.extend(animation_stem(row['id'], name, direction, index) for index in range(int(count)))
    if len(names) != len(set(names)):
        raise ValueError(f'duplicate animation frames for {row["id"]}')
    return names
