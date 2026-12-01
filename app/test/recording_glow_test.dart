// The golden recording glow, from PR #3 (OsintOwl), fitted here (SkyEngine.orbUniforms,
// RecordSession.level, voiceLevelFromDb): a calm breath in silence, lifting in reach and brightness
// when the microphone hears a voice, stilling when paused by a call, its reach still under Reduce
// Motion, and no rebuild of the screens at each reading.
//
//   flutter test test/recording_glow_test.dart

import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:upon_thy_head/data/blessing.dart';
import 'package:upon_thy_head/lock/lock.dart';
import 'package:upon_thy_head/place/where.dart';
import 'package:upon_thy_head/record/session.dart';
import 'package:upon_thy_head/record/transcriber.dart';
import 'package:upon_thy_head/sky/sky_engine.dart';
import 'package:upon_thy_head/sky/sky_view.dart';

import 'recording_faults_test.dart' show folder, pumpHome, session, settle, tap;

void main() {
  test('room noise at or below -50 dBFS is silence; a voice rises smoothly to full', () {
    expect(voiceLevelFromDb(double.nan), 0);
    expect(voiceLevelFromDb(double.negativeInfinity), 0);
    expect(voiceLevelFromDb(-160), 0);
    expect(voiceLevelFromDb(-50), 0);
    final quiet = voiceLevelFromDb(-38), normal = voiceLevelFromDb(-24), clear = voiceLevelFromDb(-16);
    expect(quiet, greaterThan(.10));
    expect(normal, greaterThan(quiet));
    expect(clear, greaterThan(normal));
    expect(voiceLevelFromDb(-14), closeTo(1, 1e-9));
    expect(voiceLevelFromDb(-3), 1);
  });

  test('the session\'s level follows the microphone only while live and not paused, and notifies no one else', () async {
    final dir = Directory.systemTemp.createTempSync('rec-level');
    addTearDown(() => dir.deleteSync(recursive: true));
    final rec = SilentRecorder();
    final s = RecordSession(recorder: rec, audioDir: dir.path, practice: true)..draft = draftBlessing(DateTime.now(), place: saltLakeTemple);
    addTearDown(s.dispose);
    await s.checkPermissions(ask: false);
    await s.begin();
    expect(s.live, isTrue);
    var notified = 0;
    s.addListener(() => notified++);
    rec.emitDb(-20);
    await Future<void>.delayed(Duration.zero);
    expect(s.level.value, greaterThan(.6));
    expect(notified, 0, reason: 'a reading rebuilt the screens');
    // a call: at once to zero, and readings meanwhile are ignored
    rec.emitPaused(true);
    await Future<void>.delayed(Duration.zero);
    expect(s.level.value, 0);
    rec.emitDb(-15);
    await Future<void>.delayed(Duration.zero);
    expect(s.level.value, 0);
    rec.emitPaused(false);
    await Future<void>.delayed(Duration.zero);
    rec.emitDb(-18);
    await Future<void>.delayed(Duration.zero);
    expect(s.level.value, greaterThan(.75));
    s.discard();
    expect(s.level.value, 0);
  });

  test('the glow rises fast and settles slowly, keeps its reach under Reduce Motion, and dims in a call', () {
    final e = SkyEngine(const [])
      ..setView(SkyView.record)
      ..snap();
    final silent = e.orbUniforms();
    e.voice = .85;
    for (var i = 0; i < 15; i++) {
      e.step(1 / 60);
    }
    expect(e.voiceShown, greaterThan(.75), reason: 'a quarter of a second of voice');
    final speaking = e.orbUniforms();
    expect(speaking.radius, greaterThan(silent.radius + .06));
    expect(speaking.strength, greaterThan(silent.strength + .35));
    final peak = e.voiceShown;
    e.voice = 0;
    for (var i = 0; i < 9; i++) {
      e.step(1 / 60);
    }
    expect(e.voiceShown, inExclusiveRange(.35, peak), reason: 'it lingers between words');
    e.reduceMotion = true;
    e.voiceShown = 0;
    final stillSilent = e.orbUniforms();
    e.voiceShown = .9;
    final stillSpeaking = e.orbUniforms();
    expect(stillSpeaking.radius, closeTo(stillSilent.radius, 1e-9), reason: 'no movement under Reduce Motion');
    expect(stillSpeaking.strength, greaterThan(stillSilent.strength + .35));
    e
      ..reduceMotion = false
      ..recordingPaused = true;
    for (var i = 0; i < 60; i++) {
      e.step(1 / 60);
    }
    expect(e.voiceShown, lessThan(.05));
    expect(e.orbUniforms().strength, lessThan(silent.strength * .6));
  });

  testWidgets('the home screen hands the microphone\'s level and a call\'s pause to the sky', (t) async {
    final f = folder(t);
    final rec = SilentRecorder();
    await pumpHome(t, f, lock: AppLock(api: NoLockApi(), startUnlocked: true), recorder: rec);
    await tap(t, 'new');
    await t.runAsync(() => session(t).checkPermissions(ask: false));
    await settle(t);
    await tap(t, 'begin');
    expect(session(t).live, isTrue);
    final engine = t.widget<SkyWidget>(find.byKey(const Key('sky'))).engine;
    final quiet = engine.orbUniforms().strength;
    rec.emitDb(-18);
    await settle(t, frames: 12);
    expect(engine.voiceShown, greaterThan(.65));
    expect(engine.orbUniforms().strength, greaterThan(quiet + .25));
    rec.emitPaused(true);
    await settle(t, frames: 20);
    expect(engine.recordingPaused, isTrue);
    expect(engine.voice, 0);
  });
}
