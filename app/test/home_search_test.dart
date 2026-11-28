import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:upon_thy_head/data/blessing.dart';
import 'package:upon_thy_head/home/home_screen.dart';
import 'package:upon_thy_head/lock/lock.dart';
import 'package:upon_thy_head/people/person.dart';
import 'package:upon_thy_head/search/search_panel.dart';
import 'package:upon_thy_head/sky/astro.dart';
import 'package:upon_thy_head/strings.dart';

import 'home_harness.dart';
import 'support/semantics.dart';

const _ownTitle = 'Morning record';
const _otherTitle = 'Winter record';
const _familyTitle = 'Record for Emma';
const _passingTitle = 'Record for a friend';
const _firstMatch = 'Carry a lantern wherever you go.';
const _deepMatch = 'The lantern guides you back.';
const _familyMatch = 'Follow the compass toward home.';
const _passingMatch = 'The horizon stretches ahead.';

const _field = Key('search-field');
final _panel = find.byKey(const Key('search-panel'));

Future<void> seedSearchBlessings(Home h) async {
  final filler = List.filled(120, 'There is time to rest and find peace.').join(' ');
  Blessing blessing(
    String id,
    String title,
    String words,
    int day, {
    String personId = '',
    String recipient = '',
    Ownership ownership = Ownership.forMe,
    bool draft = false,
  }) => Blessing(
    id: id,
    title: title,
    from: '',
    utc: DateTime.utc(2025, 6, day),
    utcOffset: Duration.zero,
    place: const Place(40, -111),
    rawText: words,
    personId: personId,
    recipient: recipient,
    ownership: ownership,
    draft: draft,
  );

  await h.store.addPerson(Person(id: 'emma', name: 'Emma'));
  await h.store.create(blessing('multi', _ownTitle, '$_firstMatch\n\n$filler\n\n$_deepMatch', 1));
  await h.store.create(blessing('single', _otherTitle, 'The lantern stayed lit.', 2));
  await h.store.create(blessing('family', _familyTitle, '$filler\n\n$_familyMatch', 3, personId: 'emma', draft: true));
  await h.store.create(
    blessing('passing', _passingTitle, _passingMatch, 4, recipient: 'Alma', ownership: Ownership.passingOn),
  );
}

Future<void> _search(WidgetTester t, String query) async {
  await tap(t, 'search');
  expect(t.widget<CupertinoTextField>(find.byKey(_field)).focusNode!.hasFocus, isTrue);
  await t.enterText(find.byKey(_field), query);
  await settle(t);
}

Finder _snippet(String words) => find.descendant(of: _panel, matching: find.text(words, findRichText: true));

double _scrollOffset(WidgetTester t) => t
    .state<ScrollableState>(
      find.descendant(of: find.byKey(const Key('read-scroll')), matching: find.byType(Scrollable)),
    )
    .position
    .pixels;

void _onReadPage(WidgetTester t, String title, {String? paragraph}) {
  final readTitle = find.byKey(const Key('read-title'));
  expect(t.widget<Text>(readTitle).data, title);
  if (paragraph == null) {
    expect(_scrollOffset(t), 0);
    expect(readTitle.hitTestable(), findsOneWidget);
  } else {
    expect(_scrollOffset(t), greaterThan(0));
    final match = find.descendant(of: find.byKey(const Key('read-scroll')), matching: find.text(paragraph));
    expect(match.hitTestable(), findsOneWidget);
    expect(t.getTopLeft(match).dy, greaterThan(104));
  }
  expect(_panel, findsNothing);
}

void main() {
  testWidgets('search is available from an empty sky', (t) async {
    final h = homeFolder(t);
    await pumpHome(t, h);
    await tap(t, 'search');
    expect(find.text(Strings.searchEmpty), findsOneWidget);
    await t.enterText(find.byKey(_field), 'lantern');
    await settle(t);
    expect(find.text(Strings.searchNoMatches), findsOneWidget);
  });

  testWidgets('groups SQLite matches and opens words or the top on the correct ring', (t) async {
    final h = homeFolder(t);
    await t.runAsync(() => seedSearchBlessings(h));
    await pumpHome(t, h);
    await _search(t, 'lantern');
    expect(find.descendant(of: _panel, matching: find.text(_ownTitle)), findsOneWidget);
    expect(find.descendant(of: _panel, matching: find.text(_otherTitle)), findsOneWidget);
    expect(_snippet(_firstMatch), findsOneWidget);
    expect(_snippet(_deepMatch), findsOneWidget);
    await tap(t, 'search-toggle-multi');
    expect(_snippet(_firstMatch), findsNothing);
    expect(_snippet(_deepMatch), findsNothing);
    expect(find.byKey(const Key('search-group-multi')), findsOneWidget);
    await tap(t, 'search-toggle-multi');
    await t.tap(_snippet(_deepMatch));
    await settle(t);
    _onReadPage(t, _ownTitle, paragraph: _deepMatch);
    await tap(t, 'read-back');
    expect(_panel, findsNothing);

    await _search(t, 'lantern');
    await tap(t, 'search-group-multi');
    _onReadPage(t, _ownTitle);
    await tap(t, 'read-back');

    await _search(t, 'compass');
    expect(
      find.descendant(of: _panel, matching: find.textContaining('Emma · ${Strings.notReviewedNote}')),
      findsOneWidget,
    );
    await t.tap(_snippet(_familyMatch));
    await settle(t);
    _onReadPage(t, _familyTitle, paragraph: _familyMatch);
    await tap(t, 'read-back');
    expect(find.text(Strings.forPerson('Emma')), findsOneWidget);

    await _search(t, 'compass');
    await tap(t, 'search-group-family');
    _onReadPage(t, _familyTitle);
    await tap(t, 'read-back');
    expect(find.text(Strings.forPerson('Emma')), findsOneWidget);
  });

  testWidgets('passed-along matches open from the sky and delete back to it', (t) async {
    final h = homeFolder(t);
    await t.runAsync(() => seedSearchBlessings(h));
    await pumpHome(t, h);
    await _search(t, 'horizon');
    expect(
      find.descendant(of: _panel, matching: find.textContaining('${Strings.forName('Alma')} · ${Strings.toPassAlong}')),
      findsOneWidget,
    );
    await tap(t, 'search-group-passing');
    _onReadPage(t, _passingTitle);
    await tap(t, 'read-back');
    expect(find.byKey(const Key('head-buttons')).hitTestable(), findsOneWidget);

    await _search(t, 'horizon');
    await tap(t, 'search-group-passing');
    await t.ensureVisible(find.byKey(const Key('read-delete')));
    await settle(t);
    await tap(t, 'read-delete');
    await tap(t, 'delete-confirm');
    expect(await t.runAsync(() => h.store.get('passing')), isNull);
    expect(find.byKey(const Key('head-buttons')).hitTestable(), findsOneWidget);
    expect(find.byKey(_field), findsNothing);
  });

  testWidgets('Back dismisses search and a lock clears results from widgets and semantics', (t) async {
    final h = homeFolder(t);
    await t.runAsync(() => seedSearchBlessings(h));
    await pumpHome(t, h);
    final home = t.widget<HomeScreen>(find.byType(HomeScreen));
    final lock = home.lock!;
    (lock.api as NoLockApi).methodIs = LockMethod.faceId;
    await lock.recheck();
    final dynamic state = t.state(find.byType(HomeScreen));
    await _search(t, 'lantern');
    expect(state.debugSystemBack(), isTrue);
    await settle(t);
    expect(_panel, findsNothing);
    expect(state.debugSystemBack(), isFalse);

    await _search(t, 'lantern');
    expect(_snippet(_deepMatch), findsOneWidget);
    expect(nodeLabelled(t, _deepMatch).getSemanticsData().label, _deepMatch);
    lock.lock();
    await settle(t);
    expect(lock.locked, isTrue);
    expect(find.byKey(_field, skipOffstage: false), findsNothing);
    final accessible = semanticsNodes(t)
        .map((n) {
          final data = n.getSemanticsData();
          return '${data.label}\n${data.value}\n${data.hint}';
        })
        .join('\n');
    for (final private in [_ownTitle, _otherTitle, _familyTitle, _passingTitle, _firstMatch, _deepMatch, 'lantern']) {
      expect(find.textContaining(private, findRichText: true, skipOffstage: false), findsNothing);
      expect(accessible, isNot(contains(private)));
    }

    expect(await lock.unlock(), isTrue);
    await settle(t);
    expect(_panel, findsNothing);
    await tap(t, 'search');
    expect(t.widget<CupertinoTextField>(find.byKey(_field)).controller!.text, isEmpty);
    expect(_snippet(_deepMatch), findsNothing);
  });

  testWidgets('an edit to a passed-along draft opened from search is the one kept', (t) async {
    final h = homeFolder(t);
    await t.runAsync(() async {
      await seedSearchBlessings(h);
      await h.store.create(
        Blessing(
          id: 'pdraft',
          title: 'Old title',
          from: '',
          utc: DateTime.utc(2025, 5, 1),
          utcOffset: Duration.zero,
          place: const Place(40, -111),
          rawText: 'Safe in the harbor.',
          ownership: Ownership.passingOn,
          recipient: 'Alma',
          draft: true,
        ),
      );
    });
    await pumpHome(t, h);
    await _search(t, 'harbor');
    await tap(t, 'search-group-pdraft');
    await tap(t, 'read-review');
    await t.enterText(find.byKey(const Key('review-title')), 'New title');
    await settle(t);
    await tap(t, 'review-done');
    if (find.byKey(const Key('read-back')).hitTestable().evaluate().isNotEmpty) await tap(t, 'read-back');
    expect((await t.runAsync(() => h.store.get('pdraft')))!.title, 'New title');
    // the oldest draft left, reviewed and finished, never writes the old copy back
    while (find.byKey(const Key('to-review')).hitTestable().evaluate().isNotEmpty) {
      await tap(t, 'to-review');
      expect(t.widget<CupertinoTextField>(find.byKey(const Key('review-title'))).controller!.text, isNot('Old title'));
      await tap(t, 'review-done');
      if (find.byKey(const Key('read-back')).hitTestable().evaluate().isNotEmpty) await tap(t, 'read-back');
    }
    expect((await t.runAsync(() => h.store.get('pdraft')))!.title, 'New title');
  });

  testWidgets('a match opens one visit at its paragraph; back from Edit starts at the top', (t) async {
    final h = homeFolder(t);
    await t.runAsync(() => seedSearchBlessings(h));
    await pumpHome(t, h);
    await _search(t, 'lantern');
    await t.tap(_snippet(_deepMatch));
    await settle(t);
    _onReadPage(t, _ownTitle, paragraph: _deepMatch);
    await tap(t, 'read-edit');
    await tap(t, 'review-back');
    expect(find.byKey(const Key('read-title')), findsOneWidget);
    expect(_scrollOffset(t), 0);
  });

  testWidgets('search stays in the head in the list, and opens over the sky from it', (t) async {
    final h = homeFolder(t);
    await t.runAsync(() => seedSearchBlessings(h));
    await pumpHome(t, h);
    final before = t.getCenter(find.byKey(const Key('list')));
    await tap(t, 'list');
    // the toggle has not moved under the finger
    expect(t.getCenter(find.byKey(const Key('list'))), before);
    await tap(t, 'search');
    expect(_panel, findsOneWidget);
    expect(find.byKey(const Key('list')), findsOneWidget);
  });

  testWidgets('a title match is marked in the head, not repeated; a tag says it is one', (t) async {
    final h = homeFolder(t);
    await t.runAsync(() async {
      await seedSearchBlessings(h);
      final b = (await h.store.get('single'))!;
      await h.store.update(b..tags = ['Winterlight']);
    });
    await pumpHome(t, h);
    await _search(t, 'winter');
    expect(find.descendant(of: _panel, matching: find.text(_otherTitle, findRichText: true)), findsOneWidget);
    expect(find.descendant(of: _panel, matching: find.text(Strings.tags)), findsOneWidget);
    expect(find.descendant(of: _panel, matching: find.text('Winterlight', findRichText: true)), findsOneWidget);
  });

  testWidgets('results stay on screen while the next answer is worked out', (t) async {
    final h = homeFolder(t);
    await t.runAsync(() => seedSearchBlessings(h));
    await pumpHome(t, h);
    await _search(t, 'lantern');
    expect(_snippet(_deepMatch), findsOneWidget);
    await t.enterText(find.byKey(_field), 'lanter');
    await t.pump(const Duration(milliseconds: 16));
    expect(_snippet(_deepMatch), findsOneWidget);
    await settle(t);
    expect(_snippet(_deepMatch), findsOneWidget);
  });

  testWidgets('every match in a long title is marked in the head, and the count is of those beneath', (t) async {
    final h = homeFolder(t);
    const title = 'Lantern at the start of a very long title that keeps going on and on past any window, and a lantern';
    await t.runAsync(() async {
      await seedSearchBlessings(h);
      final b = (await h.store.get('multi'))!;
      await h.store.update(b..title = title);
    });
    await pumpHome(t, h);
    await _search(t, 'lantern');
    final head = find.descendant(of: find.byKey(const Key('search-group-multi')), matching: find.byType(RichText));
    final spans = <InlineSpan>[];
    for (final e in head.evaluate()) {
      final text = (e.widget as RichText).text;
      if (text.toPlainText() != title) continue;
      text.visitChildren((span) {
        spans.add(span);
        return true;
      });
    }
    final marked = [for (final s in spans) if (s is TextSpan && s.style?.color != null && (s.text ?? '').isNotEmpty) s.text];
    expect(marked, ['Lantern', 'lantern']);
    // two matches in the words beneath (the title's are in the head)
    expect(find.descendant(of: find.byKey(const ValueKey('search-toggle-multi')), matching: find.textContaining('2')), findsOneWidget);
  });

  double cardShown(WidgetTester t) => t.widget<Opacity>(find.ancestor(of: _panel, matching: find.byType(Opacity)).first).opacity;

  testWidgets('search fades in from its button, and fades out before it goes', (t) async {
    final h = homeFolder(t);
    await t.runAsync(() => seedSearchBlessings(h));
    await pumpHome(t, h);
    await t.tap(find.byKey(const Key('search')));
    await t.pump();
    await t.pump(const Duration(milliseconds: 80));
    expect(cardShown(t), inExclusiveRange(0, 1));
    // the keyboard comes up with the fade, not after it
    expect(t.widget<CupertinoTextField>(find.byKey(_field)).focusNode!.hasFocus, isTrue);
    await t.pump(SearchPanel.opening);
    expect(cardShown(t), 1);
    await t.enterText(find.byKey(_field), 'lantern');
    await settle(t);
    final row = t.getCenter(_snippet(_deepMatch));

    await t.tap(find.byKey(const Key('search-close')));
    await t.pump();
    await t.pump(const Duration(milliseconds: 60));
    expect(_panel, findsOneWidget);
    expect(cardShown(t), inExclusiveRange(0, 1));
    // a tap on a match as it fades opens nothing
    await t.tapAt(row);
    await t.pump(SearchPanel.closing);
    expect(_panel, findsNothing);
    await settle(t);
    expect(find.byKey(const Key('read-title')).hitTestable(), findsNothing);
    expect(find.byKey(const Key('head-buttons')).hitTestable(), findsOneWidget);
  });

  testWidgets('a match opened fades the panel out over its page', (t) async {
    final h = homeFolder(t);
    await t.runAsync(() => seedSearchBlessings(h));
    await pumpHome(t, h);
    await _search(t, 'lantern');
    await t.tap(_snippet(_deepMatch));
    // the store's read, then the panel starts to go
    for (var i = 0; i < 20 && !t.widget<SearchPanel>(find.byType(SearchPanel)).leaving; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
      await t.pump();
    }
    await t.pump(const Duration(milliseconds: 60));
    expect(_panel, findsOneWidget);
    expect(cardShown(t), inExclusiveRange(0, 1));
    await settle(t);
    _onReadPage(t, _ownTitle, paragraph: _deepMatch);
  });

  testWidgets('a lock removes search at once, with no fade', (t) async {
    final h = homeFolder(t);
    await t.runAsync(() => seedSearchBlessings(h));
    await pumpHome(t, h);
    final lock = t.widget<HomeScreen>(find.byType(HomeScreen)).lock!;
    (lock.api as NoLockApi).methodIs = LockMethod.faceId;
    await lock.recheck();
    await _search(t, 'lantern');
    lock.lock();
    await t.pump();
    expect(lock.locked, isTrue);
    expect(_panel, findsNothing);
    expect(find.textContaining('lantern', findRichText: true, skipOffstage: false), findsNothing);

    // nor in the middle of a fade out
    expect(await lock.unlock(), isTrue);
    await settle(t);
    await _search(t, 'lantern');
    await t.tap(find.byKey(const Key('search-close')));
    await t.pump();
    await t.pump(const Duration(milliseconds: 40));
    expect(_panel, findsOneWidget);
    lock.lock();
    await t.pump();
    expect(_panel, findsNothing);
    expect(find.textContaining('lantern', findRichText: true, skipOffstage: false), findsNothing);
  });

  testWidgets('search opened again as it fades out comes back fresh', (t) async {
    final h = homeFolder(t);
    await t.runAsync(() => seedSearchBlessings(h));
    await pumpHome(t, h);
    await _search(t, 'lantern');
    await t.tap(find.byKey(const Key('search-close')));
    await t.pump();
    await t.pump(const Duration(milliseconds: 60));
    // the head is back under the fading panel, so search can be tapped again
    await t.tap(find.byKey(const Key('search')));
    await settle(t);
    expect(_panel, findsOneWidget);
    expect(cardShown(t), 1);
    final field = t.widget<CupertinoTextField>(find.byKey(_field));
    expect(field.controller!.text, isEmpty);
    expect(field.focusNode!.hasFocus, isTrue);
    expect(_snippet(_deepMatch), findsNothing);
    await t.tap(find.byKey(const Key('search-close')));
    await settle(t);
    expect(_panel, findsNothing);
  });
}
