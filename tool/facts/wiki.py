"""Asks Wikipedia and Wikidata, politely, and keeps the answers in a folder.

The folder is CACHE in the environment, or .cache here, which git ignores.
"""

import datetime as dt
import hashlib
import json
import os
import re
import time
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

CACHE = Path(os.environ.get('CACHE', Path(__file__).parent / '.cache'))
# Says what asks, and nothing about who.
AGENT = 'EventCounterFacts/1.0 (open source calendar tool)'
MONTHS = ('January February March April May June July August September October '
          'November December').split()


def ask(host, **query):
    query.update(format='json', formatversion='2', maxlag='5')
    url = f'https://{host}/w/api.php?' + urllib.parse.urlencode(query)
    file = CACHE / (hashlib.sha256(url.encode()).hexdigest()[:32] + '.json')
    if file.exists():
        return json.loads(file.read_text(encoding='utf-8'))
    for attempt in range(6):
        try:
            request = urllib.request.Request(url, headers={'User-Agent': AGENT})
            with urllib.request.urlopen(request, timeout=60) as response:
                answer = json.load(response)
            if 'error' not in answer:
                break
        except (urllib.error.URLError, TimeoutError) as error:
            answer = {'error': str(error)}
        time.sleep(5 * (attempt + 1))
    else:
        raise RuntimeError(f'No answer from {host}: {answer["error"]}')
    CACHE.mkdir(parents=True, exist_ok=True)
    file.write_text(json.dumps(answer, ensure_ascii=False), encoding='utf-8')
    time.sleep(0.6)
    return answer


def articles(titles, whole=False):
    """For each title: its Wikidata id and its text, of the beginning only
    unless [whole]. Titles without an article are left out."""
    found = {}
    titles = list(dict.fromkeys(titles))
    size = 20 if whole else 50
    for i in range(0, len(titles), size):
        part = titles[i:i + size]
        query = dict(action='query', prop='revisions|pageprops', redirects='1',
                     rvprop='content', rvslots='main', titles='|'.join(part))
        if not whole:
            query['rvsection'] = '0'
        pages, moved, more = {}, {}, {}
        while True:
            answer = ask('en.wikipedia.org', **query, **more)
            for kind in ('normalized', 'redirects'):
                for m in answer['query'].get(kind, []):
                    moved[m['from']] = m['to']
            for page in answer['query']['pages']:
                old = pages.setdefault(page['title'], {})
                for key in ('revisions', 'pageprops'):
                    if key in page:
                        old[key] = page[key]
            more = answer.get('continue')
            if not more:
                break
        for title in part:
            end = title
            for _ in range(4):
                end = moved.get(end, end)
            page = pages.get(end, {})
            if 'revisions' not in page:
                continue
            props = page.get('pageprops', {})
            found[title] = {
                'title': end,
                'id': props.get('wikibase_item'),
                'text': page['revisions'][0]['slots']['main']['content'],
                'several': 'disambiguation' in props,
            }
    return found


def items(ids):
    found = {}
    ids = sorted(set(ids))
    for i in range(0, len(ids), 50):
        answer = ask('www.wikidata.org', action='wbgetentities',
                     ids='|'.join(ids[i:i + 50]), props='claims|sitelinks')
        found.update(answer['entities'])
    return found


def days(item, prop):
    """The dates of a property that are known to the day, the preferred ones
    if there are any."""
    claims = [c for c in item.get('claims', {}).get(prop, [])
              if c['rank'] != 'deprecated']
    best = [c for c in claims if c['rank'] == 'preferred'] or claims
    result = []
    for claim in best:
        value = claim['mainsnak'].get('datavalue', {}).get('value')
        if value and value['precision'] == 11 and value['time'][0] == '+':
            day = tuple(map(int, value['time'][1:11].split('-')))
            if value['calendarmodel'].endswith('Q1985786') and day > (1582, 10, 4):
                day = gregorian(*day)
            result.append(day)
    return list(dict.fromkeys(result))


def gregorian(y, m, d):
    """A day of the Julian calendar in ours."""
    a = (14 - m) // 12
    number = (d + (153 * (m + 12 * a - 3) + 2) // 5 + 365 * (y + 4800 - a)
              + (y + 4800 - a) // 4 - 32083)
    day = dt.date.fromordinal(number - 1721425)
    return day.year, day.month, day.day


def values(item, prop):
    return [c['mainsnak']['datavalue']['value']['id']
            for c in item.get('claims', {}).get(prop, [])
            if c['rank'] != 'deprecated' and 'datavalue' in c['mainsnak']]


def has_date(text, y, m, d):
    """Whether an article names a day, in any of the usual ways."""
    month = MONTHS[m - 1]
    gap = r'(?:\s|&nbsp;|,)+'
    ways = [
        rf'\b{d}(?:st|nd|rd|th)?{gap}(?:of )?{month}{gap}{y}\b',
        rf'\b{month}{gap}{d}(?:st|nd|rd|th)?{gap}{y}\b',
        rf'\b{d}{gap}{month[:3]}\.?{gap}{y}\b',
        rf'\b{y}\s*\|\s*0?{m}\s*\|\s*0?{d}\b',
        rf'\b{y}\s*\|\s*{month}\s*\|\s*0?{d}\b',
        rf'\b{y}-{m:02}-{d:02}\b',
    ]
    text = re.sub(r'\[\[(?:[^|\]]*\|)?([^\]]*)\]\]', r'\1', text)
    return any(re.search(way, text, re.I) for way in ways)


def read_list(file):
    """The lines of a list, each with the picture of its section."""
    picture = ''
    for number, line in enumerate(
            Path(file).read_text(encoding='utf-8').splitlines(), 1):
        line = line.strip()
        if not line or line.startswith('#'):
            continue
        if line.startswith('['):
            picture = line[1:-1]
            continue
        cells = [c.strip() for c in line.split('|')]
        yield number, cells, picture


def long_date(y, m, d):
    return f'{d} {MONTHS[m - 1]} {y}'


def is_day(y, m, d):
    try:
        dt.date(y, m, d)
        return True
    except ValueError:
        return False
