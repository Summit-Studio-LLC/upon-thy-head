// The recording sweep's reproductions on the test host: the real home screen and recording screen
// over an SQLite store in a temporary folder, with stand-ins for the microphone, the lock and the
// join of a recovered recording. Synthetic data only.
//
//   REC-5: the after-Amen screen shows nothing of the blessing while the app is locked.
//   REC-7: "Review now" on the recovered sheet opens the draft on its own ring.

import 'dart:convert';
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
import 'package:upon_thy_head/place/where.dart';
import 'package:upon_thy_head/record/record_screen.dart';
import 'package:upon_thy_head/record/recovery.dart';
import 'package:upon_thy_head/record/session.dart';
import 'package:upon_thy_head/record/transcriber.dart';
import 'package:upon_thy_head/sky/sky_view.dart';
import 'package:upon_thy_head/strings.dart';
import 'package:upon_thy_head/theme.dart';
import 'package:upon_thy_head/widgets/fade.dart';

/// The join of a recovered recording: its part becomes `<id>.m4a`.
class PartJoiner implements AudioJoiner {
  @override
  Future<String?> join(String audioDir, String id) async {
    final part = File(p.join(audioDir, '$id.part1.aac'));
    if (!part.existsSync()) return null;
    part.renameSync(p.join(audioDir, '$id.m4a'));
    return '$id.m4a';
  }
}

class Folder {
  Folder(this.dir, this.store);
  final Directory dir;
  final SqliteBlessingStore store;
  String get audioDir => p.join(dir.path, 'audio');
}

/// A temporary folder, its store, and the support folder answering to it.
Folder folder(WidgetTester t) {
  final dir = Directory.systemTemp.createTempSync('recording_faults');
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

Future<void> settle(WidgetTester t, {int frames = 40}) async {
  for (var i = 0; i < frames; i++) {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
    await t.pump(const Duration(milliseconds: 50));
  }
}

Future<void> pumpHome(WidgetTester t, Folder f, {required AppLock lock, Recorder? recorder}) async {
  HomeScreen.debugSkipFirstRun = true;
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
          recorder: recorder ?? SilentRecorder(),
          transcriber: const SilentTranscriber(),
          joiner: PartJoiner(),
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

bool stage(WidgetTester t, String name) => t.widget<Fade>(find.byKey(Key('stage-$name'))).on;
RecordSession session(WidgetTester t) => t.widget<RecordLayer>(find.byType(RecordLayer)).session;

/// Every text on screen and every label a screen reader is given.
List<String> everythingSaid(WidgetTester t) {
  final out = <String>[for (final w in t.widgetList<Text>(find.byType(Text))) w.data ?? w.textSpan?.toPlainText() ?? ''];
  void walk(SemanticsNode n) {
    final d = n.getSemanticsData();
    out
      ..add(d.label)
      ..add(d.value)
      ..add(d.hint);
    n.visitChildren((c) {
      walk(c);
      return true;
    });
  }

  final root = t.binding.renderViews.first.owner!.semanticsOwner!.rootSemanticsNode;
  expect(root, isNotNull, reason: 'no semantics tree to read');
  walk(root!);
  return out;
}

void main() {
  testWidgets('REC-5: after Amen while locked, nothing of the blessing shows, to a screen reader either', (t) async {
    final f = folder(t);
    final handle = t.ensureSemantics();
    // a passcode lock; the unlock question at launch is cancelled
    final lock = AppLock(api: NoLockApi(methodIs: LockMethod.passcode, answer: false));
    await pumpHome(t, f, lock: lock);
    expect(lock.locked, isTrue);
    await tap(t, 'new');
    expect(stage(t, 'record'), isTrue);
    await t.runAsync(() => session(t).checkPermissions(ask: false));
    await settle(t);
    await tap(t, 'begin');
    expect(session(t).live, isTrue);
    final d = session(t).draft!;
    // past the first ten seconds, then hold Amen
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10600)));
    await t.pump(const Duration(milliseconds: 50));
    expect(session(t).amen, isTrue);
    final g = await t.startGesture(t.getCenter(find.byKey(const Key('hold'))));
    for (var i = 0; i < 24; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
    await g.up();
    await settle(t, frames: 60);
    expect(stage(t, 'after'), isTrue, reason: 'no after-Amen screen');
    expect(lock.locked, isTrue);
    final when = Strings.dayAndTime(d.local);
    final said = everythingSaid(t).where((s) => s.contains(when)).toList();
    expect(said, isEmpty, reason: 'the blessing\'s day and time ("$when") show while locked');
    handle.dispose();
  });

  testWidgets('REC-7: Review now on the recovered sheet opens a draft kept for me while Emma\'s ring shows', (t) async {
    final f = folder(t);
    final emma = Person(id: 'emma-rec7', name: 'Emma');
    await t.runAsync(() async {
      await f.store.addPerson(emma);
      // Emma's ring was the one showing last
      File(p.join(f.dir.path, 'settings.json')).writeAsStringSync(jsonEncode({'sky': emma.id}));
      // recorded from the locked sky (so the person's own), the app killed: its note and its part
      final began = DateTime.now().subtract(const Duration(minutes: 3));
      final note = RecordingNote(id: newBlessingId(), began: began.toUtc(), utcOffset: began.timeZoneOffset, place: saltLakeTemple, language: 'en');
      await note.write(f.audioDir);
      File(p.join(f.audioDir, '${note.id}.part1.aac')).writeAsBytesSync(List.filled(2048, 1));
    });
    await pumpHome(t, f, lock: AppLock(api: NoLockApi(), startUnlocked: true));
    final drafts = await t.runAsync(() => f.store.list());
    expect(drafts!.where((b) => b.draft), hasLength(1), reason: 'the recording was not recovered');
    final kept = drafts.firstWhere((b) => b.draft);
    expect(kept.personId, '');
    expect(find.byKey(const Key('recovered-review')).hitTestable(), findsOneWidget, reason: 'no recovered sheet');
    await tap(t, 'recovered-review');
    await settle(t, frames: 60);
    expect(find.byKey(const Key('recovered-sheet')).hitTestable(), findsNothing);
    expect(stage(t, 'read') || stage(t, 'review'), isTrue, reason: 'the sheet went away and no review page opened');
    final engine = t.widget<SkyWidget>(find.byKey(const Key('sky'))).engine;
    expect(engine.blessings[engine.focus].id, kept.id, reason: 'the page is not over the recovered draft');
  });
}
