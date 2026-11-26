// A link finished after the sheet was closed and opened again must not be sent as the blessing
// (or the person) now on screen, and a file the phone could not hand over must say so.
//
//   flutter test test/share_race_test.dart

import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart' as m;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:upon_thy_head/data/blessing.dart';
import 'package:upon_thy_head/data/samples.dart';
import 'package:upon_thy_head/data/sent_link.dart';
import 'package:upon_thy_head/data/store.dart';
import 'package:upon_thy_head/people/hand_over_sheet.dart';
import 'package:upon_thy_head/people/person.dart';
import 'package:upon_thy_head/read/read_screen.dart';
import 'package:upon_thy_head/share/link_crypto.dart';
import 'package:upon_thy_head/share/link_service.dart';
import 'package:upon_thy_head/share/links.dart';
import 'package:upon_thy_head/share/share.dart';
import 'package:upon_thy_head/share/share_sheet.dart';
import 'package:upon_thy_head/sky/placement.dart';
import 'package:upon_thy_head/strings.dart';
import 'package:upon_thy_head/theme.dart';
import 'package:upon_thy_head/widgets/sheet.dart';

import 'support/semantics.dart';

const _p = Palette.lamplight;

void main() {
  tearDown(() => Strings.use(UiLanguage.english));

  group('a delayed link', () {
    testWidgets('a link made for blessing A is not sent while blessing B is open', (t) async {
      final links = _HoldLinks();
      final share = NoShareApi();
      final sent = <String>[];
      final a = sampleBlessings().firstWhere((b) => b.id == 'surgery');
      final b = sampleBlessings().firstWhere((b) => b.id == 'job');
      final aUrl = 'https://uponthyhead.app/b/${'A' * 22}#${'k' * 43}';
      await _show(t, _ShareHost(share: share, links: links, onSent: (blessing, _) => sent.add(blessing.id)));
      final host = t.state<_ShareHostState>(find.byType(_ShareHost));

      await t.tap(find.byKey(const Key('share-send')));
      await t.pump();
      host.close();
      await t.pump();
      host.show(b);
      await t.pump();
      links.waiting.single.complete(_made(aUrl, a.id));
      await t.pump();
      await t.pump(const Duration(milliseconds: 600));
      await t.pump();

      if (find.byKey(const Key('share-send-link')).evaluate().isNotEmpty) {
        await t.ensureVisible(find.byKey(const Key('share-send-link')));
        await t.tap(find.byKey(const Key('share-send-link')));
        await t.pump();
        await t.pump();
      }
      expect(share.links, isNot(contains(aUrl)));
      expect(sent, isEmpty);
      expect(find.byKey(const Key('share-made')), findsNothing);
      expect(t.takeException(), isNull);
    });

    testWidgets('after A\'s late link is dropped, B\'s own link is made and sent as B', (t) async {
      final links = _HoldLinks();
      final share = NoShareApi();
      final sent = <String>[];
      final a = sampleBlessings().firstWhere((b) => b.id == 'surgery');
      final b = sampleBlessings().firstWhere((b) => b.id == 'job');
      final aUrl = 'https://uponthyhead.app/b/${'A' * 22}#${'k' * 43}', bUrl = 'https://uponthyhead.app/b/${'B' * 22}#${'k' * 43}';
      await _show(t, _ShareHost(share: share, links: links, onSent: (blessing, _) => sent.add(blessing.id)));
      final host = t.state<_ShareHostState>(find.byType(_ShareHost));
      await t.tap(find.byKey(const Key('share-send')));
      await t.pump();
      host.close();
      await t.pump();
      host.show(b);
      await t.pump();
      links.waiting.single.complete(_made(aUrl, a.id));
      await t.pump(const Duration(milliseconds: 600));
      await t.tap(find.byKey(const Key('share-send')));
      await t.pump();
      expect(links.waiting, hasLength(2), reason: 'B\'s sheet is not left busy');
      links.waiting.last.complete(_made(bUrl, b.id));
      await t.pump(const Duration(milliseconds: 600));
      await t.pump();
      await t.ensureVisible(find.byKey(const Key('share-send-link')));
      await t.tap(find.byKey(const Key('share-send-link')));
      await t.pump();
      await t.pump();
      expect(share.links, [bUrl]);
      expect(sent, [b.id]);
      expect(t.takeException(), isNull);
    });

    testWidgets('a link the system sheet sent after this sheet closed is still recorded as sent', (t) async {
      final links = _HoldLinks();
      final share = _HoldLink();
      final sent = <(String, bool)>[];
      final a = sampleBlessings().firstWhere((b) => b.id == 'surgery');
      final aUrl = 'https://uponthyhead.app/b/${'A' * 22}#${'k' * 43}';
      await _show(t, _ShareHost(share: share, links: links, onSent: (blessing, done) => sent.add((blessing.id, done))));
      final host = t.state<_ShareHostState>(find.byType(_ShareHost));
      await t.tap(find.byKey(const Key('share-send')));
      await t.pump();
      links.waiting.single.complete(_made(aUrl, a.id));
      await t.pump(const Duration(milliseconds: 600));
      await t.pump();
      await t.ensureVisible(find.byKey(const Key('share-send-link')));
      await t.tap(find.byKey(const Key('share-send-link')));
      await t.pump();
      host.close();
      await t.pump();
      share.gate.complete(true);
      await t.pump();
      expect(sent, [(a.id, true)]);
      expect(t.takeException(), isNull);
    });

    testWidgets('a ring link made for person A is not shared as person B', (t) async {
      final gate = Completer<MakeResult>();
      final shared = <(String, String)>[];
      final sent = <String>[];
      final aUrl = 'https://uponthyhead.app/b/${'R' * 22}#${'k' * 43}';
      await _show(
        t,
        _HandHost(
          onMake: (_) => gate.future,
          onShare: (url, title) async {
            shared.add((url, title));
            return true;
          },
          onSent: sent.add,
        ),
      );
      final host = t.state<_HandHostState>(find.byType(_HandHost));

      await t.tap(find.byKey(const Key('hand-over-send')));
      await t.pump();
      host.close();
      await t.pump();
      host.show(Person(id: 'noah', name: 'Noah'), kept: 'Mom');
      await t.pump();
      gate.complete(_made(aUrl, 'ring:emma'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 600));
      await t.pump();

      expect(shared, isEmpty);
      expect(sent, isEmpty);
      expect(find.byKey(const Key('hand-over-sent')), findsNothing);
      expect(t.takeException(), isNull);
    });
  });

  group('a file the phone could not send', () {
    for (final lang in UiLanguage.values) {
      testWidgets('the sheet comes back with ${lang.name} fileNotSent, and the button can be pressed again', (t) async {
        Strings.use(lang);
        final handle = t.ensureSemantics();
        final share = _ThrowingFile();
        await _show(t, _ShareHost(share: share, links: null, onSent: (_, _) {}, reopens: true));
        await t.tap(find.byKey(const Key('share-send')));
        await t.pump();
        await t.tap(find.byKey(const Key('share-file')));
        await t.pump();
        await t.pump(const Duration(milliseconds: 400));

        expect(find.text(Strings.fileNotSent), findsOneWidget);
        expect(t.widget<Sheet>(find.byType(Sheet)).on, isTrue);
        expect(unpressable(t), isEmpty);
        expect(pressable(t), contains(Strings.sendFile));
        await activate(t, Strings.sendFile);
        await t.pump();
        expect(share.calls.where((c) => c == 'file'), hasLength(2));
        expect(find.text(Strings.fileNotSent), findsOneWidget);
        expect(t.takeException(), isNull);
        handle.dispose();
      });
    }

    testWidgets('the failure is logged by its code only, never its message (which names the file)', (t) async {
      final logs = <String>[];
      final was = debugPrint;
      debugPrint = (String? m, {int? wrapWidth}) => logs.add(m ?? '');
      final share = _ThrowingFile(message: 'The file “Comfort before surgery, March 3, 2026.blessing” couldn’t be saved.');
      await _show(t, _ShareHost(share: share, links: null, onSent: (_, _) {}, reopens: true));
      await t.tap(find.byKey(const Key('share-send')));
      await t.pump();
      await t.tap(find.byKey(const Key('share-file')));
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      // put back before the test ends: Flutter checks that it was
      debugPrint = was;
      expect(find.text(Strings.fileNotSent), findsOneWidget);
      expect(logs.join('\n'), isNot(contains('Comfort')));
      expect(logs.join('\n'), contains('PlatformException(file)'));
    });

    testWidgets('as text from the returned sheet: the returned sheet goes', (t) async {
      final share = _ThrowingFile();
      await _show(t, _ShareHost(share: share, links: null, onSent: (_, _) {}, reopens: true));
      await t.tap(find.byKey(const Key('share-send')));
      await t.pump();
      await t.tap(find.byKey(const Key('share-file')));
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      expect(t.widget<Sheet>(find.byType(Sheet)).on, isTrue);
      await t.ensureVisible(find.byKey(const Key('share-text')));
      await t.tap(find.byKey(const Key('share-text')));
      await t.pump();
      expect(t.widget<Sheet>(find.byType(Sheet)).on, isFalse);
      expect(share.calls, contains('text'));
      expect(t.takeException(), isNull);
    });

    testWidgets('opened again by its host: back closes it, and the next opening starts afresh', (t) async {
      final share = _ThrowingFile();
      await _show(t, _ShareHost(share: share, links: null, onSent: (_, _) {}, reopens: true));
      final host = t.state<_ShareHostState>(find.byType(_ShareHost));
      await t.tap(find.byKey(const Key('share-send')));
      await t.pump();
      await t.tap(find.byKey(const Key('share-file')));
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      expect(host.on, isTrue, reason: 'the host knows the sheet is up');
      expect(t.widget<Sheet>(find.byType(Sheet)).on, isTrue);
      expect(find.text(Strings.fileNotSent), findsOneWidget);
      // Android back, or leaving the reading page: the host closes it
      host.close();
      await t.pump(const Duration(milliseconds: 400));
      expect(t.widget<Sheet>(find.byType(Sheet)).on, isFalse);
      // the same blessing again later: the sheet starts at its first step
      host.show(host.blessing);
      await t.pump(const Duration(milliseconds: 400));
      expect(find.text(Strings.fileNotSent), findsNothing);
      expect(find.byKey(const Key('share-send')), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    // a hidden share sheet must never count as up: the edge swipe back and the screen reader's go
    // back (Sheet.dismissTop) then act on the sheet in front, a Receive sheet here
    for (final reopens in [false, true]) {
      testWidgets('a failed file, then the page left and a Receive sheet up: go back closes Receive, and nothing stays up (host ${reopens ? 'reopens' : 'does not reopen'})', (t) async {
        final share = _ThrowingFile();
        await _show(t, _PageHost(share: share, reopens: reopens));
        final page = t.state<_PageHostState>(find.byType(_PageHost));
        await t.tap(find.byKey(const Key('share-send')));
        await t.pump();
        await t.tap(find.byKey(const Key('share-file')));
        await t.pump();
        await t.pump(const Duration(milliseconds: 400));
        // the reading page goes (a file arriving takes the person to the sky), and Receive rises
        page.leave();
        await t.pump(const Duration(milliseconds: 400));
        page.receive();
        await t.pump(const Duration(milliseconds: 400));
        Sheet.dismissTop();
        await t.pump(const Duration(milliseconds: 400));
        expect(page.receiving, isFalse, reason: 'the sheet in front closed');
        expect(Sheet.anyUp, isFalse, reason: 'the hidden share sheet does not count as up');
        expect(t.takeException(), isNull);
      });
    }

    testWidgets('cancelling the system sheet leaves this one closed', (t) async {
      final share = NoShareApi()..completes = false;
      var sent = 0;
      await _show(t, _ShareHost(share: share, links: null, onSent: (_, _) => sent++));
      await t.tap(find.byKey(const Key('share-send')));
      await t.pump();
      await t.tap(find.byKey(const Key('share-file')));
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));

      expect(t.widget<Sheet>(find.byType(Sheet)).on, isFalse);
      expect(find.text(Strings.fileNotSent), findsNothing);
      expect(sent, 1);
      expect(t.takeException(), isNull);
    });
  });

  // the reading page itself: an answer that comes after the page has gone (a file arriving takes the
  // person to the sky) never puts a sheet up behind it
  group('the reading page gone before the answer', () {
    testWidgets('a file that fails after the page went: no sheet is up', (t) async {
      final share = _LateFile();
      await _show(t, _ReadHost(share: share));
      final host = t.state<_ReadHostState>(find.byType(_ReadHost));
      t.state<ReadLayerState>(find.byType(ReadLayer)).debugShare();
      await t.pump(const Duration(milliseconds: 400));
      await t.tap(find.byKey(const Key('share-send')));
      await t.pump();
      await t.tap(find.byKey(const Key('share-file')));
      await t.pump(const Duration(milliseconds: 400));
      host.leave();
      await t.pump(const Duration(milliseconds: 400));
      share.gate.completeError(PlatformException(code: 'file'));
      await t.pump(const Duration(milliseconds: 400));
      expect(Sheet.anyUp, isFalse, reason: 'the share sheet came back behind a page that is gone');
      expect(t.takeException(), isNull);
    });

    testWidgets('Delete whose link count comes after the page went: no sheet is up', (t) async {
      final count = Completer<int>();
      await _show(t, _ReadHost(share: NoShareApi(), liveLinks: (_) => count.future));
      final host = t.state<_ReadHostState>(find.byType(_ReadHost));
      await t.ensureVisible(find.byKey(const Key('read-delete')));
      await t.tap(find.byKey(const Key('read-delete')));
      await t.pump();
      host.leave();
      await t.pump(const Duration(milliseconds: 400));
      count.complete(0);
      await t.pump(const Duration(milliseconds: 400));
      expect(Sheet.anyUp, isFalse, reason: 'the delete question came up behind a page that is gone');
      expect(t.takeException(), isNull);
    });
  });
}

class _ReadHost extends StatefulWidget {
  const _ReadHost({required this.share, this.liveLinks});
  final ShareApi share;
  final Future<int> Function(Blessing b)? liveLinks;

  @override
  State<_ReadHost> createState() => _ReadHostState();
}

class _ReadHostState extends State<_ReadHost> {
  bool on = true;
  final blessing = sampleBlessings().firstWhere((b) => b.id == 'surgery')..draft = false;

  void leave() => setState(() => on = false);

  @override
  Widget build(BuildContext context) => ReadLayer(
        palette: _p,
        blessing: blessing,
        placement: const OverheadPlacement(),
        on: on,
        onBack: () {},
        onReview: () {},
        onDelete: () async => false,
        share: widget.share,
        liveLinks: widget.liveLinks,
      );
}

/// "Send as a file" whose answer the test gives.
class _LateFile extends NoShareApi {
  final gate = Completer<bool>();
  @override
  Future<bool> file(String fileName, Uint8List bytes, String title) {
    calls.add('file');
    return gate.future;
  }
}

Future<void> _show(WidgetTester t, Widget page) async {
  t.view.physicalSize = const Size(402, 874) * 3;
  t.view.devicePixelRatio = 3;
  addTearDown(t.view.reset);
  await t.pumpWidget(CupertinoApp(
    localizationsDelegates: const [m.DefaultMaterialLocalizations.delegate, DefaultCupertinoLocalizations.delegate, DefaultWidgetsLocalizations.delegate],
    builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(disableAnimations: true), child: child!),
    home: ColoredBox(color: _p.ground, child: page),
  ));
  await t.pump();
}

Made _made(String url, String blessingId) => Made(
      url: url,
      link: SentLink(id: 'A' * 22, blessingId: blessingId, title: 'A', sent: DateTime.utc(2026, 11, 1), expires: DateTime.utc(2026, 12, 1)),
    );

class _ShareHost extends StatefulWidget {
  const _ShareHost({required this.share, required this.links, required this.onSent, this.reopens = false});
  final ShareApi share;
  final Links? links;
  final void Function(Blessing blessing, bool done) onSent;

  /// Opens the sheet again on a failed file, as the reading page does.
  final bool reopens;

  @override
  State<_ShareHost> createState() => _ShareHostState();
}

class _ShareHostState extends State<_ShareHost> {
  bool on = true;
  Blessing blessing = sampleBlessings().firstWhere((b) => b.id == 'surgery');

  void close() => setState(() => on = false);
  void show(Blessing next) => setState(() {
        on = true;
        blessing = next;
      });

  @override
  Widget build(BuildContext context) => ShareSheet(
        palette: _p,
        on: on,
        blessing: blessing,
        share: widget.share,
        links: widget.links,
        onClose: close,
        onSent: widget.onSent,
        onFileFailed: widget.reopens ? () => setState(() => on = true) : null,
      );
}

/// The reading page as the app has it: its share sheet, which it closes when the page goes (it is
/// faded out, still built), and a Receive sheet in front of it.
class _PageHost extends StatefulWidget {
  const _PageHost({required this.share, required this.reopens});
  final ShareApi share;
  final bool reopens;

  @override
  State<_PageHost> createState() => _PageHostState();
}

class _PageHostState extends State<_PageHost> {
  bool sharing = true, shown = true, receiving = false;
  final blessing = sampleBlessings().firstWhere((b) => b.id == 'surgery');

  void leave() => setState(() => shown = sharing = false);
  void receive() => setState(() => receiving = true);

  @override
  Widget build(BuildContext context) => Stack(children: [
        Positioned.fill(
          child: IgnorePointer(
            ignoring: !shown,
            child: Opacity(
              opacity: shown ? 1 : 0,
              child: ShareSheet(
                palette: _p,
                on: sharing,
                blessing: blessing,
                share: widget.share,
                links: null,
                onClose: () => setState(() => sharing = false),
                onSent: (_, _) {},
                onFileFailed: widget.reopens ? () => setState(() => sharing = true) : null,
              ),
            ),
          ),
        ),
        Positioned.fill(
          child: Sheet(
            palette: _p,
            on: receiving,
            barrier: true,
            label: 'Receive',
            onDismiss: () => setState(() => receiving = false),
            child: const SizedBox(height: 120),
          ),
        ),
      ]);
}

class _HandHost extends StatefulWidget {
  const _HandHost({required this.onMake, required this.onShare, required this.onSent});
  final Future<MakeResult> Function(String keptBy) onMake;
  final Future<bool> Function(String url, String title) onShare;
  final void Function(String keptBy) onSent;

  @override
  State<_HandHost> createState() => _HandHostState();
}

class _HandHostState extends State<_HandHost> {
  bool on = true;
  Person person = Person(id: 'emma', name: 'Emma');
  String keptBy = 'Dad';

  void close() => setState(() => on = false);
  void show(Person next, {required String kept}) => setState(() {
        on = true;
        person = next;
        keptBy = kept;
      });

  @override
  Widget build(BuildContext context) => HandOverSheet(
        palette: _p,
        on: on,
        person: person,
        countLine: 'Five blessings',
        keptBy: keptBy,
        onMake: widget.onMake,
        onShare: widget.onShare,
        onSent: widget.onSent,
        onClose: close,
        onDelete: () {},
      );
}

/// [Links.make] waits until the test completes it. Nothing else is called.
class _HoldLinks extends Links {
  _HoldLinks() : super(store: _NoStore(), crypto: _NoCrypto(), secrets: MemorySecrets(), service: _NoService());

  final waiting = <Completer<MakeResult>>[];

  @override
  Future<MakeResult> make(Blessing b) {
    final c = Completer<MakeResult>();
    waiting.add(c);
    return c.future;
  }
}

class _ThrowingFile extends NoShareApi {
  _ThrowingFile({this.message});
  final String? message;
  @override
  Future<bool> file(String fileName, Uint8List bytes, String title) async {
    calls.add('file');
    throw PlatformException(code: 'file', message: message);
  }
}

/// The system sheet for a link stays up until the test answers it.
class _HoldLink extends NoShareApi {
  final gate = Completer<bool>();
  @override
  Future<bool> link(String url, String title) {
    calls.add('link');
    links.add(url);
    return gate.future;
  }
}

class _NoStore implements BlessingStore {
  @override
  Future<void> addLink(SentLink link) async {}
  @override
  Future<void> addPerson(Person p) async {}
  @override
  String? audioPath(Blessing b) => null;
  @override
  Future<List<String>> allTags() async => const [];
  @override
  Future<void> close() async {}
  @override
  Future<int> count() async => 0;
  @override
  Future<void> create(Blessing b) async {}
  @override
  Future<void> delete(String id) async {}
  @override
  Future<void> eraseAudio(Blessing b) async {}
  @override
  Future<Blessing?> get(String id) async => null;
  @override
  Future<List<SentLink>> links() async => const [];
  @override
  Future<List<Blessing>> list({Ownership? ownership}) async => const [];
  @override
  Future<List<Person>> people() async => const [];
  @override
  Future<void> removeLink(String id) async {}
  @override
  Future<void> removePerson(String id, {Set<String>? only}) async {}
  @override
  Future<void> setLinkStopped(String id, DateTime at) async {}
  @override
  Future<void> update(Blessing b) async {}
  @override
  Future<void> updatePerson(Person p) async {}
  @override
  Future<String> writeWords(String id, {required String words, required WordsStatus status}) async => '';

  @override
  Future<void> deleteAudioFile(String name) async {}
}

class _NoCrypto implements LinkCrypto {
  @override
  Future<Uint8List?> open(Uint8List locked, Uint8List key) async => null;
  @override
  Future<Uint8List> random(int count) async => Uint8List(count);
  @override
  Future<Uint8List> seal(Uint8List plain, Uint8List key, Uint8List nonce) async => Uint8List(0);
}

class _NoService implements LinkService {
  @override
  Future<CreateResult> create(Uint8List locked) async => const CreateFailed(LinkTrouble.offline);
  @override
  Future<ReadResult> read(String id) async => const ReadFailed(LinkTrouble.offline);
  @override
  Future<StopResult> stop(String id, String stopToken) async => StopResult.failed;
}
