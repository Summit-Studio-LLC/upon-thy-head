// The screen's search contract, over the same index it uses on the phone.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:upon_thy_head/data/blessing.dart';
import 'package:upon_thy_head/data/store.dart';
import 'package:upon_thy_head/people/person.dart';
import 'package:upon_thy_head/polish/change.dart';
import 'package:upon_thy_head/search/search.dart';

void main() {
  late SqliteBlessingStore store;
  late BlessingSearch search;
  late String path;

  setUp(() {
    final dir = Directory.systemTemp.createTempSync('blessing_search');
    addTearDown(() => dir.deleteSync(recursive: true));
    path = '${dir.path}/blessings.sqlite';
    store = SqliteBlessingStore.open(path);
    addTearDown(store.close);
    search = BlessingSearch(store);
  });

  Blessing make(String id, String text, {String title = 'Blessing'}) => Blessing(
    id: id,
    title: title,
    from: '',
    utc: DateTime.utc(2026, 1, 2),
    utcOffset: Duration.zero,
    place: samplePlace,
    rawText: text,
  );

  test('windows preserve offsets and marks, with a cap and a full match count', () async {
    final near = List.filled(9, 'another word').join(' ');
    final text = List.generate(5, (i) => '$near Healing 🌙 HEALER $near').join('\n\n');
    await store.create(make('window', text, title: 'Healing'));
    final result = (await search.search('heal')).single;
    expect(result.found, 11);
    expect(result.snippets.length, BlessingSearch.snippetsPerGroup);
    expect(result.snippets.first.field, SearchField.title);
    expect(result.snippets.first.clippedStart, isFalse);
    expect(result.snippets.first.clippedEnd, isFalse);
    for (final (i, snippet) in result.snippets.skip(1).indexed) {
      expect(snippet.field, SearchField.words);
      expect(snippet.paragraph, i);
      final paragraph = result.blessing.paragraphs[i];
      expect(snippet.text, paragraph.substring(snippet.offset, snippet.offset + snippet.text.length));
      expect(snippet.text.length, inInclusiveRange(80, 100));
      expect(snippet.clippedStart, isTrue);
      expect(snippet.clippedEnd, isTrue);
      expect(snippet.marks.map((m) => snippet.text.substring(m.start, m.end)), ['Healing', 'HEALER']);
    }
  });

  test('spoken-only matches point into the original words', () async {
    final b = make('polished', 'First paragraph.\n\nParchment and peace.')
      ..changes = [Change(start: 18, was: 'Parchment', now: 'Patience', kind: ChangeKind.reworded)];
    await store.create(b);
    final spoken = (await search.search('parch')).single.snippets.single;
    expect(spoken.field, SearchField.spoken);
    expect(spoken.paragraph, 1);
    expect(spoken.offset, 0);
    expect(spoken.text, 'Parchment and peace.');
    expect(spoken.text.substring(spoken.marks.single.start, spoken.marks.single.end), 'Parchment');
    expect((await search.search('peace')).single.snippets.single.field, SearchField.words);
    expect((await search.search('patience')).single.snippets.single.field, SearchField.words);
  });

  test('untitled names are skipped and only dated entries can be opened', () async {
    await store.create(make('untitled-en', 'Comfort'));
    await store.create(make('untitled-es', 'Consuelo', title: 'Bendición'));
    await store.create(make('unset', '', title: 'Blessing of Comfort')..precision = DatePrecision.unset);
    await store.create(make('passing', '', title: 'Comfort')..ownership = Ownership.passingOn);
    expect(await search.search('blessing'), isEmpty);
    expect(await search.search('bendicion'), isEmpty);
    expect(await search.search(' \n\t '), isEmpty);
    final comfort = (await search.search('comfort')).map((r) => r.blessing.id);
    expect(comfort.take(2), unorderedEquals(['untitled-en', 'passing']));
    expect(comfort.skip(2), ['untitled-es']);
  });

  test('related snippets preserve the stored text, offset and match', () async {
    final near = List.filled(9, 'another word').join(' ');
    final blessing = make('translated', 'First paragraph.\n\n$near Salud 🌙 $near');
    await store.create(blessing);

    final result = (await search.search('health')).single;
    final snippet = result.snippets.single;
    expect(snippet.field, SearchField.words);
    expect(snippet.paragraph, 1);
    expect(snippet.offset, greaterThan(0));
    final paragraph = blessing.paragraphs[snippet.paragraph];
    expect(snippet.text, paragraph.substring(snippet.offset, snippet.offset + snippet.text.length));
    final mark = snippet.marks.single;
    expect(snippet.text.substring(mark.start, mark.end), 'Salud');
  });

  test('Latin query folding and marks agree with the SQLite vocabulary', () async {
    const forms = [
      'ÀÉĨÕÜ',
      'ÇAÑÓN',
      'ĀČĚĮŲ',
      'İSTANBUL',
      'Ångström',
      'Straße',
      'Łódź',
      'niño',
      'ạ́',
      'Việt',
      'Bǎrbulescu',
    ];
    await store.create(make('folds', forms.join(' ')));
    final db = sqlite3.open(path);
    addTearDown(db.close);
    final vocab = db.select('SELECT term FROM blessing_search_vocab').map((row) => row['term'] as String).toSet();
    expect(vocab, {
      'aeiou',
      'canon',
      'aceiu',
      'istanbul',
      'angstrom',
      'straße',
      'łodz',
      'nino',
      'a',
      'viet',
      'barbulescu',
    });
    for (final form in forms) {
      final original = (await search.search(form)).single.snippets.single;
      expect(original.marks.map((m) => original.text.substring(m.start, m.end)), contains(form));
    }
    for (final term in vocab) {
      final result = (await search.search(term)).single;
      expect(result.snippets, isNotEmpty);
    }
  });

  test('name and tag snippets point back into the matching field', () async {
    final person = Person(id: 'ring', name: 'María del Carmen', created: DateTime.utc(2026));
    await store.addPerson(person);
    await store.create(
      make('metadata', '', title: 'A promise')
        ..from = 'José García'
        ..recipient = 'Inés Reyes'
        ..tags = ['Family', 'Thanksgiving']
        ..personId = person.id,
    );
    for (final (query, field, source, mark) in [
      ('promise', SearchField.title, 'A promise', 'promise'),
      ('jose', SearchField.from, 'José García', 'José'),
      ('ines', SearchField.recipient, 'Inés Reyes', 'Inés'),
      ('thanks', SearchField.tags, 'Thanksgiving', 'Thanksgiving'),
      ('maria', SearchField.family, person.name, 'María'),
    ]) {
      final result = (await search.search(query)).single;
      expect(result.person, person.name);
      final snippet = result.snippets.single;
      expect(snippet.field, field);
      expect(snippet.paragraph, -1);
      expect(snippet.text, source.substring(snippet.offset, snippet.offset + snippet.text.length));
      expect(snippet.text.substring(snippet.marks.single.start, snippet.marks.single.end), mark);
    }
  });

  test('a fuzzy mark covers the full stored word and must satisfy every term', () async {
    await store.create(make('both', 'Priesthood Sánchez'));
    await store.create(make('one', 'Priesthood'));
    final result = (await search.search('preisthood san')).single;
    expect(result.blessing.id, 'both');
    final snippet = result.snippets.single;
    expect(snippet.marks.map((m) => snippet.text.substring(m.start, m.end)), ['Priesthood', 'Sánchez']);
  });

  test('reciprocal rank fusion preserves single lists and first-seen ties', () {
    const a = SourceHit('a', 5), b = SourceHit('b', 4), c = SourceHit('c', 3);
    expect(mergeRanked([]), isEmpty);
    expect(
      mergeRanked([
        [c, a, b],
      ]),
      ['c', 'a', 'b'],
    );
    expect(
      mergeRanked([
        [b, a, c],
        [c, a, b],
        [a],
      ]),
      ['a', 'b', 'c'],
    );
  });

  test('another source joins by rank and can bring back a blessing without a keyword', () async {
    await store.create(make('keyword', 'Comfort'));
    await store.create(make('meaning', 'Peace'));
    final combined = BlessingSearch(store, extra: [_Extra()]);
    final results = await combined.search('comfort');
    expect(results.map((r) => r.blessing.id), ['keyword', 'meaning']);
    expect(results.last.snippets, isEmpty);
    expect(results.last.found, 0);
  });
}

class _Extra implements SearchSource {
  @override
  Future<List<SourceHit>> find(String query, {required int limit}) async => const [
    SourceHit('meaning', 100),
    SourceHit('keyword', 99),
  ];
}
