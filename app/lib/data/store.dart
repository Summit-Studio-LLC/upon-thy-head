import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart';

import '../people/person.dart';
import '../polish/change.dart';
import '../review/tags.dart';
import '../sky/astro.dart';
import 'blessing.dart';
import 'sent_link.dart';

/// A store error, told only by its SQLite code. SQLite's own error repeats the statement and its
/// bound values (titles, names, words), and an error that is not caught is printed by Flutter even
/// in a release build, so none of it leaves this file (rule 2: nothing of a blessing in logs).
class StoreFailure implements Exception {
  const StoreFailure(this.code);
  final int code;
  @override
  String toString() => 'StoreFailure($code)';
}

/// [body], with any SQLite error told only by its code ([StoreFailure]).
T _quietly<T>(T Function() body) {
  try {
    return body();
  } on SqliteException catch (e) {
    throw StoreFailure(e.extendedResultCode);
  }
}

/// Where blessings are kept. The screens use only this; no SQL leaves this file.
abstract class BlessingStore {
  /// Every blessing, oldest given first; only those of [ownership] when it is set. "For me" here
  /// means on a ring: the person's own and every family member's (see [Blessing.personId]).
  Future<List<Blessing>> list({Ownership? ownership});

  /// The family members kept here, in the order they were added.
  Future<List<Person>> people();

  /// Adds [p].
  Future<void> addPerson(Person p);

  /// Writes [p]'s name and birth date over the stored one.
  Future<void> updatePerson(Person p);

  /// Removes the family member and every blessing on their ring, with their recordings, in one go.
  /// Nothing of anyone else's is touched.
  ///
  /// With [only], just those of theirs are removed; any other blessing on their ring (put there
  /// after the removal was confirmed) is kept, on the person's own ring.
  Future<void> removePerson(String id, {Set<String>? only});

  Future<Blessing?> get(String id);

  Future<int> count();

  /// Adds [b]. Its [Blessing.created] and [Blessing.updated] are kept as they are.
  Future<void> create(Blessing b);

  /// Writes every field of [b] over the stored one and sets [Blessing.updated] to now.
  Future<void> update(Blessing b);

  /// Words written from its recording, onto the row as it stands: [words] fill the words only
  /// where none are saved (typed words stand) and are kept as the first writing if there is none
  /// yet; the state is [status]. No other field is touched, so a copy read before the writing
  /// began (which can take minutes) never writes back an older title, ring or draft.
  ///
  /// Its review already finished and its recording kept for these words (`later`): once the phone
  /// has written words from it (not only typed ones: Android keeps it, typed words or not, until the
  /// phone writes them), the recording is let go in the same write, so no close between the two
  /// leaves it attached. The name of the file let go is answered (else ''), for the caller to put
  /// every copy it holds right first and then delete it ([deleteAudioFile]); a file left by a close
  /// just then belongs to nothing, and the next launch removes it. A `later` answered for one
  /// already `later` changes nothing.
  Future<String> writeWords(String id, {required String words, required WordsStatus status});

  /// Delete the recording file [name], which no blessing refers to any more.
  Future<void> deleteAudioFile(String name);

  /// Removes the blessing and its recording.
  Future<void> delete(String id);

  /// The recording's file, or null when [b] has none.
  String? audioPath(Blessing b);

  /// Every tag used on any blessing, most used first (then alphabetically).
  Future<List<String>> allTags();

  /// Erase the recording and forget it, keeping the words. The review step calls this when the
  /// person has finished reviewing. Only the recording is written to the row.
  Future<void> eraseAudio(Blessing b);

  /// Every link made on this phone, newest first. A link outlives its blessing (one passed along
  /// and then deleted keeps working until it stops), so each keeps a copy of the title.
  Future<List<SentLink>> links();

  Future<void> addLink(SentLink link);

  /// The link was stopped at [at] (here, or found gone at the service).
  Future<void> setLinkStopped(String id, DateTime at);

  /// Forget a link (one that ended a while ago).
  Future<void> removeLink(String id);

  Future<void> close();
}

/// [BlessingStore] in an SQLite file on the device.
class SqliteBlessingStore implements BlessingStore {
  SqliteBlessingStore._(this._db, this.audioDir);

  final Database _db;

  (int, int)? _searchVocabularyVersion;
  ({int blessingCount, List<({String term, int documents})> terms})? _searchVocabulary;

  /// Where recordings are kept (see data/audio.dart); null where there are none (unit tests).
  final String? audioDir;

  /// The file in the app's documents folder (backed up with the phone; never leaves it otherwise).
  static Future<String> defaultPath() async {
    final dir = await getApplicationDocumentsDirectory();
    return p.join(dir.path, 'blessings.sqlite');
  }

  /// Opens (creating if needed) the store at [path] and brings its schema up to date.
  static SqliteBlessingStore open(String path, {String? audioDir}) {
    File(path).parent.createSync(recursive: true);
    final db = sqlite3.open(path);
    db.execute('PRAGMA foreign_keys = ON');
    db.execute('PRAGMA journal_mode = WAL');
    migrate(db);
    return SqliteBlessingStore._(db, audioDir);
  }

  /// The schema version this code writes.
  static int get schemaVersion => _migrations.length;

  /// Step i takes the schema from version i to i + 1. Add new steps at the end; never edit old ones.
  static final List<void Function(Database)> _migrations = [
    (db) {
      db.execute('''
        CREATE TABLE blessings (
          id TEXT NOT NULL PRIMARY KEY,
          title TEXT NOT NULL,
          giver TEXT NOT NULL DEFAULT '',
          recipient TEXT NOT NULL DEFAULT '',
          ownership TEXT NOT NULL CHECK (ownership IN ('for_me', 'passing_on')),
          given_utc_minute INTEGER NOT NULL,
          utc_offset_minutes INTEGER NOT NULL,
          latitude REAL NOT NULL,
          longitude REAL NOT NULL,
          raw_text TEXT NOT NULL DEFAULT '',
          polished_text TEXT NOT NULL DEFAULT '',
          edits_json TEXT NOT NULL DEFAULT '[]',
          draft INTEGER NOT NULL DEFAULT 1,
          created_at_ms INTEGER NOT NULL,
          updated_at_ms INTEGER NOT NULL
        ) STRICT''');
      db.execute('CREATE INDEX blessings_by_owner_and_date ON blessings (ownership, given_utc_minute)');
      db.execute('''
        CREATE TABLE blessing_tags (
          blessing_id TEXT NOT NULL REFERENCES blessings (id) ON DELETE CASCADE,
          tag TEXT NOT NULL,
          position INTEGER NOT NULL,
          PRIMARY KEY (blessing_id, tag)
        ) STRICT''');
    },
    // 2: the recording, kept until reviewed, and the language it was spoken in
    (db) {
      db.execute("ALTER TABLE blessings ADD COLUMN audio TEXT NOT NULL DEFAULT ''");
      db.execute("ALTER TABLE blessings ADD COLUMN language TEXT NOT NULL DEFAULT ''");
    },
    // 3: the words as the phone first wrote them, kept unchanged under the person's corrections.
    // Until now nothing could correct the words, so what is there is still the first writing.
    (db) {
      db.execute("ALTER TABLE blessings ADD COLUMN first_text TEXT NOT NULL DEFAULT ''");
      db.execute('UPDATE blessings SET first_text = raw_text');
    },
    // 4: whether the words have been written from the recording yet, so a blessing saved at Amen
    // whose words were not yet written when the app closed gets them at the next launch. A draft
    // that already has its recording and no words is taken as not yet written.
    (db) {
      db.execute("ALTER TABLE blessings ADD COLUMN words_state TEXT NOT NULL DEFAULT 'written'");
      db.execute("UPDATE blessings SET words_state = 'pending' WHERE draft = 1 AND audio != '' AND trim(raw_text) = ''");
    },
    // 5: tags begin with a capital ("healing" → "Healing"), as they now do when added. Two tags on
    // one blessing that become the same are kept once, in the place of the first.
    (db) {
      final rows = db.select('SELECT blessing_id, tag FROM blessing_tags ORDER BY blessing_id, position');
      final byBlessing = <String, List<String>>{};
      for (final r in rows) {
        (byBlessing[r['blessing_id'] as String] ??= []).add(r['tag'] as String);
      }
      db.execute('DELETE FROM blessing_tags');
      for (final MapEntry(key: id, value: tags) in byBlessing.entries) {
        final kept = TagRules.add([], tags.join(','));
        for (var i = 0; i < kept.length; i++) {
          db.execute('INSERT INTO blessing_tags (blessing_id, tag, position) VALUES (?, ?, ?)', [id, kept[i], i]);
        }
      }
    },
    // 6: polish's changes get their own table, each with its place in the spoken words and whether
    // it is kept or restored. The earlier `edits_json` had neither: each earlier change is found in
    // the spoken words in order and kept (they were all applied before); one that cannot be found
    // is dropped. `polished_text` stays as a copy of the polished words, worked out on every save.
    (db) {
      db.execute('''
        CREATE TABLE blessing_changes (
          blessing_id TEXT NOT NULL REFERENCES blessings (id) ON DELETE CASCADE,
          position INTEGER NOT NULL,
          start_at INTEGER NOT NULL CHECK (start_at >= 0),
          was TEXT NOT NULL CHECK (was != ''),
          now TEXT NOT NULL,
          kind TEXT NOT NULL,
          source TEXT NOT NULL,
          kept INTEGER NOT NULL CHECK (kept IN (0, 1)),
          PRIMARY KEY (blessing_id, position)
        ) STRICT''');
      db.execute('ALTER TABLE blessings ADD COLUMN polish_asked INTEGER NOT NULL DEFAULT 0');
      for (final r in db.select("SELECT id, raw_text, edits_json FROM blessings WHERE edits_json NOT IN ('', '[]')")) {
        final old = [
          for (final e in jsonDecode(r['edits_json'] as String) as List)
            if (e is Map && e['was'] is String && e['now'] is String)
              (kind: kindOfLegacy(e['what'] is String ? e['what'] as String : ''), was: e['was'] as String, now: e['now'] as String),
        ];
        final changes = locateChanges(r['raw_text'] as String, old);
        _insertChanges(db, r['id'] as String, changes);
        db.execute('UPDATE blessings SET polish_asked = 1 WHERE id = ?', [r['id']]);
      }
      db.execute('ALTER TABLE blessings DROP COLUMN edits_json');
    },
    // 7: links made on this phone (share/links.dart), and when a blessing being passed along was
    // sent. A link names its blessing but does not go with it: one passed along and then deleted
    // keeps working until it stops, and stays in "Your links". Its stop token is never here; it is
    // in the Keychain (share/link_crypto.dart).
    (db) {
      db.execute('''
        CREATE TABLE links (
          id TEXT NOT NULL PRIMARY KEY,
          blessing_id TEXT NOT NULL,
          title TEXT NOT NULL,
          sent_at_ms INTEGER NOT NULL,
          expires_at_ms INTEGER NOT NULL,
          stopped_at_ms INTEGER
        ) STRICT''');
      db.execute('CREATE INDEX links_by_blessing ON links (blessing_id)');
      db.execute('ALTER TABLE blessings ADD COLUMN sent_at_ms INTEGER');
    },
    // 8: family members (people/person.dart), each with a ring of their own, and whose ring each
    // blessing is on. Every blessing so far is the person's own ('').
    (db) {
      db.execute('''
        CREATE TABLE people (
          id TEXT NOT NULL PRIMARY KEY,
          name TEXT NOT NULL CHECK (name != ''),
          born TEXT,
          created_at_ms INTEGER NOT NULL
        ) STRICT''');
      db.execute("ALTER TABLE blessings ADD COLUMN person_id TEXT NOT NULL DEFAULT ''");
      db.execute('CREATE INDEX blessings_by_person ON blessings (person_id)');
    },
    // 9: blessings entered from a written copy (typed or pasted, not recorded), and how much of the
    // date each is known to: the day, the month, or only the year ('unset' while an entry is still
    // being written). Every blessing so far was recorded, on a known day.
    (db) {
      db.execute("ALTER TABLE blessings ADD COLUMN date_precision TEXT NOT NULL DEFAULT 'day' CHECK (date_precision IN ('day', 'month', 'year', 'unset'))");
      db.execute('ALTER TABLE blessings ADD COLUMN entered INTEGER NOT NULL DEFAULT 0 CHECK (entered IN (0, 1))');
    },
    // 10: a family member's ring handed to their own phone (share/ring_file.dart): who kept each
    // blessing that came that way ('' for every other), and when a ring here was last handed over.
    (db) {
      db.execute("ALTER TABLE blessings ADD COLUMN kept_by TEXT NOT NULL DEFAULT ''");
      db.execute('ALTER TABLE people ADD COLUMN handed_at_ms INTEGER');
    },
    // 11: search over the words and names already kept here, with a short prefix index for typing.
    // The index holds no copy of the words (contentless): a search answers ids and scores, and the
    // snippets are cut from the blessing itself (search/search.dart). The triggers keep it with its
    // blessing even when the change comes from a cascade; a contentless row is changed by deleting
    // and inserting it whole, from the view. A delete only marks the old row (FTS5's secure-delete
    // does not apply to a contentless table), so [delete] and [removePerson] rewrite the index
    // after (see [_forgetDeleted]).
    (db) {
      // `polished_text` is a copy worked out on every save, and until now nothing read it: a store
      // from before 6 can hold a polish whose change was dropped then, and words written from a
      // recording left it empty. It is worked out again here, so the index has the words as shown.
      final changes = <String, List<Change>>{};
      for (final r in db.select('SELECT * FROM blessing_changes ORDER BY blessing_id, position')) {
        (changes[r['blessing_id'] as String] ??= []).add(_changeOf(r));
      }
      for (final r in db.select('SELECT id, raw_text, polished_text FROM blessings')) {
        final shown = applyChanges(r['raw_text'] as String, changes[r['id']] ?? const []);
        if (shown != r['polished_text']) db.execute('UPDATE blessings SET polished_text = ? WHERE id = ?', [shown, r['id']]);
      }
      const columns = 'rowid, title, words, spoken, giver, recipient, tags, family';
      db.execute('''
        CREATE VIRTUAL TABLE blessing_search USING fts5(
          title, words, spoken, giver, recipient, tags, family,
          content = '', contentless_delete = 1,
          tokenize = 'unicode61 remove_diacritics 2', prefix = '2 3'
        );
        CREATE VIRTUAL TABLE blessing_search_vocab USING fts5vocab(blessing_search, row);

        -- A blessing's implicit rowid can change if SQLite vacuums the file.
        CREATE TABLE blessing_search_keys (
          rowid INTEGER PRIMARY KEY,
          blessing_id TEXT NOT NULL UNIQUE
        ) STRICT;

        CREATE VIEW blessing_search_fields AS
        SELECT k.rowid AS rowid, b.id AS id,
          -- These are the two default titles in Strings.isUntitled (test/search_store_test.dart
          -- holds them to it).
          CASE WHEN b.title IN ('Blessing', 'Bendición') THEN '' ELSE b.title END AS title,
          b.polished_text AS words, b.raw_text AS spoken, b.giver AS giver, b.recipient AS recipient,
          coalesce((SELECT group_concat(tag)
            FROM blessing_tags WHERE blessing_id = b.id), '') AS tags,
          coalesce((SELECT name FROM people WHERE id = b.person_id), '') AS family
        FROM blessing_search_keys k JOIN blessings b ON b.id = k.blessing_id;

        INSERT INTO blessing_search_keys (blessing_id) SELECT id FROM blessings;
        INSERT INTO blessing_search ($columns) SELECT $columns FROM blessing_search_fields;

        CREATE TRIGGER blessing_search_insert AFTER INSERT ON blessings BEGIN
          INSERT INTO blessing_search_keys (blessing_id) VALUES (new.id);
          INSERT INTO blessing_search ($columns) SELECT $columns FROM blessing_search_fields WHERE id = new.id;
        END;

        CREATE TRIGGER blessing_search_update AFTER UPDATE ON blessings
        WHEN old.id != new.id OR old.title != new.title OR old.polished_text != new.polished_text
          OR old.raw_text != new.raw_text OR old.giver != new.giver OR old.recipient != new.recipient
          OR old.person_id != new.person_id
        BEGIN
          UPDATE blessing_search_keys SET blessing_id = new.id WHERE blessing_id = old.id;
          DELETE FROM blessing_search
            WHERE rowid = (SELECT rowid FROM blessing_search_keys WHERE blessing_id = new.id);
          INSERT INTO blessing_search ($columns) SELECT $columns FROM blessing_search_fields WHERE id = new.id;
        END;

        CREATE TRIGGER blessing_search_delete AFTER DELETE ON blessings BEGIN
          DELETE FROM blessing_search
            WHERE rowid = (SELECT rowid FROM blessing_search_keys WHERE blessing_id = old.id);
          DELETE FROM blessing_search_keys WHERE blessing_id = old.id;
        END;

        CREATE TRIGGER blessing_search_tag_insert AFTER INSERT ON blessing_tags BEGIN
          DELETE FROM blessing_search
            WHERE rowid = (SELECT rowid FROM blessing_search_keys WHERE blessing_id = new.blessing_id);
          INSERT INTO blessing_search ($columns) SELECT $columns FROM blessing_search_fields WHERE id = new.blessing_id;
        END;

        CREATE TRIGGER blessing_search_tag_delete AFTER DELETE ON blessing_tags
        -- During a cascade the blessing is already gone. Its own trigger removes the index row.
        WHEN EXISTS (SELECT 1 FROM blessings WHERE id = old.blessing_id)
        BEGIN
          DELETE FROM blessing_search
            WHERE rowid = (SELECT rowid FROM blessing_search_keys WHERE blessing_id = old.blessing_id);
          INSERT INTO blessing_search ($columns) SELECT $columns FROM blessing_search_fields WHERE id = old.blessing_id;
        END;

        CREATE TRIGGER blessing_search_person_rename AFTER UPDATE OF name ON people
        WHEN old.name != new.name
        BEGIN
          DELETE FROM blessing_search WHERE rowid IN (
            SELECT k.rowid FROM blessings b JOIN blessing_search_keys k ON k.blessing_id = b.id
            WHERE b.person_id = new.id
          );
          INSERT INTO blessing_search ($columns) SELECT $columns FROM blessing_search_fields
            WHERE id IN (SELECT id FROM blessings WHERE person_id = new.id);
        END;

        CREATE TRIGGER blessing_search_person_delete AFTER DELETE ON people BEGIN
          DELETE FROM blessing_search WHERE rowid IN (
            SELECT k.rowid FROM blessings b JOIN blessing_search_keys k ON k.blessing_id = b.id
            WHERE b.person_id = old.id
          );
          INSERT INTO blessing_search ($columns) SELECT $columns FROM blessing_search_fields
            WHERE id IN (SELECT id FROM blessings WHERE person_id = old.id);
        END;
      ''');
    },
  ];

  static Change _changeOf(Row r) => Change(
        start: r['start_at'] as int,
        was: r['was'] as String,
        now: r['now'] as String,
        kind: ChangeKind.fromCode(r['kind'] as String),
        source: r['source'] as String,
        kept: r['kept'] == 1,
      );

  static void _insertChanges(Database db, String id, List<Change> changes) {
    for (var i = 0; i < changes.length; i++) {
      final c = changes[i];
      db.execute(
        'INSERT INTO blessing_changes (blessing_id, position, start_at, was, now, kind, source, kept) VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
        [id, i, c.start, c.was, c.now, c.kind.code, c.source, c.kept ? 1 : 0],
      );
    }
  }

  static void migrate(Database db) => migrateTo(db, _migrations.length);

  /// Brings [db] up to schema version [to] (tests use this to make a file as an older release left it).
  static void migrateTo(Database db, int to) {
    final from = db.userVersion;
    if (from > _migrations.length) {
      throw StateError('The blessings file is version $from; this app reads up to ${_migrations.length}.');
    }
    for (var v = from; v < to; v++) {
      _tx(db, () {
        _migrations[v](db);
        db.userVersion = v + 1;
      });
    }
  }

  static T _tx<T>(Database db, T Function() body) => _quietly(() {
        db.execute('BEGIN IMMEDIATE');
        try {
          final r = body();
          db.execute('COMMIT');
          return r;
        } catch (_) {
          db.execute('ROLLBACK');
          rethrow;
        }
      });

  static String _owner(Ownership o) => switch (o) {
        Ownership.forMe => 'for_me',
        Ownership.passingOn => 'passing_on',
      };

  static const _columns = 'id, title, giver, recipient, ownership, given_utc_minute, utc_offset_minutes, '
      'latitude, longitude, raw_text, polished_text, polish_asked, draft, created_at_ms, updated_at_ms, audio, language, words_state, first_text, sent_at_ms, '
      'person_id, date_precision, entered, kept_by';

  List<Object?> _values(Blessing b) => [
        b.id,
        b.title,
        b.from,
        b.recipient,
        _owner(b.ownership),
        b.utc.millisecondsSinceEpoch ~/ 60000,
        b.utcOffset.inMinutes,
        b.place.lat,
        b.place.lon,
        b.rawText,
        b.polishedText,
        b.polishAsked ? 1 : 0,
        b.draft ? 1 : 0,
        b.created.millisecondsSinceEpoch,
        b.updated.millisecondsSinceEpoch,
        b.audio,
        b.language,
        b.wordsStatus.code,
        b.firstText,
        b.sent?.millisecondsSinceEpoch,
        // one passed along is on no ring
        b.ownership == Ownership.passingOn ? '' : b.personId,
        b.precision.code,
        b.entered ? 1 : 0,
        b.keptBy,
      ];

  Blessing _read(Row r, Map<String, List<String>> tags, Map<String, List<Change>> changes) {
    final id = r['id'] as String;
    return Blessing(
      id: id,
      title: r['title'] as String,
      from: r['giver'] as String,
      recipient: r['recipient'] as String,
      ownership: r['ownership'] == 'passing_on' ? Ownership.passingOn : Ownership.forMe,
      personId: r['person_id'] as String,
      utc: DateTime.fromMillisecondsSinceEpoch((r['given_utc_minute'] as int) * 60000, isUtc: true),
      utcOffset: Duration(minutes: r['utc_offset_minutes'] as int),
      place: Place(r['latitude'] as double, r['longitude'] as double),
      rawText: r['raw_text'] as String,
      changes: changes[id] ?? [],
      polishAsked: r['polish_asked'] == 1,
      tags: tags[id] ?? const [],
      draft: r['draft'] == 1,
      audio: r['audio'] as String,
      language: r['language'] as String,
      wordsStatus: WordsStatus.fromCode(r['words_state'] as String),
      firstText: r['first_text'] as String,
      sent: r['sent_at_ms'] == null ? null : DateTime.fromMillisecondsSinceEpoch(r['sent_at_ms'] as int, isUtc: true),
      created: DateTime.fromMillisecondsSinceEpoch(r['created_at_ms'] as int, isUtc: true),
      updated: DateTime.fromMillisecondsSinceEpoch(r['updated_at_ms'] as int, isUtc: true),
      precision: DatePrecision.fromCode(r['date_precision'] as String),
      entered: r['entered'] == 1,
      keptBy: r['kept_by'] as String,
    );
  }

  Map<String, List<String>> _tags([String? id]) {
    final rows = id == null
        ? _db.select('SELECT blessing_id, tag FROM blessing_tags ORDER BY blessing_id, position')
        : _db.select('SELECT blessing_id, tag FROM blessing_tags WHERE blessing_id = ? ORDER BY position', [id]);
    final out = <String, List<String>>{};
    for (final r in rows) {
      (out[r['blessing_id'] as String] ??= []).add(r['tag'] as String);
    }
    return out;
  }

  Map<String, List<Change>> _changes([String? id]) {
    final rows = id == null
        ? _db.select('SELECT * FROM blessing_changes ORDER BY blessing_id, position')
        : _db.select('SELECT * FROM blessing_changes WHERE blessing_id = ? ORDER BY position', [id]);
    final out = <String, List<Change>>{};
    for (final r in rows) {
      (out[r['blessing_id'] as String] ??= []).add(_changeOf(r));
    }
    return out;
  }

  void _writeChanges(Blessing b) {
    _db.execute('DELETE FROM blessing_changes WHERE blessing_id = ?', [b.id]);
    final sorted = [...b.changes]..sort((x, y) => x.start.compareTo(y.start));
    _insertChanges(_db, b.id, sorted);
  }

  void _writeTags(Blessing b) {
    // unchanged (almost every save): nothing written, so the search index is not rebuilt per tag
    final kept = [for (final r in _db.select('SELECT tag FROM blessing_tags WHERE blessing_id = ? ORDER BY position', [b.id])) r['tag'] as String];
    final tags = b.tags.toSet().toList();
    if (kept.length == tags.length && Iterable.generate(tags.length).every((i) => kept[i] == tags[i])) return;
    _db.execute('DELETE FROM blessing_tags WHERE blessing_id = ?', [b.id]);
    final seen = <String>{};
    for (final t in b.tags) {
      if (!seen.add(t)) continue;
      _db.execute('INSERT INTO blessing_tags (blessing_id, tag, position) VALUES (?, ?, ?)', [b.id, t, seen.length - 1]);
    }
  }

  /// Finds blessings with a reading page, by their weighted keyword score (higher is better).
  List<({String id, double score})> searchIndex(String ftsMatch, {required int limit}) => _quietly(() => [
        for (final r in _db.select('''
          SELECT b.id, -bm25(blessing_search, 10, 1, 0.6, 4, 4, 5, 4) AS score
          FROM blessing_search
            JOIN blessing_search_keys k ON k.rowid = blessing_search.rowid
            JOIN blessings b ON b.id = k.blessing_id
          WHERE blessing_search MATCH ? AND b.date_precision != 'unset'
          ORDER BY score DESC, blessing_search.rowid
          LIMIT ?
        ''', [ftsMatch, limit]))
          (id: r['id'] as String, score: r['score'] as double),
      ]);

  /// The index's folded terms and their document counts, for the typo tier.
  ({int blessingCount, List<({String term, int documents})> terms}) searchVocabulary() => _quietly(() {
    // total_changes sees writes on this connection, and data_version sees other connections.
    final version = (
      _db.select('SELECT total_changes()').single.values.single as int,
      _db.select('PRAGMA data_version').single.values.single as int,
    );
    if (_searchVocabularyVersion == version) return _searchVocabulary!;

    // Read the counts in the same snapshot, even if the vocabulary is empty.
    final rows = _db.select('''
      SELECT term, doc, blessing_count
      FROM (SELECT count(*) AS blessing_count FROM blessings)
      LEFT JOIN blessing_search_vocab ON TRUE
    ''');
    final vocabulary = (
      blessingCount: rows.first['blessing_count'] as int,
      terms: List<({String term, int documents})>.unmodifiable([
        for (final row in rows)
          if (row['term'] case final String term) (term: term, documents: row['doc'] as int),
      ]),
    );
    _searchVocabularyVersion = version;
    return _searchVocabulary = vocabulary;
  });

  @override
  Future<List<Blessing>> list({Ownership? ownership}) async => _quietly(() {
    final rows = ownership == null
        ? _db.select('SELECT $_columns FROM blessings ORDER BY given_utc_minute, created_at_ms, id')
        : _db.select('SELECT $_columns FROM blessings WHERE ownership = ? ORDER BY given_utc_minute, created_at_ms, id', [_owner(ownership)]);
    final tags = _tags(), changes = _changes();
    return [for (final r in rows) _read(r, tags, changes)];
  });

  @override
  // read, as written, quietly: SQLite's own error repeats the id it was asked for (rule 2)
  Future<Blessing?> get(String id) async => _quietly(() {
    final rows = _db.select('SELECT $_columns FROM blessings WHERE id = ?', [id]);
    return rows.isEmpty ? null : _read(rows.first, _tags(id), _changes(id));
  });

  @override
  Future<int> count() async => _db.select('SELECT count(*) AS n FROM blessings').first['n'] as int;

  @override
  Future<void> create(Blessing b) async {
    _tx(_db, () {
      _db.execute('INSERT INTO blessings ($_columns) VALUES (${List.filled(24, '?').join(', ')})', _values(b));
      _writeTags(b);
      _writeChanges(b);
    });
  }

  @override
  Future<void> update(Blessing b) async {
    b.updated = DateTime.now().toUtc();
    _tx(_db, () {
      final v = _values(b);
      _db.execute(
        'UPDATE blessings SET title = ?, giver = ?, recipient = ?, ownership = ?, given_utc_minute = ?, utc_offset_minutes = ?, '
        'latitude = ?, longitude = ?, raw_text = ?, polished_text = ?, polish_asked = ?, draft = ?, created_at_ms = ?, updated_at_ms = ?, '
        'audio = ?, language = ?, words_state = ?, '
        // the first writing is kept as it was once there is one
        "first_text = CASE WHEN first_text = '' THEN ? ELSE first_text END, "
        'sent_at_ms = ?, person_id = ?, date_precision = ?, entered = ?, kept_by = ? '
        'WHERE id = ?',
        [...v.skip(1), b.id],
      );
      if (_db.updatedRows != 1) throw StateError('No blessing ${b.id} to update');
      _writeTags(b);
      _writeChanges(b);
    });
  }

  @override
  Future<String> writeWords(String id, {required String words, required WordsStatus status}) async {
    return _tx(_db, () {
      final rows = _db.select('SELECT raw_text, first_text, draft, audio, words_state FROM blessings WHERE id = ?', [id]);
      if (rows.isEmpty) throw StateError('No blessing $id to write words to');
      final r = rows.first;
      final kept = r['words_state'] == WordsStatus.later.code;
      if (kept && status == WordsStatus.later) return '';
      // empty as the screens judge it (Dart's trim: line breaks and tabs too, not only spaces)
      final raw = r['raw_text'] as String, first = r['first_text'] as String, audio = r['audio'] as String;
      final text = raw.trim().isEmpty ? words : raw;
      // the phone's words count as kept only once they are the first writing, which nothing edits
      // (in the words alone, the next correction would leave them nowhere)
      final saved = words.trim().isNotEmpty && first.isEmpty;
      final finished = r['draft'] == 0;
      // the recording goes only once the phone's own words from it are saved (a received copy that
      // filled both places leaves them nowhere: the recording stays)
      final letGo = kept && finished && status != WordsStatus.later && saved ? audio : '';
      // finished, kept for its words, and still none: it waits on, tried again at every launch
      final state = kept && finished && text.trim().isEmpty ? WordsStatus.later : status;
      // the polished copy follows words written into an empty place (search reads it)
      final polished = text == raw ? null : applyChanges(text, _changes(id)[id] ?? const []);
      _db.execute(
        'UPDATE blessings SET raw_text = ?, polished_text = coalesce(?, polished_text), first_text = ?, words_state = ?, audio = ?, updated_at_ms = ? WHERE id = ?',
        [text, polished, first.isEmpty ? words : first, state.code, letGo.isEmpty ? audio : '', DateTime.now().toUtc().millisecondsSinceEpoch, id],
      );
      return letGo;
    });
  }

  @override
  Future<void> deleteAudioFile(String name) => _deleteFile(name);

  @override
  Future<List<Person>> people() async => _quietly(() => [
        for (final r in _db.select('SELECT * FROM people ORDER BY created_at_ms, rowid'))
          Person(
            id: r['id'] as String,
            name: r['name'] as String,
            born: Day.parse(r['born'] as String?),
            handed: r['handed_at_ms'] == null ? null : DateTime.fromMillisecondsSinceEpoch(r['handed_at_ms'] as int, isUtc: true),
            created: DateTime.fromMillisecondsSinceEpoch(r['created_at_ms'] as int, isUtc: true),
          ),
      ]);

  @override
  Future<void> addPerson(Person p) async => _quietly(() => _db.execute(
        'INSERT INTO people (id, name, born, created_at_ms, handed_at_ms) VALUES (?, ?, ?, ?, ?)',
        [p.id, p.name, p.born?.code, p.created.millisecondsSinceEpoch, p.handed?.millisecondsSinceEpoch],
      ));

  @override
  Future<void> updatePerson(Person p) async {
    _quietly(() => _db.execute('UPDATE people SET name = ?, born = ?, handed_at_ms = ? WHERE id = ?', [p.name, p.born?.code, p.handed?.millisecondsSinceEpoch, p.id]));
    if (_db.updatedRows != 1) throw StateError('No family member ${p.id} to update');
  }

  @override
  Future<void> removePerson(String id, {Set<String>? only}) async {
    // never the person's own ring, whatever is asked
    if (id.isEmpty) return;
    // what is theirs is read again inside the one write, with nothing awaited between: a blessing
    // put on their ring meanwhile is kept (on the person's own ring, with [only]); one counted but
    // moved away meanwhile is not theirs any more, and is left as it is, recording and all
    final rows = _tx(_db, () {
      final all = _db.select('SELECT id, audio FROM blessings WHERE person_id = ?', [id]);
      final gone = [for (final r in all) if (only == null || only.contains(r['id'])) r];
      for (final r in all) {
        if (only != null && !only.contains(r['id'])) _db.execute("UPDATE blessings SET person_id = '' WHERE id = ?", [r['id']]);
      }
      _db.execute('DELETE FROM blessings WHERE person_id = ?', [id]);
      _db.execute('DELETE FROM people WHERE id = ?', [id]);
      return gone;
    });
    _forgetDeleted();
    // then the recording notes of exactly those removed, with nothing awaited since the write: one
    // that moved away keeps its note, so recordings still in parts are still joined into it (a close
    // in between leaves a note that rebuilds a removed one as a draft: nothing is lost)
    for (final r in rows) {
      _deleteLeftNow(r['id'] as String, (n) => n.contains('.recording.json'));
      _deleteAside(r['id'] as String);
    }
    // a file that cannot be deleted is never taken for a removal that did not happen (the next
    // launch's tidy removes it)
    for (final r in rows) {
      try {
        await _deleteFile(r['audio'] as String);
        await _deleteParts(r['id'] as String);
      } catch (_) {}
    }
    // a page saved while the files went, still naming them: on the person's own ring
    _quietly(() => _db.execute("UPDATE blessings SET person_id = '' WHERE person_id = ?", [id]));
  }

  @override
  Future<void> delete(String id) async {
    final rows = _db.select('SELECT audio FROM blessings WHERE id = ?', [id]);
    await _deleteNote(id);
    _deleteAside(id);
    // told only by its code if it fails: SQLite's own error names the blessing's id (rule 2)
    _quietly(() => _db.execute('DELETE FROM blessings WHERE id = ?', [id]));
    _forgetDeleted();
    if (rows.isNotEmpty) {
      await _deleteFile(rows.first['audio'] as String);
      _deleteWordsPlace(rows.first['audio'] as String);
    }
    await _deleteParts(id);
  }

  /// Android keeps the words written so far from a recording beside the audio folder, as
  /// `words/<audio>.json` (record/android_words.dart): a blessing deleted mid-writing takes them
  /// now, not at the next launch's tidy.
  void _deleteWordsPlace(String audio) {
    if (audio.isEmpty || audioDir == null || p.basename(audio) != audio) return;
    for (final suffix in ['.json', '.json.tmp']) {
      try {
        final f = File(p.join(p.dirname(audioDir!), 'words', '$audio$suffix'));
        if (f.existsSync()) f.deleteSync();
      } on FileSystemException catch (_) {}
    }
  }

  /// The search index merged into one, so the words of a blessing just deleted leave its pages now
  /// rather than at some later merge (a contentless delete only marks them). A store holds tens of
  /// blessings, so this is quick; if it fails, the deleted blessing is still never found (every
  /// search joins the blessings that are kept) and the next merge drops it.
  void _forgetDeleted() {
    try {
      _db.execute("INSERT INTO blessing_search (blessing_search) VALUES ('optimize')");
    } on SqliteException catch (_) {}
  }

  /// A draft saved at Amen while its parts could not be joined still has them, and its recording
  /// note, beside it (record/recovery.dart). The note goes before the blessing does, so a close in
  /// between can never rebuild a blessing that was deleted; its parts go after.
  Future<void> _deleteNote(String id) => _deleteLeft(id, (n) => n.contains('.recording.json'));

  Future<void> _deleteParts(String id) => _deleteLeft(id, (n) => n.endsWith('.aac'));

  /// What recovery set aside because it would not open (audio/unreadable/, which no clean-up
  /// touches; Adts.kt): deleting the blessing deletes its recording, whatever state it is in. In
  /// [delete] it goes before the row, so a close in between never leaves it with nothing to delete
  /// it by; in [removePerson], at once after the one write, with nothing awaited between.
  void _deleteAside(String id) {
    final aside = audioDir == null ? null : Directory(p.join(audioDir!, 'unreadable'));
    if (aside == null || !aside.existsSync()) return;
    for (final e in aside.listSync()) {
      if (e is File && p.basename(e.path).startsWith('$id.')) {
        try {
          e.deleteSync();
        } on FileSystemException catch (_) {}
      }
    }
  }

  void _deleteLeftNow(String id, bool Function(String name) which) {
    final dir = audioDir == null ? null : Directory(audioDir!);
    if (dir == null || !dir.existsSync()) return;
    for (final e in dir.listSync()) {
      final n = p.basename(e.path);
      if (e is File && n.startsWith('$id.') && which(n)) {
        try {
          e.deleteSync();
        } on FileSystemException catch (_) {}
      }
    }
  }

  Future<void> _deleteLeft(String id, bool Function(String name) which) async {
    final dir = audioDir == null ? null : Directory(audioDir!);
    if (dir == null || !dir.existsSync()) return;
    for (final e in dir.listSync()) {
      final n = p.basename(e.path);
      if (e is File && n.startsWith('$id.') && which(n)) {
        try {
          await e.delete();
        } on FileSystemException catch (_) {}
      }
    }
  }

  @override
  Future<List<String>> allTags() async => [
        for (final r in _db.select('SELECT tag, count(*) AS n FROM blessing_tags GROUP BY tag ORDER BY n DESC, tag COLLATE NOCASE'))
          r['tag'] as String,
      ];

  @override
  String? audioPath(Blessing b) => b.audio.isEmpty || audioDir == null ? null : p.join(audioDir!, b.audio);

  @override
  Future<void> eraseAudio(Blessing b) async {
    final name = b.audio;
    if (name.isEmpty) return;
    // the recording only: the rest of the row stays as it is saved, whatever copy [b] is; [b] is
    // changed only once the row is
    _quietly(() => _db.execute('UPDATE blessings SET audio = ?, updated_at_ms = ? WHERE id = ?', ['', DateTime.now().toUtc().millisecondsSinceEpoch, b.id]));
    if (_db.updatedRows != 1) throw StateError('No blessing ${b.id} to update');
    b.audio = '';
    await _deleteFile(name);
  }

  Future<void> _deleteFile(String name) async {
    if (name.isEmpty || audioDir == null) return;
    // only a plain file name inside the audio folder, never a path elsewhere
    if (p.basename(name) != name) return;
    final f = File(p.join(audioDir!, name));
    if (await f.exists()) await f.delete();
  }

  @override
  Future<List<SentLink>> links() async => [
        for (final r in _db.select('SELECT * FROM links ORDER BY sent_at_ms DESC, id'))
          SentLink(
            id: r['id'] as String,
            blessingId: r['blessing_id'] as String,
            title: r['title'] as String,
            sent: DateTime.fromMillisecondsSinceEpoch(r['sent_at_ms'] as int, isUtc: true),
            expires: DateTime.fromMillisecondsSinceEpoch(r['expires_at_ms'] as int, isUtc: true),
            stopped: r['stopped_at_ms'] == null ? null : DateTime.fromMillisecondsSinceEpoch(r['stopped_at_ms'] as int, isUtc: true),
          ),
      ];

  @override
  Future<void> addLink(SentLink l) async => _quietly(() => _db.execute(
        'INSERT INTO links (id, blessing_id, title, sent_at_ms, expires_at_ms, stopped_at_ms) VALUES (?, ?, ?, ?, ?, ?)',
        [l.id, l.blessingId, l.title, l.sent.millisecondsSinceEpoch, l.expires.millisecondsSinceEpoch, l.stopped?.millisecondsSinceEpoch],
      ));

  @override
  Future<void> setLinkStopped(String id, DateTime at) async =>
      _db.execute('UPDATE links SET stopped_at_ms = ? WHERE id = ? AND stopped_at_ms IS NULL', [at.millisecondsSinceEpoch, id]);

  @override
  Future<void> removeLink(String id) async => _db.execute('DELETE FROM links WHERE id = ?', [id]);

  @override
  Future<void> close() async => _db.close();
}
