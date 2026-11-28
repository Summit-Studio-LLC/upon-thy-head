import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:upon_thy_head/data/blessing.dart';
import 'package:upon_thy_head/data/store.dart';
import 'package:upon_thy_head/search/related_words.dart';
import 'package:upon_thy_head/search/search.dart';

void main() {
  // One known Spanish form per group. The first form is the English test anchor.
  const spanish = {
    'salud',
    'enfermedad',
    'fiebre',
    'gripe',
    'cirugía',
    'médico',
    'clínica',
    'corazón',
    'accidente',
    'lesión',
    'fractura',
    'consuelo',
    'paz',
    'miedo',
    'ansiedad',
    'tristeza',
    'depresión',
    'esperanza',
    'duelo',
    'muerte',
    'misión',
    'familia',
    'madre',
    'padre',
    'abuelo',
    'niño',
    'bebé',
    'nacimiento',
    'embarazo',
    'matrimonio',
    'sellamiento',
    'cónyuge',
    'trabajo',
    'escuela',
    'estudio',
    'protección',
    'fe',
    'oración',
    'escrituras',
    'arrepentimiento',
    'perdón',
    'sacerdocio',
    'templo',
    'convenio',
    'bautismo',
    'confirmación',
    'jesucristo',
    'padre celestial',
    'espíritu santo',
    'linaje',
    'efraín',
    'manasés',
    'judá',
    'patriarcal',
    'talento',
    'guía',
    'inspiración',
    'obediencia',
    'servicio',
    'llamamiento',
    'amor',
    'gozo',
    'fortaleza',
    'paciencia',
    'sabiduría',
    'liderazgo',
    'amistad',
    'idioma',
    'descanso',
  };
  String unaccented(String word) =>
      word.replaceAllMapped(RegExp('[áéíóúüñ]'), (match) => 'aeiouun'['áéíóúüñ'.indexOf(match[0]!)]);

  test('the small list has distinct bilingual groups', () {
    expect(File('lib/search/related_words.dart').lengthSync(), lessThan(8 * 1024));
    final words = <String>{};
    final entry = RegExp(r'^\p{L}+( \p{L}+)*$', unicode: true);
    for (final group in relatedWords) {
      expect(spanish, isNot(contains(group.first)));
      expect(group.where(spanish.contains), hasLength(1), reason: group.first);
      for (final word in group) {
        expect(word, matches(entry));
        expect(words.add(unaccented(word)), isTrue, reason: word);
      }
    }
  });

  test('the stored English anchors are found by all written and unaccented aliases', () async {
    final dir = Directory.systemTemp.createTempSync('related_words');
    addTearDown(() => dir.deleteSync(recursive: true));
    final store = SqliteBlessingStore.open('${dir.path}/blessings.sqlite');
    addTearDown(store.close);
    final date = DateTime.utc(2026, 1, 2);
    for (final group in relatedWords) {
      await store.create(
        Blessing(
          id: group.first,
          title: 'Blessing',
          from: '',
          utc: date,
          utcOffset: Duration.zero,
          place: samplePlace,
          rawText: group.first,
        ),
      );
    }

    final search = KeywordSearchSource(store);
    for (final group in relatedWords) {
      for (final word in group) {
        for (final query in {word, unaccented(word)}) {
          final hits = await search.find(query, limit: BlessingSearch.groups);
          expect(hits.map((hit) => hit.blessingId), contains(group.first), reason: query);
        }
      }
    }
  });
}
