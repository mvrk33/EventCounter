"""Cuts down the fonts of the shared cards: python tool/card_fonts.py <folder>

Needs fonttools. The folder holds the files of https://github.com/google/fonts:
BodoniModa.ttf, BodoniModa-Italic.ttf, Baloo2.ttf (the variable ones, without
the axes in the name), BarlowCondensed-SemiBold.ttf and BarlowCondensed-Bold.ttf.
All are under the SIL Open Font License, see assets/card_fonts.
"""

import sys
from pathlib import Path

from fontTools import subset
from fontTools.ttLib import TTFont
from fontTools.varLib import instancer

OUT = Path(__file__).parent.parent / 'assets' / 'card_fonts'
LATIN = [*range(0x20, 0x7F), *range(0xA0, 0x180), *range(0x218, 0x21C),
         0x2013, 0x2014, 0x2018, 0x2019, 0x201A, 0x201C, 0x201D, 0x201E,
         0x2022, 0x2026, 0x20AC, 0x20B9]
DEVANAGARI = [*range(0x900, 0x980), 0x200C, 0x200D, 0x25CC]

FONTS = [
    ('BodoniModa', 'BodoniModa-Medium', {'wght': 500, 'opsz': 28}, LATIN),
    ('BodoniModa-Italic', 'BodoniModa-MediumItalic',
     {'wght': 500, 'opsz': 28}, LATIN),
    ('Baloo2', 'Baloo2-ExtraBold', {'wght': 800}, LATIN + DEVANAGARI),
    ('BarlowCondensed-SemiBold', 'BarlowCondensed-SemiBold', None, LATIN),
    ('BarlowCondensed-Bold', 'BarlowCondensed-Bold', None, LATIN),
]

for source, name, axes, letters in FONTS:
    font = TTFont(Path(sys.argv[1]) / f'{source}.ttf')
    if axes:
        font = instancer.instantiateVariableFont(font, axes)
    options = subset.Options()
    options.hinting = False
    options.name_IDs = ['*']
    subsetter = subset.Subsetter(options)
    subsetter.populate(unicodes=letters)
    subsetter.subset(font)
    font.save(OUT / f'{name}.ttf')
