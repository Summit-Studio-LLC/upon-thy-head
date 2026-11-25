// The real home screen on the test host: an SQLite store in a temporary folder, the app's own
// stand-ins for the microphone, speech, lock and share sheet, and the support folder pointed at the
// same temporary folder. For the defect sweep's reproductions (test/home_data_loss_test.dart).

import 'dart:async';
import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart' as m;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:upon_thy_head/data/store.dart';
import 'package:upon_thy_head/home/home_screen.dart';
import 'package:upon_thy_head/lock/lock.dart';
import 'package:upon_thy_head/record/transcriber.dart';
import 'package:upon_thy_head/share/links.dart';
import 'package:upon_thy_head/share/share.dart';
import 'package:upon_thy_head/theme.dart';

/// Words held until the test lets them go.
class HeldTranscriber implements Transcriber {
  final List<Completer<Transcript>> waiting = [];
  final List<String> asked = [];

  @override
  Future<Transcript> transcribe(String path, SpeechLanguage language) {
    asked.add(path);
    final c = Completer<Transcript>();
    waiting.add(c);
    return c.future;
  }

  void release(String words) {
    for (final c in waiting) {
      if (!c.isCompleted) c.complete(Transcript(text: words));
    }
    waiting.clear();
  }

  /// The phone's speech answers with an error.
  void fail() {
    for (final c in waiting) {
      if (!c.isCompleted) c.completeError(StateError('speech failed'));
    }
    waiting.clear();
  }
}

class Home {
  Home(this.dir, this.store);
  final Directory dir;
  final SqliteBlessingStore store;
  String get audioDir => p.join(dir.path, 'audio');
  String get dbPath => p.join(dir.path, 'blessings.sqlite');
}

/// A temporary folder, its store and the support folder answering to it. Closed and removed at the end.
Home homeFolder(WidgetTester t) {
  final dir = Directory.systemTemp.createTempSync('home');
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
  return Home(dir, store);
}

/// The home screen over [h]'s store, unlocked, past the first run.
Future<void> pumpHome(WidgetTester t, Home h, {Transcriber? transcriber, Recorder? recorder, ShareApi? share, Links? links}) async {
  HomeScreen.debugSkipFirstRun = true;
  addTearDown(() => HomeScreen.debugSkipFirstRun = false);
  t.view.physicalSize = const Size(402, 874) * 3;
  t.view.devicePixelRatio = 3;
  addTearDown(t.view.reset);
  await t.runAsync(() async {
    // the app's support folder is this test's own: never the host's, whose audio recovery would tidy
    expect((await getApplicationSupportDirectory()).path, h.dir.path, reason: 'the support folder is not the test\'s');
    await t.pumpWidget(MediaQuery(
      data: const MediaQueryData(size: Size(402, 874), devicePixelRatio: 3),
      child: CupertinoApp(
        localizationsDelegates: const [m.DefaultMaterialLocalizations.delegate, DefaultCupertinoLocalizations.delegate, DefaultWidgetsLocalizations.delegate],
        home: HomeScreen(
          palette: Palette.lamplight,
          store: h.store,
          lock: AppLock(api: NoLockApi(), startUnlocked: true),
          recorder: recorder ?? SilentRecorder(),
          transcriber: transcriber ?? const SilentTranscriber(),
          share: share,
          links: links,
        ),
      ),
    ));
    await Future<void>.delayed(const Duration(milliseconds: 300));
  });
  await settle(t);
}

/// Frames and real time for the store's and the files' own futures.
Future<void> settle(WidgetTester t, {int frames = 40}) async {
  for (var i = 0; i < frames; i++) {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
    await t.pump(const Duration(milliseconds: 50));
  }
}

Future<void> tap(WidgetTester t, String key) async {
  final f = find.byKey(Key(key));
  expect(f, findsWidgets, reason: 'no $key on screen');
  await t.tap(f.first, warnIfMissed: false);
  await settle(t);
}
