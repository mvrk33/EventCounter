import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the version has its notes in the changelog', () {
    final RegExpMatch? version =
        RegExp(r'^version: (\d+\.\d+\.\d+)\+\d+$', multiLine: true)
            .firstMatch(File('pubspec.yaml').readAsStringSync());
    // What is not released yet can stand above it.
    final RegExpMatch? latest =
        RegExp(r'^## \[(\d+\.\d+\.\d+)\] - \d{4}-\d\d-\d\d$', multiLine: true)
            .firstMatch(File('CHANGELOG.md').readAsStringSync());
    // The app only finds releases with such a number.
    expect(version, isNotNull);
    expect(latest?[1], version![1]);
  });
}
