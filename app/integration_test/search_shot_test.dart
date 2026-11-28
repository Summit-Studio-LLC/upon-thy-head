// Search on the sky, one quick look on a simulator or emulator: the icon, the field focused, matches
// for "heal" grouped by blessing, one group collapsed, a match opened on its reading page, and the
// app locked with search open (nothing of any blessing left on screen). Run by tool/search_shot.sh,
// which takes the device's own screenshots into ../design/sim/search/.

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:upon_thy_head/main.dart';
import 'package:upon_thy_head/strings.dart';

import 'support.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('search: open, type, collapse, read at a match, lock', (tester) async {
    Future<void> wait(int ms) async {
      final end = DateTime.now().add(Duration(milliseconds: ms));
      while (DateTime.now().isBefore(end)) {
        await tester.pump(const Duration(milliseconds: 16));
      }
    }

    Future<void> until(Finder f, {int seconds = 30}) async {
      for (var i = 0; i < seconds * 20 && f.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(f, findsWidgets);
    }

    Future<void> shot(String name) async {
      await wait(900);
      debugPrint('SIMSHOT $name');
      await wait(1500);
    }

    Strings.use(UiLanguage.english);
    final store = await freshSeededStore();
    final titles = [for (final b in await store.list()) b.title];
    final lock = unlockedLock();
    await tester.pumpWidget(UponThyHeadApp(store: store, stats: false, demo: false, lock: lock));
    await until(find.byKey(const Key('sky')));
    await wait(2500);
    await shot('01-sky-with-search');

    await tester.tap(find.byKey(const Key('search')));
    await wait(900);
    await shot('02-search-open');
    await tester.enterText(find.byKey(const Key('search-field')), 'heal');
    await until(find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key as ValueKey<String>).value.startsWith('search-group-')));
    await wait(600);
    await shot('03-heal-grouped');

    // collapse the first group that has a collapse control
    final toggle = find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key as ValueKey<String>).value.startsWith('search-toggle-'));
    final hasToggle = toggle.evaluate().isNotEmpty;
    debugPrint('SEARCHSHOT groups with a toggle: ${toggle.evaluate().length}');
    if (hasToggle) {
      await tester.tap(toggle.first);
      await wait(600);
      await shot('04-group-collapsed');
      await tester.tap(toggle.first);
      await wait(600);
    }

    // a match in the words: the reading page, at that paragraph
    final match = find.descendant(of: find.byKey(const Key('search-panel')), matching: find.textContaining('heals', findRichText: true));
    await tester.tap(match.last);
    await until(find.byKey(const Key('read-title')));
    await wait(1200);
    await shot('05-read-at-match');
    await tester.tap(find.byKey(const Key('read-back')));
    await wait(1500);

    // the system's Back (Android's button and gesture) closes search before anything else
    await tester.tap(find.byKey(const Key('search')));
    await wait(600);
    expect(find.byKey(const Key('search-panel')), findsOneWidget);
    await tester.binding.handlePopRoute();
    await wait(800);
    expect(find.byKey(const Key('search-panel')), findsNothing);
    expect(find.byKey(const Key('sky')), findsOneWidget);
    debugPrint('SEARCHSHOT back closed search');

    // search open with results, then the app locks
    await tester.tap(find.byKey(const Key('search')));
    await wait(600);
    await tester.enterText(find.byKey(const Key('search-field')), 'peace');
    await wait(1200);
    await shot('06-peace-before-lock');
    // the lock is on only where the phone has a passcode (the scripts give the device one)
    debugPrint('SEARCHSHOT lock active: ${lock.active}');
    expect(lock.active, isTrue, reason: 'the device needs a passcode for the app lock');
    lock.lock();
    // gone in the very next frame: a lock never waits for search's fade
    await tester.pump();
    expect(find.byKey(const Key('search-panel')), findsNothing);
    await wait(1500);
    expect(lock.locked, isTrue);
    await shot('07-locked-with-search-was-open');
    expect(find.byKey(const Key('search-panel')), findsNothing);
    expect(find.byKey(const Key('search-field')), findsNothing);
    for (final t in titles) {
      expect(find.textContaining(t, findRichText: true), findsNothing, reason: 'a title showed while locked');
    }
    expect(find.textContaining('peace', findRichText: true), findsNothing);
    expect(find.textContaining('heals', findRichText: true), findsNothing);
    final handle = tester.ensureSemantics();
    for (final t in titles) {
      expect(find.bySemanticsLabel(RegExp(RegExp.escape(t))), findsNothing, reason: 'a title reached the screen reader while locked');
    }
    handle.dispose();
    debugPrint('SEARCHSHOT locked: nothing of a blessing in the widget or semantics tree (${titles.length} titles checked)');
  });
}
