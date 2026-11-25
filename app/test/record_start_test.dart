// REC-3 from the recording sweep, on the test host: Begin whose recorder will not start (iOS refuses
// the audio session during a phone call) must not leave the screen saying "Listening" while nothing
// is recorded. The real home screen and recording screen, over the harness in
// recording_faults_test.dart.

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:upon_thy_head/lock/lock.dart';
import 'package:upon_thy_head/record/recovery.dart';
import 'package:upon_thy_head/record/transcriber.dart';
import 'package:upon_thy_head/strings.dart';

import 'recording_faults_test.dart' show folder, pumpHome, session, settle, stage, tap;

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
    expect(find.text(Strings.listening).hitTestable(), findsNothing, reason: '"Listening" on screen with nothing being recorded');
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
}
