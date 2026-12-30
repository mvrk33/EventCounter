"""Eclipses, seasons, meetings of planets and shooting stars.

    python sky.py        compares the eclipses with the list of NASA, which is
                         in eclipses_nasa.json: day (of Greenwich) and kind
"""

import datetime as dt
import json
from pathlib import Path

import astronomy as A

from calendar_india import EPOCH, local, ut

CITIES = {
    'Srinagar': (34.08, 74.80), 'Delhi': (28.61, 77.21),
    'Ahmedabad': (23.02, 72.57), 'Mumbai': (19.08, 72.88),
    'Kolkata': (22.57, 88.36), 'Guwahati': (26.14, 91.74),
    'Dibrugarh': (27.47, 94.91), 'Hyderabad': (17.39, 78.49),
    'Bengaluru': (12.97, 77.59), 'Chennai': (13.08, 80.27),
    'Thiruvananthapuram': (8.52, 76.94), 'Port Blair': (11.62, 92.73),
}

# Where the middle of an eclipse is: name, south, north, west, east. The first
# that fits counts.
REGIONS = [
    ('India', 8, 34, 69, 90), ('China', 22, 50, 90, 122),
    ('Japan', 30, 46, 129, 146), ('Arabia', 12, 30, 36, 60),
    ('North Africa', 15, 37, -17, 36),
    ('Southern Africa', -35, -12, 11, 41),
    ('Africa', -12, 15, -17, 51),
    ('Europe', 37, 70, -10, 45),
    ('Central Asia', 34, 55, 45, 90), ('Siberia', 50, 75, 60, 180),
    ('Southeast Asia', -10, 22, 92, 130),
    ('Australia', -40, -10, 112, 155),
    ('Mexico and Central America', 8, 25, -112, -80),
    ('North America', 25, 72, -168, -55),
    ('Greenland', 59, 84, -73, -20), ('South America', -56, 12, -81, -35),
    ('Antarctica', -90, -60, -180, 180), ('the Arctic', 66, 90, -180, 180),
    ('the Indian Ocean', -60, 25, 40, 110),
    ('the Atlantic Ocean', -60, 66, -70, 20),
    ('the Pacific Ocean', -60, 66, -180, 180),
]


def region(lat, lon):
    for name, south, north, west, east in REGIONS:
        if south <= lat <= north and west <= lon <= east:
            return name
    return 'the Pacific Ocean' if lat < 66 else 'the Arctic'


def greenwich(time):
    return (EPOCH + dt.timedelta(days=time.ut)).date()


def solar(first, last):
    """day, kind (T, A, P), where, how much of the Sun's width is covered at
    most in India and in which city, seconds of darkness."""
    result = []
    e = A.SearchGlobalSolarEclipse(A.Time(ut(dt.datetime(first, 1, 1))))
    while greenwich(e.peak).year <= last:
        best = (0.0, None)
        for city, (lat, lon) in CITIES.items():
            observer = A.Observer(lat, lon, 100)
            near = A.SearchLocalSolarEclipse(e.peak.AddDays(-0.6), observer)
            if abs(near.peak.time.ut - e.peak.ut) > 0.6:
                continue
            # The Sun must be up at the best moment, or at one end.
            if near.peak.altitude > 0:
                seen = near.obscuration
            elif max(near.partial_begin.altitude, near.partial_end.altitude) > 1:
                seen = 0.05
            else:
                continue
            best = max(best, (seen, city))
        kind = {'Total': 'T', 'Annular': 'A', 'Partial': 'P'}[e.kind.name]
        place, dark = None, 0
        if kind != 'P':
            place = region(e.latitude, e.longitude)
            here = A.SearchLocalSolarEclipse(
                e.peak.AddDays(-0.6), A.Observer(e.latitude, e.longitude, 0))
            if here.total_begin:
                dark = round((here.total_end.time.ut - here.total_begin.time.ut)
                             * 86400)
        day = local(e.peak.ut).date() if best[0] > 0 else greenwich(e.peak)
        result.append({'day': day, 'utc': greenwich(e.peak), 'kind': kind,
                       'where': place, 'india': best[0], 'city': best[1],
                       'dark': dark})
        e = A.NextGlobalSolarEclipse(e.peak)
    return result


def lunar(first, last):
    """day, kind (T, P), whether the dark part is seen from India."""
    result = []
    e = A.SearchLunarEclipse(A.Time(ut(dt.datetime(first, 1, 1))))
    while greenwich(e.peak).year <= last:
        if e.kind.name != 'Penumbral':
            half = (e.sd_total if e.kind.name == 'Total' else e.sd_partial) / 1440
            seen = False
            for part in (-half, 0, half):
                time = e.peak.AddDays(part)
                for lat, lon in CITIES.values():
                    observer = A.Observer(lat, lon, 100)
                    m = A.Equator(A.Body.Moon, time, observer, True, True)
                    if A.Horizon(time, observer, m.ra, m.dec,
                                 A.Refraction.Normal).altitude > 2:
                        seen = True
            result.append({
                'day': local(e.peak.ut).date() if seen else greenwich(e.peak),
                'utc': greenwich(e.peak), 'kind': e.kind.name[0],
                'india': seen})
        e = A.NextLunarEclipse(e.peak)
    return result


def seasons(first, last):
    return {name: [local(getattr(A.Seasons(y), part).ut).date()
                   for y in range(first, last + 1)]
            for name, part in (('equinox-march', 'mar_equinox'),
                               ('solstice-june', 'jun_solstice'),
                               ('equinox-september', 'sep_equinox'),
                               ('solstice-december', 'dec_solstice'))}


def meetings(first, last):
    """When two bright planets come closer than 0.4 degrees, far enough from
    the Sun to be seen: day, two names, degrees. The day is that of the evening
    or morning in India on which they are closest, and they must then still be
    closer than the Moon is wide."""
    result = []
    pairs = [('Venus', 'Jupiter'), ('Jupiter', 'Saturn'), ('Venus', 'Mars'),
             ('Mars', 'Jupiter'), ('Venus', 'Saturn'), ('Mars', 'Saturn')]
    start = ut(dt.datetime(first, 1, 1))
    end = ut(dt.datetime(last, 12, 31))

    def apart(pair, time):
        t = A.Time(time)
        a, b = (A.GeoVector(getattr(A.Body, p), t, True) for p in pair)
        return A.AngleBetween(a, b)

    for pair in pairs:
        time, before = start, [9, 9]
        while time < end:
            now = apart(pair, time)
            if before[1] < 3 and before[0] >= before[1] <= now:
                low, high = time - 2, time
                fine = min((apart(pair, low + i / 24), low + i / 24)
                           for i in range(-24, 49))
                sun = A.AngleFromSun(getattr(A.Body, pair[0]), A.Time(fine[1]))
                if fine[0] < 0.4 and sun > 15:
                    # Behind the Sun in the sky, it is seen in the evening.
                    behind = A.PairLongitude(getattr(A.Body, pair[0]),
                                             A.Body.Sun, A.Time(fine[1])) < 180
                    hour = dt.time(19) if behind else dt.time(5)
                    seen, day = min(
                        (apart(pair, ut(dt.datetime.combine(d, hour))), d)
                        for d in (local(fine[1]).date() + dt.timedelta(i)
                                  for i in (-1, 0, 1)))
                    if seen < 0.5:
                        result.append((day, *pair, round(seen, 2)))
            before = [before[1], now]
            time += 1
    return sorted(result)


def transits(first, last):
    result = []
    for name in ('Mercury', 'Venus'):
        t = A.SearchTransit(getattr(A.Body, name),
                            A.Time(ut(dt.datetime(first, 1, 1))))
        while greenwich(t.peak).year <= last:
            result.append((greenwich(t.peak), name))
            t = A.NextTransit(getattr(A.Body, name), t.finish)
    return sorted(result)


# Name, how far the Sun is on its way at the peak (International Meteor
# Organization), how many in an hour, and what is said of them.
METEORS = [
    ('quadrantids', 'Quadrantids', 283.15, 'Up to 100 an hour, before dawn.'),
    ('lyrids', 'Lyrids', 32.32, 'About 18 an hour, seen for 2,700 years.'),
    ('eta-aquariids', 'Eta Aquariids', 45.5,
     "Dust of Halley's Comet, before dawn."),
    ('perseids', 'Perseids', 140.0, 'Up to 100 an hour on a warm night.'),
    ('orionids', 'Orionids', 208.0, "Dust of Halley's Comet, about 20 an hour."),
    ('leonids', 'Leonids', 235.27, 'Fast ones, about 10 an hour in most years.'),
    ('geminids', 'Geminids', 262.2, 'The best of the year, up to 120 an hour.'),
]


# The great storms of the Leonids came from trails of dust with peaks of their
# own: 18 November 2001, 18:20, and 19 November 2002, 4:10 of Greenwich.
STORMS = {('leonids', 2001): dt.date(2001, 11, 18),
          ('leonids', 2002): dt.date(2002, 11, 18)}


def meteors(first, last):
    """The night in India, named by its evening, nearest to the peak."""
    result = {}
    for key, _, degrees, _ in METEORS:
        days = []
        for year in range(first, last + 1):
            # The sky turns against the seasons since 2000.
            goal = (degrees + (year - 2000) * 0.01397) % 360
            start = A.Time(ut(dt.datetime(year, 1, 1)))
            time = A.SearchSunLongitude(goal, start, 370)
            days.append(STORMS.get(
                (key, year), (local(time.ut) - dt.timedelta(hours=14)).date()))
        result[key] = days
    return result


def compare():
    """How many eclipses are as NASA has them, and which are not."""
    nasa = {k: set(v.split()) for k, v in json.loads(
        (Path(__file__).parent / 'eclipses_nasa.json').read_text()).items()}
    # An annular-total one is total somewhere.
    sun = {s[:8] + {'H': 'T'}.get(s[8], s[8]) for s in nasa['sun']}
    moon = {s for s in nasa['moon'] if s[8] != 'N'}
    lines = []
    for name, known, found in (('Sun', sun, solar(1950, 2060)),
                               ('Moon', moon, lunar(1950, 2060))):
        mine = {f'{e["utc"]:%Y%m%d}{e["kind"]}' for e in found}
        lines.append((name, len(known), len(known & mine),
                      sorted(mine - known)))
    return lines


if __name__ == '__main__':
    for name, all_, right, other in compare():
        print(f'Eclipses of the {name}: {right} of {all_} as NASA', other)
    for e in solar(2019, 2034):
        print(*e.values())
    print([str(e['day']) + e['kind'] for e in lunar(2020, 2030) if e['india']])
    print(meetings(2000, 2040))
    print(transits(2000, 2060))
    for k, v in meteors(2000, 2040).items():
        print(k, sorted({f'{d:%m-%d}' for d in v}))

