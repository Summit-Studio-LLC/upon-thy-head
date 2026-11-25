import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:upon_thy_head/data/blessing.dart';
import 'package:upon_thy_head/polish/changes_screen.dart';
import 'package:upon_thy_head/polish/polish.dart';
import 'package:upon_thy_head/strings.dart';
import 'package:upon_thy_head/theme.dart';

/// 393 × 852 logical, the largest accessibility text size (3.12).
const _screen = Size(393, 852);

/// A Spanish blessing whose spoken words are one sentence, then 36 "eh," fillers
/// in a row (the rules merge that run into one change), then a few more words.
Blessing longFillers() {
  final b = Blessing(
    id: 'long-fillers',
    title: 'Bendición',
    from: 'Papá',
    utc: DateTime.utc(2026, 3, 3, 16, 40),
    utcOffset: const Duration(hours: -7),
    place: samplePlace,
    recipient: 'Emma',
    ownership: Ownership.forMe,
    rawText: 'Te bendigo, ${'eh, ' * 36}con fuerza para este día.',
    language: 'es',
    draft: false,
  );
  Polish.run(b);
  return b;
}

Future<void> pumpScreen(WidgetTester tester, Blessing b) async {
  tester.view.physicalSize = const Size(1179, 2556);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MediaQuery(
    data: const MediaQueryData(
      size: _screen,
      padding: EdgeInsets.only(top: 59),
      viewPadding: EdgeInsets.only(top: 59),
      textScaler: TextScaler.linear(3.12),
    ),
    child: CupertinoApp(
      home: ChangesLayer(palette: Palette.lamplight, blessing: b, on: true, onSave: () async {}, onDone: () {}),
    ),
  ));
  await tester.pumpAndSettle();
}

/// The top of [finder] is on the 852-tall screen, scrolling the sheet first when it is not.
Future<Rect> topOnScreen(WidgetTester tester, Finder finder) async {
  var rect = tester.getRect(finder);
  if (rect.top < 0 || rect.top > _screen.height) {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    rect = tester.getRect(finder);
  }
  return rect;
}

void main() {
  tearDown(() => Strings.use(UiLanguage.english));

  for (final language in UiLanguage.values) {
    testWidgets('a long filler change at text ×3.12 stays reachable (${language.name})', (tester) async {
      Strings.use(language);
      final b = longFillers();
      expect(b.changes, hasLength(1), reason: 'the run of fillers is one change');
      await pumpScreen(tester, b);

      final errors = <Object?>[];
      Object? error;
      while ((error = tester.takeException()) != null) {
        errors.add(error);
      }
      expect(errors, isEmpty, reason: 'no overflow');

      final kind = find.byKey(const Key('sheet-kind'));
      expect(tester.widget<Text>(kind).data, contains(Strings.kindFiller));
      final kindRect = await topOnScreen(tester, kind);
      expect(kindRect.top, inInclusiveRange(0, _screen.height), reason: 'sheet-kind top ${kindRect.top}');
      expect(kindRect.bottom, lessThanOrEqualTo(_screen.height), reason: 'sheet-kind bottom ${kindRect.bottom}');

      final was = find.byKey(const Key('sheet-was'));
      final wasRect = await topOnScreen(tester, was);
      expect(wasRect.top, inInclusiveRange(0, _screen.height), reason: 'sheet-was top ${wasRect.top}');

      for (final key in ['sheet-restore', 'sheet-keep']) {
        final finder = find.byKey(Key(key));
        final rect = tester.getRect(finder);
        expect(rect.top, greaterThanOrEqualTo(0), reason: '$key top ${rect.top}');
        expect(rect.bottom, lessThanOrEqualTo(_screen.height), reason: '$key bottom ${rect.bottom}');
        expect(rect.left, greaterThanOrEqualTo(0), reason: '$key left');
        expect(rect.right, lessThanOrEqualTo(_screen.width), reason: '$key right');
        await tester.tap(finder);
        await tester.pump();
      }
      expect(tester.takeException(), isNull);
    });
  }
}
