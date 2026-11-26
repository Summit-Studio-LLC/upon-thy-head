import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../data/blessing.dart';
import '../data/quiet.dart';
import '../data/store.dart';
import '../sky/astro.dart';
import '../strings.dart';

/// A blessing is given once; it cannot be asked for again. So from the moment Begin is pressed, a
/// small note beside the audio (`<id>.recording.json` in the audio folder) holds enough to rebuild
/// the blessing if the app is closed before Amen: its id, the minute and clock offset it began, the
/// place and the language. The parts of the recording are the files `<id>.part1.aac`, `<id>.part2.aac`
/// … beside it (see ios/Runner/SpeechChannel.swift); they are found on disk rather than listed in
/// the note, so the note is written once and never rewritten while recording.
///
/// The note is removed when the blessing is in the store (after Amen) or when the recording is
/// discarded. At the next launch, a note still there means the app was closed while recording:
/// [Recovery] joins the parts and saves the blessing as a draft. A note whose draft is in the store
/// without a recording is one saved at Amen while its parts could not be joined (a full disk): they
/// are joined into that draft instead (RecordSession.stored).
class RecordingNote {
  const RecordingNote({
    required this.id,
    required this.began,
    required this.utcOffset,
    required this.place,
    required this.language,
    this.personId = '',
  });

  final String id;

  /// When Begin was pressed (UTC).
  final DateTime began;
  final Duration utcOffset;
  final Place place;

  /// "en" or "es".
  final String language;

  /// Whose ring it was being recorded for ('' for the person's own): a recording rebuilt at the
  /// next launch belongs to whoever it was started for.
  final String personId;

  static const suffix = '.recording.json';

  /// The note's file in [audioDir].
  static String pathFor(String audioDir, String id) => p.join(audioDir, '$id$suffix');

  /// The note for [draft] as its recording begins.
  factory RecordingNote.of(Blessing draft) => RecordingNote(
        id: draft.id,
        began: draft.utc,
        utcOffset: draft.utcOffset,
        place: draft.place,
        language: draft.language,
        personId: draft.personId,
      );

  Map<String, Object?> toJson() => {
        'version': 1,
        'id': id,
        'began_utc_ms': began.millisecondsSinceEpoch,
        'utc_offset_minutes': utcOffset.inMinutes,
        'latitude': place.lat,
        'longitude': place.lon,
        'language': language,
        if (personId.isNotEmpty) 'person': personId,
      };

  /// Null when [j] is not a note this app could have written.
  static RecordingNote? fromJson(Object? j) {
    if (j is! Map) return null;
    final id = j['id'], began = j['began_utc_ms'], offset = j['utc_offset_minutes'];
    final lat = j['latitude'], lon = j['longitude'];
    if (id is! String || !_plainId.hasMatch(id) || began is! int || offset is! int || lat is! num || lon is! num) return null;
    return RecordingNote(
      id: id,
      began: DateTime.fromMillisecondsSinceEpoch(began, isUtc: true),
      utcOffset: Duration(minutes: offset),
      place: Place(lat.toDouble(), lon.toDouble()),
      language: j['language'] is String ? j['language'] as String : '',
      personId: j['person'] is String && _plainId.hasMatch(j['person'] as String) ? j['person'] as String : '',
    );
  }

  /// Ids are hex (see newBlessingId); nothing that could name a path elsewhere.
  static final _plainId = RegExp(r'^[0-9a-zA-Z_-]+$');

  /// Write the note into [audioDir], whole or not at all (a new file, then renamed over).
  Future<void> write(String audioDir) async {
    await Directory(audioDir).create(recursive: true);
    final path = pathFor(audioDir, id);
    final tmp = File('$path.tmp');
    await tmp.writeAsString(jsonEncode(toJson()), flush: true);
    await tmp.rename(path);
  }

  static Future<void> remove(String audioDir, String id) async {
    for (final f in [File(pathFor(audioDir, id)), File('${pathFor(audioDir, id)}.tmp')]) {
      try {
        if (await f.exists()) await f.delete();
      } on FileSystemException catch (e) {
        debugPrint(kDebugMode ? 'recovery: could not remove ${f.path}: $e' : 'recovery: could not remove a note: ${quiet(e)}');
      }
    }
  }

  /// The blessing this recording becomes: a draft, given when Begin was pressed, with [audio].
  Blessing toBlessing({required String audio, required DateTime now, String? personId}) => Blessing(
        id: id,
        title: Strings.untitled,
        from: '',
        utc: began,
        utcOffset: utcOffset,
        place: place,
        ownership: Ownership.forMe,
        personId: personId ?? this.personId,
        draft: true,
        audio: audio,
        language: language,
        wordsStatus: WordsStatus.pending,
        created: now.toUtc(),
      );
}

/// Joins the parts of a recording the app was closed during (on iOS, ios/Runner/SpeechChannel.swift).
abstract class AudioJoiner {
  /// Join the parts of recording [id] in [audioDir] into `<id>.m4a` and remove them. The file's
  /// name, or null when nothing had been recorded. Throws when the parts could not be joined; they
  /// are then left for the next launch.
  Future<String?> join(String audioDir, String id);
}

/// Where there is no native side (tests on the host): the parts' bytes one after another. Only the
/// bookkeeping is real; the bytes are not playable audio unless there is one part.
class FileJoiner implements AudioJoiner {
  const FileJoiner();

  @override
  Future<String?> join(String audioDir, String id) async {
    final parts = partsOf(audioDir, id);
    final out = File(p.join(audioDir, '$id.m4a'));
    final heard = [for (final f in parts) if (f.lengthSync() > 0) f];
    if (heard.isEmpty) {
      for (final f in parts) {
        f.deleteSync();
      }
      if (out.existsSync() && out.lengthSync() > 0) return p.basename(out.path);
      if (out.existsSync()) out.deleteSync();
      return null;
    }
    final sink = out.openWrite();
    for (final f in heard) {
      await sink.addStream(f.openRead());
    }
    await sink.close();
    for (final f in parts) {
      f.deleteSync();
    }
    return p.basename(out.path);
  }
}

/// The parts of recording [id] in [audioDir], in order (`<id>.part1.aac`, `<id>.part2.aac`, …).
List<File> partsOf(String audioDir, String id) {
  final dir = Directory(audioDir);
  if (!dir.existsSync()) return const [];
  final re = RegExp('^${RegExp.escape(id)}\\.part(\\d+)\\.aac\$');
  final found = <(int, File)>[];
  for (final e in dir.listSync()) {
    if (e is! File) continue;
    final m = re.firstMatch(p.basename(e.path));
    if (m != null) found.add((int.parse(m.group(1)!), e));
  }
  found.sort((a, b) => a.$1.compareTo(b.$1));
  return [for (final (_, f) in found) f];
}

/// What the launch found and did.
class RecoveryReport {
  const RecoveryReport({this.recovered = const [], this.removed = const []});

  /// The blessings rebuilt from recordings the app was closed during, oldest first.
  final List<Blessing> recovered;

  /// The files removed from the audio folder because nothing they belong to remains.
  final List<String> removed;
}

/// At launch, before the sky: recordings the app was closed during become draft blessings, and
/// audio that belongs to no blessing is removed.
class Recovery {
  Recovery({required this.store, required this.audioDir, required this.joiner, DateTime Function()? now})
      : _now = now ?? DateTime.now;

  final BlessingStore store;
  final String audioDir;
  final AudioJoiner joiner;
  final DateTime Function() _now;

  Future<RecoveryReport> run() async {
    final recovered = await recover();
    final removed = await cleanUp();
    return RecoveryReport(recovered: recovered, removed: removed);
  }

  /// Every note left in the audio folder: the blessing saved as a draft (unless the store already
  /// has it, when the app was closed just after Amen), then the note removed. A recording in which
  /// nothing was heard at all (closed within its first moment) leaves nothing. One whose parts
  /// cannot be joined now is saved as a draft without its recording, and keeps its note and parts.
  Future<List<Blessing>> recover() async {
    final dir = Directory(audioDir);
    if (!dir.existsSync()) return const [];
    final out = <Blessing>[];
    final notes = [
      for (final e in dir.listSync())
        if (e is File && e.path.endsWith(RecordingNote.suffix)) e,
    ];
    for (final f in notes) {
      RecordingNote? note;
      try {
        note = RecordingNote.fromJson(jsonDecode(await f.readAsString()));
      } catch (e) {
        debugPrint(kDebugMode ? 'recovery: unreadable note ${p.basename(f.path)}: $e' : 'recovery: unreadable note: ${quiet(e)}');
      }
      if (note == null) {
        // not a note this app wrote whole; the clean-up removes whatever it pointed at
        await f.delete();
        continue;
      }
      final stored = await store.get(note.id);
      if (stored != null) {
        if (stored.audio.isEmpty) {
          // saved at Amen while its parts could not be joined: joined now, into it; its words are
          // then written from it with the rest, unless some were typed meanwhile (they stand). Its
          // review may have been finished meanwhile, without the recording ever being heard: it is
          // kept with it all the same rather than lost (deleting the blessing still removes it)
          final String? audio;
          try {
            audio = await joiner.join(audioDir, note.id);
          } catch (e) {
            debugPrint(kDebugMode ? 'recovery: could not join ${note.id}: $e' : 'recovery: could not join: ${quiet(e)}');
            continue;
          }
          if (audio != null) {
            stored
              ..audio = audio
              ..wordsStatus = stored.wordsStatus == WordsStatus.failed && stored.rawText.trim().isEmpty
                  ? WordsStatus.pending
                  : stored.wordsStatus;
            await store.update(stored);
          }
        }
        // closed after Amen had saved it: the store has the blessing; its words come with the rest
        await RecordingNote.remove(audioDir, note.id);
        continue;
      }
      // the family member it was for, if they are still here; else the person's own
      Future<String> person() async => {for (final x in await store.people()) x.id}.contains(note!.personId) ? note.personId : '';
      final String? audio;
      try {
        audio = await joiner.join(audioDir, note.id);
      } catch (e) {
        debugPrint(kDebugMode ? 'recovery: could not join ${note.id}: $e' : 'recovery: could not join: ${quiet(e)}');
        // the parts cannot be joined now (one damaged, or not readable just now; the native side
        // refuses rather than delete it): the blessing shows as a draft without its recording, as
        // after a join that failed at Amen, and the note and every part stay, so a later launch
        // joins them into it (above)
        final b = note.toBlessing(audio: '', now: _now(), personId: await person())..wordsStatus = WordsStatus.failed;
        await store.create(b);
        out.add(b);
        continue;
      }
      if (audio == null) {
        if (kDebugMode) debugPrint('recovery: ${note.id} had nothing recorded');
        await RecordingNote.remove(audioDir, note.id);
        continue;
      }
      final b = note.toBlessing(audio: audio, now: _now(), personId: await person());
      await store.create(b);
      await RecordingNote.remove(audioDir, note.id);
      if (kDebugMode) debugPrint('recovery: kept ${note.id} ($audio)');
      out.add(b);
    }
    out.sort((a, b) => a.utc.compareTo(b.utc));
    return out;
  }

  /// Remove every file in the audio folder that belongs to no blessing and to no recording whose
  /// note is still there (one that could not be joined this time). The names removed.
  Future<List<String>> cleanUp() async {
    final dir = Directory(audioDir);
    if (!dir.existsSync()) return const [];
    final kept = {for (final b in await store.list()) b.audio}..remove('');
    final names = [for (final e in dir.listSync()) if (e is File) p.basename(e.path)];
    final waiting = {
      for (final n in names)
        if (n.endsWith(RecordingNote.suffix)) n.substring(0, n.length - RecordingNote.suffix.length),
    };
    final removed = <String>[];
    for (final n in names) {
      if (kept.contains(n)) continue;
      if (waiting.contains(idOfFile(n))) continue;
      try {
        File(p.join(audioDir, n)).deleteSync();
        removed.add(n);
      } on FileSystemException catch (e) {
        debugPrint(kDebugMode ? 'recovery: could not remove $n: $e' : 'recovery: could not remove a file: ${quiet(e)}');
      }
    }
    if (kDebugMode && removed.isNotEmpty) debugPrint('recovery: removed ${removed.length} stray file(s): ${removed.join(', ')}');
    return removed;
  }
}

/// Words have been written from a kept recording ([keepsRecording]). Nothing typed: they are the
/// blessing's words. Typed meanwhile: the person's words stand, and the phone's are kept beneath
/// them as the first transcript. Either way the blessing is `written`. True when its recording is
/// to be erased now: its review was already finished (as it would have been at Done).
bool takeLaterWords(Blessing b, String words) {
  if (b.rawText.trim().isEmpty) b.rawText = words;
  b
    ..firstText = words
    ..wordsStatus = WordsStatus.written;
  return !b.draft;
}

/// The order recordings waiting for their words are written in: oldest first, by when each was
/// given. The store keeps that to the minute, so blessings given in the same minute go by when each
/// was saved (to the millisecond), then by id, so the order never changes between launches.
List<Blessing> waitingOrder(Iterable<Blessing> all) => [...all]..sort((a, b) {
    final m = (a.utc.millisecondsSinceEpoch ~/ 60000).compareTo(b.utc.millisecondsSinceEpoch ~/ 60000);
    if (m != 0) return m;
    final c = a.created.compareTo(b.created);
    return c != 0 ? c : a.id.compareTo(b.id);
  });

/// The blessing id a file in the audio folder belongs to: its name up to the first dot.
String idOfFile(String name) {
  final i = name.indexOf('.');
  return i < 0 ? name : name.substring(0, i);
}

/// The words of [b] are still to be written from its recording: a draft with audio on the phone,
/// no words, and not marked as words that could not be written.
/// The words of [b] could not be written on this phone when it was recorded, its audio is still
/// here, and nothing has been typed: worth trying again (at launch and when its review page opens).
bool couldTryWordsAgain(Blessing b, {required bool audioOnPhone}) =>
    b.draft && audioOnPhone && b.wordsStatus == WordsStatus.unavailable && b.rawText.trim().isEmpty;

bool needsWords(Blessing b, {required bool audioOnPhone}) =>
    b.draft && audioOnPhone && b.wordsStatus == WordsStatus.pending && b.rawText.trim().isEmpty;

/// The audio-keeping rule. A recording is erased when its review is finished (Done), except one
/// whose words the phone has not written yet (`WordsStatus.later`: an Android recording made before
/// the speech model was downloaded). That one is kept, typed words or not, until the phone has written
/// words from it; then it is erased if the review was already finished (home_screen.dart,
/// `_finishReview` and `_writeLaterWords`). Deleting the blessing still deletes its recording.
bool keepsRecording(Blessing b) => b.wordsStatus == WordsStatus.later;

/// A recording kept for its words, still on the phone: given to the phone again at every launch and
/// whenever its review page opens, draft or finished, typed or not.
bool wordsDueFromRecording(Blessing b, {required bool audioOnPhone}) => audioOnPhone && b.wordsStatus == WordsStatus.later;
