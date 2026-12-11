"""Validate Whiteout Idle's shipped art and authoring assets."""

import json
import sys

from wi_common import ART, CATALOG, GROUPS, INFO, SOURCE, manifest


def validate(art=ART, source=SOURCE):
    errors = []
    catalog = art / CATALOG.name
    for path in [catalog, *(catalog / group for group in set(GROUPS.values()))]:
        metadata = path / 'Contents.json'
        try:
            if json.loads(metadata.read_text(encoding='utf-8')) != INFO:
                errors.append(f'{metadata}: invalid group metadata')
        except (OSError, ValueError) as error:
            errors.append(f'{metadata}: {error}')
    try:
        manifest(source)
    except (OSError, ValueError) as error:
        errors.append(str(error))
    return errors


if __name__ == '__main__':
    errors = validate()
    for error in errors:
        print(error, file=sys.stderr)
    if not errors:
        print('Art validation passed.')
    sys.exit(bool(errors))
