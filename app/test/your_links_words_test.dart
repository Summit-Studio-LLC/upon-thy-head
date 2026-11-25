// Your links in the phone's language: a whole ring's link is named in the language shown now,
// whichever it was made in (older rows hold the label as written then), and stopping one says
// what a ring's link held (ES-6, ES-12).
//
//   flutter test test/your_links_words_test.dart

import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:upon_thy_head/data/sent_link.dart';
import 'package:upon_thy_head/data/store.dart';
import 'package:upon_thy_head/share/link_crypto.dart';
import 'package:upon_thy_head/share/links.dart';
import 'package:upon_thy_head/share/your_links.dart';
import 'package:upon_thy_head/strings.dart';
import 'package:upon_thy_head/theme.dart';

import 'links_test.dart' show FakeService;
import 'support/node_crypto.dart';

void main() {
  late Directory dir;
  late SqliteBlessingStore store;
  late Links links;
  final now = DateTime.utc(2026, 11, 16, 10);

  setUp(() {
    dir = Directory.systemTemp.createTempSync('your_links');
    store = SqliteBlessingStore.open('${dir.path}/blessings.sqlite');
    links = Links(store: store, crypto: NodeLinkCrypto(), secrets: MemorySecrets(), service: FakeService(), now: () => now);
  });
  tearDown(() async {
    Strings.use(UiLanguage.english);
    await store.close();
    dir.deleteSync(recursive: true);
  });

  SentLink row(String id, String blessingId, String title) =>
      SentLink(id: id, blessingId: blessingId, title: title, sent: now.subtract(const Duration(days: 1)), expires: now.add(const Duration(days: 29)));

  Future<void> show(WidgetTester t) async {
    await t.pumpWidget(CupertinoApp(home: YourLinksLayer(palette: Palette.lamplight, on: true, links: links, onBack: () {}, now: () => now)));
    await t.runAsync(() => t.state<YourLinksLayerState>(find.byType(YourLinksLayer)).reload());
    await t.pump();
  }

  for (final lang in UiLanguage.values) {
    testWidgets('${lang.name}: ring links named in the language shown, whatever they were made in', (t) async {
      final en = Strings.wordsFor(UiLanguage.english), es = Strings.wordsFor(UiLanguage.spanish);
      await t.runAsync(() async {
        await store.addLink(row('L1', ringLinkId('p1'), en.ringOf('Emma')));
        await store.addLink(row('L2', ringLinkId('p2'), es.ringOf('Ana')));
        // a single blessing's link keeps its own title, even one that reads like a ring's
        await store.addLink(row('L3', 'b3', 'El anillo de Rosa'));
        // a ring label in neither form is shown as kept
        await store.addLink(row('L4', ringLinkId('p4'), 'Grandpa'));
      });
      Strings.use(lang);
      await show(t);
      expect(find.text(Strings.ringOf('Emma')), findsOneWidget);
      expect(find.text(Strings.ringOf('Ana')), findsOneWidget);
      final other = lang == UiLanguage.english ? es : en;
      expect(find.text(other.ringOf('Emma')), findsNothing);
      expect(find.text(other.ringOf('Ana')), findsNothing);
      expect(find.text('El anillo de Rosa'), findsOneWidget, reason: 'a single blessing titled so keeps its title');
      expect(find.text(en.ringOf('Rosa')), findsNothing);
      expect(find.text('Grandpa'), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('${lang.name}: stopping a ring link says blessings were saved from it; a single one says the blessing', (t) async {
      await t.runAsync(() async {
        await store.addLink(row('R1', ringLinkId('p1'), Strings.wordsFor(UiLanguage.english).ringOf('Emma')));
        await store.addLink(row('B1', 'b1', 'Comfort before surgery'));
      });
      Strings.use(lang);
      // what a ring's link held: blessings, plural, saved from it
      final ring = lang == UiLanguage.english
          ? 'Anyone who saved blessings from this link still has them.'
          : 'Quien ya guardó bendiciones de este enlace las conserva.';
      final one = lang == UiLanguage.english ? 'Anyone who kept the blessing still has it.' : 'Quien ya guardó la bendición la conserva.';
      Finder inSheet(String s) => find.descendant(of: find.byKey(const Key('stop-sheet')), matching: find.textContaining(s));
      await show(t);

      await t.tap(find.byKey(const Key('link-stop-R1')));
      await t.pumpAndSettle();
      expect(inSheet(ring), findsOneWidget);
      expect(inSheet(one), findsNothing);
      await t.tap(find.byKey(const Key('stop-cancel')));
      await t.pumpAndSettle();

      await t.tap(find.byKey(const Key('link-stop-B1')));
      await t.pumpAndSettle();
      expect(inSheet(one), findsOneWidget);
      expect(inSheet(ring), findsNothing);
    });
  }
}
