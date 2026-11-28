import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart' as m;
import 'package:flutter/services.dart';

import '../data/blessing.dart';
import '../not_yet.dart';
import '../strings.dart';
import '../theme.dart';
import '../widgets/buttons.dart';
import '../widgets/icons.dart';
import '../widgets/measure.dart';
import '../widgets/over_sky_page.dart';
import 'search.dart';

/// The sky's search. The query and matches live only as long as this panel.
class SearchPanel extends StatefulWidget {
  const SearchPanel({
    super.key,
    required this.palette,
    required this.search,
    required this.onOpen,
    required this.onClose,
  });

  final Palette palette;
  final Future<List<SearchGroup>> Function(String query) search;
  final void Function(Blessing blessing, int? paragraph) onOpen;
  final VoidCallback onClose;

  @override
  State<SearchPanel> createState() => _SearchPanelState();
}

class _SearchPanelState extends State<SearchPanel> {
  final _text = TextEditingController();
  final _focus = FocusNode();
  final _collapsed = <String>{};
  List<SearchGroup>? _groups;
  Timer? _debounce;
  int _generation = 0;
  bool _failed = false;
  double _pull = 0;

  void _change(String text) {
    final generation = ++_generation;
    final query = text.trim();
    _debounce?.cancel();
    // the results shown stay until the next answer replaces them, so the panel does not shrink
    // and grow at each letter, and a screen reader's place in them is kept
    setState(() {
      _failed = false;
      if (query.isEmpty) {
        _groups = null;
        _collapsed.clear();
      }
    });
    if (query.isEmpty) return;
    _debounce = Timer(const Duration(milliseconds: 120), () async {
      try {
        final groups = await widget.search(query);
        if (!mounted || generation != _generation) return;
        setState(() => _groups = groups);
      } catch (_) {
        // A store error can contain the query. Just show a quiet status on this screen.
        if (!mounted || generation != _generation) return;
        setState(() => _failed = true);
      }
    });
  }

  void _clear() {
    _text.clear();
    _change('');
    _focus.requestFocus();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _generation++;
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final inset = MediaQuery.viewInsetsOf(context).bottom;
    return BlockSemantics(
      child: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              excludeFromSemantics: true,
              onTap: widget.onClose,
              child: ColoredBox(color: p.ground.withValues(alpha: .58)),
            ),
          ),
          Positioned.fill(
            bottom: inset,
            child: SafeArea(
              minimum: const EdgeInsets.fromLTRB(12, 12, 12, 10),
              child: Measure(
                max: Widths.reading,
                child: Align(
                  alignment: Alignment.topCenter,
                  child: CallbackShortcuts(
                    bindings: {const SingleActivator(LogicalKeyboardKey.escape): widget.onClose},
                    child: Semantics(
                      scopesRoute: true,
                      namesRoute: true,
                      explicitChildNodes: true,
                      label: Strings.searchBlessings,
                      onDismiss: widget.onClose,
                      child: TweenAnimationBuilder<double>(
                        duration: MediaQuery.disableAnimationsOf(context)
                            ? Duration.zero
                            : const Duration(milliseconds: 220),
                        curve: easeOut,
                        tween: Tween(begin: 0, end: 1),
                        builder: (context, value, child) => Transform.translate(
                          offset: Offset(0, -10 * (1 - value)),
                          child: Transform.scale(
                            scaleX: .90 + .10 * value,
                            alignment: Alignment.topRight,
                            child: Opacity(opacity: value, child: child),
                          ),
                        ),
                        child: _panel(p),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _panel(Palette p) => Container(
    key: const Key('search-panel'),
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      color: p.raised.withValues(alpha: .96),
      border: Border.all(color: p.ink.withValues(alpha: .12)),
      borderRadius: BorderRadius.circular(26),
    ),
    child: LayoutBuilder(
      builder: (context, room) {
        final header = GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onVerticalDragStart: (_) => _pull = 0,
          onVerticalDragUpdate: (event) => _pull += event.delta.dy,
          onVerticalDragEnd: (_) {
            if (_pull >= 48) widget.onClose();
            _pull = 0;
          },
          child: _header(p),
        );
        final results = _results(p);
        // In a short window above the keyboard, even the field can scroll into view.
        if (room.maxHeight < 100) {
          return SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [header, results]),
          );
        }
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            header,
            Flexible(
              child: NotificationListener<ScrollNotification>(
                onNotification: (event) {
                  if (event is ScrollStartNotification) _pull = 0;
                  if (event is OverscrollNotification && event.dragDetails != null && event.overscroll < 0) {
                    _pull -= event.overscroll;
                    if (_pull >= 48) widget.onClose();
                  }
                  return false;
                },
                child: SingleChildScrollView(
                  physics: const ClampingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
                  child: results,
                ),
              ),
            ),
          ],
        );
      },
    ),
  );

  Widget _header(Palette p) => Padding(
    padding: const EdgeInsets.fromLTRB(10, 10, 4, 6),
    child: Row(
      children: [
        Expanded(
          child: DecoratedBox(
            decoration: BoxDecoration(color: p.ink.withValues(alpha: .08), borderRadius: BorderRadius.circular(24)),
            child: Row(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: SizedBox.square(dimension: 20, child: GlyphIcon(Glyph.search, color: p.ink2)),
                ),
                Expanded(child: _field(p)),
                if (_text.text.isNotEmpty)
                  IconBtn(
                    key: const Key('search-clear'),
                    icon: Glyph.cross,
                    iconSize: 18,
                    color: p.ink2,
                    palette: p,
                    semantics: Strings.clearSearch,
                    onTap: _clear,
                  )
                else
                  const SizedBox(width: 12, height: 44),
              ],
            ),
          ),
        ),
        MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.4,
          child: TextBtn(key: const Key('search-close'), label: Strings.close, palette: p, onTap: widget.onClose),
        ),
      ],
    ),
  );

  Widget _field(Palette p) {
    final style = sans(17, 22, p.ink);
    final field = CupertinoTextField(
      key: const Key('search-field'),
      controller: _text,
      focusNode: _focus,
      autofocus: true,
      onChanged: _change,
      style: style,
      placeholder: Strings.searchBlessings,
      placeholderStyle: style.copyWith(color: p.ink3),
      decoration: null,
      padding: EdgeInsets.zero,
      cursorColor: p.light,
      keyboardAppearance: Brightness.dark,
      autocorrect: false,
      enableSuggestions: false,
      enableIMEPersonalizedLearning: false,
      textInputAction: TextInputAction.search,
      selectionControls: Phone.android ? m.materialTextSelectionHandleControls : null,
      contextMenuBuilder: Phone.android
          ? (context, s) => m.AdaptiveTextSelectionToolbar.editableText(editableTextState: s)
          : (context, s) => CupertinoAdaptiveTextSelectionToolbar.editableText(editableTextState: s),
    );
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.4,
      child: MergeSemantics(
        child: Semantics(
          // the placeholder names it while it is empty; typed, the field reads its text
          label: _text.text.isEmpty ? null : Strings.searchBlessings,
          child: Phone.android
              ? m.Theme(
                  data: m.ThemeData(
                    brightness: Brightness.dark,
                    textSelectionTheme: m.TextSelectionThemeData(selectionHandleColor: p.light, cursorColor: p.light),
                  ),
                  child: field,
                )
              : field,
        ),
      ),
    );
  }

  Widget _results(Palette p) {
    final groups = _groups;
    final status = _text.text.trim().isEmpty
        ? Strings.searchEmpty
        : _failed
        ? Strings.searchUnavailable
        : groups != null && groups.isEmpty
        ? Strings.searchNoMatches
        : null;
    if (status != null) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 18),
        child: Text(status, style: sans(14, 20, p.ink2)),
      );
    }
    if (groups == null) return const SizedBox(height: 6);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Column(
        children: [
          for (final group in groups) ...[Container(height: 1, color: p.ink.withValues(alpha: .10)), _group(p, group)],
        ],
      ),
    );
  }

  Widget _group(Palette p, SearchGroup group) {
    final b = group.blessing;
    final recipient = b.recipient.trim(), person = group.person?.trim();
    final passing = b.ownership == Ownership.passingOn;
    final who = recipient.isNotEmpty
        ? Strings.forName(recipient)
        : person != null && person.isNotEmpty
        ? Strings.forPerson(person)
        : passing
        ? Strings.toPassAlong
        : Strings.forMe;
    final details = [
      if (b.shortDate.isNotEmpty) b.shortDate,
      who,
      if (passing && who != Strings.toPassAlong) Strings.toPassAlong,
      if (b.draft) Strings.notReviewedNote,
    ].join(' · ');
    final open = !_collapsed.contains(b.id);
    // a match in the title is marked in the head itself, not repeated beneath it
    final title = [for (final s in group.snippets) if (s.field == SearchField.title) s];
    final rows = [for (final s in group.snippets) if (s.field != SearchField.title) s];
    // what is found beneath the head: every match but those in the title
    final count = group.found - title.fold<int>(0, (n, s) => n + s.marks.length);
    final canCollapse = rows.length > 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: OpenRow(
                key: ValueKey('search-group-${b.id}'),
                palette: p,
                semantics: '${b.shownTitle}\n$details',
                onTap: () => widget.onOpen(b, null),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text.rich(_titleSpans(p, b, title), style: serif(22, 26, p.ink)),
                    const SizedBox(height: 3),
                    Text(details, style: sans(13, 18, p.ink2)),
                  ],
                ),
              ),
            ),
            if (canCollapse)
              MediaQuery.withClampedTextScaling(
                maxScaleFactor: 1.6,
                child: PillBtn(
                  key: ValueKey('search-toggle-${b.id}'),
                  label: '$count ${open ? '▴' : '▾'}',
                  semanticsLabel: Strings.searchToggle(count, expanded: open),
                  palette: p,
                  kind: PillKind.tonal,
                  height: 44,
                  fontSize: 14,
                  onTap: () => setState(() => open ? _collapsed.add(b.id) : _collapsed.remove(b.id)),
                ),
              ),
          ],
        ),
        if (open || !canCollapse)
          for (final snippet in rows) _snippet(p, b, snippet),
      ],
    );
  }

  /// The title, with the words of its matches marked (each match's text is the stored title, or a
  /// stretch of it at its offset; a long title can have more than one).
  TextSpan _titleSpans(Palette p, Blessing b, List<Snippet> matches) {
    final title = b.shownTitle;
    if (matches.isEmpty || title != b.title) return TextSpan(text: title);
    final marked = TextStyle(color: p.light);
    final ranges = [
      for (final m in matches)
        for (final mark in m.marks) (start: m.offset + mark.start, end: m.offset + mark.end),
    ]..sort((x, y) => x.start.compareTo(y.start));
    final spans = <TextSpan>[];
    var at = 0;
    for (final (:start, :end) in ranges) {
      if (start < at || end > title.length) continue;
      spans
        ..add(TextSpan(text: title.substring(at, start)))
        ..add(TextSpan(text: title.substring(start, end), style: marked));
      at = end;
    }
    spans.add(TextSpan(text: title.substring(at)));
    return TextSpan(children: spans);
  }

  Widget _snippet(Palette p, Blessing b, Snippet snippet) {
    // a name or tag says which it is (the words need no label)
    final caption = switch (snippet.field) {
      SearchField.spoken => Strings.spokenWords,
      SearchField.from => Strings.fromField,
      SearchField.recipient => Strings.forField,
      SearchField.tags => Strings.tags,
      SearchField.family => Strings.whoFor,
      SearchField.words || SearchField.title => null,
    };
    final label = '${snippet.clippedStart ? '…' : ''}${snippet.text}${snippet.clippedEnd ? '…' : ''}';
    final style = serif(17, 24, p.ink2);
    final marked = style.copyWith(
      color: p.light,
      fontWeight: FontWeight.bold,
      fontVariations: const [FontVariation('wght', 700), FontVariation('opsz', 17)],
    );
    var offset = 0;
    final spans = <TextSpan>[if (snippet.clippedStart) const TextSpan(text: '…')];
    for (final mark in snippet.marks) {
      spans.add(TextSpan(text: snippet.text.substring(offset, mark.start)));
      spans.add(TextSpan(text: snippet.text.substring(mark.start, mark.end), style: marked));
      offset = mark.end;
    }
    spans.add(TextSpan(text: snippet.text.substring(offset)));
    if (snippet.clippedEnd) spans.add(const TextSpan(text: '…'));
    return Padding(
      padding: const EdgeInsets.only(left: 16, bottom: 4),
      child: OpenRow(
        palette: p,
        semantics: caption != null ? '$caption\n$label' : label,
        onTap: () =>
            widget.onOpen(b, snippet.field == SearchField.words && snippet.paragraph >= 0 ? snippet.paragraph : null),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (caption != null) Text(caption, style: sans(13, 18, p.ink3)),
            Text.rich(TextSpan(children: spans), style: style),
          ],
        ),
      ),
    );
  }
}
