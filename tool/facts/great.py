"""The great days that come rarely, and the Pushkaralu of the twelve rivers."""

import datetime as dt
import re
import urllib.parse
from pathlib import Path

import wiki
from calendar_india import DAY, jupiter, ut

RIVERS = ('Ganga Narmada Saraswati Yamuna Godavari Krishna Kaveri Bhima '
          'Pushkaravahini Tungabhadra Sindhu Pranahita').split()
SIGNS = ('Aries Taurus Gemini Cancer Leo Virgo Libra Scorpio Sagittarius '
         'Capricorn Aquarius Pisces').split()

# The first days as they were announced or reported.
KNOWN = {
    'Godavari': ['2003-07-30', '2015-07-14', '2027-06-26'],
    'Krishna': ['2016-08-12'], 'Kaveri': ['2017-09-12'],
    'Bhima': ['2018-10-11'], 'Pushkaravahini': ['2019-11-05'],
    'Tungabhadra': ['2020-11-20'], 'Sindhu': ['2021-11-20'],
    'Pranahita': ['2010-12-06', '2022-04-13'], 'Ganga': ['2023-04-22'],
    'Narmada': ['2024-05-01'], 'Saraswati': ['2013-05-31', '2025-05-15'],
    'Yamuna': ['2014-06-19', '2026-06-02'],
}
SAID = {
    # Where a river is not the one that is seen.
    'Saraswati': 'Twelve days of bathing at Kaleshwaram, where the Saraswati '
                 'is said to flow unseen.',
}
GAZETTE = ('theprint.in/india/godavari-pushkarams-to-commence-from-june-26-2027/'
           '2804981')


def entries(first, last):
    """When Jupiter came into each sign for the last time, after it had gone
    back out of it: that is when the river has its Pushkaralu."""
    found = {}
    before = None
    day = dt.date(first - 1, 6, 1)
    while day <= dt.date(last + 2, 1, 1):
        # At the end of the day, so that it is the day on which it came.
        sign = int(jupiter(ut(dt.datetime.combine(day + DAY, dt.time()))) // 30)
        if before is not None and (sign - before) % 12 == 1:
            old = found.setdefault(sign, [])
            if old and (day - old[-1]).days < 1000:
                old[-1] = day
            else:
                old.append(day)
        before = sign
        day += DAY
    return {s: [d for d in days if first <= d.year <= last]
            for s, days in found.items()}


def pushkaralu(first=2003, last=2040):
    """The days, and how far each known one is from the calculated one."""
    result, off = [], []
    for sign, days in entries(first, last).items():
        river = RIVERS[sign]
        for day in days:
            known = next((dt.date.fromisoformat(k) for k in KNOWN[river]
                          if abs((dt.date.fromisoformat(k) - day).days) < 200),
                         None)
            row = {'series': f'pushkaralu-{river.lower()}',
                   'name': f'{river} Pushkaralu', 'place': None,
                   'picture': 'water_wave', 'kind': 'festival',
                   'groups': 'telugu kannada india', 'every': 12,
                   'source': 'en.wikipedia.org/wiki/Pushkaram'}
            if known:
                off.append((river, known, (known - day).days))
                row |= {'start': known, 'end': known + 11 * DAY,
                        'exact': True, 'official': True,
                        'text': SAID.get(
                            river, 'Twelve days of bathing in the river, once '
                                   'in twelve years.')}
                if known.year == 2027:
                    row['source'] = GAZETTE
            else:
                past = day.year < 2027
                row |= {'start': day.replace(day=1), 'end': month_end(day),
                        'exact': False, 'official': False,
                        'text': f'Around {day.day} {wiki.MONTHS[day.month - 1]}'
                                f' {day.year}, when Jupiter '
                                f'{"came" if past else "comes"} into '
                                f'{SIGNS[sign]}.'}
            result.append(row)
    return result, off


def month_end(day):
    return (day.replace(day=28) + 4 * DAY).replace(day=1) - DAY


def rare():
    """The list, and what its sources do not say."""
    rows, bad = [], []
    for number, c, _ in wiki.read_list(Path(__file__).parent / 'lists/great.txt'):
        parts = [int(p) for p in c[2].split('-')]
        start = dt.date(*(parts + [1, 1])[:3])
        if len(parts) == 3:
            end = dt.date.fromisoformat(c[3]) if c[3] else None
        else:
            end = month_end(start) if len(parts) == 2 else dt.date(start.year,
                                                                   12, 31)
        rows.append({
            'series': c[0], 'name': c[1], 'start': start, 'end': end,
            'exact': len(parts) == 3, 'official': c[10] == 'official',
            'place': c[4] or None, 'text': c[5], 'picture': c[6],
            'kind': c[7], 'groups': c[8], 'every': int(c[9]) if c[9] else None,
            'source': c[11]})
    titles = {r['source']: urllib.parse.unquote(r['source'].split('/wiki/')[1])
              .replace('_', ' ') for r in rows if '/wiki/' in r['source']}
    pages = wiki.articles(list(titles.values()), whole=True)
    for row in rows:
        if row['source'] not in titles:
            continue
        text = pages.get(titles[row['source']], {}).get('text', '')
        if row['official']:
            day = row['start']
            # Of the shorter ones, the month and the year are enough.
            is_there = (wiki.has_date(text, day.year, day.month, day.day)
                        or re.search(rf'{day.day}\D.{{0,30}}'
                                     rf'{wiki.MONTHS[day.month - 1]}'
                                     rf'.{{0,20}}{day.year}', text)
                        if row['exact'] else str(day.year) in text)
        else:
            before = row['start'].year - (row['every'] or 0)
            is_there = (str(row['start'].year) in text or str(before) in text)
        if not is_there:
            bad.append((row['series'], str(row['start']), row['source']))
    return rows, bad


if __name__ == '__main__':
    rows, off = pushkaralu()
    for line in off:
        print(*line)
    print([(r['series'][11:], str(r['start'])) for r in rows if not r['exact']])
    rows, bad = rare()
    print(len(rows), 'rare days; the source does not say:', bad)
