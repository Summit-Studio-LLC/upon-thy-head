// A blessing passed along and then sent: the question after it says what deleting this copy leaves
// behind. Sent only as a file there is no link to keep working, so it speaks of the file (ES-5),
// whatever the page's count of live links says, or if it cannot count them.
//
//   flutter test test/sent_note_test.dart

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart' as m;
import 'package:flutter_test/flutter_test.dart';
import 'package:upon_thy_head/data/blessing.dart';
import 'package:upon_thy_head/data/sent_link.dart';
import 'package:upon_thy_head/data/store.dart';
import 'package:upon_thy_head/read/read_screen.dart';
import 'package:upon_thy_head/share/link_crypto.dart';
import 'package:upon_thy_head/share/links.dart';
import 'package:upon_thy_head/sky/placement.dart';
import 'package:upon_thy_head/strings.dart';
import 'package:upon_thy_head/theme.dart';

import 'links_test.dart' show FakeService;
import 'screen_reader_test.dart' show FakeShare, surgery;
import 'support/node_crypto.dart';

/// The system's share sheet, finishing whatever it is given.
class SendingShare extends FakeShare {
  @override
  Future<bool> file(String fileName, Uint8List bytes, String title) async {
    did.add('file');
    return true;
  }

  @override
  Future<bool> link(String url, String title) async {
    did.add('link');
    return true;
  }
}

/// Links that are made at once, without the service.
class MadeLinks extends Links {
  MadeLinks(SqliteBlessingStore store) : super(store: store, crypto: NodeLinkCrypto(), secrets: MemorySecrets(), service: FakeService());

  @override
  Future<MakeResult> make(Blessing b) async => Made(
        url: 'https://uponthyhead.app/b/${'A' * 22}#${'k' * 43}',
        link: SentLink(id: 'A' * 22, blessingId: b.id, title: b.title, sent: DateTime.utc(2026, 11, 25), expires: DateTime.utc(2026, 12, 25)),
      );
}

void main() {
  late Directory dir;
  late SqliteBlessingStore store;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('sent_note');
    store = SqliteBlessingStore.open('${dir.path}/blessings.sqlite');
  });
  tearDown(() async {
    Strings.use(UiLanguage.english);
    await store.close();
    dir.deleteSync(recursive: true);
  });

  // [link]: sent as a link (the service makes one); otherwise there is no service and the file is sent.
  // [lookup]: what the page's live-link count says: a number, or it throws. It must not decide the note.
  for (final lang in UiLanguage.values) {
    for (final (link, lookup) in [(false, 0), (false, 1), (false, -1), (true, -1), (true, 0)]) {
      testWidgets('${lang.name}: sent as ${link ? 'a link' : 'a file'}, live links ${lookup < 0 ? 'unknown' : lookup}: the note says what is left', (t) async {
        Strings.use(lang);
        final share = SendingShare();
        final b = surgery()
          ..draft = false
          ..ownership = Ownership.passingOn;
        await t.pumpWidget(CupertinoApp(
          localizationsDelegates: const [m.DefaultMaterialLocalizations.delegate, DefaultCupertinoLocalizations.delegate, DefaultWidgetsLocalizations.delegate],
          home: ColoredBox(
            color: Palette.lamplight.ground,
            child: ReadLayer(
              palette: Palette.lamplight,
              blessing: b,
              placement: const OverheadPlacement(),
              on: true,
              onBack: () {},
              onReview: () {},
              onDelete: () async => false,
              share: share,
              links: link ? MadeLinks(store) : null,
              liveLinks: (_) async => lookup < 0 ? throw StateError('no store') : lookup,
            ),
          ),
        ));
        await t.pump(const Duration(seconds: 1));
        await t.tap(find.byKey(const Key('read-share')));
        await t.pumpAndSettle();
        await t.tap(find.byKey(const Key('share-send')));
        await t.pumpAndSettle();
        if (link) {
          // the making step is shown for half a second at least
          await t.pump(const Duration(milliseconds: 600));
          await t.pumpAndSettle();
          await t.ensureVisible(find.byKey(const Key('share-send-link')));
          await t.tap(find.byKey(const Key('share-send-link')));
        } else {
          // no link service: Send this blessing offers the file
          await t.tap(find.byKey(const Key('share-file')));
        }
        await t.pumpAndSettle();
        expect(share.did, [link ? 'link' : 'file']);
        final note = t.widget<Text>(find.byKey(const Key('sent-note')));
        final file = lang == UiLanguage.english
            ? 'Deleting this copy does not remove the shared file.'
            : 'Eliminar esta copia no borra el archivo compartido.';
        final linkNote = lang == UiLanguage.english ? 'Its link keeps working until it stops.' : 'Su enlace sigue funcionando hasta que se detenga.';
        expect(note.data, link ? linkNote : file);
        expect(t.getRect(find.byKey(const Key('sent-sheet'))).top, lessThan(t.view.physicalSize.height / t.view.devicePixelRatio), reason: 'the question is up');
      });
    }
  }
}
