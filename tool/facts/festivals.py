"""The days of moving festivals from 2000 to 2040, checked with published ones.

    python festivals.py        shows how many are the same

checked.json has the published dates: of timeanddate.com, of drikpanchang.com
as kept in the Python package "holidays" (MIT), of the governments of some
states as listed by officeholidays.com, and of the news.
"""

import datetime as dt
import functools
import json
import math
from pathlib import Path

import astronomy as A

from calendar_india import (ASHADHA, ASVINA, BHADRAPADA, CHAITRA, DAY,
                            KARTIKA, MAGHA, MARGASIRSA, PAUSA, PHALGUNA,
                            PLACES, SRAVANA, VAISAKHA, Months, local, moon,
                            sign_entry, sunrise, sunset, ut)

FIRST, LAST = 2000, 2040
# Below this share of right days, a rule is not used for days that nobody has
# published.
ENOUGH = 0.95
M = Months(FIRST, LAST)


def lunar(month, number, part, tie='first', place='delhi', plus=0):
    def days(year):
        first = year - 1 if month >= MAGHA else year
        if month == PAUSA:
            # It can come twice in a year, or not at all.
            found = [M.day(y, month, number, part, place, tie)
                     for y in (year - 1, year) if (y, month) in M.starts]
            return [d for d in found if d.year == year]
        return [M.day(first, month, number, part, place, tie) + plus * DAY]
    return days


def solar(sign, cut, place, plus=0):
    """The day on which the Sun enters a sign, or the next one if that is later
    than a part of the day: 0 is sunrise, 1 sunset, None midnight."""
    def days(year):
        time = sign_entry(year, sign)
        day = local(time).date()
        if cut is not None:
            up, down = sunrise(day, place), sunset(day, place)
            if time > up + cut * (down - up):
                day += DAY
        return [day + plus * DAY]
    return days


def _at(day, part, place):
    up, down = sunrise(day, place), sunset(day, place)
    return up + part * (down - up)


def rama_navami(year):
    # The day whose noon has the ninth lunar day, the later one of two.
    begin, end = M.span(year, CHAITRA, 9)
    days = [local(begin).date() + i * DAY for i in range(-1, 3)]
    found = [d for d in days if begin <= _at(d, 0.5, 'delhi') < end]
    return [found[-1] if found
            else M.day(year, CHAITRA, 9, 'noon', 'delhi', 'more')]


def raksha_bandhan(year):
    # The second day only if enough of the full Moon's day is left on it.
    _, end = M.span(year, SRAVANA, 15)
    day = local(end).date()
    return [day if end - sunrise(day, 'delhi') >= 0.12 else day - DAY]


def holi(year):
    # The fire burns on the evening of the full Moon's day, the colours follow.
    # If that lunar day ends late on the second day, the fire is on that one.
    _, end = M.span(year - 1, PHALGUNA, 15)
    day = local(end).date()
    return [day + DAY if end >= _at(day, 0.875, 'delhi') else day]


def dasara(year):
    # The tenth lunar day in the afternoon, of two days that with the star
    # Shravana.
    begin, end = M.span(year, ASVINA, 10)
    found = []
    for i in range(-1, 3):
        day = local(begin).date() + i * DAY
        time = _at(day, 0.65, 'delhi')
        if begin <= time < end:
            found.append((int(moon(time) * 27 // 360) != 21, day))
    return [min(found)[1] if found
            else M.day(year, ASVINA, 10, 'sunrise', 'delhi')]


def varalakshmi(year):
    # The Friday before the full Moon of Sravana, or on it.
    _, end = M.span(year, SRAVANA, 15)
    day = local(end).date()
    if end < sunrise(day, 'hyderabad'):
        day -= DAY
    return [day - ((day.weekday() - 4) % 7) * DAY]


def bonalu(year):
    # The Monday after the last Sunday of Ashadha, which is the holiday.
    _, end = M.span(year, ASHADHA, 30)
    day = local(end).date()
    if end < sunrise(day, 'hyderabad'):
        day -= DAY
    day -= DAY
    return [day - ((day.weekday() - 6) % 7) * DAY + DAY]


def onam(year):
    # The last day of the month Chingam with the star Thiruvonam a while after
    # sunrise.
    day, end = local(sign_entry(year, 4)).date(), sign_entry(year, 5)
    if sign_entry(year, 4) > sunrise(day, 'kochi'):
        day += DAY
    found = []
    while sunrise(day, 'kochi') < end:
        if int(moon(_at(day, 0.2, 'kochi')) * 27 // 360) == 21:
            found.append(day)
        day += DAY
    return found[-1:]


def easter(year, plus=0):
    a, (b, c) = year % 19, divmod(year, 100)
    d, e = divmod(b, 4)
    f = (b + 8) // 25
    g = (b - f + 1) // 3
    h = (19 * a + b - d - g + 15) % 30
    i, k = divmod(c, 4)
    n = (32 + 2 * e + 2 * i - h - k) % 7
    m = (a + 11 * h + 22 * n) // 451
    month, day = divmod(h + n - 7 * m + 114, 31)
    return [dt.date(year, month, day + 1) + plus * DAY]


# The Moon as seen from Hyderabad in the first evenings, by the rule of Yallop.

@functools.lru_cache(None)
def _news():
    time = A.SearchMoonPhase(0, A.Time(ut(dt.datetime(FIRST - 1, 1, 1))), 40)
    found = []
    while local(time.ut).year <= LAST + 1:
        found.append(time.ut)
        time = A.SearchMoonPhase(0, time.AddDays(25), 10)
    return found


@functools.lru_cache(None)
def _is_seen(day):
    down = sunset(day, 'hyderabad')
    observer = A.Observer(*PLACES['hyderabad'], 0)
    time = A.Time(down + 18 / 1440)
    places = []
    for body in (A.Body.Moon, A.Body.Sun):
        p = A.Equator(body, time, observer, True, True)
        h = A.Horizon(time, observer, p.ra, p.dec, A.Refraction.Airless)
        places.append((math.radians(p.ra * 15), math.radians(p.dec),
                       h.altitude))
    (ra1, dec1, high), (ra2, dec2, low) = places
    apart = math.acos(math.sin(dec1) * math.sin(dec2)
                      + math.cos(dec1) * math.cos(dec2) * math.cos(ra1 - ra2))
    width = 15 * (1 - math.cos(apart))
    q = (high - low - (11.8371 - 6.3226 * width + 0.7319 * width ** 2
                       - 0.1018 * width ** 3)) / 10
    # "Easily visible" in his words.
    return q > 0.216


# The new Moon that began the first month of the year 1421, in April 2000.
_ISLAM = (1421 - 1) * 12


def islamic(month, number):
    def days(year):
        found = []
        news = _news()
        first = next(i for i, n in enumerate(news)
                     if local(n).date() >= dt.date(2000, 3, 25))
        for i, new in enumerate(news):
            if (_ISLAM + i - first) % 12 != month - 1:
                continue
            day = local(new).date()
            while not _is_seen(day):
                day += DAY
            day += number * DAY
            if day.year == year:
                found.append(day)
        return found
    return days


def lunar_new_year(year):
    # The second new Moon after the solstice, or the third with a leap month
    # before it: in this time always the one after 20 January, in China.
    time = A.SearchMoonPhase(0, A.Time(ut(dt.datetime(year, 1, 20, 21, 30))),
                             40)
    return [(local(time.ut) + dt.timedelta(hours=2.5)).date()]


def weekday(month, day_of_week, number):
    def days(year):
        first = dt.date(year, month, 1)
        return [first + ((day_of_week - first.weekday()) % 7
                         + 7 * (number - 1)) * DAY]
    return days


def bathukamma(year):
    # With a leap month between the new Moon and Navratri, the flowers wait.
    day = M.day(year, BHADRAPADA, 30, 'afternoon', 'hyderabad')
    nights = M.day(year, ASVINA, 1, 'sunrise', 'delhi')
    return [day if nights - day < 5 * DAY else nights - DAY]


def hanukkah(year):
    # The 25th of Kislev of the Jewish year that began in autumn.
    def elapsed(y):
        months = (235 * y - 234) // 19
        parts = 12084 + 13753 * months
        day = 29 * months + parts // 25920
        return day + (3 * (day + 1) % 7 < 3)

    def new_year(y):
        before, this, after = elapsed(y - 1), elapsed(y), elapsed(y + 1)
        return -1373427 + this + (2 if after - this == 356
                                  else 1 if this - before == 382 else 0)

    first = new_year(year + 3761)
    length = new_year(year + 3762) - first
    second = 30 if length % 10 == 5 else 29
    return [dt.date.fromordinal(first + 30 + second + 24)]


def parsi_new_year(year):
    # A year of 365 days without leap days.
    return [dt.date(2019, 8, 17) + (year - 2019) * 365 * DAY]


# id, name, whose, picture, weight, days it lasts, rule, sentence
FESTIVALS = [
    ('ugadi', 'Ugadi', 'telugu kannada', 'mango', 3, 1,
     lunar(CHAITRA, 1, 'sunrise', place='hyderabad'),
     'The New Year of the Telugu and Kannada people.'),
    ('gudi-padwa', 'Gudi Padwa', 'marathi', 'glowing_star', 2, 1,
     lunar(CHAITRA, 1, 'sunrise'), 'The New Year in Maharashtra.'),
    ('rama-navami', 'Sri Rama Navami', 'india', 'bow_and_arrow', 2, 1,
     rama_navami, 'The birthday of Rama.'),
    ('mahavir-jayanti', 'Mahavir Jayanti', 'jain', 'folded_hands', 2, 1,
     lunar(CHAITRA, 13, 'dawn', 'second'),
     'The birthday of Mahavira, the 24th great teacher of the Jains.'),
    ('hanuman-jayanti', 'Hanuman Jayanti', 'india', 'folded_hands', 1, 1,
     lunar(CHAITRA, 15, 'sunrise'),
     'The birthday of Hanuman, which Telugu and Tamil people keep on other '
     'days.'),
    ('akshaya-tritiya', 'Akshaya Tritiya', 'india', 'coin', 1, 1,
     lunar(VAISAKHA, 3, 'forenoon'),
     'A lucky day for new beginnings and for gold.'),
    ('buddha-purnima', 'Buddha Purnima', 'buddhist', 'lotus', 2, 1,
     lunar(VAISAKHA, 15, 'sunrise', 'second'),
     'The full Moon of the birth of the Buddha.'),
    ('rath-yatra', 'Rath Yatra', 'india', 'wheel', 1, 1,
     lunar(ASHADHA, 2, 'sunrise'),
     'The great chariots roll through Puri.'),
    ('bonalu', 'Bonalu', 'telugu', 'steaming_bowl', 2, 1, bonalu,
     'Telangana thanks the mother goddess with rice in decorated pots.'),
    ('guru-purnima', 'Guru Purnima', 'india', 'school', 1, 1,
     lunar(ASHADHA, 15, 'sunrise'), 'A day to thank teachers.'),
    ('varalakshmi-vratam', 'Varalakshmi Vratam', 'telugu kannada tamil',
     'lotus', 2, 1, varalakshmi,
     'The Friday of Lakshmi, before the full Moon of Sravana.'),
    ('raksha-bandhan', 'Raksha Bandhan', 'india', 'thread', 2, 1,
     raksha_bandhan, 'Sisters tie a thread on the wrists of their brothers.'),
    ('janmashtami', 'Krishna Janmashtami', 'india', 'peacock', 2, 1,
     lunar(SRAVANA, 23, 'sunrise'),
     'The birthday of Krishna, which some keep a day earlier.'),
    ('hartalika-teej', 'Hartalika Teej', 'hindi marathi', 'folded_hands', 1,
     1, lunar(BHADRAPADA, 3, 'sunrise', 'second'),
     'Women fast for Parvati and Shiva.'),
    ('ganesh-chaturthi', 'Vinayaka Chavithi', 'india', 'elephant', 3, 1,
     lunar(BHADRAPADA, 4, 'noon', 'more'),
     'Ganesh comes home; it is also called Ganesh Chaturthi.'),
    ('anant-chaturdashi', 'Anant Chaturdashi', 'india marathi',
     'water_wave', 1, 1, lunar(BHADRAPADA, 14, 'dawn', 'second'),
     'Ganesh is taken to the water.'),
    ('bathukamma', 'Bathukamma', 'telugu', 'blossom', 2, 9,
     bathukamma,
     'Nine evenings of flowers in Telangana.'),
    ('navratri', 'Navratri', 'india', 'diya_lamp', 2, 9,
     lunar(ASVINA, 1, 'sunrise'), 'Nine nights for the goddess begin.'),
    ('durga-puja', 'Durga Puja', 'bengali', 'diya_lamp', 2, 5,
     lunar(ASVINA, 6, 'sunrise'), 'The great days of Durga in Bengal begin.'),
    ('dasara', 'Dasara', 'india', 'bow_and_arrow', 3, 1, dasara,
     'The victory of good; it is also called Vijayadashami.'),
    ('karwa-chauth', 'Karwa Chauth', 'hindi', 'crescent_moon', 1, 1,
     lunar(ASVINA, 19, 'evening'), 'Wives fast until the Moon is up.'),
    ('naraka-chaturdashi', 'Naraka Chaturdashi', 'india', 'sparkler', 1, 1,
     lunar(ASVINA, 29, 'dawn', 'second'),
     'The day of oil baths before Diwali.'),
    ('diwali', 'Diwali', 'india', 'diya_lamp', 3, 1,
     lunar(ASVINA, 30, 'evening'), 'The festival of lights.'),
    ('govardhan-puja', 'Govardhan Puja', 'hindi', 'cow', 1, 1,
     lunar(KARTIKA, 1, 'afternoon'), 'A day for Krishna and for cows.'),
    ('bhai-dooj', 'Bhai Dooj', 'hindi marathi bengali', 'heart_hands', 1, 1,
     lunar(KARTIKA, 2, 'afternoon', 'more'),
     'Sisters wish their brothers a long life.'),
    ('chhath-puja', 'Chhath Puja', 'hindi', 'sunrise_over_mountains', 2, 1,
     lunar(KARTIKA, 6, 'sunrise'),
     'Thanks to the Sun at the water, above all in Bihar.'),
    ('dev-deepawali', 'Kartika Purnima', 'india', 'diya_lamp', 1, 1,
     lunar(KARTIKA, 15, 'sunset'),
     'Lamps by the rivers on the full Moon of Kartika.'),
    ('guru-nanak-jayanti', 'Guru Nanak Jayanti', 'sikh', 'folded_hands', 3,
     1, lunar(KARTIKA, 15, 'sunrise'),
     'The birthday of Guru Nanak, the first Guru of the Sikhs.'),
    ('dattatreya-jayanti', 'Dattatreya Jayanti', 'marathi kannada telugu',
     'folded_hands', 1, 1, lunar(MARGASIRSA, 15, 'sunset'),
     'The birthday of Dattatreya.'),
    ('guru-gobind-singh-jayanti', 'Guru Gobind Singh Jayanti', 'sikh',
     'folded_hands', 2, 1, lunar(PAUSA, 7, 'sunrise'),
     'The birthday of the tenth Guru of the Sikhs, also kept on 5 January.'),
    ('vasant-panchami', 'Vasant Panchami', 'india bengali', 'books', 1, 1,
     lunar(MAGHA, 5, 'forenoon'),
     'Spring is near, and Saraswati is asked for learning.'),
    ('maha-shivaratri', 'Maha Shivaratri', 'india', 'hindu_temple', 3, 1,
     lunar(MAGHA, 29, 'midnight'), 'The great night of Shiva.'),
    ('holi', 'Holi', 'india', 'artist_palette', 3, 1, holi,
     'The festival of colours.'),
    ('bhogi', 'Bhogi', 'telugu', 'fire', 1, 1,
     solar(9, 0.9, 'chennai', -1),
     'Bonfires in the morning, the day before Sankranti.'),
    ('sankranti', 'Sankranti', 'india', 'kite', 3, 1,
     solar(9, 0.9, 'chennai'), 'The harvest festival, with kites and rangoli.'),
    ('kanuma', 'Kanuma', 'telugu', 'cow', 1, 1, solar(9, 0.9, 'chennai', 1),
     'A day of thanks to cattle, after Sankranti.'),
    ('pongal', 'Pongal', 'tamil', 'sheaf_of_rice', 3, 1,
     solar(9, 0.9, 'chennai'), 'The Tamil harvest festival.'),
    ('tamil-new-year', 'Tamil New Year', 'tamil', 'mango', 2, 1,
     solar(0, 1, 'chennai'), 'Puthandu, the first day of Chithirai.'),
    ('vishu', 'Vishu', 'malayalam', 'mirror', 2, 1, solar(0, 0, 'kochi'),
     'The New Year in Kerala begins with a lucky sight.'),
    ('vaisakhi', 'Vaisakhi', 'sikh', 'sheaf_of_rice', 2, 1,
     solar(0, None, 'delhi'),
     'Harvest in Punjab, and the birth of the Khalsa in 1699.'),
    ('pohela-boishakh', 'Pohela Boishakh', 'bengali', 'blossom', 2, 1,
     solar(0, None, 'kolkata', 1), 'The Bengali New Year in India.'),
    ('onam', 'Onam', 'malayalam', 'blossom', 3, 1, onam,
     'Kerala welcomes King Mahabali with flowers.'),
    ('ramadan', 'Ramadan begins', 'islam', 'crescent_moon', 2, 1,
     islamic(9, 1), 'The month of fasting.'),
    ('eid-al-fitr', 'Eid al-Fitr', 'islam', 'crescent_moon', 3, 1,
     islamic(10, 1), 'The feast after the month of fasting.'),
    ('eid-al-adha', 'Eid al-Adha', 'islam', 'mosque', 3, 1, islamic(12, 10),
     'The feast of sacrifice, also called Bakrid.'),
    ('ashura', 'Ashura', 'islam', 'mosque', 1, 1, islamic(1, 10),
     'A day of mourning and of fasting in the month of Muharram.'),
    ('milad', 'Milad un-Nabi', 'islam', 'mosque', 2, 1, islamic(3, 12),
     'The birthday of the Prophet Muhammad.'),
    ('good-friday', 'Good Friday', 'christian', 'church', 1, 1,
     lambda y: easter(y, -2), 'Christians remember the death of Jesus.'),
    ('easter', 'Easter', 'christian', 'hatching_chick', 3, 1, easter,
     'Christians celebrate that Jesus rose from the dead.'),
    ('lunar-new-year', 'Lunar New Year', 'world', 'red_paper_lantern', 2, 1,
     lunar_new_year, 'The New Year of China and many others in Asia.'),
    ('hanukkah', 'Hanukkah', 'world', 'menorah', 1, 1, hanukkah,
     'Jews light one more candle on each of eight evenings.'),
    ('parsi-new-year', 'Parsi New Year', 'india', 'candle', 1, 1,
     parsi_new_year, 'Navroz of the Parsis in India.'),
    ('mothers-day', "Mother's Day", 'world', 'bouquet', 2, 1,
     weekday(5, 6, 2), 'The second Sunday of May.'),
    ('fathers-day', "Father's Day", 'world', 'necktie', 2, 1,
     weekday(6, 6, 3), 'The third Sunday of June.'),
    ('friendship-day', 'Friendship Day', 'india', 'handshake', 1, 1,
     weekday(8, 6, 1), 'The first Sunday of August in India.'),
]


def published():
    data = json.loads((Path(__file__).parent / 'checked.json').read_text())
    result = {}
    for name, sources in data.items():
        result[name] = {}
        for source, days in sources.items():
            years = result[name][source] = {}
            for day in days.split():
                years.setdefault(int(day[:4]), []).append(
                    dt.date(int(day[:4]), int(day[4:6]), int(day[6:])))
    return result


def tables():
    """For every festival its days, how many are right, and until when they were
    announced."""
    known = published()
    result = {}
    for name, *_, rule, _ in FESTIVALS:
        sources = known.get(name, {})
        found, right, wrong, notes, plan = [], 0, 0, [], {}
        for year in range(FIRST, LAST + 1):
            days = rule(year)
            said = [s[year] for s in sources.values() if year in s]
            if name != 'onam' and days:
                # A list that is weeks away from the new or full Moon of a
                # festival has a mistake.
                kept = [s for s in said if any(
                    abs(a - b) <= 3 * DAY for a in s for b in days)]
                notes += [f'({s[0]} in a list is a mistake)'
                          for s in said if s not in kept]
                said = kept
            plan[year] = days, said
            if said:
                if any(set(days) & set(s) for s in said):
                    right += 1
                else:
                    wrong += 1
                    notes.append(f'{days[0] if days else year} '
                                 f'and not {said[0][0]}')
        is_good = right + wrong >= 8 and right >= ENOUGH * (right + wrong)
        until = dt.date(2026, 12, 31)
        for year, (days, said) in plan.items():
            # What the governments of the states say comes before what almanacs
            # say, if they all say the same.
            states = sources.get('states', {}).get(year, [])
            if name not in AROUND + ONLY_AGREED and len(states) == 1 and days != states:
                if states in said:
                    notes.append(f'{states[0]} in the states and not '
                                 f'{days[0] if days else year}')
                    found += states
                    if year == 2027:
                        until = dt.date(2027, 12, 31)
                    continue
            agree = any(set(days) & set(s) for s in said)
            if name in ONLY_AGREED:
                days = days if agree else []
            elif name in AROUND:
                # What was, only as it was announced.
                if year <= 2026:
                    days = [min(days, key=lambda d: abs(d - s))
                            if agree and s in days else s
                            for s in (said[0] if said else [])]
            elif said and not agree:
                # All that has been published says something else.
                days = said[0]
            elif not said and not is_good:
                days = []
            if year == 2027 and said and name not in AROUND:
                until = dt.date(2027, 12, 31)
            found += days
        result[name] = {
            'days': sorted(set(found)), 'right': right,
            'checked': right + wrong, 'notes': notes, 'is_good': is_good,
            'until': dt.date(2099, 12, 31) if name in BY_CALENDAR else until}
    # Always the days before and after it.
    for name, plus in (('bhogi', -1), ('kanuma', 1)):
        result[name]['days'] = [d + plus * DAY
                                for d in result['sankranti']['days']]
        result[name]['is_good'] = True
    return result


# They depend on when the Moon is seen: all days of the future are "around".
AROUND = ('ramadan', 'eid-al-fitr', 'eid-al-adha', 'ashura', 'milad')
# Kept on different days by different calendars.
ONLY_AGREED = ('guru-gobind-singh-jayanti',)
# Nobody has to announce these.
BY_CALENDAR = ('easter', 'good-friday', 'mothers-day', 'fathers-day',
               'friendship-day', 'hanukkah', 'parsi-new-year',
               'lunar-new-year')

if __name__ == '__main__':
    for name, t in tables().items():
        print(f'{name:26} {t["right"]:3} of {t["checked"]:3} '
              f'{len(t["days"]):3} days {"" if t["is_good"] else "LIMITED"} '
              + '; '.join(t['notes']))
