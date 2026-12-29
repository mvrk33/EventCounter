/// Finds a picture and a colour for a habit in its name. Pure, and offline.
library;

import 'package:flutter/foundation.dart' show visibleForTesting;

import '../looks/colour_scheme.dart' show lookColors;

/// What a habit looks like: an emoji of the app and one of [lookColors].
typedef HabitLook = ({String emoji, int color});

/// For a name that says nothing to us.
final HabitLook usualHabitLook = (emoji: '🌱', color: lookColors[3]);

/// The look for [name], or null if no word in it is known. Only whole words
/// count: "bread" is not "read". A thing says more than what is done with it, so
/// "Walk the dog" is about the dog, and "morning" only counts on its own.
HabitLook? guessHabitLook(String name) {
  final List<String> words = <String>[
    for (final RegExpMatch word in _word.allMatches(name.toLowerCase()))
      word[0]!.replaceAll('’', "'").replaceFirst(RegExp(r"'s?$"), ''),
  ];
  for (final Map<String, HabitLook> known in _known) {
    for (int i = 0; i < words.length; i++) {
      final HabitLook? pair =
          i + 1 < words.length ? known['${words[i]} ${words[i + 1]}'] : null;
      final HabitLook? found = pair ?? known[words[i]] ?? known[_one(words[i])];
      if (found != null) return found;
    }
  }
  return null;
}

final RegExp _word = RegExp(r"[\p{L}\p{M}\p{N}]+(?:['’]\p{L}+)?", unicode: true);

/// "plants" as "plant".
String _one(String word) => word.length > 3 && word.endsWith('s')
    ? word.substring(0, word.length - 1)
    : word;

/// The first list in which a word of the name is found decides. Two words that
/// belong together are joined by "_".
final List<Map<String, HabitLook>> _known = <Map<String, HabitLook>>[
  for (final List<(String, int, String)> list
      in <List<(String, int, String)>>[_things, _doing, _times])
    <String, HabitLook>{
      for (final (String emoji, int color, String words) in list)
        for (final String word in words.trim().split(RegExp(r'\s+')))
          word.replaceAll('_', ' '): (emoji: emoji, color: lookColors[color]),
    },
];

// The numbers are places in [lookColors]: 0 red, 1 orange, 2 ochre, 3 green,
// 4 teal, 5 petrol, 6 blue, 7 navy, 8 violet, 9 pink, 10 brown, 11 grey.

/// All that can be found, for tests.
@visibleForTesting
Iterable<HabitLook> get knownLooks =>
    _known.expand((Map<String, HabitLook> words) => words.values);

/// What a habit is about.
const List<(String, int, String)> _things = <(String, int, String)>[
  ('🐶', 10, 'dog doggo puppy kutta kutte kutton'),
  ('🐱', 1, 'cat kitten billi'),
  ('🌱', 3,
      'plant garden gardening paudha paudhe paudhon ped pedh tulsi'),
  ('🪥', 5,
      'teeth tooth toothbrush floss flossing mouthwash daant dant dentist'),
  ('🧴', 9,
      'skin skincare sunscreen moisturiser moisturizer lotion cream serum '
          'face hair_oil oil_hair champi ubtan'),
  ('💇', 8, 'hair baal'),
  ('📿', 1, 'mantra jaap japa jap mala chanting chant rosary tasbih zikr dhikr'),
  ('🛕', 1,
      'mandir temple puja pooja pujas aarti arti hanuman chalisa gita bhajan '
          'kirtan satsang gurudwara gurbani'),
  ('🕌', 3,
      'namaz namaaz salah salat quran fajr zuhr dhuhr asr maghrib isha taraweeh '
          'masjid mosque'),
  ('⛪', 7, 'church bible'),
  ('🧘', 9,
      'surya_namaskar sun_salutation pranayam pranayama anulom kapalbhati '
          'breathwork'),
  ('🥛', 5, 'milk doodh dudh buttermilk chaas lassi'),
  ('🍵', 3, 'green_tea herbal_tea kadha kahwa matcha'),
  ('☕', 10, 'tea chai chaai coffee caffeine kaapi'),
  ('🍎', 0, 'fruit apple phal banana kela'),
  ('🥦', 3,
      'vegetable veggie veg greens broccoli sabzi sabji sabzee spinach palak'),
  ('🥗', 3, 'salad junk diet healthy calorie protein fibre fiber oats dieting'),
  ('🥚', 2, 'egg anda ande'),
  ('🥜', 10, 'nut almond badam walnut akhrot peanut chana makhana dry_fruit'),
  ('🍳', 2, 'breakfast nashta naashta'),
  ('🍬', 9, 'sugar sweet chocolate dessert candy meetha mithai cheeni chini'),
  ('🚭', 11, 'smoking smoke cigarette cigarettes vape vaping sutta bidi tobacco '
      'gutka tambaku nicotine'),
  ('🚫', 0, 'alcohol beer wine sharab daaru daru whisky'),
  ('📱', 11,
      'phone mobile screen screentime scroll scrolling instagram reel facebook '
          'whatsapp youtube tiktok twitter social_media'),
  ('📺', 11, 'tv television netflix'),
  ('📞', 6, 'call phone_call ko_phone'),
  ('💊', 0,
      'vitamin medicine medication meds tablet pill supplement capsule '
          'multivitamin omega calcium iron_tablet dawai dawa dava goli '
          'creatine magnesium zinc'),
  ('💉', 0, 'insulin injection'),
  ('🩺', 0, 'bp blood_pressure glucose blood_sugar sugar_level check_sugar'),
  ('📈', 5, 'weight weigh wazan vajan'),
  ('🏋️', 1, 'weights'),
  ('👁️', 5, 'eye eyes aankh aankhein'),
  ('💰', 3,
      'money save saving savings budget budgeting expense expenses invest '
          'investing paisa paise bachat kharcha hisab hisaab spending'),
  ('🎸', 1, 'guitar ukulele sitar veena'),
  ('🎹', 7, 'piano keyboard harmonium'),
  ('🥁', 0, 'drum tabla mridangam dholak'),
  ('🎤', 9, 'sing singing song gaana gana gaane riyaz riyaaz raga vocal vocals'),
  ('🗣️', 6,
      'language english hindi spanish french german japanese tamil telugu '
          'kannada malayalam marathi bengali gujarati punjabi urdu sanskrit '
          'mandarin korean arabic italian duolingo vocabulary angrezi'),
  ('🧮', 8, 'math maths mathematics ganit'),
  ('💻', 7,
      'code coding programming leetcode dsa laptop computer project github'),
  ('♟️', 11, 'chess shatranj'),
  ('🧩', 8, 'puzzle sudoku crossword wordle'),
  ('🎨', 9, 'art draw drawing paint painting sketch sketching rangoli'),
  ('🧶', 9, 'knit knitting crochet sewing silai'),
  ('📷', 11, 'photo photography'),
  ('🏏', 3, 'cricket'),
  ('⚽', 3, 'football soccer'),
  ('🏸', 4, 'badminton'),
  ('🎾', 3, 'tennis'),
  ('🏀', 1, 'basketball'),
  ('🏓', 0, 'table_tennis ping_pong'),
  ('🏐', 6, 'volleyball'),
  ('🥊', 0, 'boxing kickboxing karate judo taekwondo martial'),
  ('🍽️', 4, 'dishes dish bartan'),
  ('🧺', 5, 'laundry clothes kapde kapda ironing'),
  ('😴', 7, 'to_bed'),
  ('🛏️', 7, 'bed bistar'),
  ('🗑️', 11, 'trash garbage rubbish kachra koora bin'),
  ('💼', 7, 'inbox email emails office'),
];

/// What is done.
const List<(String, int, String)> _doing = <(String, int, String)>[
  ('🧘', 9,
      'yoga yog yogasan asana meditate meditation meditating mindfulness dhyan '
          'dhyaan breathe breathing breath calm vipassana headspace'),
  ('🏋️', 1,
      'gym exercise exercising workout work_out workouts weights lifting lift '
          'strength training train crossfit fitness kasrat vyayam vyayaam '
          'dumbbell'),
  ('💪', 1,
      'pushup push_up push_ups pullup pull_up pull_ups squat plank situp sit_up '
          'sit_ups abs crunch dand baithak'),
  ('🤸', 1, 'stretch stretching mobility pilates posture skipping'),
  ('🏃', 0,
      'run running jog jogging sprint marathon treadmill cardio daud daudna '
          'dauna'),
  ('👟', 3,
      'walk walking stroll step steps hike hiking trek trekking paidal chalna '
          'tahalna tehelna ghoomna ghumna sair'),
  ('🚴', 4, 'cycle cycling bike biking bicycle spinning'),
  ('🏊', 6, 'swim swimming tairna'),
  ('💃', 9, 'dance dancing zumba garba bharatanatyam kathak naach nachna'),
  ('💧', 6,
      'water hydrate hydration drink paani pani jal pina peena'),
  ('📚', 8,
      'read reading book books page pages novel chapter library kitab kitaab '
          'padhna padna padho newspaper akhbar'),
  ('🎓', 7,
      'study studying learn learning revise revision homework course exam '
          'practice practise padhai padhaai upsc class lesson lecture'),
  ('📓', 10,
      'journal journaling journalling diary gratitude grateful thankful reflect '
          'reflection shukr'),
  ('✍️', 7, 'write writing blog likhna likho poem poetry handwriting'),
  ('📋', 5, 'plan planning todo to_do prioritise prioritize review yojana'),
  ('🙏', 2,
      'pray prayer prayers praying prarthana dua ibadat bhakti namaste namaskar '
          'worship'),
  ('😴', 7,
      'sleep sleeping nap bedtime sona sone neend rest'),
  ('🧹', 4,
      'tidy tidying clean cleaning declutter sweep mop vacuum housework chores '
          'chore organise organize jhadu jhaadu pocha safai saaf'),
  ('🚿', 5, 'shower bath bathe nahana nahaana snan'),
  ('🧼', 5, 'wash hygiene dhona'),
  ('🍳', 2, 'cook cooking pakana recipe tiffin'),
  ('🍽️', 1,
      'eat eating food meal lunch dinner khana khaana fasting intermittent vrat '
          'upvas upwas roza'),
  ('🎵', 9, 'music sangeet instrument'),
  ('🎧', 11, 'listen listening podcast audiobook'),
  ('🎮', 8, 'game games gaming play khelna'),
  ('💼', 7, 'work working job kaam focus deep_work'),
  ('😊', 2, 'smile kind kindness compliment happy positive affirmation '
      'affirmations'),
  ('🛍️', 9, 'shopping shop buying'),
  ('🧸', 1, 'kids kid children child baby bachche bacche bachcha'),
  ('❤️', 0,
      'mum mom mother dad father parents mummy papa maa amma appa wife husband '
          'family love pati patni'),
  ('🤝', 4, 'friend friends dost doston volunteer volunteering seva'),
  ('🎯', 0, 'goal goals target'),
  ('🚗', 6, 'drive driving commute'),
];

/// Only when nothing else is known.
const List<(String, int, String)> _times = <(String, int, String)>[
  ('⏰', 1, 'wake waking get_up early alarm uthna uthana jaldi jagna'),
  ('🪥', 5, 'brush'),
  ('🍽️', 1, 'fast'),
  ('🌄', 1, 'morning sunrise subah savere sunlight outdoors outside'),
  ('🌙', 7, 'night evening raat shaam sham'),
  ('☀️', 1, 'sun dhoop vitamin_d'),
];
