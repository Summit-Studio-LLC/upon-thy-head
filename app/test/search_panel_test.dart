import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:upon_thy_head/data/blessing.dart';
import 'package:upon_thy_head/search/search.dart';
import 'package:upon_thy_head/search/search_panel.dart';
import 'package:upon_thy_head/sky/astro.dart';
import 'package:upon_thy_head/theme.dart';

final _blessing = Blessing(
  id: 'test',
  title: 'Quiet morning',
  from: '',
  utc: DateTime.utc(2025, 6, 1),
  utcOffset: Duration.zero,
  place: const Place(0, 0),
);

final _group = SearchGroup(
  blessing: _blessing,
  found: 5,
  snippets: const [
    Snippet(
      field: SearchField.words,
      text: 'Keep the light',
      marks: [TextRange(start: 9, end: 14)],
      clippedStart: true,
      paragraph: 3,
    ),
    Snippet(
      field: SearchField.spoken,
      text: 'the light returns',
      marks: [TextRange(start: 4, end: 9)],
      clippedEnd: true,
    ),
  ],
);

const _field = Key('search-field');

Future<void> _show(
  WidgetTester t, {
  required Future<List<SearchGroup>> Function(String) search,
  void Function(Blessing, int?)? onOpen,
  VoidCallback? onClose,
  Size size = const Size(402, 874),
  double scale = 1,
}) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = size;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    CupertinoApp(
      home: MediaQuery(
        data: MediaQueryData(
          size: size,
          textScaler: TextScaler.linear(scale),
          padding: const EdgeInsets.only(top: 54),
          viewInsets: const EdgeInsets.only(bottom: 285),
        ),
        child: SearchPanel(
          palette: Palette.lamplight,
          search: search,
          onOpen: onOpen ?? (_, _) {},
          onClose: onClose ?? () {},
        ),
      ),
    ),
  );
  await t.pump(const Duration(milliseconds: 250));
}

void main() {
  testWidgets('focuses a private field, debounces, and drops an older answer', (t) async {
    final pending = <String, Completer<List<SearchGroup>>>{};
    await _show(t, search: (query) => (pending[query] = Completer()).future);
    final field = t.widget<CupertinoTextField>(find.byKey(_field));
    expect(field.focusNode!.hasFocus, isTrue);
    expect(t.testTextInput.isVisible, isTrue);
    expect(field.autocorrect, isFalse);
    expect(field.enableSuggestions, isFalse);
    expect(field.enableIMEPersonalizedLearning, isFalse);

    await t.enterText(find.byKey(_field), 'first');
    await t.pump(const Duration(milliseconds: 100));
    expect(pending, isEmpty);
    await t.pump(const Duration(milliseconds: 30));
    await t.enterText(find.byKey(_field), 'second');
    await t.pump(const Duration(milliseconds: 130));
    expect(pending.keys, ['first', 'second']);
    pending['second']!.complete([]);
    await t.pumpAndSettle();
    expect(find.text('No matches'), findsOneWidget);
    pending['first']!.complete([_group]);
    await t.pumpAndSettle();
    expect(find.text(_blessing.title), findsNothing);

    await t.enterText(find.byKey(_field), 'third');
    await t.pump(const Duration(milliseconds: 130));
    await t.tap(find.byKey(const Key('search-clear')));
    await t.pumpAndSettle();
    pending['third']!.complete([_group]);
    await t.pumpAndSettle();
    expect(field.controller!.text, isEmpty);
    expect(find.text(_blessing.title), findsNothing);
  });

  testWidgets('expands groups, preserves and marks text, and opens the matched paragraph', (t) async {
    final opened = <(Blessing, int?)>[];
    await _show(t, search: (_) async => [_group], onOpen: (b, i) => opened.add((b, i)));
    await t.enterText(find.byKey(_field), 'light');
    await t.pump(const Duration(milliseconds: 130));
    await t.pumpAndSettle();
    final words = find.text('…Keep the light', findRichText: true);
    expect(words, findsOneWidget);
    final span = t.widget<RichText>(words).text as TextSpan;
    final marks = <TextSpan>[];
    span.visitChildren((part) {
      if (part is TextSpan && part.text == 'light') marks.add(part);
      return true;
    });
    expect(marks.single.style!.fontWeight, FontWeight.bold);
    expect(find.text('the light returns…', findRichText: true), findsOneWidget);
    expect(find.text('The spoken words'), findsOneWidget);
    final toggle = find.byKey(const Key('search-toggle-test'));
    expect(find.descendant(of: toggle, matching: find.text('5 ▴')), findsOneWidget);
    await t.tap(toggle);
    await t.pumpAndSettle();
    expect(words, findsNothing);
    expect(find.text(_blessing.title), findsOneWidget);
    expect(find.descendant(of: toggle, matching: find.text('5 ▾')), findsOneWidget);
    await t.tap(toggle);
    await t.pumpAndSettle();
    await t.tap(words);
    await t.tap(find.text('the light returns…', findRichText: true));
    await t.tap(find.text(_blessing.title));
    expect(opened, [(_blessing, 3), (_blessing, null), (_blessing, null)]);
  });

  testWidgets('ignores an answer after the panel is removed', (t) async {
    final pending = Completer<List<SearchGroup>>();
    await _show(t, search: (_) => pending.future);
    await t.enterText(find.byKey(_field), 'light');
    await t.pump(const Duration(milliseconds: 130));
    await t.pumpWidget(const SizedBox());
    pending.complete([_group]);
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(find.text(_blessing.title), findsNothing);
  });

  testWidgets('closes from the button, the dimmed sky, or a downward drag', (t) async {
    var closed = 0;
    await _show(t, search: (_) async => [_group], onClose: () => closed++);
    await t.tap(find.byKey(const Key('search-close')));
    await t.tapAt(const Offset(200, 480));
    expect(closed, 2);
    await t.enterText(find.byKey(_field), 'light');
    await t.pump(const Duration(milliseconds: 130));
    await t.pumpAndSettle();
    await t.drag(find.text(_blessing.title), const Offset(0, 100));
    expect(closed, 3);
  });

  for (final size in [const Size(390, 844), const Size(1024, 1366)]) {
    testWidgets('largest text with a keyboard at ${size.width.toInt()} wide', (t) async {
      await _show(t, search: (_) async => [_group], size: size, scale: 3.2);
      await t.enterText(find.byKey(_field), 'light');
      await t.pump(const Duration(milliseconds: 130));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(find.text(_blessing.title), findsOneWidget);
      final bounds = t.getRect(find.byKey(const Key('search-panel')));
      expect(bounds.center.dx, closeTo(size.width / 2, 1));
      expect(bounds.width, lessThanOrEqualTo(620));
      expect(bounds.bottom, lessThanOrEqualTo(size.height - 285));
    });
  }
}
