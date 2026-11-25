// Home, the family menu and the sky: the defect sweep's reproductions (2026-11-25), each driven
// through the real home screen over a real SQLite store in a temporary folder.
//
//   flutter test test/home_family_test.dart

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
import 'package:upon_thy_head/people/person.dart';
import 'package:upon_thy_head/record/transcriber.dart';
import 'package:upon_thy_head/share/blessing_file.dart';
import 'package:upon_thy_head/sky/astro.dart';
import 'package:upon_thy_head/sky/sky_view.dart';
import 'package:upon_thy_head/share/share.dart';
import 'package:upon_thy_head/strings.dart';
import 'package:upon_thy_head/theme.dart';
import 'package:upon_thy_head/widgets/edge_swipe.dart';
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

Future<void> pumpHome(WidgetTester t, Folder f, {required AppLock lock, ShareApi? share, bool firstRun = false}) async {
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
