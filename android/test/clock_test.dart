import 'dart:io' show HttpDate;

import 'package:flutter_test/flutter_test.dart';
import 'package:juango/clock.dart';

void main() {
  setUp(() => ServerClock.offset = Duration.zero);

  test('before any cloud reply the clock is the phone clock', () {
    final before = DateTime.now();
    final now = ServerClock.now();
    expect(now.difference(before).inSeconds.abs(), lessThan(2));
  });

  test('phone clock 5 minutes slow: now() moves to server time', () {
    final server = DateTime.now().toUtc().add(const Duration(minutes: 5));
    ServerClock.observe(HttpDate.format(server));
    expect(ServerClock.now().difference(server).inSeconds.abs(), lessThan(3));
  });

  test('phone clock 5 minutes fast: now() moves back to server time', () {
    final server = DateTime.now().toUtc().subtract(const Duration(minutes: 5));
    ServerClock.observe(HttpDate.format(server));
    expect(ServerClock.now().difference(server).inSeconds.abs(), lessThan(3));
  });

  test('missing or malformed Date header leaves the offset alone', () {
    ServerClock.observe(
      HttpDate.format(DateTime.now().toUtc().add(const Duration(minutes: 2))),
    );
    final kept = ServerClock.offset;
    ServerClock.observe(null);
    ServerClock.observe('');
    ServerClock.observe('not a date');
    expect(ServerClock.offset, kept);
  });
}
