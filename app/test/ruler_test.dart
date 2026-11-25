import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:upon_thy_head/data/blessing.dart';
import 'package:upon_thy_head/home/ruler.dart';
import 'package:upon_thy_head/theme.dart';

void main() {
  // the years' labels on home's date bar (fault of 2026-11-21: a ring from 1998 printed
  // "1999200120032005…", the labels on top of each other)
  group('the year labels', () {
    const spans = [1, 2, 3, 4, 5, 6, 8, 12, 20, 29, 30, 45, 60, 100];
    const widths = [230.0, 300.0, 330.0, 700.0];
    // 26: the real font at 11 points; 44: the test font; 90: far wider, as a larger text might be
    const labelWidths = [26.0, 44.0, 90.0];

    for (final span in spans) {
      for (final width in widths) {
        for (final lw in labelWidths) {
          test('$span years across $width, labels $lw wide: never touching, inside the bar, at a regular step', () {
            final start = 2027 - span;
            final labels = rulerYearLabels(startYear: start, years: span, width: width, labelWidth: lw);
            for (final l in labels) {
              expect(l.centre - lw / 2, greaterThanOrEqualTo(0), reason: '${l.year} past the start');
              expect(l.centre + lw / 2, lessThanOrEqualTo(width), reason: '${l.year} past the end');
            }
            for (var i = 1; i < labels.length; i++) {
              final gap = labels[i].centre - labels[i - 1].centre - lw;
              expect(gap, greaterThanOrEqualTo(rulerLabelGap - .001), reason: '${labels[i - 1].year} and ${labels[i].year} too close: $gap');
            }
            final steps = {for (var i = 1; i < labels.length; i++) labels[i].year - labels[i - 1].year};
            expect(steps.length, lessThanOrEqualTo(1), reason: 'one step between all labels: $steps');
            if (steps.isNotEmpty) expect(const [1, 2, 5, 10, 20, 25, 50, 100], contains(steps.single));
            // at least one year is named whenever one fits
            if (lw + 2 <= width) expect(labels, isNotEmpty);
          });
        }
      }
    }

    test('a ring of three years names each year; one of five or more every second, as before', () {
      expect(rulerYearLabels(startYear: 2024, years: 3, width: 330, labelWidth: 26).map((l) => l.year), [2024, 2025, 2026]);
      expect(rulerYearLabels(startYear: 2021, years: 6, width: 330, labelWidth: 26).map((l) => l.year), [2022, 2024, 2026]);
    });

    test('a ring from 1998: round years, every fifth or tenth', () {
      final years = rulerYearLabels(startYear: 1998, years: 29, width: 330, labelWidth: 26).map((l) => l.year).toList();
      expect(years.every((y) => y % 5 == 0), isTrue, reason: '$years');
      expect(years.length, greaterThanOrEqualTo(3));
    });
  });

  // 18:00Z on New Year's Eve, fourteen hours ahead, is already next year's morning, while here
  // the year has not turned: the bar used to run from that year to the same year and divide by zero
  testWidgets('a blessing across the date line keeps the bar a year long and the dot on a real point', (tester) async {
    await tester.pumpWidget(Directionality(
      textDirection: TextDirection.ltr,
      child: MediaQuery(
        data: const MediaQueryData(),
        child: Center(
          child: SizedBox(
            width: 330,
            child: Ruler(
              blessings: [
                Blessing(
                  id: 'a',
                  title: 'A',
                  from: '',
                  utc: DateTime.utc(2025, 12, 31, 18),
                  utcOffset: const Duration(hours: 14),
                  place: samplePlace,
                ),
              ],
              focus: 0,
              palette: Palette.lamplight,
              now: DateTime(2025, 12, 31, 10),
              onPick: (_, {required fresh}) {},
            ),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final dot = tester.widgetList<Positioned>(find.byType(Positioned)).singleWhere((p) => p.width == 20);
    expect(dot.left!.isFinite, isTrue);
  });

  // the earlier minute fourteen hours ahead is next year; the later one, twelve behind, still this
  // year: both dots on the bar
  testWidgets('blessings either side of the date line both sit on the bar', (tester) async {
    Blessing at(String id, DateTime utc, int hours) =>
        Blessing(id: id, title: id, from: '', utc: utc, utcOffset: Duration(hours: hours), place: samplePlace);
    await tester.pumpWidget(Directionality(
      textDirection: TextDirection.ltr,
      child: MediaQuery(
        data: const MediaQueryData(),
        child: Center(
          child: SizedBox(
            width: 330,
            child: Ruler(
              blessings: [at('a', DateTime.utc(2025, 12, 31, 11), 14), at('b', DateTime.utc(2025, 12, 31, 12), -12)],
              focus: 1,
              palette: Palette.lamplight,
              now: DateTime(2026, 1, 2, 10),
              onPick: (_, {required fresh}) {},
            ),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    for (final dot in tester.widgetList<Positioned>(find.byType(Positioned)).where((p) => p.width == 20)) {
      expect(dot.left! + 10, inInclusiveRange(0, 330), reason: 'a dot off the bar');
    }
  });
}
