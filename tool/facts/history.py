"""Checks the lists of what happened and of the days of the year."""

import re
from pathlib import Path

import wiki

LISTS = Path(__file__).parent / 'lists'


def history():
    """What is right, and why the rest is not."""
    rows = []
    for number, cells, picture in wiki.read_list(LISTS / 'history.txt'):
        y, m, d = map(int, cells[0].split('-'))
        rows.append({
            'day': (y, m, d), 'title': cells[1], 'text': cells[2],
            'article': cells[3],
            'picture': cells[4] if len(cells) > 4 and cells[4] else picture,
            'weight': {'*': 3, '2': 2}.get(cells[5] if len(cells) > 5 else '', 1),
            'place': f'history.txt:{number}',
        })
    pages = wiki.articles([r['article'] for r in rows], whole=True)
    good, bad = [], []
    for row in rows:
        page = pages.get(row['article'])
        if not wiki.is_day(*row['day']):
            why = 'no such day'
        elif page is None or page['several']:
            why = 'no article'
        elif not wiki.has_date(page['text'], *row['day']):
            why = 'the article does not name the day'
        else:
            good.append(row | {'id': page['id'], 'article': page['title']})
            continue
        bad.append((row['place'], row['title'], row['article'], why))
    return good, bad


def names_day(text, m, d):
    month = wiki.MONTHS[m - 1]
    text = re.sub(r'\[\[(?:[^|\]]*\|)?([^\]]*)\]\]', r'\1', text)
    text = text.replace('&nbsp;', ' ')
    return bool(re.search(
        rf'\b{d}(?:st|nd|rd|th)?(?: of)? {month}\b|\b{month} {d}(?:st|nd|rd|th)?\b'
        rf'|\|\s*0?{m}\s*\|\s*0?{d}\s*[|}}]', text, re.I))


def year_days():
    rows = []
    for number, cells, _ in wiki.read_list(LISTS / 'worlddays.txt'):
        m, d = map(int, cells[0].split('-'))
        marks = (cells[5] if len(cells) > 5 else '').split()
        rows.append({
            'day': (m, d), 'title': cells[1], 'text': cells[2],
            'article': cells[3], 'picture': cells[4],
            'group': next((x for x in marks if x.isalpha()), None),
            'weight': 3 if '*' in marks else 2 if '2' in marks else 1,
            'place': f'worlddays.txt:{number}',
        })
    pages = wiki.articles([r['article'] for r in rows], whole=True)
    good, bad = [], []
    for row in rows:
        page = pages.get(row['article'])
        if page is None or page['several']:
            why = 'no article'
        elif not names_day(page['text'], *row['day']):
            why = 'the article does not name the day'
        else:
            good.append(row | {'id': page['id'], 'article': page['title']})
            continue
        bad.append((row['place'], row['title'], row['article'], why))
    return good, bad


if __name__ == '__main__':
    for name, check in (('history', history), ('days', year_days)):
        good, bad = check()
        for line in bad:
            print(*line, sep=' | ')
        print(name, len(good), 'right,', len(bad), 'left out')
