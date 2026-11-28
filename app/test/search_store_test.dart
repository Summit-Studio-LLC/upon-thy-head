// Search migrations and writes against a real SQLite file.
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:upon_thy_head/data/blessing.dart';
import 'package:upon_thy_head/data/store.dart';
import 'package:upon_thy_head/people/person.dart';
import 'package:upon_thy_head/search/search.dart';
import 'package:upon_thy_head/strings.dart';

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

  test('v11 works the polished copy out again, so the index holds the words as the page shows them', () async {
    final old = sqlite3.open(path);
    SqliteBlessingStore.migrateTo(old, 10);
    // a polish whose change an older store dropped, and words written while the copy stayed empty
    for (final (id, raw, polished) in [('dropped', 'we pray together', 'we prey together'), ('empty', 'heaven is near', '')]) {
      old.execute(
        '''
        INSERT INTO blessings (
          id, title, ownership, given_utc_minute, utc_offset_minutes, latitude, longitude,
          raw_text, polished_text, draft, created_at_ms, updated_at_ms
        ) VALUES (?, 'Kept', 'for_me', 123456, 0, 1, 1, ?, ?, 0, 1000, 2000)
      ''',
        [id, raw, polished],
      );
    }
    old.close();
    final store = SqliteBlessingStore.open(path);
    addTearDown(store.close);
    final db = sqlite3.open(path);
    addTearDown(db.close);
    expect(_indexIds(db, 'words:prey'), isEmpty);
    expect(_indexIds(db, 'words:pray'), ['dropped']);
    expect(_indexIds(db, 'words:heaven'), ['empty']);
    // the spoken words themselves are never touched
    expect((await store.get('dropped'))!.rawText, 'we pray together');
  });

  test('words written into an empty blessing are searched as its shown words', () async {
    final store = SqliteBlessingStore.open(path);
    addTearDown(store.close);
    await store.create(make('later'));
    await store.writeWords('later', words: 'Heaven is near', status: WordsStatus.written);
    final db = sqlite3.open(path);
    addTearDown(db.close);
    expect(_indexIds(db, 'words:heaven'), ['later']);
    expect(_indexIds(db, 'spoken:heaven'), ['later']);
  });

  test("the index's untitled titles are the app's own, in every language", () async {
    final store = SqliteBlessingStore.open(path);
    addTearDown(store.close);
    for (final l in UiLanguage.values) {
      await store.create(make('untitled-${l.name}')..title = Strings.wordsFor(l).untitled);
    }
    await store.create(make('typed')..title = 'Bendición del hogar');
    final db = sqlite3.open(path);
    addTearDown(db.close);
    expect(
      db.select('SELECT id, title FROM blessing_search_fields ORDER BY id').map((r) => (r['id'], r['title'])).toList(),
      [for (final l in UiLanguage.values) ('untitled-${l.name}', ''), ('typed', 'Bendición del hogar')]..sort((a, b) => a.$1.compareTo(b.$1)),
    );
  });

  test('a save with its tags unchanged leaves the tags, and the index row, alone', () async {
    final store = SqliteBlessingStore.open(path);
    addTearDown(store.close);
    final b = make('steady');
    await store.create(b);
    final db = sqlite3.open(path);
    addTearDown(db.close);
    db.execute('''
      CREATE TABLE tag_writes (n INTEGER);
      CREATE TRIGGER count_tag_insert AFTER INSERT ON blessing_tags BEGIN INSERT INTO tag_writes VALUES (1); END;
      CREATE TRIGGER count_tag_delete AFTER DELETE ON blessing_tags BEGIN INSERT INTO tag_writes VALUES (1); END;
    ''');
    await store.update(b..rawText = 'Steady words');
    expect(db.select('SELECT count(*) AS n FROM tag_writes').single['n'], 0);
    await store.update(b..tags = ['Juniper', 'Elderberry']);
    expect(db.select('SELECT count(*) AS n FROM tag_writes').single['n'], greaterThan(0));
    expect((await store.get('steady'))!.tags, ['Juniper', 'Elderberry']);
    expect(_indexIds(db, 'steady juniper'), ['steady']);
  });

  test("a deleted blessing's words are gone from the index's own pages at once", () async {
    final store = SqliteBlessingStore.open(path);
    addTearDown(store.close);
    await store.create(make('secret')..rawText = 'zqxwvutsr kept here');
    await store.create(make('other')..rawText = 'plain words');
    final db = sqlite3.open(path);
    addTearDown(db.close);
    int holding() => db.select("SELECT count(*) AS n FROM blessing_search_data WHERE instr(block, CAST('zqxwvutsr' AS BLOB)) > 0").single['n'] as int;
    expect(holding(), greaterThan(0));
    await store.delete('secret');
    expect(holding(), 0);
    expect(_indexIds(db, 'plain'), ['other']);
    // and nothing of the words is kept beside the index (it is contentless)
    expect(db.select("SELECT name FROM sqlite_master WHERE name = 'blessing_search_content'"), isEmpty);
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
    expect(db.select('SELECT * FROM blessing_search_keys WHERE blessing_id = ?', [b.id]), isEmpty);
    // the index holds exactly one row per kept key, and no copy of the words
    expect(db.select('SELECT count(*) AS n FROM blessing_search').single['n'], db.select('SELECT count(*) AS n FROM blessing_search_keys').single['n']);
    expect(db.select('SELECT tag FROM tag_deletions').single['tag'], 'Magnolia');

    final gone = make('gone', personId: person.id);
    final stays = make('stays', personId: person.id);
    await store.create(gone);
    await store.create(stays);
    await store.removePerson(person.id, only: {gone.id});
    expect(db.select('SELECT k.blessing_id FROM blessing_search s JOIN blessing_search_keys k ON k.rowid = s.rowid').single['blessing_id'], stays.id);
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
    // a store with a blessing, so the MATCH is run rather than skipped by an empty join
    await store.create(make('one'));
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
    Future<List<String>> ids(String q) async => (await search.search(q)).map((group) => group.blessing.id).toList();

    for (final query in ['bendicion', 'bendición', 'Nino', 'heal', 'preisthood', 'preistood']) {
      expect(await ids(query), contains('words'));
    }
    expect(await ids('prieshtood'), ['words']);
    await store.create(make('exact')..title = 'Prieshtood');
    expect(await ids('prieshtood'), ['exact']);
    expect(await ids('renewal'), ['title', 'words']);
    for (final query in ['"', '*', 'AND', 'NEAR(', '-', ':', '🌙', '" OR title:*']) {
      await ids(query);
    }
  });

  test('bilingual widening is bidirectional and preserves the database bytes', () async {
    final store = SqliteBlessingStore.open(path);
    addTearDown(store.close);
    final search = BlessingSearch(store);
    final english = make('health')
      ..rawText = 'health'
      ..created = now
      ..updated = now;
    await store.create(english);
    for (final word in ['salud', 'sanidad', 'healing', 'mission', 'misión', 'corazón', 'heart']) {
      await store.create(make(word)..rawText = word);
    }
    Map<String, List<int>> databaseBytes() => {
      for (final suffix in ['', '-wal'])
        if (File('$path$suffix').existsSync()) suffix: File('$path$suffix').readAsBytesSync(),
    };

    final before = databaseBytes();
    for (final (query, matches) in [
      ('health', ['health', 'salud', 'sanidad', 'healing']),
      ('salud', ['salud', 'health', 'sanidad', 'healing']),
      ('mission', ['mission', 'misión']),
      ('misión', ['misión', 'mission']),
      ('mision', ['misión', 'mission']),
      ('heart', ['heart', 'corazón']),
      ('corazón', ['corazón', 'heart']),
      ('corazon', ['corazón', 'heart']),
    ]) {
      final results = await search.search(query);
      expect(results.map((r) => r.blessing.id), unorderedEquals(matches), reason: query);
      expect(results.first.blessing.id, matches.first, reason: query);
    }
    List<Object?> fields(Blessing b) => [
      b.id, b.title, b.from, b.recipient, b.ownership, b.personId, b.utc, b.utcOffset,
      b.place.lat, b.place.lon, b.rawText, b.polishedText, b.firstText, b.changes, b.polishAsked,
      b.tags, b.draft, b.audio, b.language, b.wordsStatus, b.sent, b.created, b.updated,
      b.precision, b.entered, b.keptBy,
    ];
    expect(fields((await store.get(english.id))!), fields(english));
    expect(databaseBytes(), before);
  });

  test('strict, typo and related hits keep their tiers and BM25 order within each tier', () async {
    final store = SqliteBlessingStore.open(path);
    addTearDown(store.close);
    await store.create(make('typo')..rawText = 'healt');
    await store.create(make('related-title')..title = 'salud');
    await store.create(make('related-words')..rawText = 'salud');
    final source = KeywordSearchSource(store);

    final hits = await source.find('health', limit: 4);
    expect(hits.map((hit) => hit.blessingId), ['typo', 'related-title', 'related-words']);
    for (var i = 1; i < hits.length; i++) {
      expect(hits[i - 1].score, greaterThan(hits[i].score));
    }
    expect((await source.find('health', limit: 2)).map((hit) => hit.blessingId), ['typo', 'related-title']);
    await store.create(make('strict')..rawText = 'health');
    expect((await source.find('health', limit: 4)).map((hit) => hit.blessingId), [
      'strict', 'related-title', 'related-words',
    ]);
  });

  test('only marked aliases match prefixes and every typed term is required', () async {
    final store = SqliteBlessingStore.open(path);
    addTearDown(store.close);
    final search = BlessingSearch(store);
    for (final (id, words) in [
      ('both', 'sanaremos together'),
      ('one', 'sanaremos'),
      ('peace', 'paz'),
      ('name', 'Pazmiño'),
      ('greeting', 'saludos'),
    ]) {
      await store.create(make(id)..rawText = words);
    }
    expect(await search.search('hea'), isEmpty);
    expect((await search.search('heal together')).map((r) => r.blessing.id), ['both']);
    expect((await search.search('peace')).map((r) => r.blessing.id), ['peace']);
    expect((await search.search('health')).map((r) => r.blessing.id), unorderedEquals(['both', 'one']));
  });

  test('typos require an absent prefix and use edit and document-count limits', () async {
    final store = SqliteBlessingStore.open(path);
    addTearDown(store.close);
    for (final (id, words) in [
      ('one', 'place crown abcdefghij mnopqrst lantern'),
      ('two', 'place crown unrelated'),
      ('three', 'place garden'),
      ('four', 'river'),
    ]) {
      await store.create(make(id)..rawText = words);
    }
    final search = BlessingSearch(store);
    Future<Iterable<String>> ids(String query) async => (await search.search(query)).map((r) => r.blessing.id);
    expect(await ids('peace'), isEmpty); // 3 of 4 documents, despite repeated index columns.
    expect(await ids('cron'), isEmpty); // Four letters cannot widen.
    expect(await ids('crwon'), unorderedEquals(['one', 'two'])); // Exactly half is allowed.
    expect(await ids('abcdefghxx'), ['one']); // Two substitutions.
    expect(await ids('mnopqrxx'), isEmpty); // Eight letters allow one edit only.
    expect(await ids('crwon garden'), isEmpty); // Every term is required in the same blessing.
    await store.create(make('five')..rawText = 'crwonship');
    expect(await ids('crwon crown'), isEmpty); // The prefix exists, in a different blessing.
  });

  test('the vocabulary is reused across reads and refreshed after local and external writes', () async {
    final store = SqliteBlessingStore.open(path);
    addTearDown(store.close);
    await store.create(make('first')..rawText = 'Priesthood');
    await store.create(make('second'));
    final before = store.searchVocabulary().terms;
    expect(before.singleWhere((entry) => entry.term == 'priesthood').documents, 1);
    expect(store.searchVocabulary().terms, same(before));
    final search = BlessingSearch(store);
    expect((await search.search('prieshtood')).single.blessing.id, 'first');
    expect(await search.search('lantren'), isEmpty);
    expect(store.searchVocabulary().terms, same(before));

    await store.writeWords('second', words: 'Lantern', status: WordsStatus.written);
    final afterLocal = store.searchVocabulary().terms;
    expect(afterLocal, isNot(same(before)));
    expect((await search.search('lantren')).single.blessing.id, 'second');
    expect(store.searchVocabulary().terms, same(afterLocal));

    final other = SqliteBlessingStore.open(path);
    addTearDown(other.close);
    await other.update((await other.get('second'))!..rawText = 'Priesthood');
    final afterExternal = store.searchVocabulary();
    expect(afterExternal.terms, isNot(same(afterLocal)));
    expect(afterExternal.blessingCount, 2);
    expect(afterExternal.terms.singleWhere((entry) => entry.term == 'priesthood').documents, 2);
    // two letters swapped are mended even in a word every blessing holds
    expect((await search.search('prieshtood')).map((r) => r.blessing.id), unorderedEquals(['first', 'second']));
    expect(await search.search('lantren'), isEmpty);
  });

  test('the list finds explicit inflections of short words and Spanish aliases', () async {
    final store = SqliteBlessingStore.open(path);
    addTearDown(store.close);
    for (final (id, words) in [
      ('anxiety', 'Worries about tomorrow. Worried all day.'),
      ('scripture', 'Lee la escritura.'),
      ('death', 'A tree dies.'),
      ('job', 'Jobs with good pay.'),
      ('mother', 'Moms at home.'),
      ('father', 'Dads at home.'),
    ]) {
      await store.create(make(id)..rawText = words);
    }
    final source = KeywordSearchSource(store);
    for (final (query, id) in [
      ('ansiedad', 'anxiety'),
      ('scripture', 'scripture'),
      ('muerte', 'death'),
      ('empleo', 'job'),
      ('madre', 'mother'),
      ('padre', 'father'),
    ]) {
      expect((await source.find(query, limit: 2)).single.blessingId, id, reason: query);
    }
  });

  test('listed phrases widen in both directions as whole phrases', () async {
    final store = SqliteBlessingStore.open(path);
    addTearDown(store.close);
    final search = BlessingSearch(store);
    for (final (id, words) in [
      ('english', 'Heavenly Father listens'),
      ('spanish', 'El Padre Celestial escucha'),
      ('separated', 'El padre vive en una ciudad celestial'),
      ('missing', 'El Padre Celestial'),
      ('boundary', 'Padre\n\nCelestial'),
    ]) {
      await store.create(make(id)..rawText = words);
    }
    await store.create(make('separate-tags')..tags = ['Padre', 'celestial']);
    final english = (await search.search('padre celestial listens')).single;
    expect(english.blessing.id, 'english');
    final snippet = english.snippets.single;
    expect(snippet.marks.map((mark) => snippet.text.substring(mark.start, mark.end)), ['Heavenly', 'Father', 'listens']);

    final spanish = await search.search('heavenly father');
    expect(spanish.first.blessing.id, 'english');
    expect(spanish.skip(1).map((r) => r.blessing.id), unorderedEquals(['missing', 'boundary', 'spanish']));
    final boundary = spanish.singleWhere((r) => r.blessing.id == 'boundary');
    expect(boundary.snippets.map((s) => (s.paragraph, s.text)), [(0, 'Padre'), (1, 'Celestial')]);
    for (final snippet in boundary.snippets) {
      final mark = snippet.marks.single;
      expect(snippet.text.substring(mark.start, mark.end), snippet.text);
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
    expect((await search.search('salud')).length, 20);
    expect(store.searchIndex('"heal"* AND "prom"*', limit: 40), isNotEmpty);
    expect(store.searchIndex('"heal" AND "prom"*', limit: 40), isEmpty);
    final prefix = await latency(() => search.search('heal'));
    final typo = await latency(() => search.search('prieshtood'));
    final related = await latency(() => search.search('salud'));
    final all = await latency(() async => store.searchIndex('"healing"* AND "prom"*', limit: 40));
    final last = await latency(() async => store.searchIndex('"healing" AND "prom"*', limit: 40));
    stdout.writeln(
      'SQLite $version, migration ${ms(migration.elapsedMicroseconds)} ms, '
      'base $bytesBefore bytes, index growth ${bytesAfter - bytesBefore} bytes, '
      'total $bytesAfter bytes',
    );
    stdout.writeln('End to end prefix $prefix, typo $typo, bilingual $related');
    stdout.writeln('Two-term MATCH only, every term prefix $all, last term prefix $last');
    // a save with its tags as they were, and a delete (which merges the index)
    final kept = (await store.list()).take(6).toList();
    final save = Stopwatch()..start();
    for (final b in kept.take(5)) {
      await store.update(b..title = '${b.title} again');
    }
    save.stop();
    final delete = Stopwatch()..start();
    await store.delete(kept.last.id);
    delete.stop();
    stdout.writeln('Save ${ms(save.elapsedMicroseconds ~/ 5)} ms each, delete with merge ${ms(delete.elapsedMicroseconds)} ms');
  }, skip: Platform.environment['RUN_SEARCH_BENCHMARK'] != '1');
}

List<String> _indexIds(Database db, String match) => [
  for (final row in db.select(
    'SELECT k.blessing_id FROM blessing_search s JOIN blessing_search_keys k ON k.rowid = s.rowid WHERE blessing_search MATCH ?',
    [match],
  ))
    row['blessing_id'] as String,
];
