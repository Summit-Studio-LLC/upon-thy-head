// Recordings that would not open are set aside in audio/unreadable/ (Adts.kt), where no clean-up
// touches them; deleting the blessing, or removing the family member it belongs to, still deletes
// them (lib/data/store.dart).
//
//   flutter test test/store_aside_test.dart

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:upon_thy_head/data/blessing.dart';
import 'package:upon_thy_head/data/store.dart';
import 'package:upon_thy_head/people/person.dart';
import 'package:upon_thy_head/sky/astro.dart';

void main() {
  late Directory dir;
  late String audio;
  late SqliteBlessingStore store;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('store_aside');
    audio = p.join(dir.path, 'audio');
    Directory(p.join(audio, 'unreadable')).createSync(recursive: true);
    store = SqliteBlessingStore.open(p.join(dir.path, 'blessings.sqlite'), audioDir: audio);
  });
  tearDown(() async {
    await store.close();
    dir.deleteSync(recursive: true);
  });

  Blessing draft({String personId = ''}) =>
      draftBlessing(DateTime.utc(2026, 11, 25, 9), place: const Place(40.77, -111.89), personId: personId)..audio = '';
  void aside(String name) => File(p.join(audio, 'unreadable', name)).writeAsBytesSync([1, 2, 3]);
  List<String> asideFiles() => [for (final f in Directory(p.join(audio, 'unreadable')).listSync()) p.basename(f.path)]..sort();

  test('deleting a blessing deletes what was set aside for it, and nothing of another', () async {
    final a = draft(), b = draft();
    await store.create(a);
    await store.create(b);
    aside('${a.id}.unreadable.m4a');
    aside('${a.id}.part2.unreadable.aac');
    aside('${a.id}.unreadable.1.m4a');
    aside('${b.id}.part1.unreadable.aac');
    await store.delete(a.id);
    expect(asideFiles(), ['${b.id}.part1.unreadable.aac']);
  });

  test('removing a family member deletes what was set aside for their blessings', () async {
    await store.addPerson(Person(id: 'emma', name: 'Emma'));
    final hers = draft(personId: 'emma'), mine = draft();
    await store.create(hers);
    await store.create(mine);
    aside('${hers.id}.unreadable.m4a');
    aside('${mine.id}.unreadable.m4a');
    await store.removePerson('emma');
    expect(asideFiles(), ['${mine.id}.unreadable.m4a']);
  });
}
