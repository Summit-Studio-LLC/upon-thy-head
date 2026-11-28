// Search over the blessings on this phone: keyword and fuzzy, from the store's own index
// (data/store.dart, schema 11). Nothing searched for, and nothing found, leaves the app's own
// screens (rule 2): no query or result is logged, given to the system's search, or kept.
//
// Stage 1 has one source of results, the keyword index. A later source (meaning-based search, being
// measured separately) joins through [SearchSource] and [mergeRanked]; the screens see only
// [SearchGroup]s and do not change.

import 'dart:math' as math;

import 'package:flutter/painting.dart' show TextRange;

import '../data/blessing.dart';
import '../data/store.dart';
import '../strings.dart';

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

/// The on-device keyword index, with exact and prefix hits ahead of hits that needed a typo match.
class KeywordSearchSource implements SearchSource {
  KeywordSearchSource(this.store);

  final SqliteBlessingStore store;

  @override
  Future<List<SourceHit>> find(String query, {required int limit}) async => _find(_queryTerms(query), limit).hits;

  ({List<SourceHit> hits, Set<String> fuzzyIds}) _find(List<_QueryTerm> terms, int limit) {
    if (terms.isEmpty || limit <= 0) return (hits: [], fuzzyIds: {});
    final strict = terms.map((term) => term.match).join(' AND ');
    final exact = store.searchIndex(strict, limit: limit);
    final hits = [for (final row in exact) SourceHit(row.id, row.score)];
    final fuzzyIds = <String>{};
    final remaining = limit - hits.length;
    if (remaining > 0 && terms.any((term) => term.edits > 0)) {
      final vocabulary = store.searchVocabulary();
      for (final term in terms) {
        term.expand(vocabulary);
      }
      if (terms.any((term) => term.alternatives.isNotEmpty)) {
        final fuzzy = terms.map((term) => term.expandedMatch).join(' AND ');
        for (final row in store.searchIndex('($fuzzy) NOT ($strict)', limit: remaining)) {
          // Keep the score in the same order as the list, even when a fuzzy title has higher BM25.
          final score = exact.isEmpty ? row.score : exact.last.score * (row.score / (1 + row.score));
          hits.add(SourceHit(row.id, score));
          fuzzyIds.add(row.id);
        }
      }
    }
    return (hits: hits, fuzzyIds: fuzzyIds);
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

  /// The blessings matching [query] as it is typed (each word also as the start of a longer one,
  /// and, with no exact match, within a typo of one), best first. Empty for a query with no words.
  Future<List<SearchGroup>> search(String query) async {
    final terms = _queryTerms(query);
    if (terms.isEmpty) return [];
    final keyword = KeywordSearchSource(store)._find(terms, groups);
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
      final snippets = _Snippets(terms, fuzzy: keyword.fuzzyIds.contains(id));
      snippets.collect(blessing, person);
      results.add(SearchGroup(blessing: blessing, person: person, snippets: snippets.items, found: snippets.found));
      if (results.length == groups) break;
    }
    return results;
  }
}

// unicode61 uses letters, numbers and private-use characters, with these combining diacritics
// ignored inside a word. Keep the original token offsets for marks on the reading page.
const _diacritics = r'\u0300-\u0304\u0306-\u030c\u030f\u0311\u031b\u0323-\u0328\u032d\u032e\u0330\u0331';
const _wordCharacters = r'\p{L}\p{N}\p{Co}';
final _words = RegExp('[$_wordCharacters][$_wordCharacters$_diacritics]*', unicode: true);
final _diacritic = RegExp('[$_diacritics]', unicode: true);
final _asciiWord = RegExp(r'^[a-z0-9]+$');
final _letters = RegExp(r'^\p{L}+$', unicode: true);

// Latin-1, Extended-A, Extended-B and Extended Additional as folded by unicode61. Ligatures and letters
// such as ß, ø and ł stay distinct in SQLite, so they stay distinct here too.
const _latinFolds = {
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
  'μ': 'µ',
  'σ': 'ς',
};
final _foldedCodePoints = {
  for (final entry in _latinFolds.entries)
    for (final rune in entry.value.runes) rune: entry.key.runes.single,
};

String _fold(String word) {
  final lower = word.toLowerCase();
  if (_asciiWord.hasMatch(lower)) return lower;
  return String.fromCharCodes(lower.replaceAll(_diacritic, '').runes.map((rune) => _foldedCodePoints[rune] ?? rune));
}

List<_QueryTerm> _queryTerms(String query) => [
  for (final word in _words.allMatches(query).map((match) => _fold(match[0]!)).toSet()) _QueryTerm(word),
];

String _quote(String word) => '"${word.replaceAll('"', '""')}"';

class _QueryTerm {
  _QueryTerm(this.word) : codes = word.runes.toList();

  final String word;
  final List<int> codes;
  final alternatives = <String>{};

  int get edits => codes.length < 4 || !_letters.hasMatch(word) ? 0 : (codes.length >= 8 ? 2 : 1);

  String get match => '${_quote(word)}*';

  String get expandedMatch => alternatives.isEmpty ? match : '($match OR ${alternatives.map(_quote).join(' OR ')})';

  bool matches(String token, {required bool fuzzy}) =>
      token.startsWith(word) || (fuzzy && alternatives.contains(token));

  void expand(List<String> vocabulary) {
    final limit = edits;
    if (limit == 0) return;
    for (final candidate in vocabulary) {
      if (candidate.startsWith(word)) continue;
      final other = candidate.runes.toList();
      if ((other.length - codes.length).abs() > limit) continue;
      if (_oneEdit(codes, other) || (limit == 2 && _withinTwoEdits(codes, other))) {
        alternatives.add(candidate);
      }
    }
  }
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
  _Snippets(this.terms, {required this.fuzzy});

  final List<_QueryTerm> terms;
  final bool fuzzy;
  final items = <Snippet>[];
  int found = 0;

  void collect(Blessing b, String? person) {
    if (!Strings.isUntitled(b.title)) _field(SearchField.title, b.title);
    final readMatches = <String>{};
    for (final (paragraph, text) in b.paragraphs.indexed) {
      _field(SearchField.words, text, paragraph: paragraph, matched: readMatches);
    }
    if (b.keptChanges > 0) {
      final separator = b.entered ? RegExp(r'\n') : RegExp(r'\n\s*\n');
      final spoken = b.rawText.split(separator).map((s) => s.trim()).where((s) => s.isNotEmpty);
      for (final (paragraph, text) in spoken.indexed) {
        _field(SearchField.spoken, text, paragraph: paragraph, omitted: readMatches);
      }
    }
    _field(SearchField.from, b.from);
    _field(SearchField.recipient, b.recipient);
    for (final tag in b.tags) {
      _field(SearchField.tags, tag);
    }
    if (person != null) _field(SearchField.family, person);
  }

  void _field(SearchField field, String value, {int paragraph = -1, Set<String>? matched, Set<String>? omitted}) {
    final words = _words.allMatches(value).toList();
    final matches = <int>[];
    for (final (index, word) in words.indexed) {
      final folded = _fold(word[0]!);
      if (omitted?.contains(folded) ?? false) continue;
      if (terms.any((term) => term.matches(folded, fuzzy: fuzzy))) {
        matches.add(index);
        matched?.add(folded);
      }
    }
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
      final end = lastWord == words.length - 1 && value.length <= idealEnd ? value.length : words[lastWord].end;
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
