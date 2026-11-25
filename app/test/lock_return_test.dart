// The return after more than a minute away locks at once, before the phone has answered whether it
// still has a passcode, so a slow answer never leaves the last page showing (home_screen.dart
// `_onActive`; AND-3 and STORE-4 of the 2026-11-25 sweep). Driven through the real home screen
// over a real SQLite store in a temporary folder.
//
//   flutter test test/lock_return_test.dart

import 'dart:async';
import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart' as m;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:upon_thy_head/data/samples.dart';
import 'package:upon_thy_head/data/store.dart';
import 'package:upon_thy_head/home/home_screen.dart';
import 'package:upon_thy_head/lock/lock.dart';
import 'package:upon_thy_head/record/transcriber.dart';
import 'package:upon_thy_head/theme.dart';

/// A phone with Face ID whose answer to "what can unlock you?" is held back after the first, as a
/// busy phone's can be, and whose return to the front the test calls.
class SlowLock implements LockApi {
  Future<void> Function(Duration away, bool background)? active;
  int calls = 0;
  Completer<LockMethod>? held;

  @override
  Future<LockMethod> method() {
    if (++calls == 1) return Future.value(LockMethod.faceId);
    return (held = Completer<LockMethod>()).future;
  }

  @override
  Future<bool> authenticate(String reason) async => false;
  @override
  Future<void> cover(bool on) async {}
  @override
  Future<String> version() async => '';
  @override
  set onActive(Future<void> Function(Duration away, bool background)? f) => active = f;
}

Future<void> settle(WidgetTester t, {int frames = 40}) async {
  for (var i = 0; i < frames; i++) {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
    await t.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  testWidgets('away 70 s with a slow answer from the phone: locked before it answers', (t) async {
    final dir = Directory.systemTemp.createTempSync('lock_return');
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
    await t.runAsync(() => seedSamplesIfEmpty(store));
    HomeScreen.debugSkipFirstRun = true;
    addTearDown(() => HomeScreen.debugSkipFirstRun = false);
    t.view.physicalSize = const Size(402, 874) * 3;
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);

    final api = SlowLock();
    final lock = AppLock(api: api, startUnlocked: true);
    await t.runAsync(() async {
      await t.pumpWidget(MediaQuery(
        data: const MediaQueryData(size: Size(402, 874), devicePixelRatio: 3),
        child: CupertinoApp(
          localizationsDelegates: const [m.DefaultMaterialLocalizations.delegate, DefaultCupertinoLocalizations.delegate, DefaultWidgetsLocalizations.delegate],
          home: HomeScreen(
            palette: Palette.lamplight,
            store: store,
            lock: lock,
            recorder: SilentRecorder(),
            transcriber: const SilentTranscriber(),
          ),
        ),
      ));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await settle(t);
    expect(lock.active, isTrue, reason: 'the lock is on and the phone has Face ID');
    expect(lock.locked, isFalse, reason: 'started unlocked, as just unlocked');
    expect(api.active, isNotNull);

    // back after 70 s; the phone's answer to the recheck does not come
    final back = api.active!(const Duration(seconds: 70), true);
    await settle(t, frames: 10);
    expect(api.held, isNotNull, reason: 'the recheck is waiting on the phone');
    expect(lock.locked, isTrue, reason: 'locked before the phone answered: nothing of the last page may show meanwhile');

    // the phone answers; still locked
    api.held!.complete(LockMethod.faceId);
    await settle(t, frames: 10);
    await t.runAsync(() => back.timeout(const Duration(seconds: 5)));
    expect(lock.locked, isTrue);
  });

  testWidgets('away 70 s, and the passcode was removed meanwhile: unlocked again once the phone says so', (t) async {
    final dir = Directory.systemTemp.createTempSync('lock_return');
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
    HomeScreen.debugSkipFirstRun = true;
    addTearDown(() => HomeScreen.debugSkipFirstRun = false);
    final api = SlowLock();
    final lock = AppLock(api: api, startUnlocked: true);
    await t.runAsync(() async {
      await t.pumpWidget(CupertinoApp(
        localizationsDelegates: const [m.DefaultMaterialLocalizations.delegate, DefaultCupertinoLocalizations.delegate, DefaultWidgetsLocalizations.delegate],
        home: HomeScreen(palette: Palette.lamplight, store: store, lock: lock, recorder: SilentRecorder(), transcriber: const SilentTranscriber()),
      ));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await settle(t);
    final back = api.active!(const Duration(seconds: 70), true);
    await settle(t, frames: 10);
    expect(lock.locked, isTrue);
    api.held!.complete(LockMethod.none);
    await settle(t, frames: 10);
    await t.runAsync(() => back.timeout(const Duration(seconds: 5)));
    expect(lock.locked, isFalse, reason: 'a phone with no passcode cannot lock the app, as before');
  });
}
