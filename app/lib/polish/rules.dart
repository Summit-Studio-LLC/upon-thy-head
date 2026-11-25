import 'change.dart';
import 'words.dart';

/// Something that proposes changes to the spoken words. The rules below are the first; a model on
/// the phone could be another. Whatever the source, its changes are measured, stored, shown and
/// undone the same way (change.dart), and each must replace one stretch of the spoken words.
abstract class ChangeSource {
  /// Stored with each change it makes.
  String get name;

  /// Changes to [spoken] (in the language [language], "en" or "es"), in order, none overlapping.
  List<Change> find(String spoken, String language);
}

/// Cleanup by rule, on the phone: filler sounds left out and stumbled-over words said once. Nothing
/// else: no rewording, grammar or punctuation. When unsure, the words are left alone. The word lists
/// are in words.dart.
class PolishRules implements ChangeSource {
  const PolishRules();

  @override
  String get name => Change.rulesSource;

  @override
  List<Change> find(String spoken, String language) {
    final lang = rulesLanguage(language);
    final toks = [for (final m in wordPattern.allMatches(spoken)) _Tok(m.start, m.end, m.group(0)!)];
    final out = <Change>[];
    var i = 0;
    while (i < toks.length) {
      final c = _filler(spoken, toks, i, lang) ?? _betweenCommas(spoken, toks, i, lang) ?? _repeat(spoken, toks, i, lang);
      if (c == null) {
        i++;
        continue;
      }
      if (out.isEmpty || !out.last.overlaps(c.$1)) out.add(c.$1);
      i = c.$2;
    }
    return out;
  }

  // A word stands alone when nothing joins it to the next word (a hyphen, a slash): what is before
  // and after it is a space, the edge of the text, or ordinary punctuation.
  static final _before = RegExp(r'[\s"“‘(¿¡]');
  static final _after = RegExp(r'[\s,.;:!?…"”’)]');
  static final _terminal = RegExp(r'[.!?…]');

  static bool _alone(String s, int start, int end) =>
      (start == 0 || _before.hasMatch(s[start - 1])) && (end == s.length || _after.hasMatch(s[end]));

  /// Between two words: only spaces, with at most one comma (or semicolon), and no line break.
  static bool _softGap(String gap) => RegExp(r'^\s*[,;]?\s*$').hasMatch(gap) && !gap.contains('\n') && gap.isNotEmpty;

  /// A filler sound, or several in a row ("um, uh,"), left out with what it leaves behind: the
  /// comma after it, and a capital for the word that now begins the sentence. A comma or full stop
  /// before it stays: "head, um, to give" → "head, to give"; "your body, um." → "your body.".
  (Change, int)? _filler(String s, List<_Tok> t, int i, String lang) {
    final set = fillers[lang]!;
    if (!set.contains(t[i].lower) || !_alone(s, t[i].start, t[i].end)) return null;
    var k = i;
    while (k + 1 < t.length && set.contains(t[k + 1].lower) && _softGap(s.substring(t[k].end, t[k + 1].start)) && _alone(s, t[k + 1].start, t[k + 1].end)) {
      k++;
    }
    final runStart = t[i].start, runEnd = t[k].end;
    final prevEnd = i > 0 ? t[i - 1].end : null;
    final next = k + 1 < t.length ? t[k + 1] : null;
    final before = s.substring(prevEnd ?? 0, runStart);
    final after = s.substring(runEnd, next?.start ?? s.length);
    final startsSentence = prevEnd == null || _terminal.hasMatch(before) || before.contains('\n');
    final endsSentence = next == null || _terminal.hasMatch(after) || after.contains('\n');
    final Change c;
    if (endsSentence && !startsSentence) {
      // "body, um. Strength" → "body. Strength": what came before it up to the filler goes
      c = Change(start: prevEnd, was: s.substring(prevEnd, runEnd), now: '', kind: ChangeKind.filler);
    } else if (next == null) {
      // the filler is all there is, or all of the last sentence
      c = Change(start: runStart, was: s.substring(runStart), now: '', kind: ChangeKind.filler);
    } else if (startsSentence && _lowerFirst(next.text)) {
      // "Um, your strength" → "Your strength"
      c = Change(start: runStart, was: s.substring(runStart, next.end), now: _capitalise(next.text), kind: ChangeKind.filler);
    } else {
      c = Change(start: runStart, was: s.substring(runStart, next.start), now: '', kind: ChangeKind.filler);
    }
    return (c, k + 1);
  }

  /// "este", "you know" and the like, only when they stand alone between two commas:
  /// "y, este, te bendigo" → "y, te bendigo". The comma before them stays. "este" beside another
  /// compass direction is east ("norte, este, sur") and is left alone.
  (Change, int)? _betweenCommas(String s, List<_Tok> t, int i, String lang) {
    if (i == 0) return null;
    for (final phrase in fillersBetweenCommas[lang]!) {
      final words = phrase.split(' ');
      final k = i + words.length - 1;
      if (k + 1 >= t.length) continue;
      var match = true;
      for (var j = 0; j < words.length && match; j++) {
        match = t[i + j].lower == words[j] && (j == 0 || s.substring(t[i + j - 1].end, t[i + j].start) == ' ');
      }
      if (!match) continue;
      final before = s.substring(t[i - 1].end, t[i].start), after = s.substring(t[k].end, t[k + 1].start);
      if (!RegExp(r'^,\s+$').hasMatch(before) || !RegExp(r'^,\s+$').hasMatch(after)) continue;
      // East, not a pause, when the word on either side of the commas is another direction.
      if (phrase == 'este' && _eastBeside(t[i - 1].text, t[k + 1].text)) continue;
      return (Change(start: t[i].start, was: s.substring(t[i].start, t[k + 1].start), now: '', kind: ChangeKind.filler), k + 1);
    }
    return null;
  }

  /// True when [before] or [after] (the words either side of a between-commas "este") is another
  /// compass direction. Accents and capitals do not count: "nórte" is "norte".
  static bool _eastBeside(String before, String after) =>
      otherCompassDirections.contains(_fold(before)) || otherCompassDirections.contains(_fold(after));

  /// Lower case, accents dropped, so a direction compares as the same word either way it is written.
  static String _fold(String s) {
    const from = 'áàâäãéèêëíìîïóòôöõúùûüñ';
    const to = 'aaaaaeeeeiiiiooooouuuun';
    final out = StringBuffer();
    for (final r in s.toLowerCase().runes) {
      final c = String.fromCharCode(r);
      final i = from.indexOf(c);
      out.write(i < 0 ? c : to[i]);
    }
    return out.toString();
  }

  /// A short function word said twice or more ("with with", "I, I", "de de") said once.
  (Change, int)? _repeat(String s, List<_Tok> t, int i, String lang) {
    if (!repeatable[lang]!.contains(t[i].lower) || !_alone(s, t[i].start, t[i].end)) return null;
    var k = i;
    while (k + 1 < t.length && t[k + 1].lower == t[i].lower && _softGap(s.substring(t[k].end, t[k + 1].start)) && _alone(s, t[k + 1].start, t[k + 1].end)) {
      k++;
    }
    if (k == i) return null;
    return (Change(start: t[i].start, was: s.substring(t[i].start, t[k].end), now: t[i].text, kind: ChangeKind.repeat), k + 1);
  }

  static bool _lowerFirst(String w) {
    final f = String.fromCharCode(w.runes.first);
    return f != f.toUpperCase();
  }

  static String _capitalise(String w) {
    final f = String.fromCharCode(w.runes.first);
    return f.toUpperCase() + w.substring(f.length);
  }
}

class _Tok {
  _Tok(this.start, this.end, this.text) : lower = text.toLowerCase();
  final int start, end;
  final String text, lower;
}
