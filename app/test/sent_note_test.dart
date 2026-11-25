// A blessing passed along and then sent: the question after it says what deleting this copy leaves
// behind. Sent only as a file there is no link to keep working, so it speaks of the file (ES-5).
//
//   flutter test test/sent_note_test.dart

import 'dart:typed_data';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart' as m;
import 'package:flutter_test/flutter_test.dart';
import 'package:upon_thy_head/data/blessing.dart';
import 'package:upon_thy_head/read/read_screen.dart';
import 'package:upon_thy_head/sky/placement.dart';
import 'package:upon_thy_head/strings.dart';
import 'package:upon_thy_head/theme.dart';

import 'screen_reader_test.dart' show FakeShare, surgery;

/// The system's share sheet, finishing whatever it is given.
class SendingShare extends FakeShare {
  @override
  Future<bool> file(String fileName, Uint8List bytes, String title) async {
    did.add('file');
    return true;
  }
}

void main() {
  tearDown(() => Strings.use(UiLanguage.english));

  for (final lang in UiLanguage.values) {
    for (final live in [0, 1]) {
      testWidgets('${lang.name}: sent as a file with ${live == 0 ? 'no link' : 'a live link'}: the note says what is left', (t) async {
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
              liveLinks: (_) async => live,
            ),
          ),
        ));
        await t.pump(const Duration(seconds: 1));
        await t.tap(find.byKey(const Key('read-share')));
        await t.pumpAndSettle();
        // no link service: Send this blessing offers the file
        await t.tap(find.byKey(const Key('share-send')));
        await t.pumpAndSettle();
        await t.tap(find.byKey(const Key('share-file')));
        await t.pumpAndSettle();
        expect(share.did, ['file']);
        final note = t.widget<Text>(find.descendant(of: find.byKey(const Key('sent-sheet')), matching: find.byKey(const Key('sent-note')), matchRoot: true).first);
        final file = lang == UiLanguage.english
            ? 'Deleting this copy does not remove the shared file.'
            : 'Eliminar esta copia no borra el archivo compartido.';
        final link = lang == UiLanguage.english ? 'Its link keeps working until it stops.' : 'Su enlace sigue funcionando hasta que se detenga.';
        expect(note.data, live == 0 ? file : link);
        expect(t.getRect(find.byKey(const Key('sent-sheet'))).top, lessThan(t.view.physicalSize.height / t.view.devicePixelRatio), reason: 'the question is up');
      });
    }
  }
}
