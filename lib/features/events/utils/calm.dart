import 'dart:math' as math;

import '../models/event_model.dart';

RegExp _any(String words) => RegExp(words, caseSensitive: false);

/// The day on which a death is remembered every year, in the languages of India
/// and as people there write them in Latin letters. Not "tithi" or "varshikam"
/// alone, nor "Samvatsari" of the Jains: those are also good days.
const String yearlyLoss = r'\b(?:barsi|varsi|barkhi|'
    r'sh?ra+d+h?a?m?|sh?ra+rd?dh?am|sh?radh?dho|'
    r'varsha ?shra+d+ha?|pun[yi]a? ?(?:tithi|thithi|smaran\w*)|'
    r'(?:death|mrityu|mrutyu) (?:tithi|thithi|day|bars[hi]+ki)|'
    r'vard?h?anth?i|th?add?h?inam|a+bdh?ikam|sa+mvats[ah]*r[iye]+kam|ma+sikam|'
    r'charama ?va+rshikam|thiva[cs]h?am|ninaivu (?:na+l|dh?inam)|'
    r'pitru? ?paksh?a?m?)\b|'
    'पुण्य ?तिथि|पुण्य ?स्मरण|बरसी|श्राद्ध|वर्धंती|पितृ ?पक्ष|'
    'వర్[ధథ]ంతి|త[ద]్దిన|శ్రా[ద]్ధ|ఆబ్దిక|సా?ంవత్సరీక|సాంవత్సరిక|మాసికం|'
    'நினைவு ?(?:நாள்|தினம்)|திவசம்|சிரார்த்த|'
    'ಪುಣ್ಯ ?(?:ತಿಥಿ|ಸ್ಮರಣೆ)|ಶ್ರಾದ್ಧ|ചരമ ?വാർഷിക|ശ്രാദ്ധ|'
    'মৃত্যু ?বার্ষিকী|শ্রাদ্ধ|પુણ્ય ?તિથિ|શ્રાદ્ધ|ਬਰਸੀ|برسی';

/// "Shraddha" is also a girl, whose days are none of it.
final RegExp _shraddha = _any(r"\bsh?rad+ha(?:['’]s)?\b");
final RegExp _girlsDay = _any(r'\b(?:birthday|b-?day|birth|born|turns?|turning|'
    r'weds?|wedding|marri\w+|shaa?di|engage\w+|sagai|roka|graduat\w+|'
    r'janam ?din|naa?m ?karan|annapra\w+|baby shower|reception|mehe?ndi|haldi|'
    r'arangetram|convocation|farewell)\b|जन्मदिन|शादी|పుట్టినరోజు|పెళ్లి');
final RegExp _girl = _any(r"\bsh?rad+ha(?:['’]s\b| (?:and\b|&|\+|❤|anniversary|"
    r'kapoor|sharma|verma|gupta|singh|patel|shah|joshi|kulkarni|deshmukh|patil|'
    r'reddy|rao|nair|iyer|das|mishra|desai|jain|mehta|agarwal|kumari|yadav)\b)|'
    r'(?:\band|&|\+|❤|\bbaby|\bmeet|\bcall|\bvisit) sh?rad+ha\b');
final RegExp _ceremony = _any("\\b(?:$_family|ji|ga+ru)(?:['’]s)?(?: k[aei])? sh?rad+ha\\b|"
    r'\bsh?rad+ha (?:of|for|ceremony|vidhi|karma|pu+ja|pooja|tithi|paksh\w*)\b|'
    r'\b(?:tarpan\w*|pind\w*|pitru?|mahalaya|amavasya|varsh\w*|pu+ja|pooja)\b');

/// Whether "Shraddha" in [title] is a person.
bool _isGirl(String title, String category) =>
    _girlsDay.hasMatch(title) ||
    !_ceremony.hasMatch(title) &&
        (_girl.hasMatch(title) || category == 'Birthday');

const String _family = r'(?:dad|daddy|father|mum|mom|mummy|mother|papa|mama|'
    r'amma|nanna|appa|grand\w+|nan\w?|gran\w?|dadi|dada|nana|ammamma|tha+tha|'
    r'tatayya|na+namma|son|daughter|wife|husband|brother|sister|uncle|aunt\w*|'
    r'friend)(?: ?ji| ?ga+ru)?';

/// Words for a death, in English and in those of India.
final RegExp _loss = _any(
    '$yearlyLoss|'
    r'\b(?:swarga?va+s|swarga?wa+s|svarg\w?va+s|swargiya|swargast\w+|deha+nt|'
    r'chal bas[aeiy]\w*|wafa+t|mrityu|mrutyu|mruthyu|chanipo\w+|kaa?lam ches\w+|'
    r'marananth?aram|sh?rad+h?anjali|ninaivanjali|(?:pedda|chinna|dasa ?dina|'
    r'dina) karma|dasha?kriya|karuma[dt]h?i|besn[au]|tehra?v[ia]n?|tera+hv[ia]n?|'
    r'pinda? ?(?:da+n(?:am)?|prada+nam)|pindam|tarpanam|tharpanam|'
    r'antya ?kriya\w*|heavenly abode|condolences?)\b|'
    // Of a person, not of a loan.
    r'(?<!\b(?:emis?|loan|debt|mortgage|rent|card|bill|due|lease|tax|job|'
    r'office|work|school|college|exam|class|course|project|period|contract|'
    r'subscription|membership|diet|smoking|drinking|alcohol|addiction|habit|'
    r'pain|fever|cough|stress|fear|anxiety|acne|braces|plaster|weight|sugar|'
    r'cancer|car|bike|phone|laptop|app|website|shop|company|lockdown|covid|'
    r'commute|traffic)) is no more\b|'
    '\\b$_family (?:has )?(?:expired|left us)\\b|\\bka nidhan\\b|'
    r"\b(?:death|died|dies|dead|passed (?:away|on)|passing "
    r"(?:away|of)|demise|memorial|remembrance|funeral|burial|cremation|"
    r'obituary|loving memory|in memory of|rest in peace|'
    r'last rites|prayer meet(?:ing)?|widow(?:ed|er)?|orphaned|'
    r'heavenly birthday|in heaven|killed|suicide|'
    r'miscarriage|miscarried|still ?birth|stillborn|'
    r'(?:put|puts|putting) (?:(?:him|her|it|them|\w+) )?to sleep|'
    r'rainbow bridge|death ?anniversary|'
    r'tervi|'
    r'rasam pagri|pagdi rasam|antim (?:sanskar|ardas)|jana+zah?|chautha|uthala|'
    r'uthamna|pind da+n|chehlum|asthi visarjan)\b|'
    r'\blost (?:my|our) (?:dear |beloved |sweet )?(?:dad|father|mum|mom|mother|'
    r'papa|mama|grand\w+|nan\w?|gran\w?|son|daughter|baby|wife|husband|brother|'
    r'sister|uncle|aunt\w*|cousin|friend|dog|cat|puppy|kitten|pet)\b|'
    // "Late" only of a person: not a late dinner or a late fee.
    r"\b(?:my|our|the) late (?:dad|father|mum|mom|mother|papa|mama|grand\w+|"
    r'son|daughter|wife|husband|brother|sister|uncle|aunt\w*|friend)\b|'
    r"^late (?:dad|father|mum|mom|mother|papa|mama|grand\w+|sh(?:ri|\.)|smt|sri|"
    r'mr|mrs|dr)\b|'
    // Not Mrityunjaya, who overcomes death, nor Smriti.
    'मृत्यु(?!ं|न्)|निधन|देहांत|देहान्त|तेरहवीं|अंतिम संस्कार|अंत्येष्टि|'
    'स्वर्गवास|स्वर्गीय|चल बस|श्रद्धांजलि|शोक सभा|तर्पण|पिंड ?दान|दशक्रिया|'
    'మరణ|చనిపోయ|(?<!్)మృతి|మృత్యు(?!ంజ)|కాలం చేస|కన్నుమూ[శసి]|(?:పెద్ద|చిన్న|దశదిన) ?కర్మ|'
    'పిండ ?ప్రదాన|తర్పణ|అంత్యక్రియ|స్వర్గస్[తథ]|శ్రద్ధాంజలి|'
    'இறந்த|காலமான|நினைவஞ்சலி|கருமாதி|ನಿಧನ|ಮರಣ|മരണ|'
    'মৃত্যু(?!ঞ্জ)|প্রয়াণ|মৃত্যুবার্ষিকী|અવસાન|બેસણું|મૃત્યુ(?!ં)|وفات');

/// The same words for something else.
final RegExp _noLoss = _any(r'\b(?:dead ?sea|death valley|day of the dead|'
    r'walking dead|dead ?line|dead ?lift\w*|deadpool|evil dead|grateful dead|'
    r'dead by|death star|death note|death metal|drop dead|'
    r'memorial (?:hospital|park|school|stadium|hall|museum|trust)|'
    r'(?:kid|baby|child|toddler)s? to sleep|life insurance)\b|^memorial day$');

/// Hard times that are no death. Not what is over and won.
final RegExp _hard = _any(r'\b(?:divorced?|separat(?:ed|ion)|break ?up|broke '
    r'up|breaking up|broken up|split up|(?:car|bike|road|train|plane) crash|'
    r'crash(?:ed)? (?:my|the|our)|accident|surger(?:y|ies)|illness|cancer|'
    r'chemo\w*|radiation|radiotherapy|biopsy|heart attack|stroke|diagnos\w+|'
    r'hospitali[sz]ed|admitted to (?:the )?hospital|icu|dialysis|tumou?r|'
    r'relapse|laid off|lay ?off|fired|bankrupt\w*|evict\w*|eviction|earthquake|'
    r'flood|house fire)\b|दुर्घटना|तलाक|ऑपरेशन');
final RegExp _won = _any(
    r'\b(?:free|remission|survivor|surviv\w+|beat|recovered|'
    r'recovery|last chemo|end of|over|cured|fund ?raiser|run|walk|awareness|'
    r'stroke play|back ?stroke|breast ?stroke|insurance|course|firework\w*)\b');

/// Without "1000 days: " of a milestone.
String _titleOf(EventModel event) =>
    event.title.replaceFirst(RegExp(r'^\d+ (?:day|year)s?: '), '');

/// Whether [event] is about a death, by its name or by the emoji of a coffin or
/// a headstone. Then nothing about it is a celebration,
/// and nobody waits for it: no rings, no medal, no balloons, and never "to go".
bool isLoss(EventModel event) {
  String title = _titleOf(event);
  if (_shraddha.hasMatch(title) && _isGirl(title, event.category)) {
    title = title.replaceAll(_shraddha, ' ');
  }
  return _loss.hasMatch(title) && !_noLoss.hasMatch(title) ||
      event.emoji.contains(RegExp('[\u{26B0}\u{1FAA6}]', unicode: true));
}

/// The same for a breakup, an accident, an illness and the like.
bool isHardTime(EventModel event) =>
    _hard.hasMatch(_titleOf(event)) && !_won.hasMatch(_titleOf(event));

/// Whether [event] is nothing to celebrate.
bool isCalm(EventModel event) => isLoss(event) || isHardTime(event);

/// Emojis that the app may have proposed for such an event, or that belong to a
/// feast.
const String _festive =
    '🎂🎁🎈🥳🎉🎊🍰🧁💍💒👰🤵💕💖💗💘💝💞💑💏💐🥂🏆🏅🥇🎆🎇✨🌟⭐❤';

/// The emoji of [event] in lists and on the widgets.
String shownEmoji(EventModel event) {
  final String own = event.emoji.replaceAll('\uFE0F', '');
  if (own.isEmpty || !_festive.contains(own)) return event.emoji;
  return isLoss(event)
      ? '🕯️'
      : isHardTime(event)
          ? '🌱'
          : event.emoji;
}

/// The colour of [event]. That of a death keeps its hue and loses its glare.
int shownColour(EventModel event) {
  if (!isLoss(event)) return event.color;
  final int alpha = event.color & 0xFF000000;
  final List<int> parts = <int>[
    for (final int shift in <int>[16, 8, 0]) (event.color >> shift) & 0xFF,
  ];
  final double middle =
      (parts.reduce(math.max) + parts.reduce(math.min)) / 2 * 0.85;
  int calm = 0;
  for (final int part in parts) {
    calm = calm << 8 | (middle + (part - middle) * 0.12).round().clamp(0, 255);
  }
  return alpha | calm;
}
