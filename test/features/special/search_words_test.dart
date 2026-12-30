import 'package:event_counter/features/special/search_words.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  bool finds(String query, String text) => SearchWords(query).isIn(text);

  test('a short name is not found in other words', () {
    const String notes = 'Pay water and power. Bring a dark folder. List what is '
        'left. Take the mat along, an apple in a bag, on a day that is a rest.';
    for (final String name in <String>[
      'Ann', 'Anna', 'Ada', 'Lee', 'Matt', 'Ina', 'Isa', 'Ona', 'Emma', //
    ]) {
      expect(finds(name, notes), isFalse, reason: name);
      expect(finds(name, '$name turns 40'), isTrue, reason: name);
    }
    expect(finds('Harry', 'Haryana'), isFalse);
  });

  test('a name stays while it is being typed', () {
    for (final String name in <String>[
      'Stan Lee', 'Theodore Roosevelt', 'Tiger Woods', 'Deepika', 'Holi', //
      'Rabindranath Tagore', 'Maha Shivaratri', 'Emmy Noether',
    ]) {
      for (int i = 1; i <= name.length; i++) {
        expect(finds(name.substring(0, i), name), isTrue,
            reason: name.substring(0, i));
      }
      for (final String word in name.split(' ')) {
        for (int i = 1; i <= word.length; i++) {
          expect(finds(word.substring(0, i), name), isTrue,
              reason: word.substring(0, i));
        }
      }
    }
  });

  test('other spellings, initials and joined words are found', () {
    for (final (String query, String text) in const <(String, String)>[
      ('Sivarathri', 'Maha Shivaratri'),
      ('siva', 'Maha Shivaratri'),
      ('holee', 'Holi'),
      ('pooja', 'Durga Puja'),
      ('divali', 'Diwali'),
      ('apj', 'A. P. J. Abdul Kalam'),
      ('apjabdul', 'A. P. J. Abdul Kalam'),
      ('cv raman', 'C. V. Raman'),
      ('eidulfitr', 'Eid ul-Fitr'),
      ('ram navami', 'Ramnavami'),
      ('mahakumbh', 'Maha Kumbh'),
    ]) {
      expect(finds(query, text), isTrue, reason: query);
    }
  });

  test('a year is one of the words, but not alone', () {
    final SearchText diwali = SearchText('Diwali');
    expect(SearchWords('diwali 2027').isInText(diwali, year: 2027), isTrue);
    expect(SearchWords('2027 diw').isInText(diwali, year: 2027), isTrue);
    expect(SearchWords('diwali 20').isInText(diwali, year: 2027), isTrue);
    expect(SearchWords('diwali 2028').isInText(diwali, year: 2027), isFalse);
    expect(SearchWords('holi 2027').isInText(diwali, year: 2027), isFalse);
    expect(SearchWords('2027').isInText(diwali, year: 2027), isFalse);
    expect(SearchWords('diwali 2027').isIn('Diwali'), isFalse);
  });
}
