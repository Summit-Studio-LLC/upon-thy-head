// REC-3 from the recording sweep, on the test host: Begin whose recorder will not start (iOS refuses
// the audio session during a phone call) must not leave the screen saying "Listening" while nothing
// is recorded. The real home screen and recording screen, over the harness in
// recording_faults_test.dart.

import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:upon_thy_head/lock/lock.dart';
import 'package:upon_thy_head/data/blessing.dart';
import 'package:upon_thy_head/place/where.dart';
import 'package:upon_thy_head/record/recovery.dart';
import 'package:upon_thy_head/record/session.dart';
import 'package:upon_thy_head/record/transcriber.dart';
import 'package:upon_thy_head/strings.dart';
import 'package:upon_thy_head/widgets/fade.dart';

import 'recording_faults_test.dart' show folder, pumpHome, session, settle, stage, tap;

/// A microphone that answers only when the test says, and then refuses.
class SlowRefusingRecorder extends SilentRecorder {
  final List<Completer<void>> waiting = [];
  int cancels = 0;

  @override
  Future<void> start(String path) {
    final c = Completer<void>();
    waiting.add(c);
    return c.future;
  }

  @override
  Future<void> cancel() async {
    cancels++;
  }
}

/// A microphone the system will not give.
class RefusingRecorder extends SilentRecorder {
  int starts = 0, cancels = 0;

  @override
  Future<void> start(String path) async {
    starts++;
    throw PlatformException(code: 'record', message: 'Session activation failed');
  }

  @override
  Future<void> cancel() async {
    cancels++;
  }
}

void main() {
  testWidgets('REC-3: a recorder that will not start does not leave the screen saying Listening', (t) async {
    final f = folder(t);
    final rec = RefusingRecorder();
    await pumpHome(t, f, lock: AppLock(api: NoLockApi(), startUnlocked: true), recorder: rec);
    await tap(t, 'new');
    expect(stage(t, 'record'), isTrue);
    await t.runAsync(() => session(t).checkPermissions(ask: false));
    await settle(t);
    await tap(t, 'begin');
    await settle(t);
    expect(rec.starts, 1, reason: 'Begin did not ask the recorder to start');
    final s = session(t);
    expect(s.live && !s.paused, isFalse, reason: 'the recorder never started, yet the session is live and not paused');
    // the title's own fade is what shows "Listening" (hit-testing cannot see it: the screen ignores touches there)
    final title = find.ancestor(of: find.byKey(const Key('listening')), matching: find.byType(Fade)).first;
    expect(t.widget<Fade>(title).on, isFalse, reason: '"Listening" on screen with nothing being recorded');
    // what it says instead, and Begin to try again
    expect(find.text(Strings.couldNotStart), findsOneWidget);
    expect(find.byKey(const Key('begin')).hitTestable(), findsOneWidget);
    expect(rec.cancels, greaterThan(0), reason: 'the native side was not told to let go');
    // no recording note is left to rebuild a blessing that has no audio
    final notes = Directory(f.audioDir).listSync().where((e) => e.path.endsWith(RecordingNote.suffix));
    expect(notes, isEmpty);
    // Begin again tries again
    await tap(t, 'begin');
    await settle(t);
    expect(rec.starts, 2);
    expect(session(t).live, isFalse);
  });

  test('REC-3: a start that fails late ends only its own Begin, never a later one', () async {
    final dir = Directory.systemTemp.createTempSync('record_start');
    addTearDown(() => dir.deleteSync(recursive: true));
    final rec = SlowRefusingRecorder();
    final s = RecordSession(recorder: rec, audioDir: dir.path)..draft = draftBlessing(DateTime.now(), place: saltLakeTemple);
    await s.checkPermissions(ask: false);
    // the session's own steps (the note written at Begin, then start) take as long as the disk does
    Future<void> until(bool Function() ok) async {
      while (!ok()) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    }

    unawaited(s.begin());
    await until(() => rec.waiting.length == 1);
    // discarded while the first start is still in flight, then Begin again
    s.discard();
    unawaited(s.begin());
    await until(() => rec.waiting.length == 2);
    expect(s.started, isFalse, reason: 'started before the recorder said so');
    // the first start fails now: the second Begin goes on
    rec.waiting.first.completeError(Exception('Session activation failed'));
    await Future<void>.delayed(Duration.zero);
    expect(s.live, isTrue, reason: 'a late failure of the first Begin ended the second');
    expect(s.started, isFalse);
    expect(s.couldNotStart, isFalse);
    // the second fails: that one is ended, and said
    rec.waiting.last.completeError(Exception('Session activation failed'));
    await until(() => !s.live);
    expect(s.couldNotStart, isTrue);
    // a start that answers: now it is listening
    unawaited(s.begin());
    await until(() => rec.waiting.length == 3);
    expect(s.started, isFalse);
    rec.waiting.last.complete();
    await until(() => s.started);
    s.discard();
    // disposed while a start is in flight: a late failure touches nothing
    unawaited(s.begin());
    await until(() => rec.waiting.length == 4);
    s.dispose();
    rec.waiting.last.completeError(Exception('Session activation failed'));
    await Future<void>.delayed(Duration.zero);
  });

  // From PR #3 (OsintOwl): a start that answers after the recording was thrown away or closed is
  // stopped again, since the stop sent at the discard went before the recorder was listening.
  test('a start that answers after a discard or a close is stopped; a later Begin keeps the microphone', () async {
    final dir = Directory.systemTemp.createTempSync('record_start');
    addTearDown(() => dir.deleteSync(recursive: true));
    Future<void> until(bool Function() ok) async {
      while (!ok()) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    }

    for (final practice in [false, true]) {
      final rec = SlowRefusingRecorder();
      final s = RecordSession(recorder: rec, audioDir: dir.path, practice: practice)..draft = draftBlessing(DateTime.now(), place: saltLakeTemple);
      await s.checkPermissions(ask: false);
      unawaited(s.begin());
      await until(() => rec.waiting.length == 1);
      s.discard();
      final afterDiscard = rec.cancels;
      rec.waiting.single.complete();
      await until(() => rec.cancels > afterDiscard);
      expect(s.live, isFalse);
      expect(s.started, isFalse);

      // discarded, Begin again, then the first start answers: the second keeps listening
      unawaited(s.begin());
      await until(() => rec.waiting.length == 2);
      s.discard();
      unawaited(s.begin());
      await until(() => rec.waiting.length == 3);
      final beforeLate = rec.cancels;
      rec.waiting[1].complete();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(rec.cancels, beforeLate, reason: 'the first start answering stopped the second Begin');
      expect(s.live, isTrue);
      rec.waiting[2].complete();
      await until(() => s.started);
      s.discard();

      // closed while a start is in flight
      unawaited(s.begin());
      await until(() => rec.waiting.length == 4);
      s.dispose();
      final afterDispose = rec.cancels;
      rec.waiting.last.complete();
      await until(() => rec.cancels > afterDispose);
    }
  });
}
