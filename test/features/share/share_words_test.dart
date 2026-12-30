import 'package:event_counter/features/events/models/event_model.dart';
import 'package:event_counter/features/events/utils/calm.dart';
import 'package:event_counter/features/events/utils/milestones.dart';
import 'package:event_counter/features/looks/look_views.dart' show EventCount;
import 'package:event_counter/features/looks/views/scene_art.dart';
import 'package:event_counter/features/share/share_words.dart';
import 'package:event_counter/shared/utils/date_helpers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart' show Brightness;

import '../../core/fake_devices.dart' show event;

final DateTime now = DateTime.now();
DateTime inDays(int days) => DateTime(now.year, now.month, now.day + days);

/// Without the day of the week.
String on(DateTime day) => DateFormat('d MMMM y').format(day);

EventModel made(String title, DateTime date,
        {EventRecurrence every = EventRecurrence.once,
        EventMode? mode,
        String category = 'Other',
        DateTime? createdAt}) =>
    event('e').copyWith(
      title: title,
      date: date,
      recurrence: every,
      mode: mode ??
          (every == EventRecurrence.once && date.isBefore(now)
              ? EventMode.countup
              : EventMode.countdown),
      category: category,
      emoji: '',
      createdAt: createdAt ?? now,
    );

ShareWords words(EventModel event, {Milestone? milestone, String? typed}) =>
    ShareWords.of(event, milestone: milestone, today: now, typed: typed);

void main() {
  tearDown(() => DateHelpers.countIn = CountIn.days);

  String said(EventModel event, {Milestone? milestone, String? typed}) =>
      words(event, milestone: milestone, typed: typed).words.sentence;

  group('a wedding', () {
    test('counts the days married', () {
      final DateTime day = inDays(-1000);
      expect(said(made('Meera and Arjun wedding', day)),
          '1000 days married, Meera & Arjun, Since ${on(day)}');
      expect(said(made('Our wedding', day)),
          '1000 days married, Since ${on(day)}');
      expect(said(made('Our wedding', day), typed: 'Meera & Arjun'),
          '1000 days married, Meera & Arjun, Since ${on(day)}');
      expect(said(made('Got married', inDays(-1))),
          '1 day married, Since ${on(inDays(-1))}');
      expect(words(made('Our wedding', day)).kind, CardKind.rings);
    });

    test('is known by many names, and with its date in the title', () {
      final DateTime day = inDays(-1000);
      for (final String title in <String>[
        'Our wedding ${on(day)}', 'Wedding', 'Our shaadi', 'Nikah', //
        'Wedding day', 'We got married', 'Our marriage', 'हमारी शादी',
        'Wedding anniversary', 'Our Wedding Day 💍',
      ]) {
        expect(said(made(title, day, category: 'Anniversary')),
            '1000 days married, Since ${on(day)}',
            reason: title);
      }
      expect(said(made('Shaadi', day)), startsWith('1000 days married'));
      expect(said(made("Priya's wedding", day)),
          "1000 days married, Priya's wedding, Since ${on(day)}");
      expect(said(made('Meera & Arjun shaadi', day)),
          '1000 days married, Meera & Arjun, Since ${on(day)}');
      // One that was just celebrated is not when it began.
      expect(said(made('Wedding anniversary', inDays(-10))),
          startsWith('10 days since, '));
      expect(said(made('Our first date ${on(day)}', day)),
          '1000 days since, Our first date, ${on(day)}');
    });

    test('is not claimed for anything else about two people', () {
      for (final String title in <String>[
        'First date',
        'Anniversary',
        'Valentine’s Day',
        'Engagement party',
        'Anniversary party',
        'Wedding shopping',
        'Wedding dress fitting',
        'Meera & Arjun',
        'We are together',
        'Engaged',
        'Honeymoon with Meera',
      ]) {
        final ShareWords all = words(made(title, inDays(-100)));
        expect(all.words.sentence, isNot(contains('married')), reason: title);
        expect(all.words.number, '100');
      }
      expect(said(made('First date', inDays(-100))),
          '100 days since, First date, ${on(inDays(-100))}');
      expect(said(made('Engaged', inDays(-100))),
          '100 days engaged, Since ${on(inDays(-100))}');
      expect(said(made('We are together', inDays(-100))),
          '100 days together, Since ${on(inDays(-100))}');
    });

    test('still ahead, or today', () {
      expect(said(made('Our wedding', inDays(3))),
          startsWith('3 days to go, Our wedding, '));
      expect(said(made('Meera & Arjun wedding', inDays(3))),
          startsWith('3 days until the wedding, Meera & Arjun, '));
      expect(said(made('Our wedding', inDays(0))),
          startsWith('Today, Our wedding, '));
    });

    test('says the years only where the first day is known', () {
      final DateTime day = DateTime(now.year - 5, now.month, now.day);
      final EventModel yearly =
          made('Wedding anniversary', day, every: EventRecurrence.yearly);
      if (day.day == now.day) {
        expect(
            said(yearly),
            '5 years married, '
            'Since ${on(day)}');
      }
      // The day of last year, as many people write it down.
      final EventModel lately = made(
          'Wedding anniversary', DateTime(now.year, now.month, now.day - 300),
          every: EventRecurrence.yearly);
      expect(said(lately), isNot(contains('married')));
      expect(said(lately), contains('days to go'));
      final EventModel known = made('Wedding anniversary',
          DateTime(now.year - 5, now.month, now.day + 20),
          every: EventRecurrence.yearly);
      expect(said(known), contains('days until 5 years married'));
    });
  });

  group('a birthday', () {
    test('has the age if the year of birth is known', () {
      final DateTime day = DateTime(now.year - 60, now.month, now.day + 6);
      final ShareWords all =
          words(made("Mum's birthday", day, every: EventRecurrence.yearly));
      expect(all.kind, CardKind.cake);
      expect(all.words.number, '60');
      expect(all.head, 'Mum turns 60');
      expect(all.stack, isEmpty);
      expect(all.suggested, 'Mum');
    });

    test('has the days left if not', () {
      for (final EventModel e in <EventModel>[
        made("Mum's birthday", inDays(7), every: EventRecurrence.yearly),
        made("Mum's birthday", inDays(7)),
      ]) {
        final ShareWords all = words(e);
        expect(all.words.sentence, startsWith("7 days to go, Mum's birthday"));
        expect(all.stack, 'days\nto go');
      }
      // Last year's day is not the day of birth.
      expect(
          words(made('Ravi birthday',
                  DateTime(now.year - 1, now.month, now.day + 9),
                  every: EventRecurrence.yearly))
              .words
              .number,
          isNot('1'));
    });

    test('on the day', () {
      expect(words(made("Ravi's birthday", inDays(0))).head,
          'Happy birthday, Ravi');
      expect(words(made("Ravi's 30th birthday", inDays(0))).words.number, '30');
      expect(words(made('My birthday', inDays(0))).head, 'My birthday');
      expect(words(made('Birthday party', inDays(0))).head, 'Birthday party');
      expect(words(made('Birthday party', inDays(0)), typed: 'Ravi').head,
          'Happy birthday, Ravi');
    });

    test('with days since birth', () {
      final EventModel mum =
          made("Mum's birthday", inDays(-9990), every: EventRecurrence.yearly);
      final Milestone next = (label: '10000 days', day: inDays(10));
      final ShareWords ahead = words(mum, milestone: next);
      expect(ahead.head, 'Mum will be');
      expect(ahead.stack, 'days\nold');
      expect(ahead.words.date, 'On ${on(inDays(10))}');
      final ShareWords now = words(
          made('My birthday', inDays(-10000), every: EventRecurrence.yearly),
          milestone: (label: '10000 days', day: inDays(0)));
      expect(now.head, 'I am');
      expect(now.words.sentence, contains('I am 10000 days old'));
    });
  });

  test('a baby is as old as the days since birth', () {
    final ShareWords all = words(made('Aarav born', inDays(-100)));
    expect(all.kind, CardKind.windows);
    expect(all.head, 'Aarav is\n100 days old');
    expect(all.words.date, 'Born on ${on(inDays(-100))}');
    expect(
        words(made('Birth of Aarav', inDays(-1))).head, 'Aarav is\n1 day old');
    expect(
        words(made('Aarav born', inDays(-90)),
            milestone: (label: '100 days', day: inDays(10))).head,
        'Aarav will be\n100 days old');
    // Nobody was born yet.
    expect(words(made('Baby shower', inDays(7))).head,
        'Baby shower\n7 days to go');
    expect(words(made('Baby due', inDays(0))).head, 'Baby due');
  });

  test('a trip names the place and who comes along only if they are known', () {
    ShareWords trip(String title, [int days = 7, String? typed]) =>
        words(made(title, inDays(days)), typed: typed);
    for (final String title in <String>[
      'Trip to Goa', 'Goa trip', 'Flight to Goa ✈️', 'Vacation in Goa', //
    ]) {
      expect(trip(title).place, 'Goa', reason: title);
      expect(trip(title).head, 'Off to');
      expect(trip(title).company, isEmpty);
    }
    expect(trip('Trip to Goa with Anu and Ravi').company, 'Anu and Ravi');
    expect(trip('Trip to Goa', 7, 'Anu').head, 'We are off to');
    expect(trip('Trip to Goa', 7, 'Anu').words.sentence,
        startsWith('7 days to go, Goa with Anu, '));
    // Not a place.
    for (final String title in <String>[
      'Family trip', 'Office trip', 'My first flight', 'Flight 302', //
    ]) {
      expect(trip(title).place, title);
      expect(trip(title).head, 'Coming up');
    }
    expect(trip('Trip to Goa', -12).head, 'Trip to');
    expect(trip('Trip to Goa', -12).stack, 'days\nago');
    expect(trip('Trip to Goa', 0).words.number, 'Today');
    expect(trip('Trip to Goa', 0).stack, isEmpty);
  });

  group('a death', () {
    // All of what the words, the cards and the lists say.
    test('is never celebrated and never waited for', () {
      for (final String title in <String>[
        "Dad's death anniversary", 'Dad passed away', 'Grandpa died',
        "Grandma's funeral", 'In loving memory of Dad', 'Late Dad’s birthday',
        'My late father', 'Barsi of Nana ji', 'Punyatithi', 'Shraddh',
        'Antim sanskar', 'Janazah', 'Bruno was put to sleep', 'Miscarriage',
        'We lost our dog', 'दादाजी की पुण्यतिथि', //
      ]) {
        for (final String category in <String>[
          'Anniversary', 'Birthday', 'Milestone', 'Pet', 'Personal', //
        ]) {
          for (final int days in <int>[-5000, -1000, -100, 0, 5]) {
            for (final EventRecurrence every in <EventRecurrence>[
              EventRecurrence.once, EventRecurrence.yearly, //
            ]) {
              final EventModel e =
                  made(title, inDays(days), every: every, category: category)
                      .copyWith(emoji: '❤️');
              final ShareWords all = words(e);
              final String what = '$title $category $days: '
                  '${all.words.sentence}';
              expect(all.kind, CardKind.calm, reason: what);
              expect(all.words.sentence.toLowerCase(),
                  isNot(matches(r'to go|married|happy|turn|together')),
                  reason: what);
              expect(all.words.sentence, contains(title), reason: what);
              expect(EventCount.of(e).sentence, isNot(contains('to go')));
              expect(ageLabel(e), isNull);
              expect(lacksFirstDay(e, now), isFalse);
              expect(shownEmoji(e), '🕯️');
              final SceneArt art = SceneArt.of(e, Brightness.light);
              expect(art.scene, Scene.memorial);
              expect(art.pictures.large, 'candle');
              // No round number of days, and no medal for a year.
              for (final Milestone m in milestonesOf(e, now, count: 3)) {
                expect(m.label, contains('year'));
                final EventModel year = milestoneEvent(e, m);
                expect(SceneArt.of(year, Brightness.light).hasMedal, isFalse);
              }
            }
          }
        }
      }
    });

    test('is known in the words of India', () {
      for (final String title in <String>[
        'Nanna vardhanthi', 'Nanna vardhanti', 'Thatha vardanthi',
        'Nanna taddinam', 'Nanna thaddinam', 'Amma abdikam', 'Aabdhikam',
        'Nanna samvatsarikam', 'Samvatsareekam', 'Nanna masikam',
        'Pedda karma', 'Chinna karma', 'Dasa dina karma', 'Nanna chanipoyaru',
        'Papa ki punya tithi', 'Punyathithi', 'Papa punyasmaran',
        'Papa swargwas', 'Dadi chal basi', 'Dada ji chal base', 'Papa dehant',
        'Dadi ka nidhan', 'Shradh', 'Sraddham', 'Shraddha of Nana ji',
        'Shraddhanjali', 'Tehravi', 'Dashakriya vidhi', 'Besna',
        'Pitru Paksha', 'Tarpanam for thatha', 'Pinda pradanam',
        'Appa thivasam', 'Ninaivu naal', 'Karumathi', 'Charama varshikam',
        'Dad expired', 'Father left us', 'Grandpa is no more',
        'Rahul is no more', 'Shraddha', 'Papa ka shraddha',
        'Tarpan and Shraddha', "Nana ji's Shraddha and puja",
        'Shraddha passed away', 'Papa shraddha anniversary',
        'నాన్న తద్దినం', 'నాన్న శ్రాద్ధం', 'నాన్న సంవత్సరీకం',
        'నాన్న సాంవత్సరికం', 'నాన్న ఆబ్దికం', 'నాన్న మృతి', 'నాన్న వర్థంతి',
        'నాన్న వర్ధంతి', 'పెద్ద కర్మ', 'తాతయ్య కాలం చేసారు',
        'पापा की पुण्य तिथि', 'पापा की पुण्यतिथि', 'पापा स्वर्गवास',
        'दादी चल बसीं', 'दादाजी का श्राद्ध', 'श्रद्धांजलि', 'माँ का देहान्त',
        'அப்பா நினைவு தினம்', 'அப்பா திவசம்', 'ಅಪ್ಪ ಪುಣ್ಯಸ್ಮರಣೆ',
        'বাবার মৃত্যুবার্ষিকী', 'પપ્પાની પુણ્યતિથિ', //
      ]) {
        final EventModel e =
            made(title, inDays(3), every: EventRecurrence.yearly);
        expect(isLoss(e), isTrue, reason: title);
        expect(EventCount.of(e).sentence, isNot(contains('to go')),
            reason: title);
      }
    });

    test('good days of India are none', () {
      for (final String title in <String>[
        "Shraddha's birthday", 'Shraddha weds Arjun', 'Shraddha birthday',
        'Birthday of Shraddha', 'Shraddha 5th birthday',
        'Shraddha Sharma birthday', 'Rahul weds Shraddha',
        'Shraddha anniversary', 'Rahul and Shraddha', 'Baby Shraddha',
        'EMI is no more', 'Loan is no more',
        'Shraddha and Arjun wedding', "Smriti's birthday", 'స్మృతి పుట్టినరోజు',
        'Janma tithi', 'Akshaya Tritiya', 'Samvatsari', 'Ugadi samvatsaram',
        'Pelli roju', 'Vivaha varshikotsavam', 'School varshikotsavam',
        'Maha Mrityunjaya homam', 'महामृत्युंजय जाप', 'మృత్యుంజయ హోమం',
        'Gandhi Jayanti', 'Vardhan birthday', 'Abhishekam', 'Annaprasana',
        'Satyanarayana vratam', 'Karma yoga class', 'Karwa Chauth',
        'Nanna birthday', 'Dada birthday', 'Passport expired', 'Varalakshmi vratam',
        'Varsha turns 5', 'Masik Shivaratri', 'Smarana birthday',
        'జన్మదినం', 'పెళ్లి రోజు', 'जन्मदिन', 'शादी की सालगिरह', 'వివాహ వార్షికోత్సవం',
        'Gruhapravesam', 'Upanayanam', 'Seemantham', 'Barsana Holi',
        'Moksha birthday', 'Tarpan Ghosh birthday', //
      ]) {
        expect(isLoss(made(title, inDays(3))), isFalse, reason: title);
      }
    });

    test('is known by the emoji of a grave too', () {
      for (final String emoji in <String>['\u{26B0}\u{FE0F}', '\u{1FAA6}']) {
        expect(
            isLoss(made('Grandma', inDays(3)).copyWith(emoji: emoji)), isTrue);
      }
    });

    test('is told in plain sentences', () {
      final DateTime day = DateTime(now.year - 12, now.month, math(now.day));
      final EventModel yearly =
          made("Dad's death anniversary", day, every: EventRecurrence.yearly);
      if (now.day <= 28) {
        expect(said(yearly),
            "12 years, Dad's death anniversary, Since ${on(day)}");
      }
      expect(said(made('Dad passed away', inDays(-400))),
          '400 days since, Dad passed away, ${on(inDays(-400))}');
      expect(said(made("Dad's death anniversary", inDays(5))),
          startsWith("5 days until, Dad's death anniversary, "));
      expect(said(made('Grandpa died', inDays(-400)), typed: 'Grandpa'),
          startsWith('400 days since, Grandpa, '));
    });

    test('is not seen in other words', () {
      for (final String title in <String>[
        'Dead Sea trip', 'Project deadline', 'Late dinner', 'Late fee',
        'Deadlift day', 'Memorial Day', 'Varsity match', 'Rip Curl Pro',
        'Life insurance', 'Get kids to sleep', 'Walking Dead', 'Latest news',
        'Lost my keys', 'Halloween: Day of the Dead', //
      ]) {
        expect(isLoss(made(title, inDays(3))), isFalse, reason: title);
      }
    });

    test('nor is a breakup, an accident or an illness a celebration', () {
      for (final String title in <String>[
        'Divorce', 'Breakup', 'Car accident', 'Surgery', 'Cancer diagnosis',
        'We broke up', 'Laid off', 'Heart attack', //
      ]) {
        for (final int days in <int>[-1000, -100, 0, 5]) {
          final EventModel e =
              made(title, inDays(days), category: 'Anniversary');
          final ShareWords all = words(e);
          expect(all.kind, CardKind.calm, reason: title);
          expect(shownEmoji(e.copyWith(emoji: '💍')), '🌱');
          expect(shownEmoji(e.copyWith(emoji: '🏥')), '🏥');
          final SceneArt art = SceneArt.of(e, Brightness.light);
          expect(art.scene, Scene.hard, reason: title);
          for (final Milestone m in milestonesOf(e, now)) {
            expect(SceneArt.of(milestoneEvent(e, m), Brightness.light).hasMedal,
                isFalse);
          }
        }
      }
      for (final String title in <String>[
        'Cancer free', 'Last chemo', 'Cancer survivor walk', 'Crash course',
        'Accident insurance', //
      ]) {
        expect(isCalm(made(title, inDays(-3))), isFalse, reason: title);
      }
    });
  });

  test('nothing says an age that is only guessed', () {
    final DateTime lately = DateTime(now.year, now.month, now.day - 3);
    for (final EventMode mode in EventMode.values) {
      final EventModel mum = made("Mum's birthday", lately,
          every: EventRecurrence.yearly, mode: mode, category: 'Birthday');
      expect(ageLabel(mum), isNull);
      expect(said(mum), isNot(contains('old')));
      expect(said(mum), isNot(contains('turn')));
      for (final Milestone m in milestonesOf(mum, now, count: 4)) {
        final String sentence = said(mum, milestone: m);
        expect(sentence, isNot(contains('old')), reason: sentence);
        expect(sentence, isNot(contains('turn')), reason: sentence);
        expect(sentence, startsWith('${m.label} since'));
      }
    }
    expect(said(made("Mum's birthday", lately)), isNot(contains('old')));
    // A year that was written down on purpose is known.
    final EventModel known = made(
        "Mum's birthday", DateTime(now.year - 60, now.month, now.day + 5),
        every: EventRecurrence.yearly, category: 'Birthday');
    expect(ageLabel(known), 'turns 60');
  });

  test('a ticket is only for a trip', () {
    for (final String title in <String>[
      'Book flight to Goa', 'Summer sale', 'Sea food dinner', 'Beach cleanup',
      'Trip to the dentist', 'Pay for the trip', 'Summer', 'Guilt trip',
      'Travel insurance', //
    ]) {
      expect(words(made(title, inDays(7))).kind, isNot(CardKind.ticket),
          reason: title);
    }
    for (final (String title, String category) in <(String, String)>[
      ('Trip to Goa', 'Other'), ('Beach trip', 'Other'), ('Goa', 'Travel'),
      ('Honeymoon in Bali', 'Anniversary'), //
    ]) {
      final EventModel e = made(title, inDays(7), category: category);
      if (Scene.of(e) == Scene.love) continue;
      expect(words(e).kind, CardKind.ticket, reason: title);
    }
    // The user knows better where they go.
    final EventModel family = made('Family trip', inDays(7));
    expect(words(family).head, 'Coming up');
    final ShareWords own =
        ShareWords.of(family, today: now, typedPlace: 'Kerala');
    expect((own.head, own.place, own.suggestedPlace),
        ('Off to', 'Kerala', 'Family trip'));
    expect(own.words.sentence, startsWith('7 days to go, Kerala, '));
  });

  test('a milestone of a trip says its day once', () {
    final EventModel trip = made('Trip to Goa', inDays(-900));
    final ShareWords ahead =
        words(trip, milestone: (label: '1000 days', day: inDays(100)));
    expect((ahead.when, ahead.words.date), ('On', on(inDays(100))));
    final ShareWords today = words(made('Trip to Goa', inDays(-1000)),
        milestone: (label: '1000 days', day: inDays(0)));
    expect((today.when, today.words.date), ('Since', on(inDays(-1000))));
    expect(today.words.sentence, '1000 days since, Goa, ${on(inDays(-1000))}');
    expect(words(made('Trip to Goa', inDays(7))).when, 'Leaving');
    expect(words(trip).when, 'On');
  });

  test('days since something', () {
    expect(said(made('Quit smoking', inDays(-500))),
        '500 days without a cigarette, Since ${on(inDays(-500))}');
    expect(said(made('Quit sugar', inDays(-1))),
        '1 day without sugar, Since ${on(inDays(-1))}');
    expect(said(made('Quit my job', inDays(-30))),
        startsWith('30 days ago, Quit my job, '));
    expect(said(made('Moved to Berlin 🏠', inDays(-30))),
        startsWith('30 days ago, Moved to Berlin 🏠, '));
    expect(said(made('Surgery', inDays(-30))),
        startsWith('30 days since, Surgery, '));
    expect(said(made('Surgery', inDays(-30)), typed: 'All is well'),
        startsWith('30 days since, All is well, '));
    expect(words(made('Quit smoking', inDays(-500))).kind, CardKind.dots);
  });

  test('ahead, today and in months', () {
    expect(said(made('Exam', inDays(12))), startsWith('12 days to go, Exam, '));
    expect(said(made('Exam', inDays(1))), startsWith('1 day to go, Exam, '));
    expect(said(made('Exam', inDays(0))), startsWith('Today, Exam, '));
    DateHelpers.countIn = CountIn.years;
    expect(
        said(made(
            'Quit smoking', DateTime(now.year - 1, now.month, math(now.day)))),
        startsWith('1 year without a cigarette'));
  });

  test('days that are counted in years are no birthday', () {
    final EventModel mum =
        made("Mum's birthday", DateTime(1967, 1, 5), every: EventRecurrence.yearly);
    for (final (String label, String head) in <(String, String)>[
      ('15000 days', '41, Mum turned 41'), ('19000 days', '52, Mum turned 52'),
    ]) {
      for (final CountIn unit in CountIn.values) {
        final String sentence = ShareWords.of(mum,
                today: now,
                milestone: milestoneOf(mum, label),
                countIn: unit)
            .words
            .sentence;
        expect(sentence, isNot(startsWith(head)), reason: '$unit');
        expect(sentence, contains('old'), reason: '$unit');
      }
    }
    expect(
        ShareWords.of(mum,
                today: now,
                milestone: milestoneOf(mum, '41 years'),
                countIn: CountIn.days)
            .words
            .sentence,
        startsWith('41, Mum turned 41, '));
  });

  test('milestones', () {
    final EventModel smoke = made('Quit smoking', inDays(-400));
    expect(
        said(smoke, milestone: (label: '500 days', day: inDays(100))),
        '500 days without a cigarette, On ${on(inDays(100))}, '
        'since ${on(inDays(-400))}');
    // "1000 days ago" would not be true on another day.
    expect(
        said(made('Moved to Berlin', inDays(-900)),
            milestone: (label: '1000 days', day: inDays(100))),
        startsWith('1000 days, Moved to Berlin, On '));
    final EventModel wedding = made('Our wedding', inDays(-1000));
    final Milestone? today = milestoneToShare(wedding, null, now);
    expect(today?.label, '1000 days');
    expect(
        milestoneToShare(made('Our wedding', inDays(-999)), null, now), isNull);
    for (final Milestone m in milestonesOf(wedding, now, count: 4)) {
      expect(milestoneToShare(wedding, milestoneEvent(wedding, m).id, now), m);
    }
    expect(said(wedding, milestone: (label: '5 years', day: inDays(826))),
        startsWith('5 years married, On '));
  });

  test('dots stand for a day, a week or a month', () {
    expect(dotsFor(500), (500, 'day'));
    expect(dotsFor(1000), (1000, 'day'));
    expect(dotsFor(1001), (143, 'week'));
    expect(dotsFor(7000), (1000, 'week'));
    expect(dotsFor(12000), (394, 'month'));
    expect(words(made('Moved to Berlin', inDays(-12000))).dots!.words.date,
        'One dot for every month since ${on(inDays(-12000))}');
    expect(words(made('Exam', inDays(12))).dots!.count, 12);
    expect(words(made('Exam', inDays(12))).dots!.words.date,
        'One dot for every day until ${on(inDays(12))}');
    expect(words(made('Exam', inDays(0))).dots, isNull);
  });

  test('no sentence is left unfinished', () {
    for (final String title in <String>[
      'Our wedding', 'Anniversary', 'Meera & Arjun', "Mum's birthday", //
      'My birthday', 'Birthday', 'Aarav born', 'Baby', 'Trip to Goa', 'Beach',
      'Quit smoking', 'Moved to Berlin', 'Exam', '🎉', 'मीरा का जन्मदिन',
    ]) {
      for (final int days in <int>[-12345, -1000, -1, 0, 1, 365]) {
        for (final EventRecurrence every in EventRecurrence.values) {
          for (final String? typed in <String?>[null, '', 'Meera']) {
            final ShareWords all =
                words(made(title, inDays(days), every: every), typed: typed);
            final String sentence = all.words.sentence;
            expect(
                sentence,
                isNot(matches(RegExp(r'(since|until), *[A-Z]\w+ \d|'
                    r'^,|, ,|  |-\d'))),
                reason: '$title $days $every $typed: $sentence');
            expect(all.words.number, isNotEmpty);
            expect(all.head, isNot(contains('null')));
            if (all.words.line.endsWith('since')) {
              expect(all.words.name, isNotEmpty, reason: '$title $typed');
            }
          }
        }
      }
    }
  });

  test('a card counts the years from a leap day as the event does', () {
    final EventModel leap = made('Our wedding', DateTime(2004, 2, 29))
        .copyWith(recurrence: EventRecurrence.yearly, mode: EventMode.countup);
    String number(EventModel event) => ShareWords.of(event,
            today: DateTime(2027, 2, 28), countIn: CountIn.years)
        .words
        .number;
    expect(number(leap), '23');
    expect(number(leap.withLeapDay(inMarch: true)), '22');
  });
}

/// A day that every month has.
int math(int day) => day > 28 ? 28 : day;
