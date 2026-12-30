"""Makes assets/facts/facts.json out of the lists and the calculations.

    pip install -r tool/facts/requirements.txt
    python tool/facts/build.py [file for the report]

Everything is checked again each time, see docs/facts.md: what does not agree
with its sources is left out and named in the report. CACHE in the environment
is the folder in which the answers of Wikipedia and Wikidata are kept.
"""

import datetime as dt
import json
import sys
from pathlib import Path

import festivals
import great
import history
import people
import sky
import stars
import wiki

APP = Path(__file__).resolve().parent.parent.parent
FILE = APP / 'assets' / 'facts' / 'facts.json'
PICTURES = APP / 'assets' / 'fluent'

# These bring the star to a card by themselves. Few, so that it stays special:
# on the page of a day, all the others are there as well.
TOP_PEOPLE = {
    'A. P. J. Abdul Kalam', 'Rabindranath Tagore', 'Swami Vivekananda',
    'Sachin Tendulkar', 'N. T. Rama Rao', 'Lata Mangeshkar',
    'S. P. Balasubrahmanyam', 'Srinivasa Ramanujan', 'C. V. Raman',
    'Marie Curie', 'Albert Einstein', 'Isaac Newton', 'Nelson Mandela',
    'Mother Teresa', 'Amitabh Bachchan', 'Leonardo da Vinci',
    'Mokshagundam Visvesvaraya', 'Vallabhbhai Patel', 'Rajinikanth',
    'Chiranjeevi', 'Mahatma Gandhi', 'Jawaharlal Nehru', 'B. R. Ambedkar',
    'Sarvepalli Radhakrishnan', 'Subhas Chandra Bose', 'Bhagat Singh',
    'Alluri Sitarama Raju',
}
TOP_HISTORY = {
    'The first human in space', 'The first landing on the Moon',
    'On top of the world', 'India wins the World Cup', 'India lands on the Moon',
    'India is free', 'India becomes a republic', 'Telangana',
    'Andhra Pradesh, Karnataka and Kerala',
}
TOP_DAYS = {
    "New Year's Day", 'Republic Day of India', 'Leap day',
    "International Women's Day", 'Ambedkar Jayanti',
    'Telangana Formation Day', 'International Day of Yoga',
    'Independence Day of India', "Teachers' Day in India", 'Gandhi Jayanti',
    'Andhra Pradesh Formation Day', 'Kannada Rajyotsava', 'Kerala Piravi',
    "Children's Day in India", 'Christmas',
}
# Cards with a scene are chosen by these words in the id of a fact.
WORDS = ('eclipse', 'full', 'moon', 'meteor', 'shooting', 'solstice', 'ugadi',
         'pushkar')
KINDS = ('festival', 'sky', 'person', 'history', 'worldDay')
GROUPS = ('telugu tamil kannada malayalam marathi bengali hindi sikh islam '
          'christian buddhist jain india world').split()


def number(day):
    return day.year * 10000 + day.month * 100 + day.day


def main():
    report = []

    def say(*words):
        report.append(' '.join(str(w) for w in words))
        print(report[-1], flush=True)

    def left_out(bad):
        for line in bad:
            say('  left out:', ' | '.join(line))

    # Festivals.
    series = []
    tables = festivals.tables()
    say('Festivals, days as published out of those published:')
    for key, name, groups, picture, weight, span, _, text in festivals.FESTIVALS:
        t = tables[key]
        say(f'  {key}: {t["right"]} of {t["checked"]}'
            + ('' if t['is_good'] else ', only the published years'
               if key not in festivals.AROUND else ', "around" from now on')
            + (f' ({"; ".join(t["notes"])})' if t['notes'] else ''))
        series.append([
            key, name, 0, groups, picture, weight, span,
            1 if key in festivals.AROUND else 0, text,
            'www.timeanddate.com/holidays/india/', number(t['until']),
            [number(d) for d in t['days']]])

    # The sky.
    lines = sky.compare()
    for name, all_, right, other in lines:
        say(f'Eclipses of the {name}: {right} of {all_} as NASA has them. What '
            f'NASA has otherwise is taken from NASA: {", ".join(other)}')
    nasa = {k: {s[:8]: s[8] for s in v.split()} for k, v in json.loads(
        (Path(__file__).parent / 'eclipses_nasa.json').read_text()).items()}
    suns, moons = [], []
    for e in sky.solar(1950, 2060):
        kind = nasa['sun'].get(f'{e["utc"]:%Y%m%d}')
        assert kind, e
        suns.append([number(e['day']), {'H': 'T'}.get(kind, kind),
                     round(e['india'] * 100), e['where'] or '', e['dark']])
    for e in sky.lunar(1950, 2060):
        if nasa['moon'].get(f'{e["utc"]:%Y%m%d}') in ('T', 'P'):
            moons.append([number(e['day']), e['kind'], int(e['india'])])
    seasons = {k: [number(d) for d in v]
               for k, v in sky.seasons(1950, 2060).items()}
    meteors = [[key, name, text, [number(d) for d in days]]
               for (key, name, _, text), days in zip(
                   sky.METEORS, sky.meteors(2000, 2040).values())]
    meetings = [[number(d), a, b] for d, a, b, _ in sky.meetings(2000, 2040)]
    transits = [[number(d), p] for d, p in sky.transits(2000, 2060)]

    # Rivers, Kumbh Mela and the like.
    rivers, off = great.pushkaralu()
    say('Pushkaralu, days from the calculated to the announced begin:',
        ', '.join(f'{r} {k.year}: {o}' for r, k, o in off))
    assert all(-1 <= o <= 1 for _, _, o in off)
    rare, bad = great.rare()
    left_out(bad)
    assert not bad
    events = [[r['series'], r['name'], number(r['start']),
               number(r['end']) if r['end'] else 0, int(r['exact']),
               int(r['official']), r['place'] or '', r['text'], r['picture'],
               KINDS.index(r['kind']), r['groups'], r['every'] or 0,
               r['source']]
              for r in sorted(rivers + rare,
                              key=lambda r: (r['series'], r['start']))]

    # People.
    good, bad = people.check(people.collect())
    say(f'People: {len(good)} right, {len(bad)} left out')
    left_out(bad)
    for p in good:
        if p['source']:
            say('  looked up:', p['name'], wiki.long_date(*p['born']),
                p['source'])
    good.sort(key=lambda p: (p['born'][1:], p['name'] not in TOP_PEOPLE,
                             not p['great'], -p['links']))
    rows = [[p['name'], number(dt.date(*p['born'])), p['text'], p['picture'],
             3 if p['name'] in TOP_PEOPLE else 2, p['id']] for p in good]
    missing = TOP_PEOPLE - {p['name'] for p in good}
    assert not missing, missing

    # History and the days of the year.
    good, bad = history.history()
    say(f'History: {len(good)} right, {len(bad)} left out')
    left_out(bad)
    assert not TOP_HISTORY - {h['title'] for h in good}
    past = [[number(dt.date(*h['day'])), h['title'], h['text'], h['picture'],
             3 if h['title'] in TOP_HISTORY else 2 if h['weight'] > 1 else 1,
             h['id'] or '']
            for h in sorted(good, key=lambda h: (h['day'][1:], -h['weight'],
                                                 h['day'][0]))]
    good, bad = history.year_days()
    say(f'Days of the year: {len(good)} right, {len(bad)} left out')
    left_out(bad)
    assert not TOP_DAYS - {d['title'] for d in good}
    year = [[d['day'][0] * 100 + d['day'][1], d['title'], d['text'],
             d['picture'],
             3 if d['title'] in TOP_DAYS else 2 if d['weight'] > 1 else 1,
             d['group'] or '', d['id'] or '']
            for d in sorted(good, key=lambda d: (d['day'], -d['weight']))]

    good, bad = stars.check()
    say(f'Stars: {len(good)} right, {len(bad)} left out')
    left_out(bad)
    far = [[s['name'], s['far'], s['id']]
           for s in sorted(good, key=lambda s: s['far'])]

    facts = {
        'form': 1, 'version': number(dt.date.today()), 'series': series,
        'events': events, 'suns': suns, 'moons': moons, 'seasons': seasons,
        'meteors': meteors, 'meetings': meetings, 'transits': transits,
        'people': rows, 'history': past, 'year': year, 'stars': far}
    check(facts)

    # Only what is new makes a new version.
    old = json.loads(FILE.read_text(encoding='utf-8')) if FILE.exists() else {}
    if {**old, 'version': 0} == {**facts, 'version': 0}:
        say('Nothing has changed.')
    else:
        write(facts)
    say(f'{FILE.stat().st_size} bytes')
    if len(sys.argv) > 1:
        Path(sys.argv[1]).write_text('\n'.join(report) + '\n', encoding='utf-8')


def write(facts):
    """One fact in a line, so that a change can be read."""
    def small(value):
        return json.dumps(value, ensure_ascii=False, separators=(',', ':'))
    lines = []
    for key, value in facts.items():
        if isinstance(value, list):
            lines.append(f'"{key}":[\n'
                         + ',\n'.join(small(v) for v in value) + ']')
        else:
            lines.append(f'"{key}":{small(value)}')
    FILE.write_text('{' + ',\n'.join(lines) + '}\n', encoding='utf-8',
                    newline='\n')


def check(facts):
    """What the app expects as well: it refuses a file that is not so."""
    def picture(name):
        assert (PICTURES / f'{name}.webp').exists(), name

    def words(*texts):
        for text in texts:
            assert text and len(text) <= 140, text
            assert '<' not in text and '://' not in text, text

    for s in facts['series']:
        words(s[1], s[8])
        picture(s[4])
        assert all(g in GROUPS for g in s[3].split()), s
        assert s[0] == 'ugadi' or not any(w in s[0] for w in WORDS), s[0]
        assert s[11] == sorted(s[11]) and len(s[11]) < 100
    for e in facts['events']:
        words(e[1], e[7])
        picture(e[8])
        assert all(g in GROUPS for g in e[10].split()), e
        assert e[0].startswith('pushkaralu-') or not any(
            w in e[0] for w in WORDS), e[0]
    for p in facts['people']:
        words(p[0], p[2])
        picture(p[3])
    for h in facts['history']:
        words(h[1], h[2])
        picture(h[3])
    for d in facts['year']:
        words(d[1], d[2])
        picture(d[3])
        assert not d[5] or d[5] in GROUPS, d
    for m in facts['meteors']:
        words(m[1], m[2])


if __name__ == '__main__':
    main()
