// Search migrations and writes against a real SQLite file.
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:upon_thy_head/data/blessing.dart';
import 'package:upon_thy_head/data/store.dart';
import 'package:upon_thy_head/people/person.dart';
import 'package:upon_thy_head/search/search.dart';

void main() {
  late String path;
  final now = DateTime.utc(2026, 1, 2);

  setUp(() {
    final dir = Directory.systemTemp.createTempSync('blessing_search');
    path = '${dir.path}/blessings.sqlite';
    addTearDown(() => dir.deleteSync(recursive: true));
  });

  Blessing make(String id, {String personId = ''}) => Blessing(
    id: id,
    title: 'Orchard',
    from: 'Salvador',
    recipient: 'Beatriz',
    utc: now,
    utcOffset: const Duration(hours: -6),
    place: samplePlace,
    personId: personId,
    tags: ['Elderberry', 'Juniper'],
    wordsStatus: WordsStatus.pending,
  );

  test('v11 indexes every field of v10 blessings without rewriting their records', () async {
    final old = sqlite3.open(path);
    SqliteBlessingStore.migrateTo(old, 10);
    old.execute("INSERT INTO people VALUES ('ring', 'Guadalupe', '2000-01-01', 1000, 2000)");
    for (final id in ['first', 'second', 'third']) {
      old.execute(
        '''
        INSERT INTO blessings (
          id, title, giver, recipient, ownership, given_utc_minute, utc_offset_minutes,
          latitude, longitude, raw_text, polished_text, draft, created_at_ms, updated_at_ms,
          language, first_text, polish_asked, person_id, date_precision, entered, kept_by
        ) VALUES (?, ?, ?, ?, 'for_me', 123456, -360, 1.25, -2.5, ?, ?, 1, 1000, 2000,
          'es', 'Original', 1, 'ring', 'month', 0, 'Papá')
      ''',
        [id, 'Title$id', 'Giver$id', 'Recipient$id', 'Spoken$id', 'Polished$id'],
      );
      old.execute('INSERT INTO blessing_tags VALUES (?, ?, 0)', [id, 'Tag$id']);
      old.execute(
        '''
        INSERT INTO blessing_changes VALUES (?, 0, 0, ?, ?, 'reworded', 'rules', 1)
      ''',
        [id, 'Spoken$id', 'Polished$id'],
      );
    }
    List<Object?> records(Database db) => [
      for (final table in ['blessings', 'blessing_tags', 'blessing_changes', 'people'])
        db.select('SELECT * FROM $table ORDER BY rowid').map((row) => Map.of(row)).toList(),
    ];
    final before = records(old);
    old.close();

    final store = SqliteBlessingStore.open(path);
    addTearDown(store.close);
    final db = sqlite3.open(path);
    addTearDown(db.close);
    expect(db.userVersion, 11);
    expect(records(db), before);
    for (final id in ['first', 'second', 'third']) {
      expect((await store.get(id))!.polishedText, 'Polished$id');
      for (final field in ['title', 'words', 'spoken', 'giver', 'recipient', 'tags']) {
        final stem = switch (field) {
          'words' => 'polished',
          'tags' => 'tag',
          _ => field,
        };
        expect(_indexIds(db, '$field:$stem$id'), [id]);
      }
    }
    expect(_indexIds(db, 'family:guadalupe'), unorderedEquals(['first', 'second', 'third']));
  });

  test('index follows writes, tag cascades and family removal', () async {
    final store = SqliteBlessingStore.open(path);
    addTearDown(store.close);
    final db = sqlite3.open(path);
    addTearDown(db.close);
    // A trigger on the tag table proves the bundled SQLite runs it even for a cascade.
    db.execute('''
      CREATE TABLE tag_deletions (blessing_id TEXT, tag TEXT);
      CREATE TRIGGER observe_tag_delete AFTER DELETE ON blessing_tags BEGIN
        INSERT INTO tag_deletions VALUES (old.blessing_id, old.tag);
      END;
    ''');
    final person = Person(id: 'ring', name: 'Guadalupe', created: now);
    await store.addPerson(person);
    final b = make('editable', personId: person.id);
    await store.create(b);
    expect(_indexIds(db, 'orchard elderberry juniper guadalupe'), [b.id]);

    b
      ..title = 'Garden'
      ..tags = ['Magnolia'];
    await store.update(b);
    expect(_indexIds(db, 'orchard OR elderberry OR juniper'), isEmpty);
    expect(_indexIds(db, 'garden magnolia'), [b.id]);

    await store.writeWords(b.id, words: 'Abundant', status: WordsStatus.written);
    expect(_indexIds(db, 'abundant'), [b.id]);
    await store.updatePerson(Person(id: person.id, name: 'Ángela', created: now));
    expect(_indexIds(db, 'guadalupe'), isEmpty);
    expect(_indexIds(db, 'angela'), [b.id]);

    db.execute('VACUUM');
    expect(_indexIds(db, 'garden angela'), [b.id]);

    db.execute('DELETE FROM tag_deletions');
    await store.delete(b.id);
    expect(_indexIds(db, 'garden OR magnolia OR abundant'), isEmpty);
    expect(db.select('SELECT * FROM blessing_search WHERE blessing_id = ?', [b.id]), isEmpty);
    expect(db.select('SELECT tag FROM tag_deletions').single['tag'], 'Magnolia');

    final gone = make('gone', personId: person.id);
    final stays = make('stays', personId: person.id);
    await store.create(gone);
    await store.create(stays);
    await store.removePerson(person.id, only: {gone.id});
    expect(db.select('SELECT blessing_id FROM blessing_search').single['blessing_id'], stays.id);
    expect(_indexIds(db, 'angela'), isEmpty);
    expect(_indexIds(db, 'elderberry'), [stays.id]);
    expect((await store.get(stays.id))!.personId, '');
  });

  test('direct people deletion clears family terms of blessings still present', () async {
    final store = SqliteBlessingStore.open(path);
    addTearDown(store.close);
    await store.addPerson(Person(id: 'ring', name: 'Guadalupe', created: now));
    await store.create(make('blessing', personId: 'ring'));
    final db = sqlite3.open(path);
    addTearDown(db.close);
    db.execute("DELETE FROM people WHERE id = 'ring'");
    expect(_indexIds(db, 'guadalupe'), isEmpty);
    expect(_indexIds(db, 'orchard'), ['blessing']);
  });

  test('invalid MATCH syntax surfaces only a store error code', () async {
    final store = SqliteBlessingStore.open(path);
    addTearDown(store.close);
    expect(
      () => store.searchIndex('"unclosed', limit: 1),
      throwsA(isA<StoreFailure>().having((error) => error.toString(), 'text', 'StoreFailure(1)')),
    );
  });

  test('store search folds accents, handles prefixes and ranks strict matches first', () async {
    final store = SqliteBlessingStore.open(path);
    addTearDown(store.close);
    final search = BlessingSearch(store);
    await store.create(make('words')..rawText = 'Bendición niño healing priesthood renewal');
    await store.create(make('title')..title = 'Renewal');
    await store.create(make('exact')..title = 'Prieshtood');
    Future<List<String>> ids(String q) async => (await search.search(q)).map((group) => group.blessing.id).toList();

    for (final query in ['bendicion', 'bendición', 'Nino', 'heal', 'preisthood', 'preistood']) {
      expect(await ids(query), contains('words'));
    }
    expect(await ids('prieshtood'), ['exact', 'words']);
    final ranked = await KeywordSearchSource(store).find('prieshtood', limit: 2);
    expect(ranked.first.score, greaterThan(ranked.last.score));
    expect(await ids('renewal'), ['title', 'words']);
    for (final query in ['"', '*', 'AND', 'NEAR(', '-', ':', '🌙', '" OR title:*']) {
      await ids(query);
    }
  });

  // RUN_SEARCH_BENCHMARK=1 flutter test --no-pub test/search_store_test.dart --plain-name 'measure the local index'
  test('measure the local index on 500 synthetic blessings', () async {
    final old = sqlite3.open(path);
    SqliteBlessingStore.migrateTo(old, 10);
    final random = Random(11);
    final vocabulary = List.generate(
      12000,
      (_) => String.fromCharCodes(List.generate(5 + random.nextInt(9), (_) => 97 + random.nextInt(26))),
    );
    old.execute('BEGIN');
    final insert = old.prepare("""
      INSERT INTO blessings (
        id, title, ownership, given_utc_minute, utc_offset_minutes, latitude, longitude,
        raw_text, polished_text, created_at_ms, updated_at_ms
      ) VALUES (?, 'Blessing', 'for_me', 0, 0, 0, 0, ?, ?, 0, 0)
    """);
    for (var i = 0; i < 500; i++) {
      final words = [
        if (i < 20) ...['healing', 'promises'],
        if (i >= 20 && i < 44) 'priesthood',
        for (var j = 0; j < 596; j++) vocabulary[random.nextInt(vocabulary.length)],
      ].join(' ');
      insert.execute(['$i', words, words]);
    }
    insert.close();
    old.execute('COMMIT');
    final version = old.select('SELECT sqlite_version() AS version').single['version'];
    old.close();
    final bytesBefore = File(path).lengthSync();

    final migration = Stopwatch()..start();
    var store = SqliteBlessingStore.open(path);
    migration.stop();
    await store.close();
    final bytesAfter = File(path).lengthSync();
    store = SqliteBlessingStore.open(path);
    addTearDown(store.close);
    final search = BlessingSearch(store);

    String ms(int micros) => (micros / 1000).toStringAsFixed(2);
    Future<String> latency(Future<Object> Function() query) async {
      for (var i = 0; i < 10; i++) {
        await query();
      }
      final observations = <int>[];
      for (var i = 0; i < 40; i++) {
        final watch = Stopwatch()..start();
        await query();
        watch.stop();
        observations.add(watch.elapsedMicroseconds);
      }
      observations.sort();
      return '${ms(observations[20])} ms median, ${ms(observations[37])} ms p95';
    }

    expect(await search.search('heal'), isNotEmpty);
    expect(await search.search('prieshtood'), isNotEmpty);
    expect(store.searchIndex('"heal"* AND "prom"*', limit: 40), isNotEmpty);
    expect(store.searchIndex('"heal" AND "prom"*', limit: 40), isEmpty);
    final prefix = await latency(() => search.search('heal'));
    final typo = await latency(() => search.search('prieshtood'));
    final all = await latency(() async => store.searchIndex('"healing"* AND "prom"*', limit: 40));
    final last = await latency(() async => store.searchIndex('"healing" AND "prom"*', limit: 40));
    stdout.writeln(
      'SQLite $version, migration ${ms(migration.elapsedMicroseconds)} ms, '
      'base $bytesBefore bytes, index growth ${bytesAfter - bytesBefore} bytes, '
      'total $bytesAfter bytes',
    );
    stdout.writeln('End to end prefix $prefix, typo $typo');
    stdout.writeln('Two-term MATCH only, every term prefix $all, last term prefix $last');
  }, skip: Platform.environment['RUN_SEARCH_BENCHMARK'] != '1');
}

List<String> _indexIds(Database db, String match) => [
  for (final row in db.select('SELECT blessing_id FROM blessing_search WHERE blessing_search MATCH ?', [match]))
    row['blessing_id'] as String,
];
