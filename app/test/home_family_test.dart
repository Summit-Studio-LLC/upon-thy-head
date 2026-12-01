// Home, the family menu and the sky: the defect sweep's reproductions (2026-11-25), each driven
// through the real home screen over a real SQLite store in a temporary folder.
//
//   flutter test test/home_family_test.dart

import 'dart:async';
import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart' as m;
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:upon_thy_head/data/blessing.dart';
import 'package:upon_thy_head/data/store.dart';
import 'package:upon_thy_head/home/home_screen.dart';
import 'package:upon_thy_head/lock/lock.dart';
import 'package:upon_thy_head/onboarding/first_run.dart';
import 'package:upon_thy_head/people/person.dart';
import 'package:upon_thy_head/record/record_screen.dart';
import 'package:upon_thy_head/record/session.dart';
import 'package:upon_thy_head/record/transcriber.dart';
import 'package:upon_thy_head/share/blessing_file.dart';
import 'package:upon_thy_head/share/link_crypto.dart';
import 'package:upon_thy_head/share/link_service.dart';
import 'package:upon_thy_head/share/links.dart';
import 'package:upon_thy_head/sky/astro.dart';
import 'package:upon_thy_head/sky/sky_view.dart';
import 'package:upon_thy_head/share/share.dart';
import 'package:upon_thy_head/strings.dart';
import 'package:upon_thy_head/theme.dart';
import 'package:upon_thy_head/widgets/edge_swipe.dart';
import 'package:upon_thy_head/widgets/fade.dart';

import 'support/node_crypto.dart';
import 'package:upon_thy_head/widgets/sheet.dart';

/// A phone with Face ID that refuses every face, and whose return to the front the test calls.
class RefusingLock implements LockApi {
  Future<void> Function(Duration away, bool background)? active;
  int asked = 0;
  @override
  Future<LockMethod> method() async => LockMethod.faceId;
  @override
  Future<bool> authenticate(String reason) async {
    asked++;
    return answer;
  }

  bool answer = false;
  @override
  Future<void> cover(bool on) async {}
  @override
  Future<String> version() async => '';
  @override
  set onActive(Future<void> Function(Duration away, bool background)? f) => active = f;
}

/// The link service, each read held until the test lets it go.
class HeldService implements LinkService {
  final Map<String, Uint8List> copies = {};
  final List<Completer<void>> reads = [];
  var _n = 0;
  @override
  Future<CreateResult> create(Uint8List locked) async {
    final id = 'L${(_n++).toString().padLeft(21, '0')}';
    copies[id] = locked;
    return Created(id: id, expires: DateTime.utc(2026, 12, 16), stop: 'T' * 43);
  }

  @override
  Future<ReadResult> read(String id) async {
    final c = Completer<void>();
    reads.add(c);
    await c.future;
    return ReadCopy(copies[id]!);
  }

  @override
  Future<StopResult> stop(String id, String stopToken) async => StopResult.stopped;
}

/// The first run's questions; the phone's Face ID held until [gate] is completed, then not there.
class HeldAsker implements FirstRunAsker {
  final gate = Completer<void>();
  @override
  Future<Biometry> biometry() async {
    await gate.future;
    throw StateError('no biometry here');
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

/// The share sheet, with [waiting] already queued when the app starts (a blessing file that opened it).
class QueuedShare implements ShareApi {
  QueuedShare([this.waiting = const []]);
  final List<IncomingFile> waiting;
  @override
  Future<void> text(String text, String subject) async {}
  @override
  Future<void> pdf(Map<String, Object> pdf) async {}
  @override
  Future<bool> file(String fileName, Uint8List bytes, String title) async => false;
  @override
  Future<bool> link(String url, String title) async => false;
  @override
  Future<List<IncomingFile>> receiving(void Function(IncomingFile) onIncoming) async => waiting;
  @override
  Future<void> dismiss() async {}
  @override
  Future<void> clean() async {}
}

class Folder {
  Folder(this.dir, this.store);
  final Directory dir;
  final SqliteBlessingStore store;
}

/// A temporary folder, its store and the support folder answering to it. Closed and removed at the end.
Folder folder(WidgetTester t) {
  final dir = Directory.systemTemp.createTempSync('home_family');
  Directory(p.join(dir.path, 'audio')).createSync();
  final store = SqliteBlessingStore.open(p.join(dir.path, 'blessings.sqlite'), audioDir: p.join(dir.path, 'audio'));
  t.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/path_provider'), (_) async => dir.path);
  addTearDown(() {
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/path_provider'), null);
    try {
      store.close();
    } catch (_) {}
    dir.deleteSync(recursive: true);
  });
  return Folder(dir, store);
}

/// Frames and real time for the store's and the files' own futures.
Future<void> settle(WidgetTester t, {int frames = 40}) async {
  for (var i = 0; i < frames; i++) {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
    await t.pump(const Duration(milliseconds: 50));
  }
}

Future<void> pumpHome(WidgetTester t, Folder f, {required AppLock lock, ShareApi? share, bool firstRun = false, Links? links, FirstRunAsker? asker}) async {
  HomeScreen.debugSkipFirstRun = !firstRun;
  addTearDown(() => HomeScreen.debugSkipFirstRun = false);
  t.view.physicalSize = const Size(402, 874) * 3;
  t.view.devicePixelRatio = 3;
  addTearDown(t.view.reset);
  await t.runAsync(() async {
    await t.pumpWidget(MediaQuery(
      data: const MediaQueryData(size: Size(402, 874), devicePixelRatio: 3),
      child: CupertinoApp(
        localizationsDelegates: const [m.DefaultMaterialLocalizations.delegate, DefaultCupertinoLocalizations.delegate, DefaultWidgetsLocalizations.delegate],
        home: HomeScreen(
          palette: Palette.lamplight,
          store: f.store,
          lock: lock,
          share: share,
          links: links,
          firstRunAsker: asker,
          recorder: SilentRecorder(),
          transcriber: const SilentTranscriber(),
        ),
      ),
    ));
    await Future<void>.delayed(const Duration(milliseconds: 300));
  });
  await settle(t);
}

Future<void> tap(WidgetTester t, String key) async {
  final f = find.byKey(Key(key));
  expect(f, findsWidgets, reason: 'no $key on screen');
  await t.tap(f.first, warnIfMissed: false);
  await settle(t);
}

/// Any semantics node on screen whose label holds [text].
bool spoken(WidgetTester t, String text) {
  var found = false;
  void walk(SemanticsNode n) {
    if (n.label.contains(text) || n.value.contains(text)) found = true;
    n.visitChildren((c) {
      walk(c);
      return true;
    });
  }

  for (final v in t.binding.renderViews) {
    final root = v.owner?.semanticsOwner?.rootSemanticsNode;
    if (root != null) walk(root);
  }
  return found;
}

/// The badge's own count, as a screen reader hears it ('' when there is no badge).
String badge(WidgetTester t) {
  final f = find.byKey(const Key('to-review'));
  if (f.evaluate().isEmpty) return '';
  return t.getSemantics(f.first).label;
}

Future<Blessing> stored(WidgetTester t, Folder f, String id) async => (await t.runAsync<Blessing?>(() => f.store.get(id)))!;

Future<Blessing> keep(WidgetTester t, Folder f, Blessing b) async {
  await t.runAsync(() => f.store.create(b));
  return b;
}

Blessing draftOf(String id, {Ownership ownership = Ownership.forMe, String personId = '', DatePrecision precision = DatePrecision.day, bool entered = false, String recipient = ''}) => Blessing(
      id: id,
      title: 'Before the surgery',
      from: 'Dad',
      utc: DateTime.utc(2026, 11, 20, 18),
      utcOffset: Duration.zero,
      place: samplePlace,
      rawText: 'Words already written for this one.',
      firstText: 'Words already written for this one.',
      language: 'en',
      draft: true,
      ownership: ownership,
      personId: personId,
      precision: precision,
      entered: entered,
      recipient: recipient,
    );

void main() {
  final emma = Person(id: 'emma', name: 'Emma', created: DateTime.utc(2026, 11, 1));
  final james = Person(id: 'james', name: 'James', created: DateTime.utc(2026, 11, 2));

  testWidgets('HOME-6: an undated draft passed along, then given to Emma, is counted once, on her sky only', (t) async {
    final h = t.ensureSemantics();
    final f = folder(t);
    await t.runAsync(() => f.store.addPerson(emma));
    final d = await keep(t, f, draftOf('undated-1', ownership: Ownership.passingOn, precision: DatePrecision.unset, entered: true));
    await pumpHome(t, f, lock: AppLock(api: NoLockApi(), startUnlocked: true));
    expect(badge(t), Strings.toReviewLabel(1));
    // For me: the badge opens it; it is given to Emma, and the page left
    await tap(t, 'to-review');
    await tap(t, 'review-person-${emma.id}');
    await settle(t, frames: 60);
    await tap(t, 'review-back');
    expect((await stored(t, f, d.id)).personId, emma.id, reason: 'moved and saved');
    expect(badge(t), '', reason: 'For me still counts the draft now on Emma\'s ring');
    // Emma's sky: one draft, counted once
    await tap(t, 'sky-switch-glass');
    await tap(t, 'pull-down-p:${emma.id}');
    expect(badge(t), Strings.toReviewLabel(1), reason: 'one draft on Emma\'s ring counted twice');
    h.dispose();
  });

  testWidgets('HOME-6: a blank entry passed along and left is not counted once it is gone', (t) async {
    final f = folder(t);
    await pumpHome(t, f, lock: AppLock(api: NoLockApi(), startUnlocked: true));
    await tap(t, 'new');
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 500)));
    await settle(t);
    await tap(t, 'enter-past');
    await tap(t, 'review-passing');
    await settle(t, frames: 60);
    await tap(t, 'review-back');
    await settle(t, frames: 60);
    expect(await t.runAsync(() => f.store.list(ownership: Ownership.passingOn)), isEmpty, reason: 'the blank entry was kept');
    expect(badge(t), '', reason: 'the badge counts a blank entry that is gone');
  });

  testWidgets('HOME-9: given to Emma with For empty, then to James: For follows, James', (t) async {
    final h = t.ensureSemantics();
    final f = folder(t);
    await t.runAsync(() async {
      await f.store.addPerson(emma);
      await f.store.addPerson(james);
    });
    final d = await keep(t, f, draftOf('moved-1'));
    await pumpHome(t, f, lock: AppLock(api: NoLockApi(), startUnlocked: true));
    await tap(t, 'to-review');
    await tap(t, 'review-person-${emma.id}');
    await settle(t, frames: 60);
    await tap(t, 'review-back');
    var row = await stored(t, f, d.id);
    expect((row.personId, row.recipient), (emma.id, 'Emma'), reason: 'For took her name');
    // opened again, on Emma's sky now, and moved to James
    await tap(t, 'to-review');
    await tap(t, 'review-person-${james.id}');
    await settle(t, frames: 60);
    await tap(t, 'review-back');
    row = await stored(t, f, d.id);
    expect(row.personId, james.id);
    expect(row.recipient, 'James', reason: 'the reading page says "For Emma" on James\'s ring');
    h.dispose();
  });

  testWidgets('HOME-9: a name typed in For that is the family member\'s own is never changed by a move', (t) async {
    final f = folder(t);
    await t.runAsync(() async {
      await f.store.addPerson(emma);
      await f.store.addPerson(james);
    });
    final d = await keep(t, f, draftOf('typed-2', recipient: 'Emma'));
    await pumpHome(t, f, lock: AppLock(api: NoLockApi(), startUnlocked: true));
    await tap(t, 'to-review');
    await tap(t, 'review-person-${emma.id}');
    await settle(t, frames: 60);
    await tap(t, 'review-back');
    await tap(t, 'to-review');
    await tap(t, 'review-person-${james.id}');
    await settle(t, frames: 60);
    await tap(t, 'review-back');
    final row = await stored(t, f, d.id);
    expect((row.personId, row.recipient), (james.id, 'Emma'), reason: 'the name the person typed was replaced');
  });

  testWidgets('HOME-9: a filled-in name cleared and typed again is the person\'s own', (t) async {
    final f = folder(t);
    await t.runAsync(() async {
      await f.store.addPerson(emma);
      await f.store.addPerson(james);
    });
    final d = await keep(t, f, draftOf('retyped-1'));
    await pumpHome(t, f, lock: AppLock(api: NoLockApi(), startUnlocked: true));
    await tap(t, 'to-review');
    await tap(t, 'review-person-${emma.id}');
    await settle(t, frames: 20);
    final field = find.descendant(of: find.byKey(const Key('review-for')), matching: find.byType(EditableText));
    await t.enterText(field, '');
    await t.enterText(field, 'Emma');
    await settle(t, frames: 60);
    await tap(t, 'review-back');
    await tap(t, 'to-review');
    await tap(t, 'review-person-${james.id}');
    await settle(t, frames: 60);
    await tap(t, 'review-back');
    final row = await stored(t, f, d.id);
    expect((row.personId, row.recipient), (james.id, 'Emma'), reason: 'the name typed again was replaced');
  });

  testWidgets('HOME-9: a filled-in name with a space typed after it is the person\'s own', (t) async {
    final f = folder(t);
    await t.runAsync(() async {
      await f.store.addPerson(emma);
      await f.store.addPerson(james);
    });
    final d = await keep(t, f, draftOf('spaced-1'));
    await pumpHome(t, f, lock: AppLock(api: NoLockApi(), startUnlocked: true));
    await tap(t, 'to-review');
    await tap(t, 'review-person-${emma.id}');
    await settle(t, frames: 20);
    await t.enterText(find.descendant(of: find.byKey(const Key('review-for')), matching: find.byType(EditableText)), 'Emma ');
    await settle(t, frames: 60);
    await tap(t, 'review-back');
    await tap(t, 'to-review');
    await tap(t, 'review-person-${james.id}');
    await settle(t, frames: 60);
    await tap(t, 'review-back');
    final row = await stored(t, f, d.id);
    expect((row.personId, row.recipient), (james.id, 'Emma'), reason: 'the name typed was replaced');
  });

  testWidgets('HOME-9: a name the person typed in For is never changed by a move', (t) async {
    final f = folder(t);
    await t.runAsync(() async {
      await f.store.addPerson(emma);
      await f.store.addPerson(james);
    });
    final d = await keep(t, f, draftOf('typed-1', recipient: 'Emma Lund'));
    await pumpHome(t, f, lock: AppLock(api: NoLockApi(), startUnlocked: true));
    await tap(t, 'to-review');
    await tap(t, 'review-person-${emma.id}');
    await settle(t, frames: 60);
    await tap(t, 'review-back');
    await tap(t, 'to-review');
    await tap(t, 'review-person-${james.id}');
    await settle(t, frames: 60);
    await tap(t, 'review-back');
    final row = await stored(t, f, d.id);
    expect((row.personId, row.recipient), (james.id, 'Emma Lund'));
  });

  testWidgets('HOME-8: recording before a light dated later, the ring\'s line runs through every light', (t) async {
    final f = folder(t);
    // the ring's only light is dated after today, far south of where the recording is made, so the
    // recording's own light becomes the first, and the ring moves to its latitude
    final later = draftOf('later-1')
      ..draft = false
      ..utc = DateTime.now().toUtc().add(const Duration(days: 40))
      ..place = const Place(19.4, -99.1);
    await keep(t, f, later);
    await pumpHome(t, f, lock: AppLock(api: NoLockApi(), startUnlocked: true));
    await tap(t, 'new');
    final sky = t.widget<SkyWidget>(find.byKey(const Key('sky')));
    final lights = sky.engine.blessings;
    expect(lights, hasLength(2));
    expect(sky.line, isNotEmpty);
    for (final b in lights) {
      expect(sky.line.first.z, closeTo(b.v.z, 1e-9), reason: 'the line is on another circle of sky from ${b.id}');
    }
  });

  testWidgets('locked on the recording start: its light alone, on its own latitude, never an earlier blessing\'s', (t) async {
    final f = folder(t);
    // the ring's first light, far south of where the recording is made: the ring lies at its latitude
    final earlier = draftOf('earlier-1')
      ..draft = false
      ..utc = DateTime.utc(2024, 3, 1, 18)
      ..place = const Place(19.4, -99.1);
    await keep(t, f, earlier);
    final api = RefusingLock();
    final lock = AppLock(api: api, startUnlocked: true);
    await pumpHome(t, f, lock: lock);
    await tap(t, 'new');
    await t.runAsync(() => api.active!(const Duration(seconds: 61), true));
    // the first frame locked: the light is already where it lies alone, not sliding from the ring
    await t.pump(const Duration(milliseconds: 16));
    expect(lock.locked, isTrue);
    final now = t.widget<SkyWidget>(find.byKey(const Key('sky'))).engine;
    expect(now.shown.single.z, closeTo(Vec3.radec(0, now.blessings.single.place.lat * deg).z, 1e-9), reason: 'the light slides from the earlier blessing\'s latitude');
    await settle(t);
    final sky = t.widget<SkyWidget>(find.byKey(const Key('sky')));
    final lights = sky.engine.blessings;
    expect(lights, hasLength(1), reason: 'only the recording\'s own light while locked');
    expect(lights.single.id, isNot(earlier.id));
    expect(lights.single.dec, closeTo(lights.single.place.lat * deg, 1e-9), reason: 'the light still lies at the earlier blessing\'s latitude');
    expect(sky.line, isEmpty);
  });

  // From PR #3 (OsintOwl): a delete whose links are still being stopped when the lock comes on.
  testWidgets('locked while a delete stops its links: deleted, and no blessing comes back on screen', (t) async {
    final f = folder(t);
    final one = draftOf('kept-1')..draft = false;
    final two = draftOf('kept-2')
      ..draft = false
      ..title = 'Before the move'
      ..utc = DateTime.utc(2026, 11, 22, 18);
    await keep(t, f, one);
    await keep(t, f, two);
    final service = _HeldStop();
    final links = Links(store: f.store, crypto: NodeLinkCrypto(), secrets: MemorySecrets(), service: service);
    // both have a live link, so whichever is in focus has one to stop
    await t.runAsync(() async {
      expect(await links.make(one), isA<Made>());
      expect(await links.make(two), isA<Made>());
    });
    final api = RefusingLock();
    final lock = AppLock(api: api, startUnlocked: true);
    await pumpHome(t, f, lock: lock, links: links);
    await tap(t, 'read');
    await t.ensureVisible(find.byKey(const Key('read-delete')));
    await tap(t, 'read-delete');
    await tap(t, 'delete-confirm');
    expect(service.stops, hasLength(1), reason: 'the link is being stopped');
    await t.runAsync(() => api.active!(const Duration(seconds: 61), true));
    await settle(t);
    expect(lock.locked, isTrue);
    service.stops.single.complete();
    await settle(t, frames: 60);
    final left = await t.runAsync(() => f.store.list());
    expect(left, hasLength(1), reason: 'deleted, as the person asked');
    expect(t.widget<SkyWidget>(find.byKey(const Key('sky'))).engine.blessings, isEmpty, reason: 'no light while locked');
    expect(spoken(t, left!.single.title), isFalse, reason: 'nothing of the one left, to the eye or a screen reader');
  });

  group('HOME-10: the review page\'s date sheet, and going back', () {
    void dismiss(WidgetTester t, Finder f) => t.binding.renderViews.first.owner!.semanticsOwner!.performAction(t.getSemantics(f).id, SemanticsAction.dismiss);
    // the review page's own go back: the edge swipe's node around it
    Finder reviewPage() => find.ancestor(of: find.byKey(const Key('review-back')), matching: find.byType(EdgeSwipeBack)).first;

    testWidgets('a screen reader\'s go back with Given open closes the sheet first, then the page', (t) async {
      final h = t.ensureSemantics();
      final f = folder(t);
      await keep(t, f, draftOf('entry-1', entered: true));
      await pumpHome(t, f, lock: AppLock(api: NoLockApi(), startUnlocked: true));
      await tap(t, 'to-review');
      await tap(t, 'review-given-row');
      expect(Sheet.anyUp, isTrue);
      dismiss(t, reviewPage());
      await settle(t);
      expect(Sheet.anyUp, isFalse, reason: 'the date sheet is still up');
      expect(find.byKey(const Key('review-back')).hitTestable(), findsOneWidget, reason: 'the page left with its sheet up');
      dismiss(t, reviewPage());
      await settle(t);
      expect(find.byKey(const Key('review-back')).hitTestable(), findsNothing, reason: 'the second go back leaves the page');
      expect(Sheet.anyUp, isFalse);
      h.dispose();
    });

    testWidgets('locked with Given open: no sheet is left counted as up after the unlock', (t) async {
      final f = folder(t);
      await keep(t, f, draftOf('entry-2', entered: true));
      final api = RefusingLock();
      final lock = AppLock(api: api, startUnlocked: true);
      await pumpHome(t, f, lock: lock);
      await tap(t, 'to-review');
      await tap(t, 'review-given-row');
      expect(Sheet.anyUp, isTrue);
      await t.runAsync(() => api.active!(const Duration(seconds: 61), true));
      await settle(t);
      expect(lock.locked, isTrue);
      api.answer = true;
      await t.runAsync(() => lock.unlock());
      await settle(t);
      expect(lock.locked, isFalse);
      expect(Sheet.anyUp, isFalse, reason: 'the hidden review\'s date sheet still counts as up, so no edge swipe works');
    });
  });

  group('the second review of HOME-2, HOME-6 and HOME-9', () {
    bool stage(WidgetTester t, String name) => t.widget<Fade>(find.byKey(Key('stage-$name'))).on;
    RecordSession session(WidgetTester t) => t.widget<RecordLayer>(find.byType(RecordLayer)).session;
    List<String> said(WidgetTester t) {
      final out = <String>[for (final w in t.widgetList<Text>(find.byType(Text))) w.data ?? w.textSpan?.toPlainText() ?? ''];
      void walk(SemanticsNode n) {
        out.add(n.label);
        n.visitChildren((c) {
          walk(c);
          return true;
        });
      }

      walk(t.binding.renderViews.first.owner!.semanticsOwner!.rootSemanticsNode!);
      return out;
    }

    testWidgets('1: after Amen while locked, one neutral line: nothing of whether words were heard', (t) async {
      final h = t.ensureSemantics();
      final f = folder(t);
      final lock = AppLock(api: NoLockApi(methodIs: LockMethod.passcode, answer: false));
      await pumpHome(t, f, lock: lock);
      expect(lock.locked, isTrue);
      await tap(t, 'new');
      await t.runAsync(() => session(t).checkPermissions(ask: false));
      await settle(t);
      await tap(t, 'begin');
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10600)));
      await t.pump(const Duration(milliseconds: 50));
      final g = await t.startGesture(t.getCenter(find.byKey(const Key('hold'))));
      for (var i = 0; i < 24; i++) {
        await t.pump(const Duration(milliseconds: 50));
      }
      await g.up();
      await settle(t, frames: 60);
      expect(stage(t, 'after'), isTrue);
      expect(lock.locked, isTrue);
      final all = said(t).join(' | ');
      for (final s in [Strings.noWordsHeard, Strings.wordsKept, Strings.writingWords, Strings.wordsNotWritten, Strings.wordsNotWrittenYet]) {
        expect(all.contains(s), isFalse, reason: '"$s" shows or is read out while locked');
      }
      expect(all.contains(Strings.recordingKept), isTrue);
      expect(all.contains(Strings.unlockToSeeIt), isTrue);
      h.dispose();
    });

    testWidgets('1: locked on the after-Amen screen: what it said before goes at once, not faded out', (t) async {
      final h = t.ensureSemantics();
      final f = folder(t);
      final api = RefusingLock();
      final lock = AppLock(api: api, startUnlocked: true);
      await pumpHome(t, f, lock: lock);
      await tap(t, 'new');
      await t.runAsync(() => session(t).checkPermissions(ask: false));
      await settle(t);
      await tap(t, 'begin');
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10600)));
      await t.pump(const Duration(milliseconds: 50));
      final g = await t.startGesture(t.getCenter(find.byKey(const Key('hold'))));
      for (var i = 0; i < 24; i++) {
        await t.pump(const Duration(milliseconds: 50));
      }
      await g.up();
      await settle(t, frames: 60);
      expect(stage(t, 'after'), isTrue);
      expect(said(t).join(' | ').contains(Strings.noWordsHeard), isTrue, reason: 'unlocked, it says what came of it');
      await t.runAsync(() => api.active!(const Duration(seconds: 61), true));
      await t.pump(const Duration(milliseconds: 16));
      expect(lock.locked, isTrue);
      final all = said(t).join(' | ');
      expect(all.contains(Strings.noWordsHeard), isFalse, reason: '"${Strings.noWordsHeard}" is still painted and read out as it fades, while locked');
      expect(all.contains(Strings.recordingKeptBody), isFalse);
      expect(all.contains(Strings.unlockToSeeIt), isTrue);
      h.dispose();
    });

    testWidgets('2: a first-run link read while the app locked is fetched once, and shown after the unlock', (t) async {
      final f = folder(t);
      final service = HeldService();
      // the link was made on the sender's phone
      final maker = Directory.systemTemp.createTempSync('maker');
      addTearDown(() => maker.deleteSync(recursive: true));
      final makerStore = SqliteBlessingStore.open(p.join(maker.path, 'b.sqlite'), audioDir: maker.path);
      addTearDown(makerStore.close);
      final sent = draftOf('linked-1')..draft = false;
      final url = await t.runAsync(() async {
        await makerStore.create(sent);
        return ((await Links(store: makerStore, crypto: NodeLinkCrypto(), secrets: MemorySecrets(), service: service).make(sent)) as Made).url;
      });
      final api = RefusingLock();
      final lock = AppLock(api: api);
      final links = Links(store: f.store, crypto: NodeLinkCrypto(), secrets: MemorySecrets(), service: service);
      await pumpHome(t, f, lock: lock, links: links, share: QueuedShare([IncomingFile(link: url!)]), firstRun: true);
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 600)));
      await settle(t);
      expect(service.reads, hasLength(1), reason: 'the first run reads the link');
      // locked while it is fetched; then it arrives
      await t.runAsync(() => api.active!(const Duration(seconds: 61), true));
      await settle(t);
      expect(lock.locked, isTrue);
      service.reads.single.complete();
      await settle(t);
      api.answer = true;
      await t.runAsync(() => lock.unlock());
      await settle(t, frames: 60);
      expect(service.reads, hasLength(1), reason: 'the link is fetched again after the unlock, by the first run and by the inbox');
      expect(find.byKey(const Key('shared-line')), findsOneWidget, reason: 'the first run\'s look at it is not back');
    });

    testWidgets('3: kept while locked: in the sky after the unlock', (t) async {
      final f = folder(t);
      final asker = HeldAsker();
      final api = RefusingLock();
      final lock = AppLock(api: api);
      await pumpHome(t, f, lock: lock, asker: asker, share: QueuedShare([IncomingFile(bytes: BlessingRecord.of(draftOf('kept-1')..draft = false).toFileBytes())]), firstRun: true);
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 600)));
      await settle(t);
      if (find.byKey(const Key('opening')).evaluate().isNotEmpty) await tap(t, 'opening');
      await settle(t, frames: 30);
      await tap(t, 'shared-continue');
      await settle(t, frames: 30);
      await tap(t, 'preview-keep');
      await t.runAsync(() => api.active!(const Duration(seconds: 61), true));
      await settle(t);
      expect(lock.locked, isTrue);
      asker.gate.complete();
      await settle(t, frames: 60);
      expect(await t.runAsync(() => f.store.get('kept-1')), isNotNull, reason: 'kept');
      api.answer = true;
      await t.runAsync(() => lock.unlock());
      await settle(t, frames: 60);
      final ids = t.widget<SkyWidget>(find.byKey(const Key('sky'))).engine.blessings.map((b) => b.id);
      expect(ids, contains('kept-1'), reason: 'the blessing kept while locked is not in the sky');
    });

    testWidgets('3: Keep ending during a recording\'s review: the blessing is in the sky back home', (t) async {
      final f = folder(t);
      final asker = HeldAsker();
      final api = RefusingLock();
      final lock = AppLock(api: api);
      await pumpHome(t, f, lock: lock, asker: asker, share: QueuedShare([IncomingFile(bytes: BlessingRecord.of(draftOf('kept-3')..draft = false).toFileBytes())]), firstRun: true);
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 600)));
      await settle(t);
      if (find.byKey(const Key('opening')).evaluate().isNotEmpty) await tap(t, 'opening');
      await settle(t, frames: 30);
      await tap(t, 'shared-continue');
      await settle(t, frames: 30);
      await tap(t, 'preview-keep');
      // locked while Face ID is asked; a recording from the locked sky
      await t.runAsync(() => api.active!(const Duration(seconds: 61), true));
      await settle(t);
      expect(lock.locked, isTrue);
      await tap(t, 'new');
      await t.runAsync(() => session(t).checkPermissions(ask: false));
      await settle(t);
      await tap(t, 'begin');
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10600)));
      await t.pump(const Duration(milliseconds: 50));
      final g = await t.startGesture(t.getCenter(find.byKey(const Key('hold'))));
      for (var i = 0; i < 24; i++) {
        await t.pump(const Duration(milliseconds: 50));
      }
      await g.up();
      await settle(t, frames: 60);
      // Review now unlocks; Keep ends with the review in front
      api.answer = true;
      await tap(t, 'review-now');
      await settle(t, frames: 40);
      expect(lock.locked, isFalse);
      expect(find.byKey(const Key('review-back')).hitTestable(), findsOneWidget, reason: 'the recording\'s review is not in front');
      asker.gate.complete();
      await settle(t, frames: 60);
      expect(await t.runAsync(() => f.store.get('kept-3')), isNotNull, reason: 'kept');
      expect(find.byKey(const Key('review-back')).hitTestable(), findsOneWidget, reason: 'Keep took the review away');
      await tap(t, 'review-back');
      await settle(t, frames: 60);
      final ids = t.widget<SkyWidget>(find.byKey(const Key('sky'))).engine.blessings.map((b) => b.id);
      expect(ids, contains('kept-3'), reason: 'the blessing kept during the review is not in the sky');
    });

    testWidgets('4: Keep when the settings cannot be written: kept, and the preview goes', (t) async {
      final f = folder(t);
      await pumpHome(t, f, lock: AppLock(api: NoLockApi(), startUnlocked: true), share: QueuedShare([IncomingFile(bytes: BlessingRecord.of(draftOf('kept-2')..draft = false).toFileBytes())]), firstRun: true);
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 600)));
      await settle(t);
      if (find.byKey(const Key('opening')).evaluate().isNotEmpty) await tap(t, 'opening');
      await settle(t, frames: 30);
      await tap(t, 'shared-continue');
      await settle(t, frames: 30);
      final settings = File(p.join(f.dir.path, 'settings.json'));
      if (!settings.existsSync()) settings.writeAsStringSync('{}');
      await t.runAsync(() => Process.run('chmod', ['444', settings.path]));
      addTearDown(() => Process.runSync('chmod', ['644', settings.path]));
      await tap(t, 'preview-keep');
      await settle(t, frames: 60);
      expect(await t.runAsync(() => f.store.get('kept-2')), isNotNull, reason: 'kept');
      expect(find.byKey(const Key('shared-preview')), findsNothing, reason: 'the preview stays with both its buttons dead');
    });

    testWidgets('5: given to Emma with For empty, Done, Edit, then to James: For follows', (t) async {
      final f = folder(t);
      await t.runAsync(() async {
        await f.store.addPerson(emma);
        await f.store.addPerson(james);
      });
      final d = await keep(t, f, draftOf('done-1'));
      await pumpHome(t, f, lock: AppLock(api: NoLockApi(), startUnlocked: true));
      await tap(t, 'to-review');
      await tap(t, 'review-person-${emma.id}');
      await settle(t, frames: 60);
      await tap(t, 'review-done');
      await settle(t, frames: 60);
      await tap(t, 'read-edit');
      await tap(t, 'review-person-${james.id}');
      await settle(t, frames: 60);
      await tap(t, 'review-back');
      final row = await stored(t, f, d.id);
      expect((row.personId, row.recipient), (james.id, 'James'), reason: 'still "For Emma" on James\'s ring');
    });

    testWidgets('6: a blank entry passed along, the app closed on it: not counted at the next launch', (t) async {
      final f = folder(t);
      await keep(t, f, draftOf('blank-1', ownership: Ownership.passingOn, precision: DatePrecision.unset, entered: true)
        ..rawText = ''
        ..firstText = ''
        ..title = Strings.untitled
        ..from = '');
      await pumpHome(t, f, lock: AppLock(api: NoLockApi(), startUnlocked: true));
      expect(badge(t), '', reason: 'a blank entry is counted at launch');
      expect(await t.runAsync(() => f.store.list(ownership: Ownership.passingOn)), isEmpty);
    });
  });

  group('HOME-2: the first-run preview of a shared blessing, and the lock', () {
    const title = 'Before the mission';
    const words = 'Brother Lund, by the authority of the holy priesthood, I lay my hands upon your head.';

    testWidgets('locked on the return: nothing of it shows, to the eye or a screen reader; unlocked, it is back, file and all', (t) async {
      final h = t.ensureSemantics();
      final f = folder(t);
      final sent = Blessing(
        id: 'shared-1',
        title: title,
        from: 'Elder Park',
        utc: DateTime.utc(2025, 6, 1, 18),
        utcOffset: const Duration(hours: -6),
        place: samplePlace,
        rawText: words,
        draft: false,
      );
      final api = RefusingLock();
      final lock = AppLock(api: api);
      await pumpHome(t, f, lock: lock, share: QueuedShare([IncomingFile(bytes: BlessingRecord.of(sent).toFileBytes())]), firstRun: true);
      // the first launch from a file: the opening, "A blessing has been shared with you", the preview
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 600)));
      await settle(t);
      if (find.byKey(const Key('opening')).evaluate().isNotEmpty) await tap(t, 'opening');
      await settle(t, frames: 30);
      await tap(t, 'shared-continue');
      await settle(t, frames: 30);
      expect(find.byKey(const Key('shared-preview')), findsOneWidget);
      expect(find.text(title), findsWidgets);
      expect(spoken(t, title), isTrue);
      expect(lock.locked, isFalse);

      // away more than a minute; the face is refused
      expect(api.active, isNotNull);
      await t.runAsync(() => api.active!(const Duration(seconds: 61), true));
      await settle(t, frames: 30);
      expect(lock.locked, isTrue);
      expect(api.asked, greaterThan(0), reason: 'the phone was asked on the return');
      expect(find.text(title), findsNothing, reason: 'the shared title still shows while locked');
      expect(find.textContaining('Brother Lund'), findsNothing, reason: 'the shared words still show while locked');
      expect(spoken(t, title), isFalse, reason: 'a screen reader still reads the shared title while locked');
      expect(spoken(t, 'Brother Lund'), isFalse, reason: 'a screen reader still reads the shared words while locked');
      expect(find.byKey(const Key('shared-preview')), findsNothing);

      // unlocked: the preview is back, so the file that arrived is not lost
      api.answer = true;
      await t.runAsync(() => lock.unlock());
      await settle(t, frames: 30);
      expect(lock.locked, isFalse);
      expect(find.byKey(const Key('shared-preview')), findsOneWidget);
      expect(find.text(title), findsWidgets);
      h.dispose();
    });
  });
}

/// The link service, each stop held until the test lets it go.
class _HeldStop implements LinkService {
  final List<Completer<void>> stops = [];
  var _n = 0;
  @override
  Future<CreateResult> create(Uint8List locked) async {
    final id = 'L${(_n++).toString().padLeft(21, '0')}';
    return Created(id: id, expires: DateTime.utc(2099, 12, 16), stop: 'T' * 43);
  }

  @override
  Future<ReadResult> read(String id) async => const ReadGone();

  @override
  Future<StopResult> stop(String id, String stopToken) async {
    final c = Completer<void>();
    stops.add(c);
    await c.future;
    return StopResult.stopped;
  }
}
