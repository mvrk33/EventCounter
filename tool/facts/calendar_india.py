"""The lunar and solar calendar of India, from the places of Sun and Moon.

Every rule is the one that almanacs give: a festival belongs to a lunar day
(tithi) of a lunar month, and to the day on which that lunar day holds at a
certain part of the day, such as sunrise, noon or midnight.
"""

import bisect
import datetime as dt
import functools

import astronomy as A

IST = dt.timedelta(hours=5.5)
EPOCH = dt.datetime(2000, 1, 1, 12)
DAY = dt.timedelta(1)

# Months are counted from Chaitra = 1, and begin with the new Moon as in the
# South. In the North, the dark half has the name of the next month.
(CHAITRA, VAISAKHA, JYESTHA, ASHADHA, SRAVANA, BHADRAPADA, ASVINA, KARTIKA,
 MARGASIRSA, PAUSA, MAGHA, PHALGUNA) = range(1, 13)

# Hyderabad for what is kept in the South, New Delhi for the North.
PLACES = {
    'hyderabad': (17.385, 78.487),
    'delhi': (28.614, 77.209),
    'ujjain': (23.183, 75.777),
    'kochi': (9.931, 76.267),
    'chennai': (13.083, 80.270),
    'kolkata': (22.573, 88.364),
}


def ut(local):
    """The time of astronomy-engine, days since noon of 1 January 2000."""
    return (local - IST - EPOCH) / DAY


def local(time):
    return EPOCH + dt.timedelta(days=time) + IST


def ayanamsha(time):
    """Lahiri, in degrees: the stars' zero against that of the seasons."""
    return 23.85317 + time / 36525 * 1.39697


@functools.lru_cache(None)
def _sun(time):
    return (A.SunPosition(A.Time(time)).elon - ayanamsha(time)) % 360


@functools.lru_cache(None)
def elongation(time):
    return A.MoonPhase(A.Time(time)) % 360


@functools.lru_cache(None)
def moon(time):
    """How far the Moon is among the stars, in degrees."""
    return (_sun(time) + elongation(time)) % 360


def tithi(time):
    """1 to 30, as a whole number: 15 is the full, 30 the new Moon."""
    return int(elongation(time) // 12) + 1


@functools.lru_cache(None)
def _rise_set(day, place, rise):
    observer = A.Observer(*PLACES[place], 100)
    start = A.Time(ut(dt.datetime.combine(day, dt.time(3 if rise else 12))))
    return A.SearchRiseSet(
        A.Body.Sun, observer,
        A.Direction.Rise if rise else A.Direction.Set, start, 1).ut


def sunrise(day, place):
    return _rise_set(day, place, True)


def sunset(day, place):
    return _rise_set(day, place, False)


@functools.lru_cache(None)
def moonrise(day, place):
    observer = A.Observer(*PLACES[place], 100)
    start = A.Time(ut(dt.datetime.combine(day, dt.time(12))))
    return A.SearchRiseSet(A.Body.Moon, observer, A.Direction.Rise, start,
                           1.2).ut


def window(day, part, place):
    """From when to when a part of the day lasts."""
    rise, down = sunrise(day, place), sunset(day, place)
    fifth = (down - rise) / 5
    next_rise = sunrise(day + DAY, place)
    night = (next_rise - down) / 15
    return {
        'sunrise': (rise, rise),
        'dawn': (rise - 0.0666, rise),
        'forenoon': (rise, rise + 2.5 * fifth),
        'noon': (rise + 2 * fifth, rise + 3 * fifth),
        'afternoon': (rise + 3 * fifth, rise + 4 * fifth),
        'sunset': (down, down),
        'evening': (down, down + 3 * night),
        'midnight': (down + 7 * night, down + 8 * night),
        'moonrise': (moonrise(day, place),) * 2 if part == 'moonrise' else None,
    }[part]


class Months:
    """The lunar months between two years, with their leap months."""

    def __init__(self, first, last):
        time = A.SearchMoonPhase(0, A.Time(ut(dt.datetime(first - 1, 1, 1))),
                                 40)
        news = []
        while local(time.ut).year <= last + 1:
            news.append(time.ut)
            time = A.SearchMoonPhase(0, time.AddDays(25), 10)
        signs = [int(_sun(n) // 30) for n in news]
        self.starts = {}
        for start, sign, following in zip(news, signs, signs[1:]):
            # Without a change of sign it is a leap month, which has no
            # festivals of its own. One with two changes does not come until
            # 2123.
            if sign == following:
                continue
            month = (sign + 1) % 12 + 1
            # The year in which the Chaitra of this month was.
            when = local(start)
            year = when.year - (1 if month >= PAUSA and when.month < 6 else 0)
            self.starts[year, month] = start

    @functools.lru_cache(None)
    def span(self, year, month, number):
        """When a lunar day begins and ends."""
        start = self.starts[year, month]

        def at(degrees):
            if degrees == 0:
                return start
            guess = start + degrees / 360 * 29.53
            return A.SearchMoonPhase(degrees % 360, A.Time(guess - 2), 4).ut

        return at((number - 1) * 12), at(number * 12)

    def day(self, year, month, number, part, place, tie='first'):
        """The day of a festival. [tie] says which of two days that both have
        the lunar day at that part of the day: the 'first', the 'second' or
        that with 'more' of it."""
        begin, end = self.span(year, month, number)
        found = []
        day = local(begin).date() - DAY
        while day <= local(end).date():
            a, b = window(day, part, place)
            if a == b:
                share = 1.0 if begin <= a < end else 0.0
            else:
                share = max(0.0, min(b, end) - max(a, begin)) / (b - a)
            if share > 0:
                found.append((day, share))
            day += DAY
        if not found:
            # It began and ended between two of them.
            day = local(begin).date()
            return day - DAY if begin < sunrise(day, place) else day
        if tie == 'second':
            return found[-1][0]
        if tie == 'more':
            return max(found, key=lambda f: (round(f[1], 3), -f[0].toordinal()))[0]
        return found[0][0]


def sign_entry(year, sign):
    """When the Sun enters a sign: 0 Aries in April, 9 Capricorn in January."""
    month = (sign + 3) % 12 + 1
    low = ut(dt.datetime(year, month, 5))
    high = low + 25
    goal = sign * 30
    for _ in range(45):
        middle = (low + high) / 2
        if (_sun(middle) - goal + 180) % 360 - 180 >= 0:
            high = middle
        else:
            low = middle
    return high


def star_day(year, star, first, last, part, place, tie='second'):
    """The day on which the Moon is in one of the 27 stars (0 to 26) at a part
    of the day, between two times."""
    found = []
    day = local(first).date()
    while day <= local(last).date():
        a, _ = window(day, part, place)
        if first <= a < last + 1 and int(moon(a) // (360 / 27)) == star:
            found.append(day)
        day += DAY
    return found


def jupiter(time):
    """Like the Sun and the Moon. Ecliptic is already that of the date."""
    seen = A.Ecliptic(A.GeoVector(A.Body.Jupiter, A.Time(time), True))
    return (seen.elon - ayanamsha(time)) % 360
