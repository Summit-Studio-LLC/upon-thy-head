// The last round's blocker: a kept recording is let go only once the phone's words from it are the
// first writing, never when they are in the editable words alone.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:upon_thy_head/data/blessing.dart';
import 'package:upon_thy_head/data/store.dart';

void main() {
  test('the phone\'s words only in the editable box: the recording stays', () async {
    final dir = Directory.systemTemp.createTempSync('last_round');
    addTearDown(() => dir.deleteSync(recursive: true));
    final audio = p.join(dir.path, 'audio');
    Directory(audio).createSync();
    final store = SqliteBlessingStore.open(p.join(dir.path, 'blessings.sqlite'), audioDir: audio);
    final b = Blessing(id: 'x', title: 'T', from: '', utc: DateTime.utc(2026, 11, 20), utcOffset: Duration.zero, place: samplePlace,
        rawText: '', firstText: 'Their words.', language: 'en', draft: false, audio: 'x.m4a', wordsStatus: WordsStatus.later);
    File(p.join(audio, 'x.m4a')).writeAsBytesSync(const [1]);
    await store.create(b);
    expect(await store.writeWords('x', words: 'My phone\'s words.', status: WordsStatus.written), '');
    final row = (await store.get('x'))!;
    expect(row.audio, 'x.m4a');
    expect(File(p.join(audio, 'x.m4a')).existsSync(), isTrue);
    expect(row.rawText, 'My phone\'s words.');
    await store.close();
  });
}
