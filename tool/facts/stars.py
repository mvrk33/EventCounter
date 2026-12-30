"""How far bright stars are, by the parallax that Wikidata has of them, which
comes from Hipparcos and Gaia, compared with what books say."""

from pathlib import Path

import wiki


def check():
    rows = []
    for number, cells, _ in wiki.read_list(
            Path(__file__).parent / 'lists' / 'stars.txt'):
        title, _, shown = cells[0].partition(' = ')
        rows.append((title, shown or title, float(cells[1])))
    pages = wiki.articles([r[0] for r in rows])
    known = wiki.items([p['id'] for p in pages.values() if p['id']])
    good, bad = [], []
    for title, name, said in rows:
        page = pages.get(title)
        if not page or not page['id']:
            bad.append((name, 'no article'))
            continue
        found = []
        for claim in known[page['id']].get('claims', {}).get('P2214', []):
            value = claim['mainsnak'].get('datavalue', {}).get('value')
            if claim['rank'] == 'deprecated' or not value:
                continue
            angle = float(value['amount'])
            error = (float(value['upperBound']) - angle
                     if 'upperBound' in value else angle * 0.02)
            if angle > 0:
                found.append((error / angle, 3261.56 / angle))
        if not found:
            bad.append((name, 'no parallax'))
            continue
        error, far = min(found)
        if error > 0.03:
            bad.append((name, f'known only to {error:.0%}'))
        elif abs(far / said - 1) > 0.03:
            bad.append((name, f'{far:.1f} and not {said}'))
        else:
            good.append({'name': name, 'far': round(far, 1),
                         'id': page['id']})
    return good, bad


if __name__ == '__main__':
    good, bad = check()
    for line in bad:
        print(*line, sep=' | ')
    print(len(good), 'right,', len(bad), 'left out')
