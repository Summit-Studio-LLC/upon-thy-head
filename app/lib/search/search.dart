// Search over the blessings on this phone: keyword, fuzzy and bilingual related words,
// using the store's own index (data/store.dart, schema 11). Nothing searched for, and nothing found, leaves the app's own
// screens (rule 2): no query or result is logged, given to the system's search, or kept.
//
// Stage 1 has one source of results, the keyword index. Other sources can join through
// [SearchSource] and [mergeRanked]; the screens see only [SearchGroup]s.

import 'dart:math' as math;

import 'package:flutter/painting.dart' show TextRange;

import '../data/blessing.dart';
import '../data/store.dart';
import '../strings.dart';
import 'related_words.dart';

/// Where in a blessing a match was found.
enum SearchField {
  /// Its title (one never given, "Blessing"/"Bendición", is not searched).
  title,

  /// The words as the reading page shows them ([Blessing.words], by [Blessing.paragraphs]).
  words,

  /// The words as spoken ([Blessing.rawText]), only where they differ from [words]: a misheard
  /// word that polish mended is still found here.
  spoken,

  /// Who gave it ([Blessing.from]).
  from,

  /// Who it was for ([Blessing.recipient]).
  recipient,

  /// One of its tags.
  tags,

  /// The name of the family member whose ring it is on.
  family,
}

/// One match: the exact stored words around it, never reworded (rule 3), with where the matched
/// words fall in them.
class Snippet {
  const Snippet({
    required this.field,
    required this.text,
    required this.marks,
    this.clippedStart = false,
    this.clippedEnd = false,
    this.paragraph = -1,
    this.offset = 0,
  });

  final SearchField field;

  /// An exact substring of the stored field: of one paragraph for [SearchField.words] and
  /// [SearchField.spoken], of one tag for [SearchField.tags], else of the whole field.
  final String text;

  /// The matched words within [text], in order and not overlapping.
  final List<TextRange> marks;

  /// Words were cut before or after [text]; the screen shows an ellipsis there, outside the words.
  final bool clippedStart, clippedEnd;

  /// For [SearchField.words] and [SearchField.spoken], which paragraph [text] is in (an index into
  /// [Blessing.paragraphs] for words; into the spoken words split the same way for spoken); -1 else.
  final int paragraph;

  /// Where [text] starts within its paragraph (or field).
  final int offset;
}

/// One blessing found, with its matches beneath it.
class SearchGroup {
  const SearchGroup({required this.blessing, required this.snippets, required this.found, this.person});

  final Blessing blessing;

  /// The name of the family member whose ring it is on; null on the person's own ring or passed along.
  final String? person;

  /// Its matches, best first and then in reading order, at most [BlessingSearch.snippetsPerGroup].
  /// A blessing found only by its title, giver, recipient, tags or family member still has a
  /// snippet for that field, so the screen can mark what matched.
  final List<Snippet> snippets;

  /// How many matches were found in it in all (more than [snippets] when some were left out).
  final int found;
}

/// One blessing a source found, by id, with that source's own score (higher is better). Scores of
/// different sources are not comparable; only their order is used.
class SourceHit {
  const SourceHit(this.blessingId, this.score);
  final String blessingId;
  final double score;
}

/// Somewhere results come from: the keyword index now; another later.
abstract class SearchSource {
  /// The blessings matching [query], best first, at most [limit].
  Future<List<SourceHit>> find(String query, {required int limit});
}

/// One order from several ranked lists (reciprocal rank fusion, k = 60). With one list, its order
/// unchanged. Ties keep the order of the first list in which the blessing appears.
List<String> mergeRanked(List<List<SourceHit>> lists) {
  const k = 60;
  final scores = <String, double>{};
  final firstSeen = <String, int>{};
  for (final list in lists) {
    final seen = <String>{};
    for (final (index, hit) in list.indexed) {
      final id = hit.blessingId;
      if (!seen.add(id)) continue;
      firstSeen.putIfAbsent(id, () => firstSeen.length);
      final weight = 1 / (k + index + 1);
      scores.update(id, (score) => score + weight, ifAbsent: () => weight);
    }
  }
  return scores.keys.toList()..sort((a, b) {
    final rank = scores[b]!.compareTo(scores[a]!);
    return rank == 0 ? firstSeen[a]!.compareTo(firstSeen[b]!) : rank;
  });
}

/// The on-device keyword index, in order of strict prefixes, typos, then related words.
class KeywordSearchSource implements SearchSource {
  KeywordSearchSource(this.store);

  final SqliteBlessingStore store;

  @override
  Future<List<SourceHit>> find(String query, {required int limit}) async {
    final words = _queryWords(query);
    return (await _find(words, _queryTerms(words), limit)).hits;
  }

  Future<({List<SourceHit> hits, Set<String> fuzzyIds, Set<String> relatedIds, List<_RelatedTerm> relatedTerms})> _find(
    List<String> words,
    List<_QueryTerm> terms,
    int limit,
  ) async {
    final hits = <SourceHit>[];
    final fuzzyIds = <String>{};
    final relatedIds = <String>{};
    var relatedTerms = <_RelatedTerm>[];

    void addHit(({String id, double score}) row, double? previousScore, Set<String>? ids) {
      // Keep scores in tier order even when a later match has higher BM25.
      final score = previousScore == null ? row.score : previousScore * (row.score / (1 + row.score));
      hits.add(SourceHit(row.id, score));
      ids?.add(row.id);
    }

    void addTier(String match, {Set<String>? ids}) {
      final previousScore = hits.lastOrNull?.score;
      for (final row in store.searchIndex(match, limit: limit - hits.length)) {
        addHit(row, previousScore, ids);
      }
    }

    Future<void> addRelatedTier(_RelatedQuery related, String earlier) async {
      final match = '(${related.match}) NOT ($earlier)';
      if (related.accentedClauses.isEmpty) {
        addTier(match, ids: relatedIds);
        return;
      }
      // Some folded hits may be the unaccented verb. Keep fetching in BM25 order if they fill a batch.
      final previousScore = hits.lastOrNull?.score;
      var read = 0;
      for (var batch = limit - hits.length; ; batch *= 2) {
        final rows = store.searchIndex(match, limit: batch);
        for (final row in rows.skip(read)) {
          final blessing = await store.get(row.id);
          if (blessing == null || !related.matchesWrittenWords(blessing)) continue;
          addHit(row, previousScore, relatedIds);
          if (hits.length == limit) return;
        }
        if (rows.length < batch) return;
        read = rows.length;
      }
    }

    if (terms.isNotEmpty && limit > 0) {
      final strict = terms.map((term) => term.match).join(' AND ');
      addTier(strict);
      var earlier = strict;
      // A strict hit proves every typed term already has a prefix in the vocabulary.
      if (hits.isEmpty && terms.any((term) => term.edits > 0)) {
        final vocabulary = store.searchVocabulary();
        for (final term in terms) {
          term.expand(vocabulary.terms, vocabulary.blessingCount);
        }
        if (terms.any((term) => term.alternatives.isNotEmpty)) {
          final fuzzy = terms.map((term) => term.expandedMatch).join(' AND ');
          addTier('($fuzzy) NOT ($strict)', ids: fuzzyIds);
          earlier = fuzzy;
        }
      }
      if (hits.length < limit) {
        final related = _relatedQuery(words);
        if (related != null) {
          relatedTerms = related.terms;
          await addRelatedTier(related, earlier);
        }
      }
    }
    return (hits: hits, fuzzyIds: fuzzyIds, relatedIds: relatedIds, relatedTerms: relatedTerms);
  }
}

/// Search, as the screens use it.
class BlessingSearch {
  BlessingSearch(this.store, {this.extra = const []});

  final SqliteBlessingStore store;

  /// Other sources merged with the keyword index (none in stage 1).
  final List<SearchSource> extra;

  /// At most this many blessings are found.
  static const int groups = 40;

  /// At most this many matches are shown under one blessing.
  static const int snippetsPerGroup = 4;

  /// The blessings matching [query] as it is typed, including prefixes, then typos and related words.
  /// Empty for a query with no words.
  Future<List<SearchGroup>> search(String query) async {
    final words = _queryWords(query);
    if (words.isEmpty) return [];
    final terms = _queryTerms(words);
    final keyword = await KeywordSearchSource(store)._find(words, terms, groups);
    final ranked = mergeRanked([
      keyword.hits,
      ...await Future.wait(extra.map((source) => source.find(query, limit: groups))),
    ]);
    if (ranked.isEmpty) return [];
    final people = {for (final person in await store.people()) person.id: person.name};
    final results = <SearchGroup>[];
    for (final id in ranked) {
      final blessing = await store.get(id);
      if (blessing == null || blessing.precision == DatePrecision.unset) continue;
      final person = people[blessing.personId];
      final snippets = _Snippets(
        terms,
        fuzzy: keyword.fuzzyIds.contains(id),
        related: keyword.relatedIds.contains(id) ? keyword.relatedTerms : const [],
      );
      snippets.collect(blessing, person);
      results.add(SearchGroup(blessing: blessing, person: person, snippets: snippets.items, found: snippets.found));
      if (results.length == groups) break;
    }
    return results;
  }
}

// unicode61 uses letters, numbers and private-use characters, with these combining diacritics
// ignored inside a word. Newer emoji such as 🥰, 🤍 and 🥺 can count as letters in SQLite:
// typing or pasting "🤍Sanidad" can hide it from "sanidad". Speech never writes emoji.
// Keep the original token offsets for marks on the reading page.
const _diacritics = r'\u0300-\u0304\u0306-\u030c\u030f\u0311\u031b\u0323-\u0328\u032d\u032e\u0330\u0331';
const _wordCharacters = r'\p{L}\p{N}\p{Co}';
final _words = RegExp('[$_wordCharacters][$_wordCharacters$_diacritics]*', unicode: true);
final _diacritic = RegExp('[$_diacritics]', unicode: true);
final _asciiWord = RegExp(r'^[a-z0-9]+$');
final _letters = RegExp(r'^\p{L}+$', unicode: true);

// Latin and Greek forms folded by unicode61. Ligatures and letters
// such as ß, ø and ł stay distinct in SQLite, so they stay distinct here too.
const _folds = {
  'a': 'àáâãäåāăąǎǟǻȁȃȧḁạảấầẩẫậắằẳẵặ',
  'b': 'ḃḅḇ',
  'c': 'çćĉċčḉ',
  'd': 'ďḋḍḏḑḓ',
  'e': 'èéêëēĕėęěȅȇȩḕḗḙḛḝẹẻẽếềểễệ',
  'f': 'ḟ',
  'g': 'ĝğġģǧǵḡ',
  'h': 'ĥȟḣḥḧḩḫẖ',
  'i': 'ìíîïĩīĭįİǐȉȋḭḯỉị',
  'j': 'ĵǰ',
  'k': 'ķǩḱḳḵ',
  'l': 'ĺļľḷḹḻḽ',
  'm': 'ḿṁṃ',
  'n': 'ñńņňǹṅṇṉṋ',
  'o': 'òóôõöōŏőơǒǫǭȍȏȫȭȯȱṍṏṑṓọỏốồổỗộớờởỡợ',
  'p': 'ṕṗ',
  'r': 'ŕŗřȑȓṙṛṝṟ',
  's': 'śŝşšſșṡṣṥṧṩẛ',
  't': 'ţťțṫṭṯṱẗ',
  'u': 'ùúûüũūŭůűųưǔǖǘǚǜȕȗṳṵṷṹṻụủứừửữự',
  'v': 'ṽṿ',
  'w': 'ŵẁẃẅẇẉẘ',
  'x': 'ẋẍ',
  'y': 'ýÿŷȳẏẙỳỵỷỹ',
  'z': 'źżžẑẓẕ',
  'β': 'ϐ',
  'θ': 'ϑ',
  'φ': 'ϕ',
  'π': 'ϖ',
  'κ': 'ϰ',
  'ρ': 'ϱ',
  'ε': 'ϵ',
  'μ': 'µ',
  'σ': 'ς',
};
final _foldedCodePoints = {
  for (final entry in _folds.entries)
    for (final rune in entry.value.runes) rune: entry.key.runes.single,
};

String _fold(String word) {
  final lower = word.toLowerCase();
  if (_asciiWord.hasMatch(lower)) return lower;
  return String.fromCharCodes(lower.replaceAll(_diacritic, '').runes.map((rune) => _foldedCodePoints[rune] ?? rune));
}

List<String> _queryWords(String query) => [for (final match in _words.allMatches(query)) _fold(match[0]!)];

List<_QueryTerm> _queryTerms(List<String> words) => [for (final word in words.toSet()) _QueryTerm(word)];

String _quote(String word) => '"${word.replaceAll('"', '""')}"';

class _RelatedTerm {
  _RelatedTerm(this.words, {required this.prefix, this.writtenWord, this.setPhrases = const []});

  factory _RelatedTerm.fromList(String entry) {
    // SQLite folds bebé and bebés to forms of the verb beber.
    final writtenWord = entry == 'bebé' || entry == 'bebés' ? entry : null;
    final words = _queryWords(entry);
    return _RelatedTerm(
      words,
      prefix: entry.endsWith('*'),
      writtenWord: writtenWord,
      setPhrases: words.length == 1 ? _setPhrases[words.single] ?? const [] : const [],
    );
  }

  final List<String> words;
  final bool prefix;
  final String? writtenWord;

  /// Set phrases nearly every blessing says ("Heavenly Father", "child of God"): a list word found
  /// only inside one of them is not a match, or a list search would find every blessing. (The word
  /// the person typed is never held to this.)
  final List<List<String>> setPhrases;

  /// Whether the stored words need reading to judge a match ([matchesAt]), not the index alone.
  bool get judged => writtenWord != null || setPhrases.isNotEmpty;

  bool _inSetPhrase(List<String> tokens, int start) {
    for (final phrase in setPhrases) {
      for (var k = 0; k < phrase.length; k++) {
        if (phrase[k] != tokens[start]) continue;
        final from = start - k;
        if (from < 0 || from + phrase.length > tokens.length) continue;
        var all = true;
        for (var i = 0; i < phrase.length && all; i++) {
          all = tokens[from + i] == phrase[i];
        }
        if (all) return true;
      }
    }
    return false;
  }

  String get match {
    final quoted = _quote(words.join(' '));
    // The index joins separate tags with commas, which FTS treats as spaces in a phrase.
    if (words.length > 1) return '-tags : $quoted';
    return prefix ? '$quoted*' : quoted;
  }

  bool matchesAt(List<String> tokens, int start, {String? written}) {
    if (prefix) return tokens[start].startsWith(words.single);
    if (start + words.length > tokens.length) return false;
    for (var i = 0; i < words.length; i++) {
      if (tokens[start + i] != words[i]) return false;
    }
    if (setPhrases.isNotEmpty && _inSetPhrase(tokens, start)) return false;
    return writtenWord == null || written?.toLowerCase().replaceAll('e\u0301', 'é') == writtenWord;
  }
}

/// The set phrases each father and child word is not counted inside (see [_RelatedTerm.setPhrases]).
final _setPhrases = () {
  const fathers = ['father', 'fathers', 'padre', 'padres'];
  const english = ['child', 'children', 'daughter', 'daughters'], spanish = ['hijo', 'hijos', 'hija', 'hijas'];
  const children = [...english, ...spanish];
  // Only phrases whose words before the family word hold it there: "Father in Heaven" is left out,
  // since "your father. In heaven…" reads the same once the punctuation is gone.
  final phrases = [
    'heavenly father', 'eternal father', 'padre celestial', 'padre eterno',
    for (final child in english)
      for (final whose in ['god', 'heavenly father', 'your heavenly father', 'our heavenly father', 'the heavenly father'])
        '$child of $whose',
    for (final child in spanish)
      for (final whose in ['de dios', 'del padre celestial', 'de tu padre celestial', 'de nuestro padre celestial', 'de vuestro padre celestial'])
        '$child $whose',
  ];
  return {
    for (final word in [...fathers, ...children])
      word: [
        for (final phrase in phrases)
          if (_queryWords(phrase).contains(word)) _queryWords(phrase),
      ],
  };
}();

final _relatedGroups = [
  for (final group in relatedWords) group.map(_RelatedTerm.fromList).toList(),
];

final _relatedWords = {
  for (final group in _relatedGroups)
    for (final term in group)
      if (term.words.length == 1) term.words.single: group,
};

/// The marked stems ("enfermedad*"): a typed word that starts with one reaches its group too, so
/// "enfermedades" finds "illness" as "illness" finds "enfermedades".
final _relatedStems = {
  for (final group in _relatedGroups)
    for (final term in group)
      if (term.prefix) term.words.single: group,
};

List<_RelatedTerm>? _groupOf(String word) {
  final whole = _relatedWords[word];
  if (whole != null) return whole;
  for (final MapEntry(key: stem, value: group) in _relatedStems.entries) {
    if (word.startsWith(stem)) return group;
  }
  return null;
}

final _relatedPhrases = {
  for (final group in _relatedGroups)
    for (final term in group)
      if (term.words.length > 1) term: group,
};

const _relatedColumns = '{title words spoken tags}';

class _RelatedQuery {
  _RelatedQuery(this.clauses)
    : accentedClauses = [
        for (final clause in clauses)
          if (clause.any((term) => term.judged)) clause,
      ];

  final List<List<_RelatedTerm>> clauses;
  final List<List<_RelatedTerm>> accentedClauses;

  List<_RelatedTerm> get terms => clauses.expand((clause) => clause).toList();

  String get match {
    final clausesMatch = clauses.map((clause) {
      if (clause.length == 1) return clause.single.match;
      return '(${clause.map((term) => term.match).join(' OR ')})';
    }).toSet();
    return '$_relatedColumns : (${clausesMatch.join(' AND ')})';
  }

  bool matchesWrittenWords(Blessing blessing) {
    final remaining = accentedClauses.toList();
    for (final (text, tag) in [
      if (!Strings.isUntitled(blessing.title)) (blessing.title, false),
      (blessing.words, false),
      if (blessing.keptChanges > 0) (blessing.rawText, false),
      for (final tag in blessing.tags) (tag, true),
    ]) {
      final written = [for (final word in _words.allMatches(text)) word[0]!];
      final tokens = written.map(_fold).toList();
      remaining.removeWhere((clause) {
        for (final (index, word) in written.indexed) {
          for (final term in clause) {
            if (tag && term.words.length > 1) continue;
            if (term.matchesAt(tokens, index, written: word)) return true;
          }
        }
        return false;
      });
      if (remaining.isEmpty) return true;
    }
    return false;
  }
}

_RelatedQuery? _relatedQuery(List<String> words) {
  final clauses = <List<_RelatedTerm>>[];
  var widened = false;
  for (var start = 0; start < words.length;) {
    _RelatedTerm? phrase;
    for (final candidate in _relatedPhrases.keys) {
      if (candidate.words.length > (phrase?.words.length ?? 0) && candidate.matchesAt(words, start)) {
        phrase = candidate;
      }
    }

    final word = words[start];
    final typed = phrase ?? _RelatedTerm([word], prefix: true);
    start += typed.words.length;
    final group = phrase == null ? _groupOf(word) : _relatedPhrases[phrase];
    final alternatives = {typed.match: typed};
    for (final alias in group ?? const <_RelatedTerm>[]) {
      if (alias.words.length == 1 && typed.prefix && alias.words.single.startsWith(word)) continue;
      alternatives[alias.match] = alias;
    }
    widened |= alternatives.length > 1;
    clauses.add(alternatives.values.toList());
  }

  return widened ? _RelatedQuery(clauses) : null;
}

class _QueryTerm {
  _QueryTerm(this.word) : codes = word.runes.toList();

  final String word;
  final List<int> codes;
  final alternatives = <String>{};

  int get edits => codes.length < 5 || !_letters.hasMatch(word) ? 0 : (codes.length >= 9 ? 2 : 1);

  // Cristo is a whole name. Leave Cristóbal to someone actually typing its stem.
  bool get _wholeName => word == 'cristo';

  String get match {
    final quoted = _quote(word);
    if (_wholeName) return '($_relatedColumns : $quoted* OR {giver recipient family} : $quoted)';
    return '$quoted*';
  }

  String get expandedMatch => alternatives.isEmpty ? match : '($match OR ${alternatives.map(_quote).join(' OR ')})';

  bool matches(String token, {required bool fuzzy, required bool name}) =>
      (name && _wholeName ? token == word : token.startsWith(word)) || (fuzzy && alternatives.contains(token));

  void expand(List<({String term, int documents})> vocabulary, int blessingCount) {
    final limit = edits;
    if (limit == 0 || vocabulary.any((entry) => entry.term.startsWith(word))) return;
    for (final entry in vocabulary) {
      final candidate = entry.term;
      if ((candidate.runes.length - codes.length).abs() > limit) continue;
      // Some index tokens (for example those with newer emoji) have no corresponding word to mark.
      if (_words.matchAsPrefix(candidate)?.end != candidate.length) continue;
      final other = candidate.runes.toList();
      // A word in more than half the blessings is offered only where the typed word cannot be
      // another real word one letter off it ("peace" is not "place", "sealing" not "healing",
      // "fathers" not "father"): two letters swapped ("prieshtood"), a letter missing or added in
      // a word of 8 letters or more ("priestood", "authorty"), or any one edit from 9 letters
      // ("melchisedek"). So a store of one blessing still mends these.
      if (entry.documents * 2 > blessingCount &&
          !_swapped(codes, other) &&
          !(codes.length >= 8 && other.length != codes.length) &&
          codes.length < 9) {
        continue;
      }
      if (_oneEdit(codes, other) || (limit == 2 && _withinTwoEdits(codes, other))) {
        alternatives.add(candidate);
      }
    }
  }
}

/// The same letters with two neighbours swapped, and nothing else changed.
bool _swapped(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  var at = 0;
  while (at < a.length && a[at] == b[at]) {
    at++;
  }
  if (at + 1 >= a.length || a[at] != b[at + 1] || a[at + 1] != b[at]) return false;
  for (var i = at + 2; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// Insertion, deletion, substitution or adjacent transposition, with no matrix for one edit.
bool _oneEdit(List<int> a, List<int> b) {
  if (a.length > b.length) return _oneEdit(b, a);
  var at = 0;
  while (at < a.length && a[at] == b[at]) {
    at++;
  }
  if (at == a.length) return b.length - a.length <= 1;
  if (a.length != b.length) {
    if (b.length != a.length + 1) return false;
    for (var i = at; i < a.length; i++) {
      if (a[i] != b[i + 1]) return false;
    }
    return true;
  }
  if (at + 1 < a.length && a[at] == b[at + 1] && a[at + 1] == b[at]) at++;
  for (var i = at + 1; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// Tracks the last row and column of equal letters so edits can overlap a transposition.
bool _withinTwoEdits(List<int> a, List<int> b) {
  // Each absent letter needs its own edit. Most terms can skip the distance matrix.
  var missing = 0;
  for (final letter in a) {
    if (!b.contains(letter) && ++missing > 2) return false;
  }

  final unreachable = a.length + b.length;
  final distance = List.generate(a.length + 2, (_) => List.filled(b.length + 2, 0));
  distance[0][0] = unreachable;
  for (var i = 0; i <= a.length; i++) {
    distance[i + 1][0] = unreachable;
    distance[i + 1][1] = i;
  }
  for (var j = 0; j <= b.length; j++) {
    distance[0][j + 1] = unreachable;
    distance[1][j + 1] = j;
  }
  final lastRow = <int, int>{};
  for (var i = 1; i <= a.length; i++) {
    var lastColumn = 0;
    for (var j = 1; j <= b.length; j++) {
      final row = lastRow[b[j - 1]] ?? 0;
      final column = lastColumn;
      final equal = a[i - 1] == b[j - 1];
      if (equal) lastColumn = j;
      final substitution = distance[i][j] + (equal ? 0 : 1);
      final insertOrDelete = math.min(distance[i + 1][j], distance[i][j + 1]) + 1;
      final transposition = distance[row][column] + (i - row - 1) + 1 + (j - column - 1);
      distance[i + 1][j + 1] = math.min(substitution, math.min(insertOrDelete, transposition));
    }
    lastRow[a[i - 1]] = i;
  }
  return distance[a.length + 1][b.length + 1] <= 2;
}

class _Snippets {
  _Snippets(this.terms, {required this.fuzzy, required this.related});

  final List<_QueryTerm> terms;
  final bool fuzzy;
  final List<_RelatedTerm> related;
  final items = <Snippet>[];
  int found = 0;

  void collect(Blessing b, String? person) {
    if (!Strings.isUntitled(b.title)) _field(SearchField.title, b.title);
    final readMatches = <String>{};
    _paragraphs(SearchField.words, b.paragraphs, matched: readMatches);
    if (b.keptChanges > 0) {
      final separator = b.entered ? RegExp(r'\n') : RegExp(r'\n\s*\n');
      final spoken = b.rawText.split(separator).map((s) => s.trim()).where((s) => s.isNotEmpty);
      _paragraphs(SearchField.spoken, spoken, omitted: readMatches);
    }
    if (related.isEmpty) {
      _field(SearchField.from, b.from);
      _field(SearchField.recipient, b.recipient);
    }
    for (final tag in b.tags) {
      _field(SearchField.tags, tag);
    }
    if (person != null && related.isEmpty) _field(SearchField.family, person);
  }

  void _paragraphs(SearchField field, Iterable<String> values, {Set<String>? matched, Set<String>? omitted}) {
    // SQLite sees the whole field. A phrase can span a paragraph break, while a snippet cannot.
    if (related.any((term) => term.words.length > 1)) {
      final paragraphs = [for (final text in values) (text: text, words: _words.allMatches(text).toList())];
      final words = [for (final paragraph in paragraphs) ...paragraph.words];
      final tokens = [for (final word in words) _fold(word[0]!)];
      final matches = _relatedMatches(words, tokens, related);
      var start = 0;
      for (final (index, paragraph) in paragraphs.indexed) {
        final end = start + paragraph.words.length;
        final marks = <int>[];
        for (var i = start; i < end; i++) {
          if (!matches.contains(i) || (omitted?.contains(tokens[i]) ?? false)) continue;
          marks.add(i - start);
          matched?.add(tokens[i]);
        }
        _windows(field, paragraph.text, paragraph.words, marks, paragraph: index);
        start = end;
      }
      return;
    }
    for (final (paragraph, text) in values.indexed) {
      _field(field, text, paragraph: paragraph, matched: matched, omitted: omitted);
    }
  }

  Set<int> _relatedMatches(List<RegExpMatch> words, List<String> tokens, Iterable<_RelatedTerm> alternatives) {
    final matches = <int>{};
    var through = 0;
    for (var index = 0; index < tokens.length; index++) {
      for (final term in alternatives) {
        if (term.matchesAt(tokens, index, written: words[index][0])) through = math.max(through, index + term.words.length);
      }
      if (index < through) matches.add(index);
    }
    return matches;
  }

  void _field(SearchField field, String value, {int paragraph = -1, Set<String>? matched, Set<String>? omitted}) {
    final words = _words.allMatches(value).toList();
    final tokens = [for (final word in words) _fold(word[0]!)];
    final relatedMatches = related.isEmpty
        ? null
        : _relatedMatches(words, tokens, field == SearchField.tags ? related.where((term) => term.words.length == 1) : related);
    final name = field == SearchField.from || field == SearchField.recipient || field == SearchField.family;
    final matches = <int>[];
    for (final (index, folded) in tokens.indexed) {
      if (omitted?.contains(folded) ?? false) continue;
      if (relatedMatches?.contains(index) ?? terms.any((term) => term.matches(folded, fuzzy: fuzzy, name: name))) {
        matches.add(index);
        matched?.add(folded);
      }
    }
    _windows(field, value, words, matches, paragraph: paragraph);
  }

  void _windows(SearchField field, String value, List<RegExpMatch> words, List<int> matches, {required int paragraph}) {
    found += matches.length;

    const width = 96;
    var firstWord = 0;
    var nextMark = 0;
    while (nextMark < matches.length && items.length < BlessingSearch.snippetsPerGroup) {
      final anchor = matches[nextMark];
      final idealStart = math.max(0, math.min(words[anchor].start - 40, value.length - width));
      while (firstWord < anchor && words[firstWord].start < idealStart) {
        firstWord++;
      }
      final start = firstWord == 0 && idealStart == 0 ? 0 : words[firstWord].start;
      final idealEnd = math.max(start + width, words[anchor].end);
      var lastWord = anchor;
      while (lastWord + 1 < words.length && words[lastWord + 1].end <= idealEnd) {
        lastWord++;
      }
      final end = lastWord == words.length - 1 ? value.length : words[lastWord].end;
      final marks = <TextRange>[];
      while (nextMark < matches.length && matches[nextMark] <= lastWord) {
        final word = words[matches[nextMark++]];
        marks.add(TextRange(start: word.start - start, end: word.end - start));
      }
      items.add(
        Snippet(
          field: field,
          text: value.substring(start, end),
          marks: marks,
          clippedStart: start > 0,
          clippedEnd: end < value.length,
          paragraph: paragraph,
          offset: start,
        ),
      );
      firstWord = lastWord + 1;
    }
  }
}
