import 'dart:math' as math;

import '../models/event_model.dart';

RegExp _any(String words) => RegExp(words, caseSensitive: false);

/// Words for a death, in English and in those of India.
final RegExp _loss = _any(
    r"\b(?:death|died|dies|dead|passed (?:away|on)|passing "
    r"(?:away|of)|demise|memorial|remembrance|funeral|burial|cremation|"
    r'obituary|loving memory|in memory of|rest in peace|'
    r'last rites|prayer meet(?:ing)?|widow(?:ed|er)?|orphaned|'
    r'heavenly birthday|in heaven|killed|suicide|'
    r'miscarriage|miscarried|still ?birth|stillborn|'
    r'(?:put|puts|putting) (?:(?:him|her|it|them|\w+) )?to sleep|'
    r'rainbow bridge|death ?anniversary|'
    r'barsi|varsi|shra+d+h?a?m?|pun[yi]a? ?tithi|tehravin|terahvin|tervi|'
    r'rasam pagri|pagdi rasam|antim (?:sanskar|ardas)|jana+zah?|chautha|uthala|'
    r'uthamna|pind da+n|chehlum|asthi visarjan|vardhanti)\b|'
    r'\blost (?:my|our) (?:dear |beloved |sweet )?(?:dad|father|mum|mom|mother|'
    r'papa|mama|grand\w+|nan\w?|gran\w?|son|daughter|baby|wife|husband|brother|'
    r'sister|uncle|aunt\w*|cousin|friend|dog|cat|puppy|kitten|pet)\b|'
    // "Late" only of a person: not a late dinner or a late fee.
    r"\b(?:my|our|the) late (?:dad|father|mum|mom|mother|papa|mama|grand\w+|"
    r'son|daughter|wife|husband|brother|sister|uncle|aunt\w*|friend)\b|'
    r"^late (?:dad|father|mum|mom|mother|papa|mama|grand\w+|sh(?:ri|\.)|smt|sri|"
    r'mr|mrs|dr)\b|'
    'मृत्यु|निधन|देहांत|पुण्यतिथि|बरसी|श्राद्ध|तेरहवीं|अंतिम संस्कार|'
    'మరణ|వర్ధంతి|చనిపోయ|நினைவு நாள்|இறந்த');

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
bool isLoss(EventModel event) =>
    _loss.hasMatch(_titleOf(event)) && !_noLoss.hasMatch(_titleOf(event)) ||
    event.emoji.contains(RegExp('[\u{26B0}\u{1FAA6}]', unicode: true));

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
