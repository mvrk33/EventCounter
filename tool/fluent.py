"""Fetches the pictures in assets/fluent and writes the list of them.

    python tool/fluent.py [folder for the download]

Needs git and Pillow. The pictures are Fluent Emoji by Microsoft, MIT licence:
https://github.com/microsoft/fluentui-emoji. Run it after an emoji was added
anywhere in lib: every one that the app offers or sets itself has a picture.
"""

import json
import re
import shutil
import subprocess
import sys
import tempfile
import unicodedata
from pathlib import Path

from PIL import Image

REPOSITORY = 'https://github.com/microsoft/fluentui-emoji'
COMMIT = '1ffb34c752ecf5d402f04cfb4b392c77f57c54bc'

APP = Path(__file__).resolve().parent.parent
PICTURES = APP / 'assets' / 'fluent'
DRAWABLES = APP / 'android' / 'app' / 'src' / 'main' / 'res' / 'drawable-xxxhdpi'
PREVIEWS = {
    'birthday_cake': 'widget_picture',
    'airplane': 'widget_picture_trip',
}
LIST = APP / 'lib' / 'shared' / 'widgets' / 'fluent_names.dart'

# For the settings, the bar, the scenes and the facts about days, where no emoji in lib stands for them.
MORE = '''
    🔔 🗓 ☁ 🎨 📥 📁 🌏 ❤ 🏠 ℹ 🔒 🔄 🛡 📋 🪙
    🔥 ⚙ ☀ 🌙 ⭐ 🌟 ✨ 🦋 👛 🧶 🧣 🐟 🐸
    ⚛ ⚖ 🗳 🏹 ☄ 🏑 🌐 🚁 👖 🚂 🏞 🪐 🛰 🌾 🐅 🎻 🐝 🐘 🚨 🪁 🪷 🌠 🥭 🦚 🧵
    🌼 🐄
'''.split()

# People as couples and families, of whom there is no picture. The emoji itself
# stays as it is saved.
INSTEAD = {
    '💑': '💖',  # Couple with heart: a sparkling heart.
    '💏': '💘',  # Kiss: a heart with an arrow.
    '👪': '🫂',  # Family: people hugging.
}

EMOJI = re.compile(
    r'(?:[\U0001F1E6-\U0001F1FF]{2})'
    r'|[0-9#*]\uFE0F?\u20E3'
    r'|(?:[\u00A9\u00AE\u203C\u2049\u2122\u2139\u231A-\u23FF\u25AA-\u25FE'
    r'\u2600-\u27BF\u2934\u2935\u2B05-\u2B55\u3030\u303D\u3297\u3299'
    r'\U0001F000-\U0001F1E5\U0001F200-\U0001F3FA\U0001F400-\U0001FAFF]'
    r'\uFE0F?[\U0001F3FB-\U0001F3FF]?'
    r'(?:\u200D[\u2600-\u27BF\U0001F300-\U0001FAFF]\uFE0F?'
    r'[\U0001F3FB-\U0001F3FF]?)*)')


def plain(emoji):
    """Without the mark for colour and without a tone of skin."""
    return re.sub('[\uFE0F\U0001F3FB-\U0001F3FF]', '', emoji)


def emojis_of_app():
    found = {}
    for file in sorted((APP / 'lib').rglob('*.dart')):
        if file == LIST:
            continue
        for line in file.read_text(encoding='utf-8').splitlines():
            if line.lstrip().startswith('//'):
                continue
            for emoji in EMOJI.findall(line):
                found.setdefault(plain(emoji), file.name)
    return found


def main():
    work = Path(sys.argv[1] if len(sys.argv) > 1 else tempfile.mkdtemp())
    work.mkdir(parents=True, exist_ok=True)

    def git(*arguments):
        return subprocess.run(['git', '-C', str(work), *arguments],
                              capture_output=True, check=True).stdout

    # Only the descriptions of the emojis: all of it would be more than 1 GB.
    if not (work / '.git').exists():
        git('init', '-q')
        git('remote', 'add', 'origin', REPOSITORY)
        git('config', 'core.longpaths', 'true')
        git('fetch', '-q', '--depth', '1', '--filter=blob:none', 'origin',
            COMMIT)
    descriptions = ['/assets/*/metadata.json', '/LICENSE']
    git('sparse-checkout', 'set', '--no-cone', *descriptions)
    git('checkout', '-q', COMMIT)
    files = git('ls-tree', '-r', '--name-only', '-z',
                COMMIT).decode().split('\0')
    folder_of = {}
    for file in files:
        if file.endswith('/metadata.json'):
            about = json.loads((work / file).read_text(encoding='utf-8'))
            folder_of[plain(about['glyph'])] = file.split('/')[1]
    # People have a folder for each tone of skin.
    picture_of = {
        file.split('/')[1]: file
        for file in files
        if re.fullmatch(r'assets/[^/]+/(Default/)?3D/[^/]+\.png', file)
    }

    wanted = emojis_of_app()
    for emoji in MORE:
        wanted.setdefault(plain(emoji), 'MORE')
    missing = {emoji: file for emoji, file in wanted.items()
               if INSTEAD.get(emoji, emoji) not in folder_of}
    if missing:
        sys.exit(f'No picture for {missing}: use another emoji, or INSTEAD.')

    names = {}
    sources = {}
    for emoji in sorted(wanted):
        file = picture_of[folder_of[INSTEAD.get(emoji, emoji)]]
        name = re.sub(r'_3d(_default)?\.png$', '', file.split('/')[-1])
        name = unicodedata.normalize('NFKD', name.lower())
        name = re.sub('[^a-z0-9_]+', '_',
                      name.encode('ascii', 'ignore').decode())
        names[emoji] = name
        sources[name] = file

    PICTURES.mkdir(parents=True, exist_ok=True)
    git('sparse-checkout', 'set', '--no-cone', *descriptions,
        *(f'/{file}' for file in sources.values()))
    light = {}
    DRAWABLES.mkdir(exist_ok=True)
    for name, file in sources.items():
        picture = Image.open(work / file).convert('RGBA')
        # As large as they are: smaller ones would need more space, as they
        # have finer detail for their size.
        picture.save(PICTURES / f'{name}.webp', quality=80, method=4)
        light[name] = brightness(picture)
    for old in PICTURES.glob('*.webp'):
        if old.stem not in sources:
            old.unlink()
    (PICTURES / 'LICENSE.txt').write_bytes((work / 'LICENSE').read_bytes())

    dark = sorted(name for name in light if light[name] < 0.48)
    lines = [
        '// Written by tool/fluent.py. Do not change it by hand.',
        '',
        '/// The picture in assets/fluent for each emoji, without the mark for',
        '/// colour (U+FE0F) and without a tone of skin.',
        'const Map<String, String> fluentNames = <String, String>{',
        *(f"  '{emoji}': '{name}'," for emoji, name in names.items()),
        '};',
        '',
        '/// Those that are too dark to be seen well on a dark page.',
        'const Set<String> fluentDark = <String>{',
        *(f"  '{name}'," for name in dark),
        '};',
        '',
    ]
    # For the widget on the home screen, which does not know the list in Dart.
    (PICTURES / 'names.json').write_text(
        json.dumps(names, ensure_ascii=False, separators=(',', ':')),
        encoding='utf-8')
    # In the preview of the widget, 64 wide at most on every phone.
    for name, place in PREVIEWS.items():
        shutil.copyfile(PICTURES / f'{name}.webp', DRAWABLES / f'{place}.webp')
    LIST.write_bytes('\n'.join(lines).encode('utf-8'))
    size = sum(file.stat().st_size for file in PICTURES.glob('*.webp'))
    print(f'{len(sources)} pictures for {len(names)} emojis, {size} bytes, '
          f'{len(dark)} of them dark')


def brightness(picture):
    """How light a picture is where there is something: 0 black, 1 white."""
    small = picture.resize((32, 32), Image.BILINEAR)
    pixels = [(small.getpixel((x, y))) for x in range(32) for y in range(32)]
    weight = sum(p[3] for p in pixels)
    return sum(max(p[:3]) * p[3] for p in pixels) / weight / 255


if __name__ == '__main__':
    main()
