// Search over the blessings on this phone: keyword and fuzzy, from the store's own index
// (data/store.dart, schema 11). Nothing searched for, and nothing found, leaves the app's own
// screens (rule 2): no query or result is logged, given to the system's search, or kept.
//
// Stage 1 has one source of results, the keyword index. A later source (meaning-based search, being
// measured separately) joins through [SearchSource] and [mergeRanked]; the screens see only
// [SearchGroup]s and do not change.

import 'package:flutter/painting.dart' show TextRange;

import '../data/blessing.dart';
import '../data/store.dart';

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
List<String> mergeRanked(List<List<SourceHit>> lists) => throw UnimplementedError();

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
  Future<List<SearchGroup>> search(String query) => throw UnimplementedError();
}
