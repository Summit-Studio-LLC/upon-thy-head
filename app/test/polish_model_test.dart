import 'package:flutter_test/flutter_test.dart';
import 'package:upon_thy_head/data/blessing.dart';
import 'package:upon_thy_head/polish/change.dart';
import 'package:upon_thy_head/polish/model.dart';
import 'package:upon_thy_head/polish/model_check.dart';
import 'package:upon_thy_head/polish/polish.dart';
import 'package:upon_thy_head/sky/astro.dart';

/// A stand-in for the phone's model: answers each piece with [answer].
class FakeModel implements PhoneModel {
  FakeModel(this.answer, {this.isReady = true, this.delay = Duration.zero});
  final String? Function(String text) answer;
  final bool isReady;
  final Duration delay;
  final asked = <String>[];
  final cancelled = <String>[];
  String? lastInstructions;

  @override
  Future<bool> ready(String language) async => isReady;

  @override
  Future<String?> polish(String text, {required String language, required String instructions, required String id}) async {
    asked.add(text);
    lastInstructions = instructions;
    if (delay > Duration.zero) await Future<void>.delayed(delay);
    return answer(text);
  }

  @override
  Future<void> cancel(String id) async => cancelled.add(id);
}

List<Change> check(String spoken, String answer, {String lang = 'en', Set<String> names = const {}}) => ModelCheck.changes(spoken, answer, language: lang, names: names);

String applied(String spoken, List<Change> cs) => applyChanges(spoken, cs);

/// The result differs from [spoken] only in the allowed ways: the same number of words, each the
/// same apart from capitals, or one word for one word that the check allows; never a scripture
/// word or a number changed.
void expectOnlyAllowed(String spoken, String result, {String lang = 'en'}) {
  final a = wordsOf(spoken), b = wordsOf(result);
  expect(b.length, a.length, reason: 'words added or left out: "$result"');
  for (var i = 0; i < a.length; i++) {
    if (a[i] == b[i]) continue;
    expect(ModelCheck.isScripture(a[i], lang), isFalse, reason: 'scripture word "${a[i]}" changed');
    expect(ModelCheck.isNumber(a[i]) || ModelCheck.isNumber(b[i]), isFalse, reason: 'a number changed');
  }
  final changedWords = [
    for (var i = 0; i < a.length; i++)
      if (a[i] != b[i]) i,
  ];
  expect(changedWords.length, lessThanOrEqualTo((a.length * .2).ceil()));
}

void main() {
  const spoken =
      'brother james i lay my hands upon thy head and bless thee with peace '
      'the lord knows there needs and he will comfort thee in the days ahead';

  group('the check keeps', () {
    test('punctuation and capitals only', () {
      const answer =
          'Brother James, I lay my hands upon thy head and bless thee with peace. '
          'The Lord knows there needs, and He will comfort thee in the days ahead.';
      final cs = check(spoken, answer, names: {'James'});
      expect(cs, isNotEmpty);
      expect(cs.every((c) => c.kind == ChangeKind.punctuation), isTrue);
      expect(cs.every((c) => c.size == ChangeSize.light), isTrue);
      final r = applied(spoken, cs);
      expect(r, answer);
      expectOnlyAllowed(spoken, r);
    });

    test('a paragraph break, made a blank line', () {
      const s = 'I bless you with peace. And I bless you with strength.';
      final cs = check(s, 'I bless you with peace.\nAnd I bless you with strength.');
      expect(cs, hasLength(1));
      expect(cs.single.now, 'peace.\n\nAnd');
      expect(cs.single.size, ChangeSize.light);
      expect(applied(s, cs), 'I bless you with peace.\n\nAnd I bless you with strength.');
    });

    test('"there" for "their": one word, the next size up', () {
      final cs = check(spoken, spoken.replaceFirst('there needs', 'their needs'));
      expect(cs, hasLength(1));
      expect(cs.single.was, 'there');
      expect(cs.single.now, 'their');
      expect(cs.single.kind, ChangeKind.grammar);
      expect(cs.single.size, ChangeSize.moderate);
    });

    test('a name spelled as the details spell it', () {
      const s = 'Sister Katherine, I bless you.';
      final cs = check(s, 'Sister Kathryn, I bless you.', names: {'Kathryn'});
      expect(cs.single.now, 'Kathryn');
      expect(check(s, 'Sister Margaret, I bless you.', names: {'Kathryn'}), isEmpty);
      expect(check(s, 'Sister Kathryn, I bless you.'), isEmpty, reason: 'no such name in the details');
    });

    test('Spanish: accents and opening marks', () {
      const s = 'hermana ana te bendigo con paz como esta tu corazon hoy';
      const answer = 'Hermana Ana, te bendigo con paz. ¿Cómo está tu corazón hoy?';
      final cs = check(s, answer, lang: 'es', names: {'Ana'});
      final r = applied(s, cs);
      expect(r, answer);
      expectOnlyAllowed(s, r.replaceAll('ó', 'o').replaceAll('á', 'a'), lang: 'es');
    });

    test('Spanish: vosotros forms come through', () {
      const s = 'os bendigo para que seais fuertes y vosotros tendreis paz';
      final cs = check(s, 'Os bendigo para que seáis fuertes, y vosotros tendréis paz.', lang: 'es');
      expect(applied(s, cs), 'Os bendigo para que seáis fuertes, y vosotros tendréis paz.');
      // but never made modern
      final modern = check(s, 'Los bendigo para que sean fuertes, y ustedes tendrán paz.', lang: 'es');
      final r = applied(s, modern);
      expect(r, isNot(contains('ustedes')));
      expect(r, isNot(contains('sean')));
      expect(r, isNot(contains('tendrán')));
    });

    test('an introduction line and a note are taken off', () {
      const s = 'I bless you with peace and I bless you with strength';
      final cs = check(s, 'Here is the corrected text:\n\nI bless you with peace, and I bless you with strength.\n\nNote: I added punctuation.');
      expect(applied(s, cs), 'I bless you with peace, and I bless you with strength.');
      final quoted = check(s, 'Sure! Here is the text: "I bless you with peace, and I bless you with strength."');
      expect(applied(s, quoted), 'I bless you with peace, and I bless you with strength.');
    });
  });

  group('the check drops', () {
    test('"thee" made "you"', () {
      final cs = check(spoken, spoken.replaceFirst('bless thee', 'bless you'));
      expect(cs, isEmpty);
      final archaic = check('I bless you with peace', 'I bless thee with peace');
      expect(archaic, isEmpty);
    });

    test('every scripture word, though the rest is kept', () {
      const s = 'thou art blessed and thou shalt have peace unto the end';
      final cs = check(s, 'You are blessed, and you will have peace until the end.');
      final r = applied(s, cs);
      expect(wordsOf(r), wordsOf(s));
    });

    test('a sentence reworded', () {
      const s = 'I bless you that you will feel the comfort of the spirit each day.';
      final cs = check(s, 'I bless you to feel comforted by the Spirit every single day.');
      final r = applied(s, cs);
      expectOnlyAllowed(s, r);
      expect(wordsOf(r), wordsOf(s).map((w) => w).toList());
    });

    test('a sentence added at the end', () {
      const s = 'I bless you with peace and with strength';
      final cs = check(s, 'I bless you with peace and with strength. May God be with you always.');
      final r = applied(s, cs);
      expect(wordsOf(r), wordsOf(s));
      expectOnlyAllowed(s, r);
    });

    test('words left out', () {
      const s = 'I bless you that you may that you may know the Lord loves you';
      final cs = check(s, 'I bless you that you may know the Lord loves you.');
      final r = applied(s, cs);
      expect(wordsOf(r), wordsOf(s));
    });

    test('words moved', () {
      const s = 'with peace and strength I bless you';
      final r = applied(s, check(s, 'I bless you with peace and strength.'));
      expect(wordsOf(r), wordsOf(s));
    });

    test('two spoken words swapped with each other', () {
      // "light" and "sight" are one letter apart, so each looks like a mishearing
      // on its own. Swapping them is reordering, and neither change may be kept.
      const s = 'I bless you with light and sight in the years ahead.';
      final r = applied(s, check(s, 'I bless you with sight and light in the years ahead.'));
      expect(r, s);
    });

    test('a rotation within one homophone group is refused', () {
      const s = 'You will write with your right hand during the rite and remember this day.';
      const m = 'You will right with your rite hand during the write and remember this day.';
      expect(applied(s, check(s, m)), s);
    });

    test('two homophone mends in one piece both pass', () {
      const s = 'I know your going to find you\'re path in the years ahead.';
      expect(applied(s, check(s, 'I know you\'re going to find your path in the years ahead.')),
          'I know you\'re going to find your path in the years ahead.');
      const t = 'that their will be peace in there home';
      expect(applied(t, check(t, 'that there will be peace in their home')), 'that there will be peace in their home');
    });

    // A mend to a word the same answer replaces elsewhere looks exactly like a move (next test), so
    // it is refused even when that other change is refused: the words stay as spoken (rule 3).
    test('a mend to a word the answer replaces elsewhere is refused', () {
      const s = 'The Lord will heel you, and heal will come to your home.';
      final r = applied(s, check(s, 'The Lord will heal you, and help will come to your home.'));
      expect(r, s);
    });

    test('a rotation through a word that sounds the same is refused', () {
      const s = 'I bless you with light in your home and right in your work and rite in your heart.';
      final r = applied(s, check(s, 'I bless you with right in your home and rite in your work and light in your heart.'));
      expect(r, s);
    });

    test('a rotation of words is refused, even when only one of its changes would pass alone', () {
      const s = 'I bless you with light in your home and sight in your work and comfort in your heart.';
      final r = applied(s, check(s, 'I bless you with sight in your home and comfort in your work and light in your heart.'));
      expect(r, s);
    });

    test('numbers in the plural and Spanish hundreds are numbers', () {
      for (final (s, m) in [
        ('When you reach your forties you will know.', 'When you reach your fifties you will know.'),
        ('In your sixties you will serve.', 'In your fifties you will serve.'),
        ('Durante seiscientos días.', 'Durante setecientos días.'),
      ]) {
        expect(applied(s, check(s, m, lang: s.startsWith('Durante') ? 'es' : 'en')), s, reason: m);
      }
    });

    test('a word moved from where it was left out is refused', () {
      const s = 'I bless you with peace, light, joy, sight and comfort in the years ahead.';
      final r = applied(s, check(s, 'I bless you with light, peace, sight, joy and comfort in the years ahead.'));
      expect(r, isNot(contains('sight, joy, sight')));
      expectOnlyAllowed(s, r);
    });

    test('more number forms are numbers, and punctuation inside a number stays', () {
      for (final (s, m, lang) in [
        ('You will learn three fifteenths of it this year.', 'You will learn three sixteenths of it this year.', 'en'),
        ('Recibirás un doceavo de la herencia este año.', 'Recibirás un onceavo de la herencia este año.', 'es'),
        ('Your house stands at ١٢٣ on the long road home.', 'Your house stands at ١٢٤ on the long road home.', 'en'),
        ('Chapter II tells of your faith in the years ahead.', 'Chapter III tells of your faith in the years ahead.', 'en'),
        ('Your strength will grow 3.5 percent each year ahead.', 'Your strength will grow 3–5 percent each year ahead.', 'en'),
        ('The cold will be -5 degrees this winter ahead.', 'The cold will be 5 degrees this winter ahead.', 'en'),
        ('The cold will be -.5 degrees this winter ahead.', 'The cold will be .5 degrees this winter ahead.', 'en'),
        ('Celebrarás tu sesentésimo cumpleaños con tu familia.', 'Celebrarás tu setentésimo cumpleaños con tu familia.', 'es'),
      ]) {
        expect(applied(s, check(s, m, lang: lang)), s, reason: m);
      }
    });

    test('a sign separated from its number by a space stays', () {
      const s = 'The cold will be - 5 degrees this winter ahead.';
      const m = 'The cold will be 5 degrees this winter ahead.';
      expect(applied(s, check(s, m)), s);
    });

    test('a percent symbol after a number stays', () {
      const s = 'Your savings will grow 5% each year ahead.';
      const m = 'Your savings will grow 5 each year ahead.';
      expect(applied(s, check(s, m)), s);
    });

    test('a dollar symbol before a number stays', () {
      const s = r'Your savings will grow $5 each year ahead.';
      const m = 'Your savings will grow 5 each year ahead.';
      expect(applied(s, check(s, m)), s);
    });

    test('a dash used as a minus is neither dropped nor added', () {
      for (final (s, m) in [
        ('The cold will be –5 degrees this winter ahead.', 'The cold will be 5 degrees this winter ahead.'),
        ('The cold will be – 5 degrees this winter ahead.', 'The cold will be 5 degrees this winter ahead.'),
        ('The cold will be 5 degrees this winter ahead.', 'The cold will be –5 degrees this winter ahead.'),
        ('The cold will be 5 degrees this winter ahead.', 'The cold will be —5 degrees this winter ahead.'),
      ]) {
        expect(applied(s, check(s, m)), s, reason: m);
      }
    });

    test('a joined Spanish ordinal stays', () {
      const s = 'Celebrarás tu vigesimoprimer cumpleaños con tu familia.';
      const m = 'Celebrarás tu trigesimoprimer cumpleaños con tu familia.';
      expect(applied(s, check(s, m, lang: 'es')), s);
    });

    test('a joined Spanish ordinal starting with décimo stays', () {
      const s = 'Celebrarás tu decimotercera fiesta con tu familia.';
      const m = 'Celebrarás tu decimotercero fiesta con tu familia.';
      expect(applied(s, check(s, m, lang: 'es')), s);
    });

    test('a joined Spanish ordinal on octavo or nono stays', () {
      for (final (s, m) in [
        ('Celebrarás tu vigesimoctavo cumpleaños con tu familia.', 'Celebrarás tu trigesimoctavo cumpleaños con tu familia.'),
        ('Celebrarás tu decimoctava fiesta con tu familia.', 'Celebrarás tu decimoctavo fiesta con tu familia.'),
        ('Celebrarás tu vigesimonono cumpleaños con tu familia.', 'Celebrarás tu trigesimonono cumpleaños con tu familia.'),
      ]) {
        expect(applied(s, check(s, m, lang: 'es')), s, reason: m);
      }
    });

    test('a Spanish ordinal written as two words stays', () {
      const s = 'Celebrarás tu vigésimo primero con tu familia.';
      const m = 'Celebrarás tu trigésimo primero con tu familia.';
      expect(applied(s, check(s, m, lang: 'es')), s);
    });

    test('a shortened Spanish ordinal in two words stays', () {
      const s = 'Celebrarás tu vigésimo primer cumpleaños con tu familia.';
      const m = 'Celebrarás tu vigésimo primor cumpleaños con tu familia.';
      expect(applied(s, check(s, m, lang: 'es')), s);
    });

    test('a hyphenated English ordinal stays', () {
      const s = 'You will celebrate your twenty-first birthday with your family.';
      const m = 'You will celebrate your thirty-first birthday with your family.';
      expect(applied(s, check(s, m)), s);
    });

    test('neighbouring spelling-distance mends stay as spoken', () {
      const s = 'I bless you to find a safe harbor in the years ahead.';
      const m = 'I bless you to find a sane barber in the years ahead.';
      expect(applied(s, check(s, m)), s);
    });

    // Two neighbouring words changed are a phrase even when the new words are names from the details:
    // a blessing's own words can sit one letter from a name ("real peace", Neal Pearce). A full name
    // misheard in both words stays as spoken; one misheard word of it is still mended.
    test('a minus before a bracket with a space inside stays', () {
      for (final (s, m) in [
        ('The cold will be –( 5) degrees this winter ahead.', 'The cold will be ( 5) degrees this winter ahead.'),
        ('The cold will be ( 5) degrees this winter ahead.', 'The cold will be –( 5) degrees this winter ahead.'),
      ]) {
        expect(applied(s, check(s, m)), s, reason: m);
      }
    });

    test('names from the details are no cover for changing neighbouring words', () {
      const s = 'I bless you to find real peace in the years ahead.';
      expect(applied(s, check(s, 'I bless you to find Neal Pearce in the years ahead.', names: {'Neal', 'Pearce'})), s);
      const t = 'I bless you to take great hops on the path ahead of you.';
      expect(applied(t, check(t, 'I bless you to take Grace Hope on the path ahead of you.', names: {'Grace', 'Hope'})), t);
      const u = 'I bless you to find a safe harbor in the years ahead.';
      expect(applied(u, check(u, 'I bless you to find a sane Barber in the years ahead.', names: {'Barber'})), u);
      const v = 'I lay my hands upon your head anna Gonzalez and bless you with peace.';
      expect(applied(v, check(v, 'I lay my hands upon your head, Ana Gonzalez, and bless you with peace.', names: {'Ana', 'Gonzalez'})), contains('Ana Gonzalez'));
    });

    test('a minus before a bracketed number, and "nono", stay', () {
      const s = 'The cold will be –(5) degrees this winter ahead.';
      expect(applied(s, check(s, 'The cold will be (5) degrees this winter ahead.')), s);
      const t = 'Celebrarás tu nono aniversario con tu familia.';
      expect(applied(t, check(t, 'Celebrarás tu mono aniversario con tu familia.', lang: 'es')), t);
    });

    test('a homophone passes beside a refused spelling-distance mend', () {
      const s = 'You will find a sage peace of advice in the years ahead.';
      const m = 'You will find a safe piece of advice in the years ahead.';
      expect(applied(s, check(s, m)), 'You will find a sage piece of advice in the years ahead.');
    });

    test('a phrase for a phrase', () {
      const s = 'and I say these things in the name of Jesus Christ amen';
      final r = applied(s, check(s, 'And I say these words in the holy name of Jesus Christ. Amen.'));
      expectOnlyAllowed(s, r);
      expect(r, isNot(contains('holy')));
    });

    test('a number changed', () {
      const s = 'you will serve for two years in a far land';
      expect(check(s, 'You will serve for three years in a far land.').where((c) => c.now.contains('three')), isEmpty);
      expect(check('you are 12 years old', 'You are 13 years old.').where((c) => c.now.contains('13')), isEmpty);
      expect(check('I bless you to go to the temple', 'I bless you to go two the temple.').where((c) => c.now.contains('two')), isEmpty);
    });

    test('an ordinal past tenth', () {
      // "fifteenth" and "sixteenth" are close in spelling. The number guard used
      // to stop at "tenth", so this passed as a one-word mend.
      const s = 'On your fifteenth birthday you will know.';
      final r = applied(s, check(s, 'On your sixteenth birthday you will know.'));
      expect(r, s);
    });

    test('a name changed that the details do not hold', () {
      const s = 'I bless you as Sarah prayed for you';
      final r = applied(s, check(s, 'I bless you, as Sara prayed for you.'));
      expect(r, contains('Sarah'));
    });

    test('a word far from the one heard', () {
      const s = 'I bless you with love';
      expect(applied(s, check(s, 'I bless you with joy.')), contains('love'));
    });

    test('the whole text rewritten: the piece is dropped', () {
      const s = 'I bless you that you will be strong and have peace in your home';
      final cs = check(s, 'May you find strength, and may your household be filled with tranquility.');
      expect(cs, isEmpty);
    });

    test('an empty answer', () {
      expect(check(spoken, ''), isEmpty);
      expect(check(spoken, '   \n'), isEmpty);
    });

    test('markup, emoji and the like in the gaps', () {
      const s = 'I bless you with peace';
      final r = applied(s, check(s, '**I bless you** with peace 🙏'));
      expect(r, s);
    });

    test('two words run together', () {
      const s = 'every day of your life';
      expect(applied(s, check(s, 'everyday of your life')), s);
    });

    test('a paragraph already in the spoken words is never joined', () {
      const s = 'I bless you with peace.\n\nI bless you with strength.';
      expect(check(s, 'I bless you with peace. I bless you with strength.'), isEmpty);
    });

    test('a capital taken from a name or "I"', () {
      const s = 'and the Lord knows I love you';
      final r = applied(s, check(s, 'and the lord knows i love you.'));
      expect(r, contains('Lord'));
      expect(r, contains(' I '));
    });
  });

  test('after every kept change, only allowed differences remain (a mixed answer)', () {
    const s =
        'brother tom thou art called to serve and i bless thee that there family will know peace '
        'for for many years and you will be strong in the lord';
    const answer =
        'Here is the corrected text:\nBrother Tom, you are called to serve, and I bless you that their family will know great peace '
        'for many years. And you will be very strong in the Lord.';
    final cs = check(s, answer, names: {'Tom'});
    final r = applied(s, cs);
    expectOnlyAllowed(s, r);
    expect(r, contains('thou art'));
    expect(r, contains('bless thee'));
    expect(r, contains('their family'));
    expect(r, isNot(contains('great')));
    expect(r, isNot(contains('very')));
    expect(r, contains('for for'), reason: 'the model may not leave words out; that is the rules\' job');
  });

  group('pieces and stitching', () {
    test('a long blessing is cut at sentence ends, every piece within the limit', () {
      final s = List.generate(60, (i) => 'I bless you with blessing number word $i and peace in your home').join('. ');
      final ps = ModelSource.pieces(s, max: 300);
      expect(ps.length, greaterThan(5));
      for (final p in ps) {
        expect(p.text.length, lessThanOrEqualTo(300));
        expect(s.substring(p.start, p.start + p.text.length), p.text);
      }
      // nothing lost but the spaces between pieces
      expect(ps.map((p) => p.text).join(' '), s);
      expect(ps.take(ps.length - 1).every((p) => p.text.endsWith('.')), isTrue);
    });

    test('with no sentence ends, cut after a pause, then between words', () {
      final s = List.generate(80, (i) => 'and peace').join(', ');
      final ps = ModelSource.pieces(s, max: 200);
      for (final p in ps) {
        expect(p.text.length, lessThanOrEqualTo(200));
        if (p != ps.last) expect(p.text.endsWith(','), isTrue);
      }
      final bare = List.generate(80, (i) => 'peace').join(' ');
      final bp = ModelSource.pieces(bare, max: 100);
      expect(bp.map((p) => p.text).join(' '), bare);
    });

    // Words either side of a cut between pieces are neighbours too, though each piece is checked
    // alone: "real | peace" must not become Neal Pearce across the cut.
    test('neighbouring words across a cut between pieces are not both changed', () async {
      final s = '${'and ' * 298}real peace in the years ahead';
      final ps = ModelSource.pieces(s);
      expect(ps.length, 2);
      expect(ps[0].text, endsWith(' real'));
      expect(ps[1].text, startsWith('peace '));
      final both = FakeModel((t) => t.endsWith(' real') ? t.replaceFirst(RegExp(r'real$'), 'Neal') : t.replaceFirst(RegExp(r'^peace'), 'Pearce'));
      expect(applyChanges(s, await ModelSource(both).find(s, 'en', names: {'Neal', 'Pearce'})), s);
      // one of them alone is still mended
      final one = FakeModel((t) => t.replaceFirst(RegExp(r'^peace'), 'Pearce'));
      expect(applyChanges(s, await ModelSource(one).find(s, 'en', names: {'Pearce'})), contains('real Pearce'));
    });

    test('a cut between pieces at punctuation is still a cut between neighbours', () async {
      final s = '${'and ' * 298}real, (peace) in the years ahead';
      final ps = ModelSource.pieces(s);
      expect(ps.map((p) => p.text.split(' ').last), ['real,', 'ahead']);
      final both = FakeModel((t) => t.endsWith(' real,') ? t.replaceFirst(RegExp(r'real,$'), 'Neal,') : t.replaceFirst('(peace)', '(Pearce)'));
      expect(applyChanges(s, await ModelSource(both).find(s, 'en', names: {'Neal', 'Pearce'})), s);
    });

    test('mends at a cut stand when the words either side are not both replaced', () async {
      // "child" stays as it was though the change before it takes it in ("hope, child")
      final s = '${'and ' * 295}grow my hop child anna gonzalez in the years ahead';
      final ps = ModelSource.pieces(s);
      expect(ps[0].text, endsWith(' child'));
      final m = FakeModel((t) => t.endsWith(' child') ? t.replaceFirst('my hop child', 'my hope, child') : t.replaceFirst('anna', 'Ana'));
      final r = applyChanges(s, await ModelSource(m).find(s, 'en', names: {'Ana'}));
      expect(r, contains('my hope, child Ana gonzalez'));
      // an accent is no replaced word: "Ana | González"
      final t = '${'and ' * 297}grow anna gonzalez in the years ahead';
      expect(ModelSource.pieces(t)[0].text, endsWith(' anna'));
      final a = FakeModel((x) => x.endsWith(' anna') ? x.replaceFirst(RegExp(r'anna$'), 'Ana') : x.replaceFirst('gonzalez', 'González'));
      expect(applyChanges(t, await ModelSource(a).find(t, 'en', names: {'Ana', 'González'})), contains('Ana González'));
    });

    test('changes from several pieces land at the right offsets', () async {
      final sentences = [for (var i = 0; i < 30; i++) 'brother sam i bless thee that there home will have peace and joy in the years ahead number $i'];
      final s = sentences.join('.\n\n');
      // the model capitalises, adds a comma, and puts "their" right, in every piece
      final model = FakeModel((t) => t.replaceAll('brother sam i', 'Brother Sam, I').replaceAll('there home', 'their home'));
      final b = Blessing(id: 'x', title: 'A blessing', from: 'Dad', utc: DateTime.utc(2026), utcOffset: Duration.zero, place: const Place(0, 0), rawText: s, language: 'en');
      final cs = await ModelSource(model).find(s, 'en', names: {'Sam'});
      expect(model.asked.length, greaterThan(1));
      expect(model.asked.every((t) => t.length <= ModelSource.pieceChars), isTrue);
      for (final c in cs) {
        expect(s.substring(c.start, c.end), c.was);
      }
      final r = applyChanges(s, cs);
      expect('Brother Sam, I'.allMatches(r).length, 30);
      expect('their home'.allMatches(r).length, 30);
      expect('there home'.allMatches(r), isEmpty);
      expect(r, contains('bless thee'));
      b.changes = cs;
      expect(b.polishedText, r);
    });
  });

  group('polish with a model', () {
    Blessing blessing(String words, {String language = 'en'}) =>
        Blessing(id: 'b', title: 'Blessing', from: 'Dad', utc: DateTime.utc(2026), utcOffset: Duration.zero, place: const Place(0, 0), rawText: words, language: language);

    test('no model: exactly the rules', () async {
      const w = 'I bless you, um, with with peace';
      final a = blessing(w), b = blessing(w);
      final n1 = Polish.run(a);
      final n2 = await Polish.runWithModel(b, model: FakeModel((t) => 'I bless you with peace and joy.', isReady: false));
      expect(n2, n1);
      expect(b.changes.map((c) => c.toString()), a.changes.map((c) => c.toString()));
      expect(b.polishAsked, isTrue);
    });

    test('rules and model together; the rules win where both change the same words', () async {
      const w = 'brother james um i bless you with with peace and there home';
      final b = blessing(w);
      final model = FakeModel((t) => 'Brother James, um, I bless you with with peace, and their home.');
      await Polish.runWithModel(b, model: model, names: {'James'});
      final rules = b.changes.where((c) => c.source == Change.rulesSource).toList();
      final fromModel = b.changes.where((c) => c.source == ModelSource.name).toList();
      expect(rules, isNotEmpty);
      expect(fromModel, isNotEmpty);
      for (final m in fromModel) {
        expect(rules.any((r) => r.overlaps(m)), isFalse);
      }
      expect(b.polishedText, contains('their home'));
      expect(b.polishedText, isNot(contains('with with')));
      expect(b.polishedText, isNot(contains('um')));
      expect(b.rawText, w, reason: 'the spoken words are never changed');
    });

    test('a correction afterwards runs the rules again, never the model', () async {
      final b = blessing('I bless you with peace and there home');
      final model = FakeModel((t) => '$t.');
      await Polish.runWithModel(b, model: model);
      final asked = model.asked.length;
      Polish.correct(b, 'I bless you with with peace and there home');
      Polish.refresh(b);
      expect(model.asked.length, asked);
      expect(b.changes.any((c) => c.kind == ChangeKind.repeat), isTrue);
    });

    test('a refused or failed piece gets the rules alone; the rest carries on', () async {
      final s = List.generate(10, (i) => 'and there home will have peace number $i').join('. ');
      var n = 0;
      final model = FakeModel((t) => n++ == 1 ? null : t.replaceAll('there home', 'their home'));
      final cs = await ModelSource(model).find(s, 'en');
      final r = applyChanges(s, cs);
      expect(model.asked.length, greaterThanOrEqualTo(1));
      if (model.asked.length > 1) expect('there home'.allMatches(r).length, greaterThan(0));
    });

    test('leaving stops the work: nothing is added', () async {
      final b = blessing('I bless you with with peace and there home');
      final model = FakeModel((t) => '$t.', delay: const Duration(milliseconds: 50));
      final work = PolishWork();
      final f = Polish.runWithModel(b, model: model, work: work);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      work.cancel();
      expect(await f, isNull);
      expect(b.changes, isEmpty);
      expect(model.cancelled, isNotEmpty);
    });

    test('words corrected while the model worked: its changes follow them', () async {
      final b = blessing('Peace be with you. I bless there home');
      final model = FakeModel((t) => t.replaceAll('there home', 'their home.'), delay: const Duration(milliseconds: 20));
      final f = Polish.runWithModel(b, model: model);
      await Future<void>.delayed(const Duration(milliseconds: 5));
      Polish.correct(b, 'Peace be with you always. I bless there home');
      await f;
      expect(b.polishedText, 'Peace be with you always. I bless their home.');
    });

    test('the instructions are in the blessing\'s language and name its details', () async {
      final en = FakeModel((t) => t);
      await ModelSource(en).find('I bless you', 'en', names: {'Kathryn'});
      expect(en.lastInstructions, contains('thee'));
      expect(en.lastInstructions, contains('Kathryn'));
      final es = FakeModel((t) => t);
      await ModelSource(es).find('te bendigo', 'es');
      expect(es.lastInstructions, contains('vosotros'));
    });

    test('names come from the details', () {
      final b = blessing('x')
        ..from = 'Dad'
        ..recipient = 'Kathryn Lee';
      expect(Polish.namesOf(b, ['Tom']), {'Dad', 'Kathryn', 'Lee', 'Tom'});
    });
  });

  test('a piece over its time limit is stopped; the next goes on', () async {
    final s = List.generate(30, (i) => 'and there home will have peace number word $i').join('. ');
    var n = 0;
    final slow = _SlowFirst(() => n++);
    final cs = await ModelSource(slow, pieceTime: const Duration(milliseconds: 100)).find(s, 'en');
    expect(slow.cancelled, hasLength(1));
    expect(n, greaterThan(1));
    expect(applyChanges(s, cs), contains('their home'));
    expect(applyChanges(s, cs).substring(0, 40), contains('there home'), reason: 'the first piece timed out: rules alone');
  });
}

class _SlowFirst implements PhoneModel {
  _SlowFirst(this.next);
  final int Function() next;
  final cancelled = <String>[];
  @override
  Future<bool> ready(String language) async => true;
  @override
  Future<String?> polish(String text, {required String language, required String instructions, required String id}) async {
    if (next() == 0) await Future<void>.delayed(const Duration(seconds: 1));
    return text.replaceAll('there home', 'their home');
  }

  @override
  Future<void> cancel(String id) async => cancelled.add(id);
}
