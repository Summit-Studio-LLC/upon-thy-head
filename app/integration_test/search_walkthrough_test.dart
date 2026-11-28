// Search on the sky, slowly, for a person to watch: the film made by tool/search_walkthrough.sh
// (../design/sim/search/<platform>/search-walkthrough.mp4). The icon; the field; "heal" typed letter
// by letter; a group collapsed and opened; a match read at its paragraph; back; "salud" finding
// English blessings through the word list; Close; opened again, and the lock. Search is closed and
// opened again near the start too, with time between, so its fades can be watched frame by frame. Its checks are search_shot_test.dart's;
// this one only paces the same steps for the eye. `REC start` and `REC stop` lines tell the script
// when to film.

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:upon_thy_head/main.dart';
import 'package:upon_thy_head/strings.dart';

import 'support.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('search: a walkthrough to watch', (tester) async {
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

    Future<void> type(String word) async {
      for (var i = 1; i <= word.length; i++) {
        await tester.enterText(find.byKey(const Key('search-field')), word.substring(0, i));
        await wait(650);
      }
    }

    bool keyed(Widget w, String start) => w.key is ValueKey<String> && (w.key as ValueKey<String>).value.startsWith(start);

    Strings.use(UiLanguage.english);
    final store = await freshSeededStore();
    final lock = unlockedLock();
    await tester.pumpWidget(UponThyHeadApp(store: store, stats: false, demo: false, lock: lock));
    await until(find.byKey(const Key('sky')));
    await wait(2500);
    debugPrint('REC start');
    await wait(2500);

    // 1–2: the icon, then the field; closed and opened again, to watch both fades
    await tester.tap(find.byKey(const Key('search')));
    await wait(1800);
    await tester.tap(find.byKey(const Key('search-close')));
    await wait(1500);
    await tester.tap(find.byKey(const Key('search')));
    await wait(1500);

    // 3: "heal", a letter at a time
    await type('heal');
    await wait(2500);

    // 4: the group with several matches, collapsed and opened again
    final toggle = find.byWidgetPredicate((w) => keyed(w, 'search-toggle-'));
    await until(toggle);
    await tester.tap(toggle.first);
    await wait(2000);
    await tester.tap(toggle.first);
    await wait(2000);

    // 5: a match in the words: its reading page, at that paragraph
    await tester.tap(find.descendant(of: find.byKey(const Key('search-panel')), matching: find.textContaining('heals', findRichText: true)).last);
    await until(find.byKey(const Key('read-title')));
    await wait(3500);

    // 6: back, search again, cleared, and "salud"
    await tester.tap(find.byKey(const Key('read-back')));
    await wait(2000);
    await tester.tap(find.byKey(const Key('search')));
    await wait(1200);
    await type('heal');
    await wait(800);
    await tester.tap(find.byKey(const Key('search-clear')));
    await wait(1200);
    await type('salud');
    await wait(3500);

    // 7: Close
    await tester.tap(find.byKey(const Key('search-close')));
    await wait(2000);

    // 8: opened again, and the lock (on where the device has a passcode): search goes at once, no fade
    await tester.tap(find.byKey(const Key('search')));
    await wait(1500);
    expect(lock.active, isTrue, reason: 'the device needs a passcode for the app lock');
    lock.lock();
    await wait(3500);
    debugPrint('REC stop');
    await wait(1500);
  });
}
