# Facts about days

What the app knows of festivals, the sky, great people and firsts is in one file, `assets/facts/facts.json`, about 270 kB. It is made by the programs in `tool/facts`, which check every fact each time:

```
pip install -r tool/facts/requirements.txt
python tool/facts/build.py report.txt
```

This takes about five minutes, most of it waiting politely for Wikipedia. `CACHE` in the environment names a folder for their answers. The report says what was left out and why. A file that has not changed keeps its version.

## Rules

- A fact goes in only if two sources agree. What does not agree is left out by the program, not by hand.
- What the governments announced comes first, then what almanacs published, then what is calculated. Days of the future that nobody has announced are "expected" in the app.
- A rule for a festival is used for years that nobody has published only if it is right in at least 95 of 100 published years, and at least eight of them. Otherwise only the published years are in the file.
- No wars, attacks or disasters. Nobody known for crimes, for terror or as an oppressor. Those who fought for India's freedom and are honoured for it belong in the file, also if they took up arms, in neutral and respectful words. Left out is who is known mostly for one killing or a bomb. No politicians who are active in a party today, unless they are known for something else. Living people only if they are very well known, without their age.
- All sentences are our own. Nothing is copied but dates, names and numbers.

## Where it comes from

| What | From | Checked with |
| --- | --- | --- |
| Festivals of the Moon and the Sun, 2000 to 2040 | Calculated in `calendar_india.py` and `festivals.py`: the lunar day at the hour an almanac asks for, with the places of Sun and Moon by [astronomy-engine](https://github.com/cosinekitty/astronomy) (MIT) and the ayanamsha of Lahiri | `checked.json`: the days published by timeanddate.com, by drikpanchang.com (as kept in the Python package [holidays](https://github.com/vacanza/holidays), MIT), by the governments of Telangana, Andhra Pradesh, Kerala, Tamil Nadu, Karnataka, Punjab and West Bengal (as listed by officeholidays.com), and in the news |
| Festivals of Islam | Calculated: the first evening on which the new Moon is easily seen from Hyderabad, after Yallop | The same. A day in the future is "expected", as the Moon decides. Of the past, only published days are in the file |
| Easter, Hanukkah, Lunar New Year, Mother's Day and others | Calculated | timeanddate.com, 2000 to 2040 |
| Pushkaralu | The last time Jupiter comes into the sign of the river, after it has gone back out of it | 17 announced or reported begins. They are on the calculated day or one day after it. Almanacs differ, so a day in the future is only given as a month |
| Kumbh Mela and other rare festivals | `lists/great.txt`, each with its source | Wikipedia, or the news named there |
| Eclipses, 1950 to 2060 | astronomy-engine, also how much is seen from twelve cities of India | NASA's Five Millennium Catalogs, `eclipses_nasa.json` |
| Seasons, meteor showers, meetings of planets, transits | astronomy-engine; the peaks of meteor showers by the International Meteor Organization | The seasons: timeanddate.com, 2000 to 2040. The rest is calculated only, and looked over by eye |
| Great people | `lists/people_*.txt`: who, and one sentence. The day of birth is from [Wikidata](https://www.wikidata.org) (CC0), known to the day | The beginning of the English Wikipedia article must name the same day. If Wikidata has two days, somebody has to look up a third source and write the day into the list. If Wikidata is wrong, the source is written behind the day, and the report names it. If only the year is not certain, the day can be one of the days of the year, as those of Rani Lakshmibai, Soundarya and Dasari Narayana Rao are |
| History and firsts | `lists/history.txt` | The English Wikipedia article must name the day |
| Days of the year | `lists/worlddays.txt` | The same |
| Birthday stars | Parallaxes in Wikidata, from Hipparcos and Gaia, known to 3 percent | The distance in books, at most 3 percent apart |
| The Moon of a night | Calculated in the app, `moon_phase.dart`, after Meeus | 600 nights by astronomy-engine, in `test/features/special/moon_known.json`: at most 0.4 percent of light apart |

## Results of 30 December 2026

- 55 festivals. Of the published days, all rules but these are right in at least 95 of 100: Anant Chaturdashi (32 of 35), Naraka Chaturdashi (33 of 35), Vaisakhi (33 of 35) and Onam (32 of 35), which are in the file only for the years published, 2001 to 2035, and Guru Gobind Singh Jayanti, only on the days on which the calendars agree. The days of Islam: 83 of 90 exactly, the others one day apart.
- Mistakes in the published lists that the Moon shows, and that are not used: Mahavir Jayanti 2010, Buddha Purnima 2001 to 2004.
- Eclipses: all 246 of the Sun and all 158 of the Moon on the day that NASA has. For seven at the poles, the kind is taken from NASA.
- People, history, days of the year and stars: see the numbers in the report.
- All sentences were compared with their sources by readers. 239 were found wrong, unclear or out of date and were changed or dropped, and what nobody could confirm was looked up, reworded or dropped. Those added afterwards were written from their articles, but read by nobody else.
- The program checks days and names. The sentences are only as right as whoever wrote and read them. What is said of living people can become out of date.
- No birthday on which good sources agree was found for Uyyalawada Narasimha Reddy, Mangal Pandey, Kittur Chennamma, Sangolli Rayanna, Dheeran Chinnamalai, Ravi Narayana Reddy, Chakali Ilamma, Kanneganti Hanumanthu, Ramji Gond, Turrebaz Khan, the Maruthu brothers, Kunwar Singh and Begum Hazrat Mahal.
- Meetings of planets are on the evening or morning on which they are closest in India, and only if they are closer than half a degree then.
- Sources differ for the Simhastha in Ujjain in 2028: 27 March to 27 May, or only the great baths from 9 April to 8 May. For the Medaram Jatara of 2022 and 2024 there is only one source.

Left out because no good second source was found: Naga Panchami, Nagula Chavithi, Ratha Saptami, Vaikuntha Ekadashi, Thaipusam (its day differs between India and Malaysia), Samvatsari.

Regions keep some festivals on other days, such as Krishna Janmashtami, Hanuman Jayanti or Sankranti in years in which the Sun changes its sign in the afternoon. The states of Telangana and Andhra Pradesh come first then.

## The star on a card

A fact of weight 3 brings the star to a card. That must stay special: it is one day in seven, counted from 2000 to 2040 with all kinds and groups on, and a test keeps it between six and ten. Who and what has this weight is at the top of `build.py`, and for festivals and the sky in `festivals.py` and `facts_file.dart`.

Cards with a scene are chosen by words in the id of a fact, such as "eclipse" or "ugadi". A test makes sure that no other id has them.

## Updates

If the user lets the app look for updates, it fetches `facts.json` from the main branch of this repository, at most once a week. It is always the whole file, so nobody can tell from it which days somebody has. Any file that is not exactly as expected, too long, older or from the future is refused as a whole, see `facts_file.dart` and `facts_service.dart`. Texts are only shown. No link in it is ever opened.

This means that whatever is merged into main is on the phones within a week. The workflow `facts.yml` makes the file anew every month and opens a pull request with the report. It never writes to main, and a person has to read the change. For this, "Allow GitHub Actions to create and approve pull requests" must be on in the settings of the repository. The tests do not start by themselves on such a pull request: close it and open it again.

New people, firsts and days: add a line to a list, run `build.py`, and look into the report.
