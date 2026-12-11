"""Render profiles from Asset Spec 1.0, section 5."""

from dataclasses import dataclass


@dataclass(frozen=True)
class Profile:
    width: int
    height: int
    anchor: float
    shadow: bool = False
    single: bool = False

    @property
    def scale(self):
        return 1 if self.single else 3


PROFILES = {
    'character': Profile(128, 128, .16),
    'enemy': Profile(224, 224, .28),
    'building': Profile(384, 384, .08, True),
    'station': Profile(192, 192, .15, True),
    'tree': Profile(128, 176, .06, True),
    'prop': Profile(64, 64, .15, True),
    'expedition': Profile(288, 288, .08, True),
    'obstacle': Profile(192, 192, .12, True),
    'cache': Profile(128, 128, .12, True),
    'resource': Profile(48, 48, .50),
    'decal': Profile(192, 192, .50),
    'ground': Profile(1024, 1024, .50, single=True),
    'ui': Profile(64, 64, .50),
    'portrait': Profile(256, 256, .50),
    'fx': Profile(64, 64, .50),
}


def profile(category, cell=None):
    base = PROFILES[category]
    if cell is None:
        return base
    if not all(dimension > 0 for dimension in cell):
        raise ValueError('cell dimensions must be positive')
    if category not in {'building', 'prop', 'decal', 'ui', 'fx'} and cell != (base.width, base.height):
        raise ValueError(f'{category} uses a fixed cell')
    return Profile(*cell, base.anchor, base.shadow, base.single)


def cell_arg(value):
    return tuple(map(int, value.lower().split('x')))
