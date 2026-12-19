import 'package:flutter/material.dart';
import 'package:flutter_app/launch_intro.dart';
import 'package:flutter_test/flutter_test.dart';

/// The opening sequence's sky: right for the clock, with no network.
void main() {
  const lat = 53.5461, lon = -113.4938; // Edmonton

  void near(DateTime got, DateTime want, {int minutes = 4}) {
    expect(
      got.difference(want).inMinutes.abs() <= minutes,
      isTrue,
      reason: 'got ${got.toIso8601String()}, want ${want.toIso8601String()}',
    );
  }

  group('sunTimes, Edmonton (NRC almanac times, to a few minutes)', () {
    test('winter solstice: 08:49 to 16:15 MST', () {
      final t = sunTimes(DateTime(2026, 12, 21), lat, lon)!;
      near(t.sunrise, DateTime.utc(2026, 12, 21, 15, 49));
      near(t.sunset, DateTime.utc(2026, 12, 21, 23, 15));
    });

    test('summer solstice: 05:04 to 22:07 MDT', () {
      final t = sunTimes(DateTime(2026, 6, 21), lat, lon)!;
      near(t.sunrise, DateTime.utc(2026, 6, 21, 11, 4));
      near(t.sunset, DateTime.utc(2026, 6, 22, 4, 7));
    });
  });

  group('skyAt', () {
    SkyPhase at(DateTime utc) => skyAt(utc, lat, lon).phase;

    test('follows the day round, winter', () {
      expect(at(DateTime.utc(2026, 12, 21, 12)), SkyPhase.night); // 05:00
      expect(at(DateTime.utc(2026, 12, 21, 15, 45)), SkyPhase.dawn); // 08:45
      expect(at(DateTime.utc(2026, 12, 21, 19)), SkyPhase.day); // noon
      expect(at(DateTime.utc(2026, 12, 21, 23)), SkyPhase.dusk); // 16:00
      expect(at(DateTime.utc(2026, 12, 22, 3)), SkyPhase.night); // 20:00
    });

    test('dawn climbs, dusk sinks', () {
      final early = skyAt(DateTime.utc(2026, 12, 21, 15, 20), lat, lon);
      final later = skyAt(DateTime.utc(2026, 12, 21, 16, 20), lat, lon);
      expect(early.phase, SkyPhase.dawn);
      expect(later.progress, greaterThan(early.progress));
    });
  });

  group('moonPhaseFraction', () {
    test('a known full moon and a known new moon', () {
      // Full moon 2026-12-24 01:28 UTC; new moon 2026-12-09 00:52 UTC.
      expect(moonPhaseFraction(DateTime.utc(2026, 12, 24, 1, 28)), closeTo(0.5, 0.03));
      final n = moonPhaseFraction(DateTime.utc(2026, 12, 9, 0, 52));
      expect(n < 0.03 || n > 0.97, isTrue, reason: '$n');
    });
  });

  testWidgets('fades out once the forecast is in and the name has grown', (tester) async {
    var finished = false;
    Widget intro({required bool ready}) => MaterialApp(
          home: LaunchIntro(
            ready: ready,
            latitude: lat,
            longitude: lon,
            now: DateTime.utc(2026, 12, 21, 19),
            onFinished: () => finished = true,
          ),
        );
    await tester.pumpWidget(intro(ready: false));
    await tester.pump(LaunchIntro.grow + const Duration(seconds: 1));
    expect(finished, isFalse, reason: 'still waiting for the forecast');
    expect(find.text('ALBERTA'), findsOneWidget);
    await tester.pump(LaunchIntro.patience);
    expect(find.text('Waking the forecast'), findsOneWidget);

    await tester.pumpWidget(intro(ready: true));
    await tester.pump(LaunchIntro.fade + const Duration(milliseconds: 50));
    expect(finished, isTrue);
  });

  testWidgets('a warm forecast still waits for the whole name', (tester) async {
    var finished = false;
    await tester.pumpWidget(MaterialApp(
      home: LaunchIntro(
        ready: true,
        latitude: lat,
        longitude: lon,
        now: DateTime.utc(2026, 12, 21, 19),
        onFinished: () => finished = true,
      ),
    ));
    await tester.pump(LaunchIntro.grow ~/ 2);
    expect(finished, isFalse);
    await tester.pump(LaunchIntro.grow); // the name is whole; the fade starts
    await tester.pump(LaunchIntro.fade + const Duration(milliseconds: 50));
    expect(finished, isTrue);
  });
}
