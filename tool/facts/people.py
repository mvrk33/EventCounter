"""Checks the lists of people: born on which day, by Wikidata and Wikipedia."""

import re
import sys
from pathlib import Path

import wiki

LISTS = ['people_telugu.txt', 'people_india.txt', 'people_world.txt']
# Nobody may be known to Wikidata as one of these: criminal, serial killer,
# murderer, war criminal, gangster, mobster, drug trafficker, sex offender.
BAD = {'Q2159907', 'Q484188', 'Q931260', 'Q11075015', 'Q46961', 'Q1404030',
       'Q10384029', 'Q5659979'}


def collect():
    rows = []
    for name in LISTS:
        for number, cells, picture in wiki.read_list(
                Path(__file__).parent / 'lists' / name):
            title, _, shown = cells[0].partition(' = ')
            # "Dalai Lama = 14th Dalai Lama" would be the other way round.
            if shown and re.match(r'(14th|Elizabeth|Robert Baden|L\. L\.|Gukesh)',
                                  shown):
                title, shown = shown, title
            rows.append({
                'title': title.strip(), 'name': (shown or title).strip(),
                'text': cells[1],
                'picture': cells[2] if len(cells) > 2 and cells[2] else picture,
                'great': len(cells) > 3 and cells[3] == '*',
                'day': (tuple(map(int, cells[4].split('-')))
                        if len(cells) > 4 else None),
                # Where somebody has looked the day up, if Wikidata has another.
                'source': cells[5] if len(cells) > 5 else None,
                'place': f'{name}:{number}',
            })
    return rows


def said(text):
    """An article without its notes for writers and without the day of death,
    which often has the day of birth in it once more, from elsewhere."""
    text = re.sub(r'<!--.*?-->', '', text, flags=re.S)
    return re.sub(r'\{\{\s*death[- ]?(?:date|year)[^}]*\}\}', '', text, flags=re.I)


def check(rows):
    """The rows that are right, and why the others are not."""
    pages = wiki.articles([r['title'] for r in rows])
    whole = wiki.articles([r['title'] for r in rows if r['source']], whole=True)
    known = wiki.items([p['id'] for p in pages.values() if p['id']])
    good, bad, seen = [], [], set()
    for row in rows:
        def drop(why):
            bad.append((row['place'], row['name'], why))
        page = pages.get(row['title'])
        if page is None or page['several'] or not page['id']:
            drop('no article')
            continue
        item = known[page['id']]
        if 'Q5' not in wiki.values(item, 'P31'):
            drop(f'not a person: {page["title"]}')
            continue
        if page['id'] in seen:
            drop('twice in the lists')
            continue
        if BAD & set(wiki.values(item, 'P106')):
            drop('occupation')
            continue
        born = wiki.days(item, 'P569')
        if row['source']:
            # Looked up in a source that is named, as Wikidata is wrong or has
            # several days: Wikipedia must still name it somewhere.
            if not wiki.has_date(whole[row['title']]['text'], *row['day']):
                drop(f'Wikipedia does not say {row["day"]}')
                continue
            born = [row['day']]
        if not born:
            drop('the day of birth is not known to Wikidata')
            continue
        text = said(page['text'])
        right = ([row['day']] if row['source'] else
                 [b for b in born if wiki.has_date(text, *b)])
        if row['day'] and not row['source']:
            # Somebody has looked it up elsewhere as well, as the two do not
            # quite agree: at least the day of the year must be in both.
            if (not wiki.has_date(text, *row['day'])
                    or row['day'][1:] not in [b[1:] for b in born]):
                drop(f'not {row["day"]} but {born}')
                continue
            right = born = [row['day']]
        if len(right) != 1:
            drop(f'Wikipedia does not say {born}' if not right
                 else f'more than one date: {right}')
            continue
        if len({b[1:] for b in born}) > 1:
            drop(f'Wikidata has several days: {born}')
            continue
        seen.add(page['id'])
        good.append(row | {'id': page['id'], 'born': right[0],
                           'article': page['title'],
                           'died': bool(item['claims'].get('P570')),
                           'links': len(item.get('sitelinks', {}))})
    return good, bad


if __name__ == '__main__':
    good, bad = check(collect())
    for line in bad:
        print(*line, sep=' | ')
    print(len(good), 'right,', len(bad), 'left out')
