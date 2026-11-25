// Phone check, on the test host, with the method channels answered by the test.
// The page is built either way; PHONE_CHECK only adds the Settings row.
//
// SPEECH-3: pop the page while a check is still waiting, then start a recording the way a
// blessing would. The diagnostic must not start, stop or cancel the real recorder after that.
// SPEECH-12: the new engine returning no words must not be reported as working.

import 'dart:async';
import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
// Transitive on purpose: the test stands a folder in front of path_provider, and pubspec is not ours to edit.
// ignore: depend_on_referenced_packages
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:upon_thy_head/check/check_page.dart';
import 'package:upon_thy_head/check/checks.dart';
import 'package:upon_thy_head/record/speech.dart';
import 'package:upon_thy_head/theme.dart';

const _speech = MethodChannel('upon_thy_head/speech');
const _check = MethodChannel('upon_thy_head/check');
const _lock = MethodChannel('upon_thy_head/lock');
const _player = MethodChannel('upon_thy_head/player');
const _location = MethodChannel('upon_thy_head/location');

/// A blessing's recording, started by the test after the page has closed.
const _realBlessing = '/blessings/real.m4a';

const _recorderCalls = {'start', 'stop', 'cancel'};

class _SpeechCall {
  _SpeechCall(this.method, this.path, this.afterClose);
  final String method;
  final String? path;
  final bool afterClose;

  bool get fromDiagnostic => afterClose && _recorderCalls.contains(method) && !(method == 'start' && path == _realBlessing);

  @override
  String toString() => '$method${path == null ? '' : ' $path'}${afterClose ? ' after close' : ''}';
}

class _Host implements CheckHost {
  @override
  void showOver(Widget? w) {}

  bool isOpen = true;

  @override
  bool get open => isOpen;
}

/// path_provider on this host would answer with the Mac's real folders.
class _Folders extends PathProviderPlatform {
  _Folders(this.root);
  final String root;

  @override
  Future<String?> getTemporaryPath() async => '$root/tmp';
  @override
  Future<String?> getApplicationSupportPath() async => '$root/support';
  @override
  Future<String?> getLibraryPath() async => '$root/library';
  @override
  Future<String?> getApplicationDocumentsPath() async => '$root/docs';
  @override
  Future<String?> getApplicationCachePath() async => '$root/cache';
  @override
  Future<String?> getDownloadsPath() async => '$root/downloads';
}

Map<String, Object?> _device() => {
      'simulated': '',
      'simulatorName': '',
      'machine': 'iPhone17,1',
      'system': 'iOS 26.0',
      'fps': 60,
      'free': 50000000000,
      'total': 128000000000,
      'memory': 8000000000,
    };

Map<String, Object?> _engines({required bool available, String enUs = 'installed'}) => {
      'analyzer': {
        'present': available,
        'isAvailable': available,
        'locales': {'en-US': enUs, 'es-US': 'unsupported', 'es-MX': 'unsupported', 'es-ES': 'unsupported'},
      },
      'recognizer': {'en-US': 'on-device', 'es-US': 'on-device', 'es-MX': 'on-device', 'es-ES': 'on-device'},
      'chosen': {
        'en': {'engine': available ? 'analyzer' : 'recognizer', 'locale': 'en-US'},
        'es': {'engine': 'recognizer', 'locale': 'es-MX'},
      },
      'model': {'available': false, 'reason': 'system'},
    };

void _mock(MethodChannel channel, Future<Object?> Function(MethodCall call) handler) {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, handler);
}

void _clearChannels() {
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  for (final c in [_speech, _check, _lock, _player, _location]) {
    messenger.setMockMethodCallHandler(c, null);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('SPEECH-3: a closed phone check does not touch the recorder', (tester) async {
    final root = Directory.systemTemp.createTempSync('phone_check');
    for (final name in ['tmp', 'support', 'docs', 'cache', 'library', 'downloads']) {
      Directory('${root.path}/$name').createSync();
    }
    final previousPaths = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _Folders(root.path);
    addTearDown(() {
      PathProviderPlatform.instance = previousPaths;
      _clearChannels();
      root.deleteSync(recursive: true);
    });

    // NativeSpeech installs its own handler the first time it is used. Put the mock on after that.
    NativeSpeech.instance;
    final calls = <_SpeechCall>[];
    var closed = false;
    final gate = Completer<Map<String, Object?>>();
    var devices = 0;

    _mock(_speech, (call) async {
      final path = call.arguments is Map ? (call.arguments as Map)['path'] as String? : null;
      calls.add(_SpeechCall(call.method, path, closed));
      return switch (call.method) {
        'permissions' => {'microphone': 'granted', 'speech': 'denied', 'microphoneAskAgain': false},
        'stop' => '$root/tmp/microphone-out.m4a',
        _ => null,
      };
    });
    _mock(_check, (call) async {
      switch (call.method) {
        case 'device':
          devices++;
          // Check 1. Held until the page has been popped and a blessing has started recording.
          if (devices == 1) return gate.future;
          return _device();
        case 'engines':
          return _engines(available: false);
        case 'audio':
          return {'en': '${root.path}/en.m4a', 'es': '${root.path}/es.m4a'};
        case 'speechAuth':
          return 'denied';
        case 'askMicrophone':
          return 'granted';
        case 'inspect':
          return {'seconds': 1.0, 'format': 'aac', 'sampleRate': 32000, 'channels': 1, 'bytes': 4000, 'peak': -12.0};
        case 'partSeconds':
          return {'seconds': 8.0, 'bytes': 12000};
        case 'backupExcluded':
          return true;
        case 'log':
          return null;
        default:
          return null;
      }
    });
    _mock(_lock, (call) async => call.method == 'version' ? 'test' : 'passcode');
    _mock(_player, (call) async => switch (call.method) { 'load' => 1.0, 'play' => true, _ => null });
    _mock(_location, (call) async => call.method == 'status' ? 'denied' : null);

    final nav = GlobalKey<NavigatorState>();
    await tester.pumpWidget(CupertinoApp(navigatorKey: nav, home: const SizedBox.shrink()));
    unawaited(nav.currentState!.push(CupertinoPageRoute<void>(builder: (_) => const PhoneCheckPage(palette: Palette.lamplight))));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(PhoneCheckPage), findsOneWidget);
    expect(gate.isCompleted, isFalse);

    await tester.tap(find.byKey(const Key('check-back')));
    for (var i = 0; i < 10 && find.byType(PhoneCheckPage).evaluate().isNotEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    if (find.byType(PhoneCheckPage).evaluate().isNotEmpty) {
      // The back button asks the navigator to pop. If that route is still up, drop the tree:
      // that is the same State.dispose the pop ends in.
      await tester.pumpWidget(const SizedBox.shrink());
    }
    expect(find.byType(PhoneCheckPage), findsNothing, reason: 'the page was popped');

    closed = true;
    await NativeSpeech.instance.start(_realBlessing);
    gate.complete(_device());
    await tester.pump();
    // Fake time, long enough for the cut-off's wait and for a check that is still blocked
    // on real file IO to hit its own limit and let the next check run.
    await tester.pump(const Duration(minutes: 6));

    final leaked = [for (final c in calls) if (c.fromDiagnostic) c.toString()];
    expect(leaked, isEmpty, reason: 'speech calls: $calls');
  });

  testWidgets('SPEECH-3: a check that ran past its limit cannot touch the recorder during the next one', (tester) async {
    final root = Directory.systemTemp.createTempSync('phone_check');
    for (final name in ['tmp', 'support', 'docs', 'cache', 'library', 'downloads']) {
      Directory('${root.path}/$name').createSync();
    }
    final previousPaths = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _Folders(root.path);
    addTearDown(() {
      PathProviderPlatform.instance = previousPaths;
      _clearChannels();
      root.deleteSync(recursive: true);
    });

    // NativeSpeech installs its own handler the first time it is used. Put the mock on after that.
    NativeSpeech.instance;
    final calls = <_SpeechCall>[];
    var closed = false;
    final gate = Completer<String>();
    var mics = 0;

    _mock(_speech, (call) async {
      final path = call.arguments is Map ? (call.arguments as Map)['path'] as String? : null;
      calls.add(_SpeechCall(call.method, path, closed));
      return switch (call.method) {
        'permissions' => {'microphone': 'granted', 'speech': 'denied', 'microphoneAskAgain': false},
        'stop' => '$root/tmp/microphone-out.m4a',
        _ => null,
      };
    });
    _mock(_check, (call) async {
      switch (call.method) {
        case 'device':
          return _device();
        case 'engines':
          return _engines(available: false);
        case 'audio':
          return {'en': '${root.path}/en.m4a', 'es': '${root.path}/es.m4a'};
        case 'speechAuth':
          return 'denied';
        case 'askMicrophone':
          // Check 5 is held past its three-minute limit; check 6 is answered.
          return ++mics == 1 ? gate.future : 'granted';
        case 'inspect':
          return {'seconds': 1.0, 'format': 'aac', 'sampleRate': 32000, 'channels': 1, 'bytes': 4000, 'peak': -12.0};
        case 'partSeconds':
          return {'seconds': 8.0, 'bytes': 12000};
        case 'backupExcluded':
          return true;
        case 'log':
          return null;
        default:
          return null;
      }
    });
    _mock(_lock, (call) async => call.method == 'version' ? 'test' : 'passcode');
    _mock(_player, (call) async => switch (call.method) { 'load' => 1.0, 'play' => true, _ => null });
    _mock(_location, (call) async => call.method == 'status' ? 'denied' : null);

    final nav = GlobalKey<NavigatorState>();
    await tester.pumpWidget(CupertinoApp(navigatorKey: nav, home: const SizedBox.shrink()));
    unawaited(nav.currentState!.push(CupertinoPageRoute<void>(builder: (_) => const PhoneCheckPage(palette: Palette.lamplight))));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(PhoneCheckPage), findsOneWidget);
    // every check up to 5 finishes or runs out of time; 5 waits for its microphone past its limit;
    // check 6 then records
    for (var i = 0; i < 40 && !calls.any((c) => c.path?.endsWith('phone-check-cutoff.m4a') ?? false); i++) {
      await tester.pump(const Duration(seconds: 30));
    }
    expect(mics, 2, reason: 'check 6 asked for the microphone after check 5 ran out of time: $calls');
    closed = true; // from here, any recorder call from check 5 is the defect
    gate.complete('granted');
    // check 5 makes its file with real IO, which fake time does not run
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump(const Duration(seconds: 1));
    }
    await tester.pump(const Duration(minutes: 1));
    final late = [for (final c in calls) if (c.afterClose && (c.path?.endsWith('microphone.m4a') ?? false)) c.toString()];
    expect(late, isEmpty, reason: 'speech calls: $calls');
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(minutes: 1));
  });

  testWidgets('SPEECH-12: an empty transcript is not the new engine working', (tester) async {
    addTearDown(_clearChannels);
    NativeSpeech.instance;
    _mock(_speech, (call) async => call.method == 'permissions' ? {'microphone': 'granted', 'speech': 'denied'} : null);
    _mock(_location, (call) async => 'denied');
    _mock(_check, (call) async {
      switch (call.method) {
        case 'speechAuth':
          return 'denied';
        case 'engines':
          return _engines(available: true, enUs: 'installed');
        case 'audio':
          return {'en': '/tmp/en.m4a', 'es': '/tmp/es.m4a'};
        case 'transcribe':
          return {'text': '', 'locale': 'en-US', 'seconds': 38.0, 'ms': 1000};
        default:
          return null;
      }
    });

    final outcome = await phoneChecks().firstWhere((c) => c.number == 4).body(_Host());
    final lines = outcome.lines.join('\n');
    expect(lines, contains('it did not work'));
    expect(lines, isNot(contains(': it works')));
    expect(lines, isNot(contains('the app can write words with the new engine without asking')));
  });

  testWidgets('SPEECH-3: closing the page mid-recording stops the check\'s recording at once, and nothing after', (tester) async {
    final root = Directory.systemTemp.createTempSync('phone_check');
    for (final name in ['tmp', 'support', 'docs', 'cache', 'library', 'downloads']) {
      Directory('${root.path}/$name').createSync();
    }
    final previousPaths = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _Folders(root.path);
    addTearDown(() {
      PathProviderPlatform.instance = previousPaths;
      _clearChannels();
      root.deleteSync(recursive: true);
    });
    NativeSpeech.instance;
    final calls = <String>[];
    _mock(_speech, (call) async {
      final path = call.arguments is Map ? (call.arguments as Map)['path'] as String? : null;
      calls.add('${call.method}${path == null ? '' : ' ${path.split('/').last}'}');
      return null;
    });
    _mock(_check, (call) async => call.method == 'askMicrophone' ? 'granted' : {'seconds': 8.0, 'bytes': 12000});

    final host = _Host();
    final run = phoneChecks().firstWhere((c) => c.number == 6).body(host);
    await tester.pump(const Duration(seconds: 2));
    expect(calls, ['start phone-check-cutoff.m4a'], reason: 'the cut-off check is recording');
    // the page closes (what PhoneCheckPageState.dispose does), then a blessing starts
    host.isOpen = false;
    await releaseCheckAudio();
    await NativeSpeech.instance.start(_realBlessing);
    await tester.pump(const Duration(seconds: 20));
    final outcome = await run;
    expect(calls, ['start phone-check-cutoff.m4a', 'cancel', 'start real.m4a'],
        reason: 'the check\'s own recording is cancelled as the page closes; the blessing is never touched');
    expect(outcome.lines.join(), contains('closed'));
  });
}
