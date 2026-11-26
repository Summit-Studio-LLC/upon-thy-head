// The native recovery of a recording, driven through the real channel on a simulator or emulator
// (NativeSpeech.join, which every launch's recovery calls). Synthetic tones only, nothing played aloud.
//
//   flutter test integration_test/recording_faults_test.dart -d <simulator or emulator>
//
// REC-4: after Amen joins the parts into `<id>.m4a`, the parts are removed one by one. A kill in the
// middle of that leaves the whole `.m4a`, its note and a later part. The next launch must keep the
// whole recording, not rebuild it from the part that was left.

import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:upon_thy_head/record/speech.dart';

import 'audio/tones.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late Directory dir;
  final speech = NativeSpeech.instance;
  const id = 'rec4-test';
  File file(String name) => File(p.join(dir.path, name));
  Future<double> seconds(String name) => speech.seconds(file(name).path);
  List<String> names() => [for (final e in dir.listSync()) if (e is File) p.basename(e.path)]..sort();
  // what recovery could not read and kept, never deleted (SpeechChannel.swift `unreadable`)
  File aside(String name) => File(p.join(dir.path, 'unreadable', name));
  List<String> asideNames() => Directory(p.join(dir.path, 'unreadable')).existsSync()
      ? ([for (final e in Directory(p.join(dir.path, 'unreadable')).listSync()) p.basename(e.path)]..sort())
      : <String>[];

  setUp(() async {
    dir = Directory(p.join((await getApplicationSupportDirectory()).path, 'recording_faults'));
    if (dir.existsSync()) dir.deleteSync(recursive: true);
    dir.createSync(recursive: true);
  });
  tearDown(() => dir.deleteSync(recursive: true));

  testWidgets('REC-4: a kill while the parts were being removed keeps the whole recording', (tester) async {
    file('$id.part1.aac').writeAsBytesSync(base64Decode(toneOne));
    file('$id.part2.aac').writeAsBytesSync(base64Decode(toneTwo));
    final one = await seconds('$id.part1.aac'), two = await seconds('$id.part2.aac');
    expect(one, greaterThan(two + 0.5), reason: 'the two tones must differ in length: $one, $two');
    // the join as at Amen (or at a launch), complete
    expect(await speech.join(dir.path, id), '$id.m4a');
    final whole = await seconds('$id.m4a');
    expect(whole, closeTo(one + two, 0.3), reason: 'the joined file is both parts');
    expect(names(), ['$id.m4a']);
    // killed after the join and before any part was removed: the whole file beside every part
    file('$id.part1.aac').writeAsBytesSync(base64Decode(toneOne));
    file('$id.part2.aac').writeAsBytesSync(base64Decode(toneTwo));
    expect(await speech.join(dir.path, id), '$id.m4a');
    expect(await seconds('$id.m4a'), closeTo(whole, 0.05), reason: 'a whole join beside all its parts was not kept');
    expect(names(), ['$id.m4a']);
    // killed after part 1 was removed and before part 2 was: the whole file and part 2 are left
    file('$id.part2.aac').writeAsBytesSync(base64Decode(toneTwo));
    expect(await speech.join(dir.path, id), '$id.m4a');
    final kept = await seconds('$id.m4a');
    // ignore: avoid_print
    print('REC-4 parts $one + $two s; joined $whole s; after the relaunch $kept s');
    expect(kept, closeTo(whole, 0.05), reason: 'the whole recording was replaced by its last part ($kept s of $whole s)');
    expect(names(), ['$id.m4a'], reason: 'the part left behind is removed');
  });

  testWidgets('REC-4: twenty parts, a short first one removed: the whole recording is kept', (tester) async {
    // nineteen interruptions, the first just after Begin: a join measures a little short of each
    // part, so the leftover parts must not outweigh a whole join with one short part already gone
    List<int> tone(int n) => base64Decode(n == 1 ? toneShort : toneTwo);
    for (var n = 1; n <= 20; n++) {
      file('$id.part$n.aac').writeAsBytesSync(tone(n));
    }
    expect(await speech.join(dir.path, id), '$id.m4a');
    final whole = await seconds('$id.m4a');
    for (var n = 2; n <= 20; n++) {
      file('$id.part$n.aac').writeAsBytesSync(tone(n));
    }
    expect(await speech.join(dir.path, id), '$id.m4a');
    final kept = await seconds('$id.m4a');
    // ignore: avoid_print
    print('REC-4 twenty parts joined $whole s; after the relaunch $kept s');
    expect(kept, closeTo(whole, 0.05), reason: 'the short first part was lost ($kept s of $whole s)');
    expect(names(), ['$id.m4a']);
  });

  testWidgets('REC-4: a join cut short is made again from every part, and the cut file kept aside', (tester) async {
    file('$id.part1.aac').writeAsBytesSync(base64Decode(toneOne));
    file('$id.part2.aac').writeAsBytesSync(base64Decode(toneTwo));
    final one = await seconds('$id.part1.aac'), two = await seconds('$id.part2.aac');
    // a real join, then only its first half on disk, as an export killed halfway leaves it
    expect(await speech.join(dir.path, id), '$id.m4a');
    final bytes = file('$id.m4a').readAsBytesSync();
    file('$id.m4a').writeAsBytesSync(bytes.sublist(0, bytes.length ~/ 2));
    file('$id.part1.aac').writeAsBytesSync(base64Decode(toneOne));
    file('$id.part2.aac').writeAsBytesSync(base64Decode(toneTwo));
    expect(await speech.join(dir.path, id), '$id.m4a');
    expect(await seconds('$id.m4a'), closeTo(one + two, 0.3));
    // the half that does not open is never deleted for being unreadable: it is kept aside
    expect(names(), ['$id.m4a']);
    expect(asideNames(), ['$id.unreadable.m4a']);
    expect(aside('$id.unreadable.m4a').readAsBytesSync(), bytes.sublist(0, bytes.length ~/ 2));
  });

  testWidgets('REC-4: a join finished but not yet moved into place is made again from the parts', (tester) async {
    file('$id.part1.aac').writeAsBytesSync(base64Decode(toneOne));
    file('$id.part2.aac').writeAsBytesSync(base64Decode(toneTwo));
    final one = await seconds('$id.part1.aac'), two = await seconds('$id.part2.aac');
    // killed between the export finishing and its move: the export beside the parts, no .m4a
    file('$id.joining.m4a').writeAsBytesSync(List.filled(4096, 7));
    expect(await speech.join(dir.path, id), '$id.m4a');
    expect(await seconds('$id.m4a'), closeTo(one + two, 0.3));
    expect(names(), ['$id.m4a']);
  });

  // A file that has bytes but cannot be read may still hold the blessing (damaged, or not readable
  // just now): recovery never deletes it. It is kept aside and the recording made from what can be
  // read; when nothing can be read, nothing is touched, and the app keeps the note and shows a draft
  // without its recording (recovery.dart).
  final damaged = List<int>.generate(3000, (i) => (i * 37 + 11) % 256);

  testWidgets('unreadable: a damaged part is kept aside; the recording is the rest', (tester) async {
    file('$id.part1.aac').writeAsBytesSync(damaged);
    file('$id.part2.aac').writeAsBytesSync(base64Decode(toneTwo));
    final two = await seconds('$id.part2.aac');
    expect(await speech.join(dir.path, id), '$id.m4a');
    expect(await seconds('$id.m4a'), closeTo(two, 0.3));
    expect(names(), ['$id.m4a']);
    expect(asideNames(), ['$id.part1.unreadable.aac'], reason: 'the damaged part was deleted');
    expect(aside('$id.part1.unreadable.aac').readAsBytesSync(), damaged);
  });

  testWidgets('unreadable: an .m4a that cannot be read is kept aside; the recording is made from the parts', (tester) async {
    file('$id.m4a').writeAsBytesSync(damaged);
    file('$id.part1.aac').writeAsBytesSync(base64Decode(toneOne));
    final one = await seconds('$id.part1.aac');
    expect(await speech.join(dir.path, id), '$id.m4a');
    expect(await seconds('$id.m4a'), closeTo(one, 0.3));
    expect(names(), ['$id.m4a']);
    expect(asideNames(), ['$id.unreadable.m4a'], reason: 'the .m4a that could not be read was deleted');
    expect(aside('$id.unreadable.m4a').readAsBytesSync(), damaged);
  });

  testWidgets('unreadable: a name already taken in unreadable/ is never written over', (tester) async {
    final earlier = List<int>.filled(500, 3);
    aside('$id.unreadable.m4a')
      ..parent.createSync(recursive: true)
      ..writeAsBytesSync(earlier);
    file('$id.m4a').writeAsBytesSync(damaged);
    file('$id.part1.aac').writeAsBytesSync(base64Decode(toneOne));
    expect(await speech.join(dir.path, id), '$id.m4a');
    expect(asideNames(), ['$id.unreadable.1.m4a', '$id.unreadable.m4a']);
    expect(aside('$id.unreadable.m4a').readAsBytesSync(), earlier);
    expect(aside('$id.unreadable.1.m4a').readAsBytesSync(), damaged);
  });

  for (final c in [
    (name: 'only a damaged part', files: {'$id.part1.aac': damaged}),
    (name: 'only an .m4a that cannot be read', files: {'$id.m4a': damaged}),
  ]) {
    testWidgets('unreadable: ${c.name}: nothing is touched, recovery waits', (tester) async {
      c.files.forEach((n, b) => file(n).writeAsBytesSync(b));
      await expectLater(speech.join(dir.path, id), throwsA(isA<PlatformException>()), reason: 'recovery went on as if nothing was recorded');
      expect(names(), [...c.files.keys]..sort(), reason: 'a file was removed');
      expect(asideNames(), isEmpty);
      c.files.forEach((n, b) => expect(file(n).readAsBytesSync(), b, reason: '$n changed'));
    });
  }
}
