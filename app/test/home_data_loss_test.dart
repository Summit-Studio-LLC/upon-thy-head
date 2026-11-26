// The defect sweep of 2026-11-25, storage and home: each reproduction drives the real home screen
// (test/home_harness.dart) and checks the SQLite row and the audio file, not only the screen.
//
//   flutter test test/home_data_loss_test.dart

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart' as sql;
import 'package:upon_thy_head/data/blessing.dart';
import 'package:upon_thy_head/data/samples.dart';
import 'package:upon_thy_head/data/store.dart';
import 'package:upon_thy_head/people/family.dart';
import 'package:upon_thy_head/people/person.dart';
import 'package:upon_thy_head/record/transcriber.dart';
import 'package:upon_thy_head/share/blessing_file.dart';
import 'package:upon_thy_head/share/link_crypto.dart';
import 'package:upon_thy_head/share/link_service.dart';
import 'package:upon_thy_head/share/ring_file.dart';
import 'package:upon_thy_head/share/links.dart';
import 'package:upon_thy_head/share/share.dart';
import 'package:upon_thy_head/strings.dart';
import 'package:upon_thy_head/widgets/fade.dart';

import 'home_harness.dart';
import 'support/node_crypto.dart';

Finder _field(String key) => find.descendant(of: find.byKey(Key(key)), matching: find.byType(EditableText));
Finder _words() => _field('review-words');

bool _stage(WidgetTester t, String name) => t.widget<Fade>(find.byKey(Key('stage-$name'))).on;

/// A recording saved before its words were written (as after Amen, with the app closed), its file
/// on the phone.
Future<Blessing> _pendingDraft(Home h, String id, {String title = 'Before the surgery', Ownership ownership = Ownership.forMe, String personId = '', WordsStatus status = WordsStatus.pending}) async {
  final b = Blessing(
    id: id,
    title: title,
    from: 'Dad',
    utc: DateTime.utc(2026, 11, 20, 18),
    utcOffset: Duration.zero,
    place: samplePlace,
    rawText: '',
    firstText: '',
    language: 'en',
    draft: true,
    audio: '$id.m4a',
    wordsStatus: status,
    ownership: ownership,
    personId: personId,
  );
  File(p.join(h.audioDir, b.audio)).writeAsBytesSync(const [1, 2, 3]);
  await h.store.create(b);
  return b;
}

class _Share implements ShareApi {
  _Share([this.waiting = const []]);
  final List<IncomingFile> waiting;
  void Function(IncomingFile)? incoming;
  @override
  Future<void> text(String text, String subject) async {}
  @override
  Future<void> pdf(Map<String, Object> pdf) async {}
  @override
  Future<bool> file(String fileName, Uint8List bytes, String title) async => false;
  @override
  Future<bool> link(String url, String title) async => linkSent;

  /// The system share sheet sends a link.
  bool linkSent = false;
  @override
  Future<List<IncomingFile>> receiving(void Function(IncomingFile) onIncoming) async {
    incoming = onIncoming;
    return waiting;
  }

  @override
  Future<void> dismiss() async {}
  @override
  Future<void> clean() async {}
}

/// Speech that answers every recording with an error, as the iPhone's can.
class _FailingWords implements Transcriber {
  int asked = 0;
  @override
  Future<Transcript> transcribe(String path, SpeechLanguage language) async {
    asked++;
    throw StateError('speech failed');
  }
}

/// Files as the app's, except one recording whose deletion waits until [gate] completes.
final class _GatedDelete extends IOOverrides {
  _GatedDelete(this.name);
  final String name;
  final gate = Completer<void>();
  bool waiting = false;
  @override
  File createFile(String path) {
    final f = super.createFile(path);
    return p.basename(path) == name ? _HeldFile(f, this) : f;
  }
}

class _HeldFile implements File {
  _HeldFile(this._f, this._o);
  final File _f;
  final _GatedDelete _o;
  @override
  String get path => _f.path;
  @override
  Future<bool> exists() => _f.exists();
  @override
  bool existsSync() => _f.existsSync();
  @override
  Future<FileSystemEntity> delete({bool recursive = false}) async {
    _o.waiting = true;
    await _o.gate.future;
    return _f.delete(recursive: recursive);
  }

  @override
  void writeAsBytesSync(List<int> bytes, {FileMode mode = FileMode.write, bool flush = false}) => _f.writeAsBytesSync(bytes, mode: mode, flush: flush);
  @override
  dynamic noSuchMethod(Invocation i) => throw UnimplementedError('${i.memberName}');
}

/// The microphone, counting.
class _Mic extends SilentRecorder {
  int started = 0, cancelled = 0;
  @override
  Future<void> start(String path) {
    started++;
    return super.start(path);
  }

  @override
  Future<void> cancel() {
    cancelled++;
    return super.cancel();
  }
}

/// The link service in memory, its reads held until the test lets them go.
class _HeldService implements LinkService {
  final Map<String, Uint8List> copies = {};
  final List<Completer<void>> reads = [];
  var _n = 0;
  /// Holds the next upload until completed.
  Completer<void>? createGate;

  @override
  Future<CreateResult> create(Uint8List locked) async {
    final gate = createGate;
    if (gate != null) await gate.future;
    final id = 'L${(_n++).toString().padLeft(21, '0')}';
    copies[id] = locked;
    return Created(id: id, expires: DateTime.utc(2026, 12, 16), stop: 'T' * 43);
  }

  @override
  Future<ReadResult> read(String id) async {
    final c = Completer<void>();
    reads.add(c);
    await c.future;
    return ReadCopy(copies[id]!);
  }

  @override
  Future<StopResult> stop(String id, String stopToken) async => StopResult.stopped;
}

/// Everything printed while [body] runs.
Future<List<String>> _printed(Future<void> Function() body) async {
  final lines = <String>[];
  final was = debugPrint;
  debugPrint = (String? m, {int? wrapWidth}) => lines.add(m ?? '');
  try {
    await body();
  } finally {
    debugPrint = was;
  }
  return lines;
}

void main() {
  testWidgets('STORE-1 / HOME-1: an undated entry reopened from the badge keeps its words, and Back keeps the row', (t) async {
    final h = homeFolder(t);
    await pumpHome(t, h);
    await tap(t, 'new');
    await tap(t, 'enter-past');
    await t.enterText(_words(), 'I bless you with peace.');
    await settle(t, frames: 60);
    await tap(t, 'review-back');
    final saved = await t.runAsync(() => h.store.list());
    expect(saved!.single.rawText, 'I bless you with peace.', reason: 'autosave wrote the words');
    await tap(t, 'to-review');
    expect(t.widget<EditableText>(_words()).controller.text, 'I bless you with peace.', reason: 'the badge reopens what was typed');
    await tap(t, 'review-back');
    final after = await t.runAsync(() => h.store.list());
    expect(after, hasLength(1), reason: 'Back must not delete the entry');
    expect(after!.single.rawText, 'I bless you with peace.');
    expect(after.single.draft, isTrue);
  });

  group('STORE-2: Finish while the words are still being written', () {
    testWidgets('the recording is kept until the words come, then erased; the words are saved', (t) async {
      final h = homeFolder(t);
      final words = HeldTranscriber();
      final b = await t.runAsync(() => _pendingDraft(h, 'pending-1'));
      final file = File(p.join(h.audioDir, b!.audio));
      await pumpHome(t, h, transcriber: words);
      expect(words.waiting, isNotEmpty, reason: 'the launch is writing its words');
      await tap(t, 'to-review');
      await tap(t, 'review-done');
      expect(find.text(Strings.finishBodyLater), findsOneWidget, reason: 'the question says the recording stays until its words are written');
      await tap(t, 'finish-confirm');
      final row = (await t.runAsync(() => h.store.get(b.id)))!;
      expect(row.draft, isFalse, reason: 'finished');
      expect(file.existsSync(), isTrue, reason: 'the recording is all there is of it until the words come');
      expect(row.audio, b.audio);
      words.release('I bless you that the surgeons will be guided.');
      await settle(t);
      final done = (await t.runAsync(() => h.store.get(b.id)))!;
      expect(done.rawText, 'I bless you that the surgeons will be guided.');
      expect(done.wordsStatus, WordsStatus.written);
      expect(done.audio, '', reason: 'erased once its words are written, as at Done');
      expect(file.existsSync(), isFalse);
    });

    testWidgets('closed before they come: the next launch writes them from the kept recording, then erases it', (t) async {
      final h = homeFolder(t);
      final b = await t.runAsync(() => _pendingDraft(h, 'pending-2'));
      final file = File(p.join(h.audioDir, b!.audio));
      await pumpHome(t, h, transcriber: HeldTranscriber());
      await tap(t, 'to-review');
      await tap(t, 'review-done');
      await tap(t, 'finish-confirm');
      expect(file.existsSync(), isTrue, reason: 'never both the words and the recording gone');
      // the app is closed; the next launch can write the words
      await t.pumpWidget(const SizedBox());
      final next = HeldTranscriber();
      await pumpHome(t, h, transcriber: next);
      expect(next.asked, [file.path], reason: 'the kept recording is given to the phone again');
      next.release('Words from the kept recording.');
      await settle(t);
      final row = (await t.runAsync(() => h.store.get(b.id)))!;
      expect((row.rawText, row.draft, row.audio, row.wordsStatus), ('Words from the kept recording.', false, '', WordsStatus.written));
      expect(file.existsSync(), isFalse);
    });
  });

  testWidgets('STORE-2: finished while being written, and nothing heard: the recording stays with the blessing', (t) async {
    final h = homeFolder(t);
    final words = HeldTranscriber();
    final b = await t.runAsync(() => _pendingDraft(h, 'pending-3'));
    final file = File(p.join(h.audioDir, b!.audio));
    await pumpHome(t, h, transcriber: words);
    await tap(t, 'to-review');
    await tap(t, 'review-done');
    await tap(t, 'finish-confirm');
    words.release('');
    await settle(t);
    final row = (await t.runAsync(() => h.store.get(b.id)))!;
    expect(row.draft, isFalse);
    expect(file.existsSync(), isTrue, reason: 'no words came: the recording is all there is of it');
    expect(row.audio, b.audio);
  });

  testWidgets('REC-6, the session: the words of a blessing just recorded never write back an older copy', (t) async {
    final h = homeFolder(t);
    final words = HeldTranscriber();
    final emma = Person(id: 'emma', name: 'Emma', created: DateTime.utc(2026, 11, 1));
    await t.runAsync(() => h.store.addPerson(emma));
    await pumpHome(t, h, transcriber: words);
    await tap(t, 'new');
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 1000)));
    await settle(t);
    await tap(t, 'begin');
    // past the first ten seconds, then hold Amen
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10600)));
    await t.pump(const Duration(milliseconds: 50));
    final g = await t.startGesture(t.getCenter(find.byKey(const Key('hold'))));
    for (var i = 0; i < 24; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
    await g.up();
    await settle(t, frames: 60);
    await tap(t, 'save-later');
    expect(words.waiting, hasLength(1), reason: 'the session is writing its words');
    // Emma's sky and back: the person's own ring read again, a copy of its own
    await tap(t, 'sky-switch-glass');
    await tap(t, 'pull-down-${SkyMenu.person(emma.id)}');
    await tap(t, 'sky-switch-glass');
    await tap(t, 'pull-down-${SkyMenu.me}');
    await tap(t, 'to-review');
    await t.enterText(_field('review-title'), 'New title');
    await settle(t, frames: 60);
    await tap(t, 'review-back');
    final id = (await t.runAsync(() => h.store.list()))!.single.id;
    expect((await t.runAsync(() => h.store.get(id)))!.title, 'New title', reason: 'saved');
    words.release('Words from the session.');
    await settle(t);
    final row = (await t.runAsync(() => h.store.get(id)))!;
    expect(row.title, 'New title', reason: 'the session\'s own copy must not write back');
    expect(row.rawText, 'Words from the session.');
  });

  testWidgets('STORE-5: the launch\'s words never write back a title changed meanwhile (to pass along)', (t) async {
    final h = homeFolder(t);
    final words = HeldTranscriber();
    final b = await t.runAsync(() => _pendingDraft(h, 'passing-1', title: 'Old title', ownership: Ownership.passingOn));
    await pumpHome(t, h, transcriber: words);
    await tap(t, 'to-review');
    await t.enterText(_field('review-title'), 'New title');
    await settle(t, frames: 60);
    await tap(t, 'review-back');
    expect((await t.runAsync(() => h.store.get(b!.id)))!.title, 'New title', reason: 'saved');
    words.release('Words for the one passed along.');
    await settle(t);
    final row = (await t.runAsync(() => h.store.get(b!.id)))!;
    expect(row.title, 'New title', reason: 'the old title must not return');
    expect(row.rawText, 'Words for the one passed along.');
  });

  testWidgets('REC-6: the launch\'s words never write back a title changed on another ring\'s copy', (t) async {
    final h = homeFolder(t);
    final words = HeldTranscriber();
    final emma = Person(id: 'emma', name: 'Emma', created: DateTime.utc(2026, 11, 1));
    await t.runAsync(() => h.store.addPerson(emma));
    final b = await t.runAsync(() => _pendingDraft(h, 'emma-1', title: 'Old title', personId: emma.id));
    await pumpHome(t, h, transcriber: words);
    expect(words.waiting, isNotEmpty);
    // Emma's sky: her ring read again, a copy of its own
    await tap(t, 'sky-switch-glass');
    await tap(t, 'pull-down-${SkyMenu.person(emma.id)}');
    await tap(t, 'to-review');
    await t.enterText(_field('review-title'), 'New title');
    await settle(t, frames: 60);
    await tap(t, 'review-back');
    words.release('Words for Emma.');
    await settle(t);
    final row = (await t.runAsync(() => h.store.get(b!.id)))!;
    expect(row.title, 'New title');
    expect(row.rawText, 'Words for Emma.');
  });

  testWidgets('HOME-4: words kept for later never move a draft back to the ring it was moved from', (t) async {
    final h = homeFolder(t);
    final words = HeldTranscriber();
    final emma = Person(id: 'emma', name: 'Emma', created: DateTime.utc(2026, 11, 1));
    final james = Person(id: 'james', name: 'James', created: DateTime.utc(2026, 11, 2));
    await t.runAsync(() async {
      await h.store.addPerson(emma);
      await h.store.addPerson(james);
    });
    final b = await t.runAsync(() => _pendingDraft(h, 'later-1', personId: emma.id, status: WordsStatus.later));
    await pumpHome(t, h, transcriber: words);
    expect(words.waiting, isNotEmpty, reason: 'the kept recording is given to the phone at launch');
    await tap(t, 'sky-switch-glass');
    await tap(t, 'pull-down-${SkyMenu.person(emma.id)}');
    await tap(t, 'to-review');
    await tap(t, 'review-person-${james.id}');
    await settle(t, frames: 60);
    await tap(t, 'review-back');
    expect((await t.runAsync(() => h.store.get(b!.id)))!.personId, james.id, reason: 'moved and saved');
    words.release('Words for James.');
    await settle(t);
    final row = (await t.runAsync(() => h.store.get(b!.id)))!;
    expect(row.personId, james.id, reason: 'it stays on James\'s ring');
    expect(row.rawText, 'Words for James.');
  });

  testWidgets('HOME-3 / SHARE-3: removing a family member counts and names every blessing that leaves', (t) async {
    final h = homeFolder(t);
    final emma = Person(id: 'emma', name: 'Emma', created: DateTime.utc(2026, 11, 1));
    final finished = sampleBlessings().firstWhere((b) => b.id == 'surgery')
      ..draft = false
      ..personId = emma.id;
    final entry = enteredBlessing(DateTime(2026, 11, 24), place: samplePlace, personId: emma.id)..rawText = 'Words typed from the old letter.';
    await t.runAsync(() async {
      await h.store.addPerson(emma);
      await h.store.create(finished);
      await h.store.create(entry);
    });
    await pumpHome(t, h);
    await tap(t, 'sky-switch-glass');
    await tap(t, 'pull-down-${SkyMenu.manage}');
    await tap(t, 'family-row-${emma.id}');
    await t.ensureVisible(find.byKey(const Key('person-remove')));
    await settle(t);
    await tap(t, 'person-remove');
    final body = find.descendant(of: find.byKey(const Key('remove-sheet')), matching: find.textContaining('leave'));
    final text = t.widget<Text>(body.first).data!;
    expect(text, startsWith('Two blessings leave this phone with Emma'), reason: 'the draft with no date is removed too');
    expect(text, contains('One of them is not finished yet.'), reason: 'and it never travelled with a ring');
    await tap(t, 'remove-confirm');
    expect(await t.runAsync(() => h.store.count()), 0, reason: 'what was said is what left');
  });

  test('HOME-3: the unfinished line in English and Spanish', () {
    final en = Strings.wordsFor(UiLanguage.english), es = Strings.wordsFor(UiLanguage.spanish);
    expect(en.removeUnfinished(1, of: 1), 'It is not finished yet. Unfinished blessings are never sent when a ring is handed over.');
    expect(es.removeUnfinished(1, of: 1), 'Aún no está terminada. Las bendiciones sin terminar nunca se envían al entregar un anillo.');
    expect(en.removeUnfinished(1, of: 2), 'One of them is not finished yet. Unfinished blessings are never sent when a ring is handed over.');
    expect(en.removeUnfinished(3, of: 4), startsWith('Three of them are not finished yet.'));
    expect(es.removeUnfinished(1, of: 2), 'Una de ellas aún no está terminada. Las bendiciones sin terminar nunca se envían al entregar un anillo.');
    expect(es.removeUnfinished(2, of: 3), startsWith('Dos de ellas aún no están terminadas.'));
  });

  group('round 3 (review of ffb535f, 2fc9901)', () {
    testWidgets('1: finished while its words are still to come: never sent with a ring, and named unfinished on removal', (t) async {
      final h = homeFolder(t);
      final words = HeldTranscriber();
      final emma = Person(id: 'emma', name: 'Emma', created: DateTime.utc(2026, 11, 1));
      await t.runAsync(() => h.store.addPerson(emma));
      final b = await t.runAsync(() => _pendingDraft(h, 'emma-held', personId: emma.id));
      await pumpHome(t, h, transcriber: words);
      await tap(t, 'sky-switch-glass');
      await tap(t, 'pull-down-${SkyMenu.person(emma.id)}');
      await tap(t, 'to-review');
      await tap(t, 'review-done');
      await tap(t, 'finish-confirm');
      final rows = (await t.runAsync(() => h.store.list()))!.where((x) => x.personId == emma.id).toList();
      expect(rows.single.draft, isFalse, reason: 'finished');
      expect(RingBundle.of(rows, keptBy: 'Dad').records, isEmpty, reason: 'an empty record must not travel while its recording holds the words');
      await tap(t, 'read-back');
      await tap(t, 'sky-switch-glass');
      await tap(t, 'pull-down-${SkyMenu.manage}');
      await tap(t, 'family-row-${emma.id}');
      await t.ensureVisible(find.byKey(const Key('person-remove')));
      await settle(t);
      await tap(t, 'person-remove');
      final body = find.descendant(of: find.byKey(const Key('remove-sheet')), matching: find.textContaining('leave'));
      expect(t.widget<Text>(body.first).data, contains('It is not finished yet.'), reason: 'named as not finished');
      expect(File(p.join(h.audioDir, b!.audio)).existsSync(), isTrue);
    });

    testWidgets('2: the iPhone\'s speech failing every time: the recording is kept, never Android\'s message', (t) async {
      final h = homeFolder(t);
      final b = await t.runAsync(() => _pendingDraft(h, 'ios-fails'));
      final file = File(p.join(h.audioDir, b!.audio));
      await pumpHome(t, h, transcriber: HeldTranscriber());
      await tap(t, 'to-review');
      await tap(t, 'review-done');
      await tap(t, 'finish-confirm');
      await t.pumpWidget(const SizedBox());
      final failing = _FailingWords();
      await pumpHome(t, h, transcriber: failing);
      expect(failing.asked, greaterThan(0), reason: 'the kept recording is given to the phone again');
      final row = (await t.runAsync(() => h.store.get(b.id)))!;
      expect(row.wordsStatus, WordsStatus.later, reason: 'still kept for its words: tried again at every launch');
      expect(file.existsSync(), isTrue, reason: 'no words: the recording still stays');
      await tap(t, 'read');
      await tap(t, 'read-edit');
      expect(find.text(Strings.wordsLaterHere), findsNothing, reason: 'never Android\'s download message on the iPhone');
      await tap(t, 'review-done');
      expect(t.getRect(find.byKey(const Key('finish-sheet'))).top, lessThan(874), reason: 'a finished blessing reopened asks before its recording is erased');
      expect(find.text(Strings.finishBodyLater), findsOneWidget, reason: 'no words came: the recording stays until they do');
      await tap(t, 'finish-confirm');
      expect(file.existsSync(), isTrue, reason: 'a recording is erased only once the blessing has words');
    });

    test('3: words that let a kept recording go clear it in the same write', () async {
      final dir = Directory.systemTemp.createTempSync('words_write');
      addTearDown(() => dir.deleteSync(recursive: true));
      final h = Home(dir, SqliteBlessingStore.open(p.join(dir.path, 'blessings.sqlite'), audioDir: p.join(dir.path, 'audio')));
      Directory(h.audioDir).createSync();
      final b = await _pendingDraft(h, 'kept', status: WordsStatus.later);
      b.draft = false;
      await h.store.update(b);
      expect(await h.store.writeWords(b.id, words: 'The words.', status: WordsStatus.written), b.audio, reason: 'the file let go');
      final row = (await h.store.get(b.id))!;
      expect((row.rawText, row.audio, row.wordsStatus), ('The words.', '', WordsStatus.written), reason: 'in the same write');
      await h.store.deleteAudioFile(b.audio);
      expect(File(p.join(h.audioDir, b.audio)).existsSync(), isFalse);
      await h.store.close();
    });

    testWidgets('4: a recording the store cannot erase at Done stays, and the page goes on', (t) async {
      final h = homeFolder(t);
      final b = await t.runAsync(() async {
        final b = await _pendingDraft(h, 'no-erase', status: WordsStatus.written);
        b.rawText = 'Words already here.';
        await h.store.update(b);
        final db = sql.sqlite3.open(h.dbPath);
        db.execute("CREATE TRIGGER no_erase BEFORE UPDATE OF audio ON blessings WHEN NEW.audio = '' BEGIN SELECT RAISE(ABORT, 'full'); END");
        db.close();
        return b;
      });
      await pumpHome(t, h);
      await tap(t, 'to-review');
      await tap(t, 'review-done');
      await tap(t, 'finish-confirm');
      expect(t.takeException(), isNull);
      expect(_stage(t, 'review'), isTrue, reason: 'not finished: the page stays, to try again');
      expect(File(p.join(h.audioDir, b!.audio)).existsSync(), isTrue, reason: 'not erased: it stays');
      expect((await t.runAsync(() => h.store.get(b.id)))!.audio, b.audio);
      expect(find.byKey(const Key('listen')), findsOneWidget, reason: 'the page still has the recording to listen to');
    });

    testWidgets('5: during a quiet retry, the Finish question says what Finish does', (t) async {
      final h = homeFolder(t);
      final words = HeldTranscriber();
      final b = await t.runAsync(() => _pendingDraft(h, 'retry', status: WordsStatus.unavailable));
      await pumpHome(t, h, transcriber: words);
      expect(words.waiting, isNotEmpty, reason: 'tried again quietly at launch');
      await tap(t, 'to-review');
      await tap(t, 'review-done');
      expect(find.text(Strings.finishBodyLater), findsOneWidget, reason: 'the recording is kept while the retry runs');
      expect(find.text(Strings.finishBody), findsNothing);
      await tap(t, 'finish-confirm');
      expect(File(p.join(h.audioDir, b!.audio)).existsSync(), isTrue, reason: 'and it is');
    });
  });

  group('round 4 (review of 1f317ee)', () {
    testWidgets('B1: words that come after the ring was sent: the removal names what the link did not carry', (t) async {
      final h = homeFolder(t);
      final words = HeldTranscriber();
      final emma = Person(id: 'emma', name: 'Emma', created: DateTime.utc(2026, 11, 1));
      final done = sampleBlessings().firstWhere((b) => b.id == 'surgery')
        ..draft = false
        ..personId = emma.id;
      final service = _HeldService();
      final links = Links(store: h.store, crypto: NodeLinkCrypto(), secrets: MemorySecrets(), service: service);
      final share = _Share()..linkSent = true;
      await t.runAsync(() async {
        await h.store.addPerson(emma);
        await h.store.create(done);
      });
      await t.runAsync(() => _pendingDraft(h, 'emma-late', personId: emma.id));
      await pumpHome(t, h, transcriber: words, share: share, links: links);
      await tap(t, 'sky-switch-glass');
      await tap(t, 'pull-down-${SkyMenu.person(emma.id)}');
      await tap(t, 'to-review');
      await tap(t, 'review-done');
      await tap(t, 'finish-confirm');
      await tap(t, 'read-back');
      await tap(t, 'sky-switch-glass');
      await tap(t, 'pull-down-${SkyMenu.manage}');
      await tap(t, 'family-row-${emma.id}');
      await tap(t, 'person-hand-over');
      expect(t.widget<Text>(find.byKey(const Key('hand-over-count'))).data, startsWith('One blessing'), reason: 'the card counts what will travel');
      await tap(t, 'hand-over-send');
      for (var i = 0; i < 100 && find.byKey(const Key('hand-over-delete')).evaluate().isEmpty; i++) {
        await settle(t, frames: 2);
      }
      expect(find.byKey(const Key('hand-over-delete')), findsOneWidget, reason: 'sent');
      // the words come while the sheet is open: it is finished now, but was not in the link
      words.release('Words that came after the link was made.');
      await settle(t);
      await tap(t, 'hand-over-delete');
      final body = find.descendant(of: find.byKey(const Key('remove-sheet')), matching: find.textContaining('leave'));
      final text = t.widget<Text>(body.first).data!;
      expect(text, startsWith('Two blessings leave'));
      expect(text, contains('One of them was not in the ring you sent.'));
    });

    testWidgets('B2: a quiet retry that fails after the Finish question was shown: Finish keeps, as it said', (t) async {
      final h = homeFolder(t);
      final words = HeldTranscriber();
      final b = await t.runAsync(() => _pendingDraft(h, 'retry-fails', status: WordsStatus.unavailable));
      await pumpHome(t, h, transcriber: words);
      await tap(t, 'to-review');
      await tap(t, 'review-done');
      expect(find.text(Strings.finishBodyLater), findsOneWidget);
      words.fail();
      await settle(t);
      await tap(t, 'finish-confirm');
      expect(File(p.join(h.audioDir, b!.audio)).existsSync(), isTrue, reason: 'the question said it stays');
    });

    testWidgets('B3: a title saved while the words are written never brings back the empty words or the recording', (t) async {
      final h = homeFolder(t);
      final b = await t.runAsync(() => _pendingDraft(h, 'kept-edit'));
      await pumpHome(t, h, transcriber: HeldTranscriber());
      await tap(t, 'to-review');
      await tap(t, 'review-done');
      await tap(t, 'finish-confirm');
      await t.pumpWidget(const SizedBox());
      final words = HeldTranscriber();
      await pumpHome(t, h, transcriber: words);
      await tap(t, 'read');
      await tap(t, 'read-edit');
      await t.enterText(_field('review-title'), 'A title typed meanwhile');
      words.release('The words, written.');
      await settle(t, frames: 80);
      await tap(t, 'review-back');
      final row = (await t.runAsync(() => h.store.get(b!.id)))!;
      expect((row.title, row.rawText, row.audio, row.wordsStatus), ('A title typed meanwhile', 'The words, written.', '', WordsStatus.written));
      expect(File(p.join(h.audioDir, b!.audio)).existsSync(), isFalse);
    });

    testWidgets('S1: one whose words are still to come cannot be shared yet', (t) async {
      final h = homeFolder(t);
      await t.runAsync(() => _pendingDraft(h, 'no-share'));
      await pumpHome(t, h, transcriber: HeldTranscriber(), share: _Share());
      await tap(t, 'to-review');
      await tap(t, 'review-done');
      await tap(t, 'finish-confirm');
      expect(_stage(t, 'read'), isTrue);
      expect(find.byKey(const Key('read-share')), findsNothing, reason: 'it would leave the phone empty');
    });

    test('S2: typed words alone never let a kept recording go; the phone\'s words do', () async {
      final dir = Directory.systemTemp.createTempSync('words_typed');
      addTearDown(() => dir.deleteSync(recursive: true));
      final h = Home(dir, SqliteBlessingStore.open(p.join(dir.path, 'blessings.sqlite'), audioDir: p.join(dir.path, 'audio')));
      Directory(h.audioDir).createSync();
      final b = await _pendingDraft(h, 'typed', status: WordsStatus.later);
      b
        ..draft = false
        ..rawText = 'Typed while waiting.';
      await h.store.update(b);
      expect(await h.store.writeWords(b.id, words: '', status: WordsStatus.written), '', reason: 'nothing written from it');
      expect((await h.store.get(b.id))!.audio, b.audio, reason: 'kept: the phone has not written words from it');
      expect(File(p.join(h.audioDir, b.audio)).existsSync(), isTrue);
      await h.store.close();
    });
  });

  group('round 5 (review of e02769b)', () {
    testWidgets('B-a: words that come while the ring link is uploading were not in it, and the removal says so', (t) async {
      final h = homeFolder(t);
      final words = HeldTranscriber();
      final emma = Person(id: 'emma', name: 'Emma', created: DateTime.utc(2026, 11, 1));
      final done = sampleBlessings().firstWhere((b) => b.id == 'surgery')
        ..draft = false
        ..personId = emma.id;
      final service = _HeldService()..createGate = Completer<void>();
      final links = Links(store: h.store, crypto: NodeLinkCrypto(), secrets: MemorySecrets(), service: service);
      final share = _Share()..linkSent = true;
      await t.runAsync(() async {
        await h.store.addPerson(emma);
        await h.store.create(done);
      });
      await t.runAsync(() => _pendingDraft(h, 'emma-upload', personId: emma.id));
      await pumpHome(t, h, transcriber: words, share: share, links: links);
      await tap(t, 'sky-switch-glass');
      await tap(t, 'pull-down-${SkyMenu.person(emma.id)}');
      await tap(t, 'to-review');
      await tap(t, 'review-done');
      await tap(t, 'finish-confirm');
      await tap(t, 'read-back');
      await tap(t, 'sky-switch-glass');
      await tap(t, 'pull-down-${SkyMenu.manage}');
      await tap(t, 'family-row-${emma.id}');
      await tap(t, 'person-hand-over');
      await tap(t, 'hand-over-send');
      // the upload is held; the words come meanwhile; then it is done
      for (var i = 0; i < 100 && service.copies.isEmpty && !service.createGate!.isCompleted; i++) {
        await settle(t, frames: 2);
        if (i == 20) {
          words.release('Words that came during the upload.');
          await settle(t);
          service.createGate!.complete();
        }
      }
      for (var i = 0; i < 100 && find.byKey(const Key('hand-over-delete')).evaluate().isEmpty; i++) {
        await settle(t, frames: 2);
      }
      await tap(t, 'hand-over-delete');
      final body = find.descendant(of: find.byKey(const Key('remove-sheet')), matching: find.textContaining('leave'));
      expect(t.widget<Text>(body.first).data, contains('One of them was not in the ring you sent.'));
    });

    testWidgets('B3, forced: a title autosaved while the recording\'s file is being deleted keeps the words', (t) async {
      final h = homeFolder(t);
      final b = await t.runAsync(() async {
        final b = await _pendingDraft(h, 'kept-race', status: WordsStatus.later);
        b.draft = false;
        await h.store.update(b);
        return b;
      });
      final o = _GatedDelete(b!.audio);
      await IOOverrides.runWithIOOverrides(() async {
        final words = HeldTranscriber();
        await pumpHome(t, h, transcriber: words);
        await tap(t, 'read');
        await tap(t, 'read-edit');
        await t.enterText(_field('review-title'), 'A title typed meanwhile');
        words.release('The words, written.');
        for (var i = 0; i < 100 && !o.waiting; i++) {
          await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
          await t.pump();
        }
        expect(o.waiting, isTrue, reason: 'the words are saved and the file\'s deletion is held');
        // the title's autosave, now
        await t.pump(const Duration(milliseconds: 500));
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
        await t.pump();
        o.gate.complete();
        await settle(t);
        final row = (await t.runAsync(() => h.store.get(b.id)))!;
        expect((row.title, row.rawText, row.audio), ('A title typed meanwhile', 'The words, written.', ''));
      }, o);
    });

    test('B-d: removing someone removes only what was counted; anything put on their ring since stays, on the person\'s own', () async {
      final dir = Directory.systemTemp.createTempSync('remove_only');
      addTearDown(() => dir.deleteSync(recursive: true));
      final h = Home(dir, SqliteBlessingStore.open(p.join(dir.path, 'blessings.sqlite'), audioDir: p.join(dir.path, 'audio')));
      Directory(h.audioDir).createSync();
      await h.store.addPerson(Person(id: 'emma', name: 'Emma', created: DateTime.utc(2026, 11, 1)));
      final counted = await _pendingDraft(h, 'counted', personId: 'emma');
      final later = await _pendingDraft(h, 'moved-since', personId: 'emma');
      await h.store.removePerson('emma', only: {counted.id});
      expect(await h.store.get(counted.id), isNull);
      final kept = (await h.store.get(later.id))!;
      expect(kept.personId, '', reason: 'kept, on the person\'s own ring');
      expect(File(p.join(h.audioDir, later.audio)).existsSync(), isTrue);
      expect(await h.store.people(), isEmpty);
      await h.store.close();
    });

    test('B-d, during the removal: one put on their ring meanwhile stays; never a blessing kept without its recording\'s note', () async {
      final dir = Directory.systemTemp.createTempSync('remove_race');
      addTearDown(() => dir.deleteSync(recursive: true));
      final h = Home(dir, SqliteBlessingStore.open(p.join(dir.path, 'blessings.sqlite'), audioDir: p.join(dir.path, 'audio')));
      Directory(h.audioDir).createSync();
      await h.store.addPerson(Person(id: 'emma', name: 'Emma', created: DateTime.utc(2026, 11, 1)));
      final counted = await _pendingDraft(h, 'counted-a', personId: 'emma');
      // one whose recording is still in parts, waiting to be joined at the next launch by its note
      final inParts = await _pendingDraft(h, 'counted-b', personId: 'emma');
      File(p.join(h.audioDir, inParts.audio)).deleteSync();
      inParts.audio = '';
      await h.store.update(inParts);
      File(p.join(h.audioDir, '${inParts.id}.part1.aac')).writeAsBytesSync(const [7, 7, 7]);
      File(p.join(h.audioDir, '${inParts.id}.recording.json')).writeAsStringSync('{}');
      final arriving = await _pendingDraft(h, 'arrives', personId: '');
      // the removal begins; then, before it is awaited, one is put on their ring and one taken off it
      final removal = h.store.removePerson('emma', only: {counted.id, inParts.id});
      arriving.personId = 'emma';
      await h.store.update(arriving);
      inParts.personId = '';
      try {
        await h.store.update(inParts);
      } on StateError {
        // removed already, as it was theirs when the removal wrote
      }
      await removal;
      expect(await h.store.get(counted.id), isNull);
      expect(await h.store.get(arriving.id), isNotNull, reason: 'never counted: never removed');
      expect(File(p.join(h.audioDir, arriving.audio)).existsSync(), isTrue);
      final kept = await h.store.get(inParts.id) != null;
      final note = File(p.join(h.audioDir, '${inParts.id}.recording.json')).existsSync();
      expect(note, kept, reason: 'a blessing kept keeps the note its parts are joined by; one removed leaves none');
      expect(File(p.join(h.audioDir, '${inParts.id}.part1.aac')).existsSync(), kept);
      await h.store.close();
    });

    testWidgets('5: Done on a blessing removed meanwhile goes home, never to a page for it', (t) async {
      final h = homeFolder(t);
      final b = await t.runAsync(() async {
        final b = await _pendingDraft(h, 'removed-meanwhile', status: WordsStatus.written);
        b.rawText = 'Words already here.';
        await h.store.update(b);
        return b;
      });
      await pumpHome(t, h);
      await tap(t, 'to-review');
      await t.runAsync(() => h.store.delete(b!.id));
      await tap(t, 'review-done');
      // its recording went with it, so Done may not ask
      if (t.getRect(find.byKey(const Key('finish-sheet'))).top < 874) await tap(t, 'finish-confirm');
      expect(_stage(t, 'home'), isTrue);
      expect(_stage(t, 'read'), isFalse);
      expect(find.byKey(const Key('read')), findsNothing, reason: 'nothing left to read');
    });

    testWidgets('7-1: Replace mine on a recording kept for its words: the words that arrive later never erase it', (t) async {
      final h = homeFolder(t);
      final words = HeldTranscriber();
      final mine = await t.runAsync(() async {
        final b = await _pendingDraft(h, 'replace-kept', status: WordsStatus.later);
        b.draft = false;
        await h.store.update(b);
        return b;
      });
      final theirs = Blessing(
        id: mine!.id,
        title: 'Their copy',
        from: 'Dad',
        utc: mine.utc,
        utcOffset: Duration.zero,
        place: samplePlace,
        rawText: 'Their words.',
        firstText: 'Their words.',
        language: 'en',
        draft: false,
      );
      await pumpHome(t, h, transcriber: words, share: _Share([IncomingFile(bytes: BlessingRecord.of(theirs).toFileBytes())]));
      expect(words.waiting, isNotEmpty, reason: 'its recording is being written');
      await tap(t, 'receive-replace');
      words.release('Words from my own recording.');
      await settle(t);
      final row = (await t.runAsync(() => h.store.get(mine.id)))!;
      expect(row.rawText, 'Their words.');
      expect(File(p.join(h.audioDir, mine.audio)).existsSync(), isTrue, reason: 'the recording is all there is of what my phone heard');
      expect(row.audio, mine.audio);
    });

    testWidgets('8-1: Replace mine, then Finish again while my recording is still being written: it is never erased under the received words', (t) async {
      final h = homeFolder(t);
      final words = HeldTranscriber();
      final mine = await t.runAsync(() async {
        final b = await _pendingDraft(h, 'replace-refinish', status: WordsStatus.later);
        b.draft = false;
        await h.store.update(b);
        return b;
      });
      final theirs = Blessing(
        id: mine!.id,
        title: 'Their copy',
        from: 'Dad',
        utc: mine.utc,
        utcOffset: Duration.zero,
        place: samplePlace,
        rawText: 'Their words.',
        firstText: 'Their words.',
        language: 'en',
        draft: false,
      );
      await pumpHome(t, h, transcriber: words, share: _Share([IncomingFile(bytes: BlessingRecord.of(theirs).toFileBytes())]));
      await tap(t, 'receive-replace');
      await tap(t, 'read-edit');
      await tap(t, 'review-done');
      await tap(t, 'finish-confirm');
      words.release('Words from my own recording.');
      await settle(t);
      final row = (await t.runAsync(() => h.store.get(mine.id)))!;
      expect(row.rawText, 'Their words.');
      expect(File(p.join(h.audioDir, mine.audio)).existsSync(), isTrue, reason: 'my phone\'s words were saved nowhere: the recording stays');
      expect(row.audio, mine.audio);
    });

    testWidgets('8-2: a finished recording with no words keeps being tried, launch after launch, until words come', (t) async {
      final h = homeFolder(t);
      final b = await t.runAsync(() async {
        final b = await _pendingDraft(h, 'keeps-trying', status: WordsStatus.later);
        b.draft = false;
        await h.store.update(b);
        return b;
      });
      final failing = _FailingWords();
      await pumpHome(t, h, transcriber: failing);
      expect(failing.asked, 1);
      expect((await t.runAsync(() => h.store.get(b!.id)))!.wordsStatus, WordsStatus.later);
      await t.pumpWidget(const SizedBox());
      final words = HeldTranscriber();
      await pumpHome(t, h, transcriber: words);
      expect(words.asked, [p.join(h.audioDir, b!.audio)], reason: 'tried again at the next launch');
      words.release('At last.');
      await settle(t);
      final row = (await t.runAsync(() => h.store.get(b.id)))!;
      expect((row.rawText, row.audio), ('At last.', ''));
    });

    testWidgets('S-1: Done with nothing in the box keeps the recording, and says so', (t) async {
      final h = homeFolder(t);
      final b = await t.runAsync(() => _pendingDraft(h, 'no-words', status: WordsStatus.written));
      await pumpHome(t, h);
      await tap(t, 'to-review');
      await tap(t, 'review-done');
      expect(find.text(Strings.finishBodyLater), findsOneWidget);
      expect(find.text(Strings.finishBody), findsNothing);
      await tap(t, 'finish-confirm');
      expect(File(p.join(h.audioDir, b!.audio)).existsSync(), isTrue);
    });

    testWidgets('SPEECH: the writing failed after Amen: Done keeps the recording, and the next launch tries again', (t) async {
      final h = homeFolder(t);
      final b = await t.runAsync(() => _pendingDraft(h, 'speech-failed'));
      final file = File(p.join(h.audioDir, b!.audio));
      await pumpHome(t, h, transcriber: _FailingWords());
      expect((await t.runAsync(() => h.store.get(b.id)))!.wordsStatus, WordsStatus.failed, reason: 'the phone\'s speech gave an error');
      await tap(t, 'to-review');
      await tap(t, 'review-done');
      await tap(t, 'finish-confirm');
      final row = (await t.runAsync(() => h.store.get(b.id)))!;
      expect(row.draft, isFalse);
      expect(row.audio, b.audio, reason: 'no words: the recording is all there is of it');
      expect(file.existsSync(), isTrue);
      await t.pumpWidget(const SizedBox());
      final words = HeldTranscriber();
      await pumpHome(t, h, transcriber: words);
      expect(words.asked, [file.path], reason: 'given to the phone again');
      words.release('The words at last.');
      await settle(t);
      final done = (await t.runAsync(() => h.store.get(b.id)))!;
      expect((done.rawText, done.audio), ('The words at last.', ''));
      expect(file.existsSync(), isFalse, reason: 'erased once the blessing has words');
    });

    testWidgets('SPEECH: a draft whose writing failed is tried again at launch', (t) async {
      final h = homeFolder(t);
      final b = await t.runAsync(() => _pendingDraft(h, 'failed-draft', status: WordsStatus.failed));
      final words = HeldTranscriber();
      await pumpHome(t, h, transcriber: words);
      expect(words.asked, [p.join(h.audioDir, b!.audio)]);
      words.release('Written this time.');
      await settle(t);
      final row = (await t.runAsync(() => h.store.get(b.id)))!;
      expect((row.rawText, row.wordsStatus, row.draft), ('Written this time.', WordsStatus.written, true));
    });

    testWidgets('S-2: a Finish the store refuses leaves the blessing a draft in memory too: not shared', (t) async {
      final h = homeFolder(t);
      final b = await t.runAsync(() async {
        final b = await _pendingDraft(h, 'refused', status: WordsStatus.written);
        b.rawText = 'Words already here.';
        await h.store.update(b);
        final db = sql.sqlite3.open(h.dbPath);
        db.execute("CREATE TRIGGER no_finish BEFORE UPDATE OF draft ON blessings WHEN NEW.draft = 0 BEGIN SELECT RAISE(ABORT, 'full'); END");
        db.close();
        return b;
      });
      await pumpHome(t, h, share: _Share());
      await tap(t, 'to-review');
      await tap(t, 'review-done');
      await tap(t, 'finish-confirm');
      expect(t.takeException(), isNull);
      expect((await t.runAsync(() => h.store.get(b!.id)))!.draft, isTrue);
      expect(_stage(t, 'review'), isTrue, reason: 'not finished: the page stays, to try again');
      expect(_stage(t, 'read'), isFalse);
    });

    testWidgets('S-3: Replace mine never puts back a recording let go while the question was up', (t) async {
      final h = homeFolder(t);
      final words = HeldTranscriber();
      final mine = await t.runAsync(() async {
        final b = await _pendingDraft(h, 'replace-me', status: WordsStatus.later);
        b.draft = false;
        await h.store.update(b);
        return b;
      });
      final theirs = Blessing(
        id: mine!.id,
        title: 'Their copy',
        from: 'Dad',
        utc: mine.utc,
        utcOffset: Duration.zero,
        place: samplePlace,
        rawText: 'Their words.',
        firstText: 'Their words.',
        language: 'en',
        draft: false,
      );
      final share = _Share([IncomingFile(bytes: BlessingRecord.of(theirs).toFileBytes())]);
      await pumpHome(t, h, transcriber: words, share: share);
      expect(find.byKey(const Key('receive-replace')), findsOneWidget);
      words.release('Words from my recording.');
      await settle(t);
      expect((await t.runAsync(() => h.store.get(mine.id)))!.audio, '', reason: 'let go with its words');
      await tap(t, 'receive-replace');
      final row = (await t.runAsync(() => h.store.get(mine.id)))!;
      expect(row.audio, '', reason: 'never the name of a file that is gone');
      expect(row.rawText, 'Their words.');
    });
  });

  testWidgets('SHARE-5: a link fetched slowly never takes the recording\'s controls away', (t) async {
    final h = homeFolder(t);
    final service = _HeldService();
    final links = Links(store: h.store, crypto: NodeLinkCrypto(), secrets: MemorySecrets(), service: service);
    final mine = sampleBlessings().firstWhere((b) => b.id == 'surgery')..draft = false;
    final url = await t.runAsync(() async {
      await h.store.create(mine);
      return ((await links.make(mine)) as Made).url;
    });
    final share = _Share();
    final mic = _Mic();
    await pumpHome(t, h, share: share, links: links, recorder: mic);
    // the link arrives on the sky; its fetch is held
    share.incoming!(IncomingFile(link: url!));
    await settle(t);
    expect(service.reads, hasLength(1));
    await tap(t, 'new');
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 1000)));
    await settle(t);
    await tap(t, 'begin');
    expect(mic.started, 1, reason: 'the microphone is on');
    final lines = <String>[];
    final was = debugPrint;
    debugPrint = (String? m, {int? wrapWidth}) => lines.add(m ?? '');
    try {
      service.reads.single.complete();
      // until the link is opened (its copy unlocked), however long that takes here
      for (var i = 0; i < 200 && !lines.any((l) => l.startsWith('receive: link')); i++) {
        await settle(t, frames: 2);
      }
      await settle(t);
    } finally {
      debugPrint = was;
    }
    expect(lines.any((l) => l.startsWith('receive: link ArrivalSame')), isTrue, reason: 'the fetch resolved');
    expect(_stage(t, 'record'), isTrue, reason: 'the recording\'s controls stay');
    expect(_stage(t, 'read'), isFalse, reason: 'no reading page over a recording');
    expect(mic.cancelled, 0, reason: 'the recording goes on');
  });

  testWidgets('SHARE-6: a failed import prints nothing of the blessing', (t) async {
    final h = homeFolder(t);
    final b = sampleBlessings().firstWhere((b) => b.id == 'surgery')..draft = false;
    final share = _Share([IncomingFile(bytes: BlessingRecord.of(b).toFileBytes())]);
    await pumpHome(t, h, share: share);
    expect(find.byKey(const Key('receive-keep')), findsOneWidget, reason: 'a new one, offered to keep');
    // the same blessing reaches the store another way before Keep
    await t.runAsync(() => h.store.create(b));
    final lines = await _printed(() => tap(t, 'receive-keep'));
    final all = lines.join('\n');
    expect(all, contains('receive'), reason: 'the failure is still logged');
    for (final secret in [b.title, b.from, b.rawText.substring(0, 20)]) {
      expect(all, isNot(contains(secret)), reason: 'logged: $secret');
    }
  });
}
