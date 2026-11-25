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
  List<String> names() => [for (final e in dir.listSync()) p.basename(e.path)]..sort();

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

  testWidgets('REC-4: a playable join that lacks a part on disk is made again with it', (tester) async {
    // a join of parts 2 to 20 beside all twenty parts: the short first part is only in its part
    // file, so it must not be removed in favour of the join
    List<int> tone(int n) => base64Decode(n == 1 ? toneShort : toneTwo);
    for (var n = 2; n <= 20; n++) {
      file('$id.part$n.aac').writeAsBytesSync(tone(n));
    }
    expect(await speech.join(dir.path, id), '$id.m4a');
    final without = await seconds('$id.m4a');
    for (var n = 1; n <= 20; n++) {
      file('$id.part$n.aac').writeAsBytesSync(tone(n));
    }
    expect(await speech.join(dir.path, id), '$id.m4a');
    final kept = await seconds('$id.m4a');
    // ignore: avoid_print
    print('REC-4 a join without the short part $without s; after the relaunch $kept s');
    expect(kept, greaterThan(without + 0.1), reason: 'the short first part was dropped');
    expect(names(), ['$id.m4a']);
  });

  testWidgets('REC-4: a join cut short is still made again from every part', (tester) async {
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
    expect(names(), ['$id.m4a']);
  });

  testWidgets('REC-4: a joined file shorter than its parts is made again from them', (tester) async {
    // a whole file of part 1 only, beside both parts (as if part 2 had been written after it): the
    // parts hold more, so they are joined again and nothing is lost
    file('$id.part1.aac').writeAsBytesSync(base64Decode(toneOne));
    expect(await speech.join(dir.path, id), '$id.m4a');
    final first = await seconds('$id.m4a');
    file('$id.part1.aac').writeAsBytesSync(base64Decode(toneOne));
    file('$id.part2.aac').writeAsBytesSync(base64Decode(toneTwo));
    final two = await seconds('$id.part2.aac');
    expect(await speech.join(dir.path, id), '$id.m4a');
    expect(await seconds('$id.m4a'), closeTo(first + two, 0.3));
    expect(names(), ['$id.m4a']);
  });
}
