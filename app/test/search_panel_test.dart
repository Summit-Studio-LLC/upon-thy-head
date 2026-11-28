import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:upon_thy_head/data/blessing.dart';
import 'package:upon_thy_head/search/search.dart';
import 'package:upon_thy_head/search/search_panel.dart';
import 'package:upon_thy_head/sky/astro.dart';
import 'package:upon_thy_head/strings.dart';
import 'package:upon_thy_head/theme.dart';

import 'support/semantics.dart';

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
  ValueListenable<bool>? leaving,
  VoidCallback? onGone,
  bool still = false,
  Duration settle = const Duration(milliseconds: 250),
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
          disableAnimations: still,
        ),
        child: ValueListenableBuilder<bool>(
          valueListenable: leaving ?? ValueNotifier(false),
          builder: (context, going, _) => SearchPanel(
            palette: Palette.lamplight,
            search: search,
            onOpen: onOpen ?? (_, _) {},
            onClose: onClose ?? () {},
            leaving: going,
            onGone: onGone,
          ),
        ),
      ),
    ),
  );
  await t.pump(settle);
}

final _card = find.byKey(const Key('search-panel'));

/// How much of the panel shows: the card's own fade, and the dimmed sky's.
({double card, double sky}) _shown(WidgetTester t) => (
  card: t.widget<Opacity>(find.ancestor(of: _card, matching: find.byType(Opacity)).first).opacity,
  // the dimmed sky is the panel's first fade
  sky: t
      .widget<FadeTransition>(find.descendant(of: find.byType(SearchPanel), matching: find.byType(FadeTransition)).first)
      .opacity
      .value,
);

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
    double turns() => t.widget<AnimatedRotation>(find.descendant(of: toggle, matching: find.byType(AnimatedRotation))).turns;
    expect(find.descendant(of: toggle, matching: find.text('5')), findsOneWidget);
    expect(find.descendant(of: toggle, matching: find.text(' ▴')), findsOneWidget);
    expect(turns(), 0);
    await t.tap(toggle);
    await t.pumpAndSettle();
    expect(words, findsNothing);
    expect(find.text(_blessing.title), findsOneWidget);
    // the arrow turns to point down
    expect(turns(), .5);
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

  testWidgets('the panel and the dimmed sky fade in together, with the field focused at once', (t) async {
    await _show(t, search: (_) async => [], settle: Duration.zero);
    expect(_shown(t), (card: 0, sky: 0));
    expect(t.widget<CupertinoTextField>(find.byKey(_field)).focusNode!.hasFocus, isTrue);
    await t.pump(const Duration(milliseconds: 60));
    final early = _shown(t);
    expect(early.card, inExclusiveRange(0, 1));
    expect(early.sky, early.card);
    await t.pump(const Duration(milliseconds: 60));
    expect(_shown(t).card, greaterThan(early.card));
    await t.pump(SearchPanel.opening);
    expect(_shown(t), (card: 1, sky: 1));
  });

  testWidgets('closing fades out, takes no touch meanwhile, and only then is gone', (t) async {
    final leaving = ValueNotifier(false);
    addTearDown(leaving.dispose);
    var closed = 0, gone = 0;
    final opened = <Blessing>[];
    await _show(
      t,
      search: (_) async => [_group],
      leaving: leaving,
      onClose: () => closed++,
      onGone: () => gone++,
      onOpen: (b, _) => opened.add(b),
    );
    await t.enterText(find.byKey(_field), 'light');
    await t.pump(const Duration(milliseconds: 130));
    await t.pumpAndSettle();
    final title = t.getCenter(find.text(_blessing.title));
    leaving.value = true;
    await t.pump();
    expect(t.testTextInput.isVisible, isFalse, reason: 'the keyboard goes down with the fade');
    await t.pump(const Duration(milliseconds: 60));
    expect(_shown(t).card, inExclusiveRange(0, 1));
    // taps on the fading panel do nothing
    await t.tapAt(title);
    await t.tap(find.byKey(const Key('search-close')), warnIfMissed: false);
    await t.tapAt(const Offset(200, 560));
    expect(closed, 0);
    expect(opened, isEmpty);
    expect(gone, 0);
    await t.pump(SearchPanel.closing);
    expect(_shown(t).card, 0);
    expect(gone, 1);
  });

  testWidgets('fading out, it says nothing to a screen reader', (t) async {
    final handle = t.ensureSemantics();
    final leaving = ValueNotifier(false);
    addTearDown(leaving.dispose);
    await _show(t, search: (_) async => [_group], leaving: leaving);
    await t.enterText(find.byKey(_field), 'light');
    await t.pump(const Duration(milliseconds: 130));
    await t.pumpAndSettle();
    String said() => semanticsNodes(t).map((n) => n.getSemanticsData().label).join('\n');
    expect(said(), contains(_blessing.title));
    leaving.value = true;
    await t.pump();
    expect(said(), isNot(contains(_blessing.title)));
    expect(said(), isNot(contains(Strings.close)));
    handle.dispose();
  });

  testWidgets('opened again while fading out, it fades back in as a fresh search', (t) async {
    final leaving = ValueNotifier(false);
    addTearDown(leaving.dispose);
    var gone = 0;
    await _show(t, search: (_) async => [_group], leaving: leaving, onGone: () => gone++);
    await t.enterText(find.byKey(_field), 'light');
    await t.pump(const Duration(milliseconds: 130));
    await t.pumpAndSettle();
    leaving.value = true;
    await t.pump();
    await t.pump(const Duration(milliseconds: 80));
    final mid = _shown(t).card;
    leaving.value = false;
    await t.pump();
    // from where the fade had got to, not from nothing
    expect(_shown(t).card, closeTo(mid, .05));
    await t.pumpAndSettle();
    expect(gone, 0);
    expect(_shown(t), (card: 1, sky: 1));
    final field = t.widget<CupertinoTextField>(find.byKey(_field));
    expect(field.controller!.text, isEmpty);
    expect(field.focusNode!.hasFocus, isTrue);
    expect(find.text(_blessing.title), findsNothing);
    expect(find.text(Strings.searchEmpty), findsOneWidget);
  });

  testWidgets('with Reduce Motion it appears and goes at once', (t) async {
    final leaving = ValueNotifier(false);
    addTearDown(leaving.dispose);
    var gone = 0;
    await _show(t, search: (_) async => [_group], leaving: leaving, onGone: () => gone++, still: true, settle: Duration.zero);
    expect(_shown(t), (card: 1, sky: 1));
    await t.enterText(find.byKey(_field), 'light');
    await t.pump(const Duration(milliseconds: 130));
    await t.pump();
    // no cross-fade: the status has gone and the matches are all there at once
    expect(find.text(Strings.searchEmpty), findsNothing);
    expect(find.text('…Keep the light', findRichText: true), findsOneWidget);
    await t.tap(find.byKey(const Key('search-toggle-test')));
    await t.pump();
    expect(find.text('…Keep the light', findRichText: true), findsNothing);
    leaving.value = true;
    await t.pump();
    expect(_shown(t).card, 0);
    await t.pump();
    expect(gone, 1);
  });

  testWidgets('the clear button, the matches and the status fade rather than cut', (t) async {
    final handle = t.ensureSemantics();
    await _show(t, search: (_) async => [_group]);
    Finder clear() => find.byKey(const Key('search-clear'));
    double opacityOf(Finder f) => t.widget<FadeTransition>(find.ancestor(of: f, matching: find.byType(FadeTransition)).first).opacity.value;

    await t.enterText(find.byKey(_field), 'light');
    await t.pump();
    await t.pump(const Duration(milliseconds: 60));
    expect(opacityOf(clear()), inExclusiveRange(0, 1));
    // the first letter: the status fades, keeping its room, until the answer comes
    final height = t.getSize(_card).height;
    // the results grow only downwards: as wide for a short status as for the matches
    double resultsWidth() => t.getSize(find.byType(AnimatedSize)).width;
    final width = resultsWidth();
    expect(width, greaterThan(300));
    expect(opacityOf(find.text(Strings.searchEmpty)), inExclusiveRange(0, 1));
    await t.pump(const Duration(milliseconds: 60));
    expect(t.getSize(_card).height, height);
    await t.pump(const Duration(milliseconds: 40));
    final words = find.text('…Keep the light', findRichText: true);
    expect(opacityOf(words), inExclusiveRange(0, 1));
    expect(t.getSize(_card).height, inExclusiveRange(height, 874));
    expect(resultsWidth(), width);
    await t.pumpAndSettle();
    expect(opacityOf(words), 1);

    // folding a group away: its matches shrink and fade, and are gone for a screen reader at once
    await t.tap(find.byKey(const Key('search-toggle-test')));
    await t.pump();
    expect(semanticsNodes(t).map((n) => n.getSemanticsData().label), isNot(contains(contains('Keep the light'))));
    await t.pump(const Duration(milliseconds: 60));
    expect(words, findsOneWidget);
    final folding = t.widget<Opacity>(find.ancestor(of: words, matching: find.byType(Opacity)).first).opacity;
    expect(folding, inExclusiveRange(0, 1));
    await t.pumpAndSettle();
    expect(words, findsNothing);

    // cleared: the button fades out and is gone for a screen reader at once
    await t.tap(clear());
    await t.pump();
    expect(pressable(t), isNot(contains(Strings.clearSearch)));
    await t.pump(const Duration(milliseconds: 60));
    expect(opacityOf(clear()), inExclusiveRange(0, 1));
    await t.pumpAndSettle();
    expect(clear(), findsNothing);
    handle.dispose();
  });
}
