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

  test('a snippet keeps trailing punctuation when no words were clipped', () async {
    final text = 'Healings ${List.filled(11, 'comfort').join(' ')}.';
    expect(text.length, 97);
    final blessing = make('punctuation', text);
    await store.create(blessing);

    final snippet = (await search.search('heal')).single.snippets.single;
    expect(snippet.text, text);
    expect(snippet.clippedEnd, isFalse);
    expect(snippet.offset, 0);
  });

  test('shared blessing wording leaves exact, prefix, typo and list results relevant', () async {
    const shared =
        'I place my hands upon your head. Hear and seal these words. '
        'The gift of the Holy Ghost. The work of the Lord. Padre Celestial. Child of God.';
    for (final (id, topic, giver, recipient) in [
      ('peace', 'May you have peace and bendición.', 'Consuelo', ''),
      ('paz', 'Te bendigo con paz.', 'Fe', 'Esperanza'),
      ('heal', 'May healing come.', 'Salvador', 'Paz'),
      ('salud', 'Te bendigo con salud.', 'Cristóbal', ''),
      ('sanidad', 'Encontrarás sanidad.', '', ''),
      ('heart', 'Your heart will be strong.', '', ''),
      ('health', 'Your health will improve.', '', ''),
      ('priesthood', 'You will honor the priesthood.', '', ''),
    ]) {
      await store.create(
        make(id, '$shared $topic')
          ..from = giver
          ..recipient = recipient,
      );
    }

    Future<List<String>> ids(String query) async => (await search.search(query)).map((r) => r.blessing.id).toList();
    for (final (query, expected) in [
      ('peace', ['peace', 'paz']),
      ('heal', ['heal', 'health', 'salud', 'sanidad']),
      ('cristob', ['salud']),
      ('heart', ['heart']),
      ('fear', <String>[]),
      ('health', ['health', 'heal', 'salud', 'sanidad']),
      ('salud', ['salud', 'heal', 'health', 'sanidad']),
      ('bendicion', ['peace']),
      ('prieshtood', ['priesthood']),
    ]) {
      final found = await ids(query);
      expect(found, unorderedEquals(expected), reason: query);
      if (expected.isNotEmpty) expect(found.first, expected.first, reason: query);
    }
    for (final query in ['hope', 'comfort', 'savior', 'faith', 'cristo']) {
      expect(await ids(query), isEmpty, reason: query);
    }
  });

  test('the set phrases of nearly every blessing never make a list search find them all', () async {
    // how blessings open and close, in both languages (from the re-check of the word list)
    const english =
        'By the authority of the Holy Melchizedek Priesthood I place my hands upon your head and give you a blessing. '
        'Heavenly Father loves you; you are a child of God, born of goodly parents. '
        'Hear and seal these words. In the name of Jesus Christ, amen.';
    const spanish =
        'Por la autoridad del Santo Sacerdocio de Melquisedec pongo mis manos sobre tu cabeza. '
        'El Padre Celestial te ama; eres hija de Dios. Sello estas palabras. En el nombre de Jesucristo, amén.';
    for (final (id, topic) in [
      ('dad', 'Your dad will bless you.'),
      ('kids', 'Your children will be a joy.'),
      ('temple', 'You will be sealed in the temple.'),
      ('savior', 'Remember the Savior.'),
      ('baby', 'The birth of your baby.'),
      ('plain1', 'Work hard.'),
      ('plain2', 'Read often.'),
    ]) {
      await store.create(make(id, '$english $topic'));
    }
    for (final (id, topic) in [
      ('papa', 'Tu papá te bendecirá.'),
      ('hijo', 'Tu hijo vendrá.'),
      ('plain3', 'Lee a menudo.'),
    ]) {
      await store.create(make(id, '$spanish $topic'));
    }
    Future<List<String>> ids(String query) async => (await search.search(query)).map((r) => r.blessing.id).toList();
    for (final (query, expected) in [
      ('dad', ['dad', 'papa']),
      ('papá', ['papa', 'dad']),
      ('children', ['kids', 'hijo']),
      ('hijos', ['hijo', 'kids']),
      ('sealing', ['temple']),
      ('salvador', ['savior']),
      ('redeemer', ['savior']),
      ('daughter', <String>[]),
      ('parto', ['baby']),
    ]) {
      expect(await ids(query), unorderedEquals(expected), reason: query);
    }
    // the word typed is never filtered: "father" finds Heavenly Father where it was written (the
    // seven in English), and Spanish only where a father is not the Padre Celestial
    expect(await ids('father'), unorderedEquals(['dad', 'kids', 'temple', 'savior', 'baby', 'plain1', 'plain2', 'papa']));
    // typos of the words every blessing holds are still mended
    for (final typo in ['prieshtood', 'preisthood', 'priestood', 'melchisedek', 'authorty']) {
      expect(await ids(typo), isNotEmpty, reason: typo);
    }
    // but not a 7-letter word one letter off one of them: it has the shape of a real word
    // ("sealing" and "healing"), so "blesing" is left to the person
    expect(await ids('blesing'), isEmpty);
    // and a short real word is still not taken for a common one ("peace" is not "place")
    expect(await ids('peace'), isEmpty);
  });

  test('a typo is mended in a store of one blessing', () async {
    await store.create(make('one', 'By the authority of the Holy Melchizedek Priesthood. Keep your covenants.'));
    Future<List<String>> ids(String query) async => (await search.search(query)).map((r) => r.blessing.id).toList();
    expect(await ids('prieshtood'), ['one']);
    expect(await ids('covenents'), ['one']);
    expect(await ids('place'), isEmpty);
  });

  test('the list finds the common forms in the other language', () async {
    for (final (id, words) in [
      ('heals', 'The body heals.'),
      ('sanado', 'Has sido sanado.'),
      ('sanacion', 'Habrá sanación.'),
      ('enfermedades', 'Libre de enfermedades.'),
      ('esperanzas', 'Tus esperanzas.'),
      ('temores', 'Tus temores se irán.'),
      ('fears', 'Your fears will go.'),
      ('missions', 'Two missions.'),
      ('casaras', 'Te casarás en el templo.'),
      ('estudios', 'En tus estudios.'),
    ]) {
      await store.create(make(id, words));
    }
    Future<Set<String>> ids(String query) async => (await search.search(query)).map((r) => r.blessing.id).toSet();
    expect(await ids('health'), containsAll(['heals', 'sanado', 'sanacion']));
    expect(await ids('sick'), contains('enfermedades'));
    expect(await ids('hope'), contains('esperanzas'));
    expect(await ids('fear'), containsAll(['temores', 'fears']));
    expect(await ids('miedo'), containsAll(['temores', 'fears']));
    expect(await ids('misiones'), contains('missions'));
    expect(await ids('marriage'), contains('casaras'));
    expect(await ids('study'), contains('estudios'));
  });

  test('a real word one letter off a common word is not taken for it', () async {
    for (final id in ['a', 'b']) {
      await store.create(make(id, 'May healing come. Your Heavenly Father knows you.'));
    }
    Future<List<String>> ids(String query) async => (await search.search(query)).map((r) => r.blessing.id).toList();
    expect(await ids('sealing'), isEmpty);
    expect(await ids('fathers'), isEmpty);
    expect(await ids('dad'), isEmpty);
    expect(await ids('haeling'), unorderedEquals(['a', 'b']));
  });

  test('a father before a sentence break is a father; a child of a Heavenly Father is not', () async {
    await store.create(make('father', 'Listen to your father. In heaven, you will see him again.'));
    await store.create(make('daughter', 'You are a daughter of your Heavenly Father.'));
    await store.create(make('hija', 'Eres hija de nuestro Padre Celestial.'));
    Future<List<String>> ids(String query) async => (await search.search(query)).map((r) => r.blessing.id).toList();
    expect(await ids('dad'), ['father']);
    expect(await ids('daughter'), ['daughter']);
    expect(await ids('hija'), ['hija']);
  });

  test('a form of a marked stem widens both ways, and casar is the verb only', () async {
    await store.create(make('illness', 'Healed of an illness.'));
    await store.create(make('hope', 'Keep your hope.'));
    await store.create(make('study', 'Your study will bless you.'));
    await store.create(make('marry', 'You will marry in the temple.'));
    await store.create(make('surname', 'Conocerás a la familia Casariego.'));
    Future<List<String>> ids(String query) async => (await search.search(query)).map((r) => r.blessing.id).toList();
    expect(await ids('enfermedades'), ['illness']);
    expect(await ids('esperanzas'), ['hope']);
    expect(await ids('esperanzado'), ['hope']);
    expect(await ids('estudios'), ['study']);
    expect(await ids('casarás'), ['marry']);
    expect(await ids('marriage'), ['marry']);
  });

  for (final (query, unrelated) in [
    ('hear', 'corazón'),
    ('fall', 'muerte'),
    ('part', 'nacimiento'),
    ('casa', 'boda'),
    ('live', 'empleo'),
    ('line', 'tribe'),
    ('done', 'talento'),
    ('gran', 'abuela'),
    ('child', 'nacimiento'),
    ('sleep', 'Restoration'),
    ('lineage', 'tribulation'),
    ('family', 'familiar'),
    ('baby', 'Bebe del agua viva'),
    ('love', 'amargura'),
    ('wisdom', 'sabía'),
    ('nacimiento', 'birthright'),
    ('nacer', 'borne'),
    ('holy ghost', 'spiritual'),
  ]) {
    test('search for $query excludes unrelated wording $unrelated', () async {
      await store.create(make('unrelated', unrelated));
      expect(await search.search(query), isEmpty);
    });
  }

  test('Cristo remains searchable as a whole name and as a prefix in blessing text', () async {
    await store.create(make('name', '')..from = 'Cristo');
    await store.create(make('other-name', '')..from = 'Cristóbal');
    await store.create(make('text', 'Cristología')..recipient = 'Cristóbal');
    final results = await search.search('cristo');
    expect(results.map((r) => r.blessing.id), unorderedEquals(['name', 'text']));
    expect(results.singleWhere((r) => r.blessing.id == 'text').snippets.single.field, SearchField.words);
  });

  test('list snippets never mark an equivalent in the name columns', () async {
    await store.addPerson(Person(id: 'ring', name: 'Paz', created: DateTime.utc(2026)));
    await store.create(make('decoy', '')..personId = 'ring');
    await store.create(
      make('translated', '')
        ..personId = 'ring'
        ..from = 'Paz'
        ..recipient = 'Paz'
        ..tags = ['Paz'],
    );
    final result = (await search.search('peace')).single;
    expect(result.blessing.id, 'translated');
    expect(result.snippets.single.field, SearchField.tags);
  });

  test('the baby aliases require the written accent in stored words', () async {
    for (final (id, words) in [
      ('singular', 'El bebé'),
      ('plural', 'Los bebe\u0301s'),
      ('verb', 'Bebe del agua viva'),
      ('verbs', 'Bebes del agua viva'),
      ('both', 'El bebé bebe'),
    ]) {
      await store.create(make(id, words));
    }
    await store.create(make('verb-title', '', title: 'Bebe'));
    final source = KeywordSearchSource(store);
    expect((await source.find('baby', limit: 1)).single.blessingId, isIn(['singular', 'plural', 'both']));
    final results = await search.search('baby');
    expect(results.map((result) => result.blessing.id), unorderedEquals(['singular', 'plural', 'both']));
    for (final result in results) {
      final snippet = result.snippets.single;
      expect(snippet.marks, hasLength(1));
      final mark = snippet.marks.single;
      expect(snippet.text.substring(mark.start, mark.end), startsWith('beb'));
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

  test('Latin and Greek query folding and marks agree with the SQLite vocabulary', () async {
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
      'ϐϑϕϖϰϱϵ',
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
      'βθφπκρε',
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
    await store.create(make('two', 'Renewal'));
    await store.create(make('three', 'Courage'));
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
