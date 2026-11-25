// A create is proven with a fresh challenge bound to the locked bytes, or sent raw when proof cannot be had.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:upon_thy_head/share/link_service.dart';
import 'package:upon_thy_head/share/proof.dart';

const linkId = 'CRAXHiUsMzpBSE9WXWRrcg';
const linkExpiresText = '2026-12-16T10:00:00Z';
final linkExpires = DateTime.utc(2026, 12, 16, 10);
final stopToken = 'S' * 43;

const keyPass = 'kp1.v1.key-pass-for-the-attested-key';
// A week from now, to the second, so the kept-key tests never age out.
final keyExpires = DateTime.fromMillisecondsSinceEpoch(
  (DateTime.now().millisecondsSinceEpoch ~/ 1000 + 7 * 86400) * 1000,
  isUtc: true,
);
final keyExpiresText = '${keyExpires.toIso8601String().substring(0, 19)}Z';

const cloudProject = '123456789012';
const playToken = 'play-integrity-standard-token';

// 41 bytes: version 0x01, then 0x10, 0x11, ... 0x37.
// The digest literals below were computed outside this file, twice, and pasted.
// They were not produced with package:crypto or with HttpLinkService.binding.
//
//   python3 - <<'PY'
//   import hashlib, base64
//   locked = bytes([0x01] + [0x10 + i for i in range(40)])
//   digest = hashlib.sha256(locked).digest()
//   b64url = base64.urlsafe_b64encode(digest).decode().rstrip('=')
//   print(base64.b64encode(locked).decode())
//   print(b64url)
//   client = f'POST /api/b\nc1.1764100000.9f3a1c8b7e.4d2e6a0b15\n{b64url}'
//   cd = hashlib.sha256(client.encode()).digest()
//   print(cd.hex())
//   print(base64.urlsafe_b64encode(cd).decode().rstrip('='))
//   PY
//
// The same four values were checked with openssl dgst -sha256 and base64.
const bindingChallenge = 'c1.1764100000.9f3a1c8b7e.4d2e6a0b15';
const lockedStandardB64 =
    'ARAREhMUFRYXGBkaGxwdHh8gISIjJCUmJygpKissLS4vMDEyMzQ1Njc=';
const lockedDigestB64Url = 'BMvUfQgmr13zaTjtWYQmpg0e2lg9cws2ECRc6JLHdBk';
const expectedClientData =
    'POST /api/b\n$bindingChallenge\n$lockedDigestB64Url';
const clientDataSha256Hex =
    'c9e6780b9ddb28b79886ad8f903e9f76bad4e5fb0614113ea13da2ac7d1226f8';
const clientDataSha256B64Url = 'yeZ4C53bKLeYhq2PkD6fdrrU5fsGFBE-oT2irH0SJvg';

Uint8List bindingLocked() =>
    Uint8List.fromList([0x01, for (var i = 0; i < 40; i++) 0x10 + i]);

/// A fixed locked copy whose first byte is the version, so a legacy body can be compared byte for byte.
Uint8List sampleLocked() =>
    Uint8List.fromList([0x01, ...List<int>.filled(40, 0x7e)]);

/// What one create attempt is answered with. An empty queue means a normal 201.
class Answer {
  Answer(this.status, this.body);
  final int status;
  final Object? body;

  static Answer created({bool withKey = false}) => Answer(201, {
    'id': linkId,
    'expires': linkExpiresText,
    'stop': stopToken,
    if (withKey) 'key': keyPass,
    if (withKey) 'keyExpires': keyExpiresText,
  });

  static Answer error(int status, String error) =>
      Answer(status, {'error': error});
}

class Hit {
  Hit(this.method, this.uri, this.type, this.bytes);
  final String method;
  final Uri uri;
  final String? type;
  final Uint8List bytes;
}

/// The fake service. Challenges look like `c1.<n>.<random>.<mac>`.
class Script {
  int challengeStatus = 200;
  bool challengeJson = true;

  /// null omits `create`. Anything else is sent as the `create` field.
  bool? createFlag = true;
  String? androidProject = cloudProject;
  String? pinnedChallenge;
  Duration challengeDelay = Duration.zero;

  /// The first this many challenges are usable. Later ones are 503, so a retry can run out of proof.
  int okChallenges = 1000;
  int served = 0;
  int n = 0;
  final List<Answer> creates = [];

  String challenge() {
    final pinned = pinnedChallenge;
    if (pinned != null) return pinned;
    final i = ++n;
    final random = (0x9f3a1c00 + i).toRadixString(16);
    final mac = (0x4d2e6a00 + i * 17).toRadixString(16);
    return 'c1.$i.$random.$mac';
  }

  void reset() {
    challengeStatus = 200;
    challengeJson = true;
    createFlag = true;
    androidProject = cloudProject;
    pinnedChallenge = null;
    challengeDelay = Duration.zero;
    okChallenges = 1000;
    served = 0;
    creates.clear();
  }
}

/// Stands in for the iOS native side. One object is the Keychain: a new [HttpLinkService] with the
/// same prover still has the key. A kept key with more than a day left signs an assertion; otherwise
/// a new key is attested, which is what the phone does when the pass is missing, refused, or short.
class IosFakeProver implements AppProver {
  String? keyId;
  String? key;
  DateTime? expires;
  Duration delay = Duration.zero;
  bool available = true;
  int _minted = 0;
  final calls = <({String clientData, String? androidProject})>[];
  final keeps = <({String keyId, String key, DateTime expires})>[];
  final log = <String>[];
  final forgotten = <String>[];
  int forgets = 0;

  bool get _keyHasADayLeft {
    final until = expires;
    if (keyId == null || key == null || until == null) return false;
    return until.isAfter(DateTime.now().toUtc().add(const Duration(hours: 24)));
  }

  void seed({
    required String keyId,
    required String key,
    required DateTime expires,
  }) {
    this.keyId = keyId;
    this.key = key;
    this.expires = expires;
  }

  @override
  Future<Map<String, String>?> prove(
    String clientData, {
    String? androidProject,
  }) async {
    calls.add((clientData: clientData, androidProject: androidProject));
    if (delay > Duration.zero) {
      await Future<void>.delayed(delay);
    }
    if (!available) return null;
    if (_keyHasADayLeft) {
      log.add('assert:$keyId');
      return {
        'platform': 'ios',
        'keyId': keyId!,
        'key': key!,
        'assertion': 'assert-$keyId',
      };
    }
    final id = 'ios-key-${++_minted}';
    log.add('attest:$id');
    return {'platform': 'ios', 'keyId': id, 'attestation': 'attest-$id'};
  }

  @override
  Future<void> keep({
    required String keyId,
    required String key,
    required DateTime expires,
  }) async {
    this.keyId = keyId;
    this.key = key;
    this.expires = expires;
    keeps.add((keyId: keyId, key: key, expires: expires));
    log.add('keep:$keyId');
  }

  @override
  Future<void> forget(String keyId) async {
    forgets++;
    forgotten.add(keyId);
    // like the Keychain item: only the key named is dropped, never a newer one kept since
    if (this.keyId == keyId) {
      this.keyId = null;
      key = null;
      expires = null;
    }
    log.add('forget');
  }
}

/// Stands in for Play Integrity. It never has a key to keep; calls are counted so a mistaken keep shows up.
class AndroidFakeProver implements AppProver {
  final calls = <({String clientData, String? androidProject})>[];
  final keeps = <String>[];
  int forgets = 0;

  @override
  Future<Map<String, String>?> prove(
    String clientData, {
    String? androidProject,
  }) async {
    calls.add((clientData: clientData, androidProject: androidProject));
    return {'platform': 'android', 'token': playToken};
  }

  @override
  Future<void> keep({
    required String keyId,
    required String key,
    required DateTime expires,
  }) async {
    keeps.add(keyId);
  }

  @override
  Future<void> forget(String keyId) async {
    forgets++;
  }
}

/// A native side whose keep and forget never answer. Its first proof is an attestation, then
/// assertions once [assertNext] is set, so a 401 key reaches forget.
class StuckProver implements AppProver {
  bool assertNext = false;
  int kept = 0;
  int forgot = 0;
  int _n = 0;

  @override
  Future<Map<String, String>?> prove(String clientData, {String? androidProject}) async {
    _n++;
    if (assertNext && _n == 2) return {'platform': 'ios', 'keyId': 'K', 'key': keyPass, 'assertion': 'A'};
    return {'platform': 'ios', 'keyId': 'K$_n', 'attestation': 'T'};
  }

  @override
  Future<void> keep({required String keyId, required String key, required DateTime expires}) {
    kept++;
    return Completer<void>().future;
  }

  @override
  Future<void> forget(String keyId) {
    forgot++;
    return Completer<void>().future;
  }
}

class Harness {
  final seen = <Hit>[];
  final script = Script();
  late HttpServer server;

  Future<void> start() async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((r) async {
      try {
        await _handle(r);
      } catch (_) {
        // The client gives up on a slow challenge while this request is still open.
      }
    });
  }

  Future<void> stop() => server.close(force: true);

  HttpLinkService svc(
    AppProver? prover, {
    Duration proofTimeout = const Duration(seconds: 5),
  }) => HttpLinkService(
    base: 'http://127.0.0.1:${server.port}',
    timeout: const Duration(seconds: 5),
    prover: prover,
    proofTimeout: proofTimeout,
  );

  List<Hit> get posts => seen.where((h) => h.uri.path == '/api/b').toList();
  List<Hit> get challenges =>
      seen.where((h) => h.uri.path == '/api/proof/challenge').toList();

  void fresh() {
    seen.clear();
    script.reset();
  }

  Future<void> _handle(HttpRequest r) async {
    final bytes = (await r.fold<BytesBuilder>(
      BytesBuilder(),
      (b, c) => b..add(c),
    )).takeBytes();
    seen.add(Hit(r.method, r.uri, r.headers.contentType?.mimeType, bytes));
    if (r.uri.path == '/api/proof/challenge') {
      // Hold the answer, not the accept, so a timed-out create can still post /api/b.
      if (script.challengeDelay > Duration.zero) {
        await Future<void>.delayed(script.challengeDelay);
      }
      final n = ++script.served;
      if (!script.challengeJson) {
        await _text(r, 200, 'not json');
        return;
      }
      if (script.challengeStatus != 200) {
        await _json(r, script.challengeStatus, {
          'error': script.challengeStatus == 429 ? 'slow_down' : 'unavailable',
        });
        return;
      }
      if (n > script.okChallenges) {
        await _json(r, 503, {'error': 'unavailable'});
        return;
      }
      final flag = script.createFlag;
      final project = script.androidProject;
      await _json(r, 200, {
        'challenge': script.challenge(),
        'expires': '2026-11-25T18:08:22Z',
        'create': ?flag,
        if (project != null) 'android': {'project': project},
      });
      return;
    }
    if (r.uri.path == '/api/b') {
      final answer = script.creates.isEmpty
          ? Answer.created()
          : script.creates.removeAt(0);
      if (answer.status == 0) {
        // the request arrived, the answer is lost: the connection is cut with nothing sent
        final socket = await r.response.detachSocket(writeHeaders: false);
        socket.destroy();
        return;
      }
      final body = answer.body;
      if (body == null) {
        r.response.statusCode = answer.status;
        await r.response.close();
        return;
      }
      await _json(r, answer.status, body);
      return;
    }
    await _json(r, 404, {'error': 'not_found'});
  }

  Future<void> _json(HttpRequest r, int status, Object body) async {
    r.response
      ..statusCode = status
      ..headers.contentType = ContentType.json
      ..write(jsonEncode(body));
    await r.response.close();
  }

  Future<void> _text(HttpRequest r, int status, String body) async {
    r.response
      ..statusCode = status
      ..headers.contentType = ContentType.text
      ..write(body);
    await r.response.close();
  }
}

Map<String, dynamic> jsonOf(Hit hit) =>
    jsonDecode(utf8.decode(hit.bytes)) as Map<String, dynamic>;

Map<String, dynamic> proofOf(Hit hit) =>
    jsonOf(hit)['proof'] as Map<String, dynamic>;

void expectMade(CreateResult result) {
  expect(result, isA<Created>());
  final made = result as Created;
  expect((made.id, made.expires, made.stop), (linkId, linkExpires, stopToken));
}

void expectTrouble(CreateResult result, LinkTrouble trouble) {
  expect(result, isA<CreateFailed>());
  expect((result as CreateFailed).trouble, trouble);
}

void expectRaw(Harness h, Uint8List locked) {
  expect(h.posts, hasLength(1));
  expect(h.posts.single.method, 'POST');
  expect(h.posts.single.type, 'application/octet-stream');
  expect(h.posts.single.bytes, locked);
}

void main() {
  late Harness h;

  setUp(() async {
    h = Harness();
    await h.start();
  });
  tearDown(() => h.stop());

  test(
    'a first create attests and the next service asserts with the kept key',
    () async {
      // The key pass lives in the prover, not the service, so a new client object still has it.
      final prover = IosFakeProver();
      h.script.creates.add(Answer.created(withKey: true));
      h.script.creates.add(Answer.created(withKey: true));
      final locked = sampleLocked();

      expectMade(await h.svc(prover).create(locked));
      expectMade(await h.svc(prover).create(locked));

      expect(h.challenges, hasLength(2));
      for (final challenge in h.challenges) {
        expect(challenge.method, 'POST');
        expect(challenge.uri.queryParameters['for'], 'create');
        expect(challenge.bytes, isEmpty);
      }
      expect(h.posts, hasLength(2));
      final first = proofOf(h.posts[0]);
      final second = proofOf(h.posts[1]);
      expect(first.keys.toSet(), {
        'platform',
        'keyId',
        'attestation',
        'challenge',
      });
      expect(first['platform'], 'ios');
      expect(first['attestation'], 'attest-${first['keyId']}');
      expect(prover.keeps, hasLength(1));
      expect(prover.keeps.single.keyId, first['keyId']);
      expect(prover.keeps.single.key, keyPass);
      expect(prover.keeps.single.expires, keyExpires);
      expect(prover.keeps.single.expires.isUtc, isTrue);
      // A second 201 that also carries a key must not keep again: this proof is an assertion.
      expect(second.keys.toSet(), {
        'platform',
        'keyId',
        'key',
        'assertion',
        'challenge',
      });
      expect(second['keyId'], first['keyId']);
      expect(second['key'], keyPass);
      expect(second['assertion'], 'assert-${first['keyId']}');
      expect(second['challenge'], isNot(first['challenge']));
      expect(
        first['challenge'],
        matches(RegExp(r'^c1\.\d+\.[0-9a-f]+\.[0-9a-f]+$')),
      );
      expect(
        second['challenge'],
        matches(RegExp(r'^c1\.\d+\.[0-9a-f]+\.[0-9a-f]+$')),
      );
      expect(prover.calls[0].clientData.split('\n').sublist(0, 2), [
        'POST /api/b',
        first['challenge'],
      ]);
      expect(prover.calls[1].clientData.split('\n').sublist(0, 2), [
        'POST /api/b',
        second['challenge'],
      ]);
      expect(prover.calls.map((c) => c.androidProject), [
        cloudProject,
        cloudProject,
      ]);
      expect(prover.log, [
        'attest:${first['keyId']}',
        'keep:${first['keyId']}',
        'assert:${first['keyId']}',
      ]);
    },
  );

  test('a key pass with under a day left attests a new key', () async {
    final prover = IosFakeProver()
      ..seed(
        keyId: 'ios-key-old',
        key: 'kp1.old-pass',
        expires: DateTime.now().toUtc().add(const Duration(hours: 23)),
      );
    h.script.creates.add(Answer.created(withKey: true));

    expectMade(await h.svc(prover).create(sampleLocked()));

    final proof = proofOf(h.posts.single);
    expect(proof.keys.toSet(), {
      'platform',
      'keyId',
      'attestation',
      'challenge',
    });
    expect(proof['keyId'], isNot('ios-key-old'));
    expect(prover.keeps.single.keyId, proof['keyId']);
    expect(prover.log.first, 'attest:${proof['keyId']}');
  });

  test('a 401 key refusal forgets the key and attests once more', () async {
    // The phone had a key. The service rejects the pass, so the key is forgotten and the one retry
    // attests a new key against a different challenge.
    final prover = IosFakeProver()
      ..seed(
        keyId: 'ios-key-existing',
        key: 'kp1.existing-pass',
        expires: DateTime.now().toUtc().add(const Duration(days: 20)),
      );
    h.script.creates.add(Answer.error(401, 'key'));
    h.script.creates.add(Answer.created(withKey: true));

    expectMade(await h.svc(prover).create(sampleLocked()));

    expect(h.challenges, hasLength(2));
    expect(h.posts, hasLength(2));
    expect(h.posts.every((p) => p.type == 'application/json'), isTrue);
    final first = proofOf(h.posts[0]);
    final second = proofOf(h.posts[1]);
    expect(first['assertion'], 'assert-ios-key-existing');
    expect(first['key'], 'kp1.existing-pass');
    expect(second.keys.toSet(), {
      'platform',
      'keyId',
      'attestation',
      'challenge',
    });
    expect(second['challenge'], isNot(first['challenge']));
    expect(prover.forgets, 1);
    expect(prover.forgotten, ['ios-key-existing']);
    expect(prover.keeps.single.keyId, second['keyId']);
    expect(prover.log, [
      'assert:ios-key-existing',
      'forget',
      'attest:${second['keyId']}',
      'keep:${second['keyId']}',
    ]);
  });

  test(
    'a second 401 key refusal falls back to one create without proof',
    () async {
      final prover = IosFakeProver()
        ..seed(
          keyId: 'ios-key-existing',
          key: 'kp1.existing-pass',
          expires: DateTime.now().toUtc().add(const Duration(days: 20)),
        );
      h.script.creates.add(Answer.error(401, 'key'));
      h.script.creates.add(Answer.error(401, 'key'));
      final locked = sampleLocked();

      expectMade(await h.svc(prover).create(locked));

      // One retry, then the raw copy once. The second 401 also forgets, so the rejected key does not stay.
      expect(h.challenges, hasLength(2));
      expect(h.posts, hasLength(3));
      expect(h.posts.take(2).every((p) => p.type == 'application/json'), isTrue);
      expect(h.posts[2].type, 'application/octet-stream');
      expect(h.posts[2].bytes, locked);
      expect(
        proofOf(h.posts[0])['challenge'],
        isNot(proofOf(h.posts[1])['challenge']),
      );
      expect(prover.forgets, 2);
      expect(prover.forgotten, ['ios-key-existing', 'ios-key-1']);
      expect(prover.keeps, isEmpty);
      expect(prover.log, [
        'assert:ios-key-existing',
        'forget',
        'attest:ios-key-1',
        'forget',
      ]);
    },
  );

  test('a 409 replay is retried once with a fresh challenge', () async {
    final prover = IosFakeProver();
    h.script.creates.add(Answer.error(409, 'replay'));
    h.script.creates.add(Answer.created(withKey: true));

    expectMade(await h.svc(prover).create(sampleLocked()));

    expect(h.challenges, hasLength(2));
    expect(h.posts, hasLength(2));
    final first = proofOf(h.posts[0]);
    final second = proofOf(h.posts[1]);
    expect(first['challenge'], isNot(second['challenge']));
    expect(first.keys.toSet(), {
      'platform',
      'keyId',
      'attestation',
      'challenge',
    });
    expect(second.keys.toSet(), {
      'platform',
      'keyId',
      'attestation',
      'challenge',
    });
    expect(prover.forgets, 0);
    expect(prover.keeps.single.keyId, second['keyId']);
  });

  // While the service does not require proof, a phone whose proof fails still shares (decisions,
  // 2026-11-18): one retry with a fresh challenge, then the raw copy once, never more.
  test('a phone whose proof fails twice (rooted, failed integrity) still shares without proof', () async {
    final prover = IosFakeProver();
    h.script.creates.add(Answer.error(400, 'proof'));
    h.script.creates.add(Answer.error(400, 'proof'));
    // even if the answer to the raw copy carried a key pass, nothing is kept: no attestation was taken
    h.script.creates.add(Answer.created(withKey: true));
    final locked = sampleLocked();

    expectMade(await h.svc(prover).create(locked));

    expect(h.challenges, hasLength(2));
    expect(h.posts, hasLength(3));
    expect(h.posts.take(2).every((p) => p.type == 'application/json'), isTrue);
    expect(
      proofOf(h.posts[0])['challenge'],
      isNot(proofOf(h.posts[1])['challenge']),
    );
    expect(h.posts[2].type, 'application/octet-stream');
    expect(h.posts[2].bytes, locked);
    expect(prover.calls, hasLength(2));
    expect(prover.forgets, 0);
    expect(prover.keeps, isEmpty);
  });

  test('the proof budget is shared by both tries', () async {
    // Each proof fits the budget alone; the two together do not, so the retry is cut short and
    // the raw copy goes instead.
    final prover = IosFakeProver()..delay = const Duration(milliseconds: 300);
    h.script.creates.add(Answer.error(409, 'replay'));
    final locked = sampleLocked();
    try {
      expectMade(await h.svc(prover, proofTimeout: const Duration(milliseconds: 500)).create(locked));
      expect(h.challenges, hasLength(2));
      expect(h.posts.map((p) => p.type), ['application/json', 'application/octet-stream']);
      expect(h.posts[1].bytes, locked);
    } finally {
      await Future<void>.delayed(const Duration(milliseconds: 400));
    }
  });

  test('a proven create whose answer is lost is not sent again', () async {
    // The service may have stored the copy before the answer was lost; another post could make a
    // second link. So it is "no internet", and nothing more is sent.
    final prover = IosFakeProver();
    h.script.creates.add(Answer(0, null));

    expectTrouble(await h.svc(prover).create(sampleLocked()), LinkTrouble.offline);

    expect(h.challenges, hasLength(1));
    expect(h.posts, hasLength(1));
    expect(h.posts.single.type, 'application/json');
  });

  test('two replays, then one create without proof', () async {
    final prover = AndroidFakeProver();
    h.script.creates.add(Answer.error(409, 'replay'));
    h.script.creates.add(Answer.error(409, 'replay'));
    final locked = sampleLocked();

    expectMade(await h.svc(prover).create(locked));

    expect(h.challenges, hasLength(2));
    expect(h.posts.map((p) => p.type), ['application/json', 'application/json', 'application/octet-stream']);
    expect(h.posts[2].bytes, locked);
    expect(prover.calls, hasLength(2));
  });

  test('once proof is required, the fallback is refused and no link is made', () async {
    // With LINKS_REQUIRE_PROOF=1 the service answers the raw copy 403 proof: "could not make a link",
    // and nothing is tried after it.
    final prover = IosFakeProver();
    h.script.creates.add(Answer.error(400, 'proof'));
    h.script.creates.add(Answer.error(400, 'proof'));
    h.script.creates.add(Answer.error(403, 'proof'));

    expectTrouble(await h.svc(prover).create(sampleLocked()), LinkTrouble.unavailable);

    expect(h.challenges, hasLength(2));
    expect(h.posts.map((p) => p.type), ['application/json', 'application/json', 'application/octet-stream']);
  });

  test('a 403 proof refusal is unavailable and is not sent raw', () async {
    // 403 means the service refused the proof outright. Falling back to the raw copy would repeat
    // the request it just forbade, so there is no retry and no octet-stream post.
    final prover = IosFakeProver();
    h.script.creates.add(Answer.error(403, 'proof'));

    expectTrouble(
      await h.svc(prover).create(sampleLocked()),
      LinkTrouble.unavailable,
    );

    expect(h.challenges, hasLength(1));
    expect(h.posts, hasLength(1));
    expect(h.posts.single.type, 'application/json');
    expect(prover.forgets, 0);
    expect(prover.calls, hasLength(1));
  });

  test('creates with no proof send the locked bytes unchanged', () async {
    final locked = sampleLocked();

    // The prover was asked and had nothing.
    h.fresh();
    final none = IosFakeProver()..available = false;
    expectMade(await h.svc(none).create(locked));
    expect(none.calls, hasLength(1));
    expect(h.challenges, hasLength(1));
    expectRaw(h, locked);

    // A challenge the service cannot give is not proof.
    h.fresh();
    final down = IosFakeProver();
    h.script.challengeStatus = 503;
    expectMade(await h.svc(down).create(locked));
    expect(down.calls, isEmpty);
    expect(h.challenges, hasLength(1));
    expectRaw(h, locked);

    // 429 on the challenge is the same: do not prove, send the raw copy.
    h.fresh();
    final limited = IosFakeProver();
    h.script.challengeStatus = 429;
    expectMade(await h.svc(limited).create(locked));
    expect(limited.calls, isEmpty);
    expectRaw(h, locked);

    // Not JSON, so the body is not a challenge.
    h.fresh();
    final garbled = IosFakeProver();
    h.script.challengeJson = false;
    expectMade(await h.svc(garbled).create(locked));
    expect(garbled.calls, isEmpty);
    expectRaw(h, locked);

    // Missing create, and create:false, are not a create challenge.
    for (final flag in <bool?>[null, false]) {
      h.fresh();
      final prover = IosFakeProver();
      h.script.createFlag = flag;
      expectMade(await h.svc(prover).create(locked));
      expect(prover.calls, isEmpty, reason: 'create flag $flag');
      expectRaw(h, locked);
    }

    // No prover at all: do not ask for a challenge. Plain HTTP has no native prover unless one is given.
    h.fresh();
    expectMade(await h.svc(null).create(locked));
    expect(h.challenges, isEmpty);
    expect(h.seen, hasLength(1));
    expectRaw(h, locked);
  });

  test('a prover slower than the budget falls back to the raw copy', () async {
    final prover = IosFakeProver()..delay = const Duration(seconds: 2);
    final locked = sampleLocked();
    try {
      final watch = Stopwatch()..start();
      final result = await h
          .svc(prover, proofTimeout: const Duration(milliseconds: 200))
          .create(locked);
      watch.stop();
      expectMade(result);
      expect(
        watch.elapsed,
        lessThan(const Duration(milliseconds: 1500)),
        reason: 'returned in ${watch.elapsed}',
      );
      expect(h.challenges, hasLength(1));
      expectRaw(h, locked);
    } finally {
      // The prove call keeps running after the budget. Wait it out while the server is still up.
      await Future<void>.delayed(const Duration(milliseconds: 2500));
    }
    expect(h.posts, hasLength(1));
    expect(prover.calls, hasLength(1));
  });

  test('a challenge slower than the budget falls back to the raw copy', () async {
    // The budget covers the challenge as well as prove. A slow challenge is no proof.
    final prover = IosFakeProver();
    h.script.challengeDelay = const Duration(seconds: 2);
    final locked = sampleLocked();
    try {
      final watch = Stopwatch()..start();
      final result = await h
          .svc(prover, proofTimeout: const Duration(milliseconds: 200))
          .create(locked);
      watch.stop();
      expectMade(result);
      expect(
        watch.elapsed,
        lessThan(const Duration(milliseconds: 1500)),
        reason: 'returned in ${watch.elapsed}',
      );
      expectRaw(h, locked);
    } finally {
      await Future<void>.delayed(const Duration(milliseconds: 2500));
    }
    expect(h.posts, hasLength(1));
    // The challenge came after the create stopped waiting: nothing native was started for it.
    expect(prover.calls, isEmpty);
  });

  test(
    'the binding and its digest match constants computed outside Dart',
    () async {
      final prover = IosFakeProver();
      h.script.pinnedChallenge = bindingChallenge;
      h.script.androidProject = null;
      final locked = bindingLocked();

      expectMade(await h.svc(prover).create(locked));

      final recorded = prover.calls.single.clientData;
      expect(recorded, expectedClientData);
      expect(prover.calls.single.androidProject, isNull);
      // Hash the recorded string here only to check it against the pasted digest. The expected
      // digest of the locked bytes is the literal inside expectedClientData, not a Dart hash of locked.
      final digest = sha256.convert(utf8.encode(recorded));
      expect(digest.toString(), clientDataSha256Hex);
      expect(
        base64Url.encode(digest.bytes).replaceAll('=', ''),
        clientDataSha256B64Url,
      );
      final body = jsonOf(h.posts.single);
      expect(body['locked'], lockedStandardB64);
      expect(proofOf(h.posts.single)['challenge'], bindingChallenge);
      expect(h.posts.single.type, 'application/json');
    },
  );

  test('Android proof carries the challenge project and keeps nothing', () async {
    final prover = AndroidFakeProver();
    h.script.creates.add(Answer.created(withKey: true));
    h.script.creates.add(Answer.created(withKey: true));

    expectMade(await h.svc(prover).create(sampleLocked()));
    expect(prover.calls.single.androidProject, cloudProject);
    expect(proofOf(h.posts.single).keys.toSet(), {
      'platform',
      'token',
      'challenge',
    });
    expect(proofOf(h.posts.single)['token'], playToken);

    // The next challenge has no Play project, so prove is asked with null and still sends a token.
    h.seen.clear();
    h.script.androidProject = null;
    expectMade(await h.svc(prover).create(sampleLocked()));
    expect(prover.calls[1].androidProject, isNull);
    expect(proofOf(h.posts.single)['token'], playToken);
    expect(prover.keeps, isEmpty);
    expect(prover.forgets, 0);
  });

  test('a refused proof whose retry cannot be proven sends the raw copy once', () async {
    // The first proof was a replay and the fresh challenge is unusable, so there is no second
    // proof: the link is asked for without proof, as any phone without proof does.
    final prover = IosFakeProver();
    h.script.okChallenges = 1;
    h.script.creates.add(Answer.error(409, 'replay'));
    final locked = sampleLocked();

    expectMade(await h.svc(prover).create(locked));

    expect(h.challenges, hasLength(2));
    expect(h.posts.map((p) => p.type), ['application/json', 'application/octet-stream']);
    expect(h.posts[1].bytes, locked);
    expect(prover.calls, hasLength(1));
  });

  test('a refused key whose new key cannot be had sends the raw copy', () async {
    // A key pass that ran out is no sign of a false app: with no new proof in hand the link is asked
    // for without proof, as any phone without proof does.
    final prover = IosFakeProver()
      ..seed(
        keyId: 'ios-key-existing',
        key: 'kp1.existing-pass',
        expires: DateTime.now().toUtc().add(const Duration(days: 20)),
      );
    h.script.okChallenges = 1;
    h.script.creates.add(Answer.error(401, 'key'));
    final locked = sampleLocked();

    expectMade(await h.svc(prover).create(locked));

    expect(h.challenges, hasLength(2));
    expect(h.posts, hasLength(2));
    expect(h.posts[0].type, 'application/json');
    expect(h.posts[1].type, 'application/octet-stream');
    expect(h.posts[1].bytes, locked);
    expect(prover.forgotten, ['ios-key-existing']);
    expect(prover.keyId, isNull);
  });

  test('a native side that never answers keep or forget does not hold up the link', () async {
    final stuck = StuckProver();
    h.script.creates.add(Answer.created(withKey: true));
    final watch = Stopwatch()..start();
    expectMade(await h.svc(stuck).create(sampleLocked()));
    expect(watch.elapsed, lessThan(const Duration(seconds: 4)));
    expect(stuck.kept, 1);

    h.fresh();
    stuck.assertNext = true;
    h.script.creates.add(Answer.error(401, 'key'));
    watch.reset();
    expectMade(await h.svc(stuck).create(sampleLocked()));
    expect(watch.elapsed, lessThan(const Duration(seconds: 4)));
    expect(stuck.forgot, 1);
    expect(h.posts, hasLength(2));
  });

  test('a key pass expiry with a fraction of a second is still kept', () async {
    final prover = IosFakeProver();
    h.script.creates.add(Answer(201, {
      'id': linkId,
      'expires': linkExpiresText,
      'stop': stopToken,
      'key': keyPass,
      'keyExpires': '${keyExpiresText.substring(0, 19)}.250Z',
    }));
    expectMade(await h.svc(prover).create(sampleLocked()));
    expect(prover.keeps.single.expires, keyExpires.add(const Duration(milliseconds: 250)));
  });

  test('the binding keeps both base64 alphabets apart', () async {
    // Locked bytes chosen (by the python below) so the body's base64 has '+' and '/' and the digest's
    // base64url has '-' and '_': swapping either alphabet fails here.
    //   l = bytes([1] + [(13*7 + i*31) % 256 for i in range(40)])
    //   base64.b64encode(l); base64.urlsafe_b64encode(hashlib.sha256(l).digest()).rstrip(b'=')
    //   then SHA-256 of 'POST /api/b\n' + challenge + '\n' + that digest, in hex and base64url
    final prover = IosFakeProver();
    h.script.pinnedChallenge = bindingChallenge;
    final locked = Uint8List.fromList([0x01, for (var i = 0; i < 40; i++) (13 * 7 + i * 31) % 256]);

    expectMade(await h.svc(prover).create(locked));

    expect(jsonOf(h.posts.single)['locked'], 'AVt6mbjX9hU0U3KRsM/uDSxLaomox+YFJENigaC/3v0cO1p5mLfW9RQ=');
    final clientData = prover.calls.single.clientData;
    expect(clientData, 'POST /api/b\n$bindingChallenge\n_vKrrSrv3LYspn0JSTIv8gSh9Br0u8wo-xc09wWhTSM');
    final digest = sha256.convert(utf8.encode(clientData));
    expect(digest.toString(), 'd0a8389b10336ac213311d295b83ff72396df61822ed413c03cb16ba8d9b0d01');
    expect(base64Url.encode(digest.bytes).replaceAll('=', ''), '0Kg4mxAzasITMR0pW4P_cjlt9hgi7UE8A8sWuo2bDQE');
  });

  test('only the real service gets the native prover', () {
    // A build pointed at this Mac, over http or https, never sends proof or a key pass there.
    expect(HttpLinkService(base: 'https://uponthyhead.app').prover, isA<NativeAppProver>());
    expect(HttpLinkService(base: 'https://127.0.0.1:4320').prover, isNull);
    expect(HttpLinkService(base: 'http://10.0.2.2:4320').prover, isNull);
    expect(HttpLinkService(base: 'https://uponthyhead.app:8443').prover, isNull);
  });

  test('other refusals keep their meaning and are not retried', () async {
    final locked = sampleLocked();

    Future<void> once(Answer answer, LinkTrouble trouble) async {
      h.fresh();
      h.script.creates.add(answer);
      final prover = IosFakeProver();
      expectTrouble(await h.svc(prover).create(locked), trouble);
      expect(h.challenges, hasLength(1), reason: '$trouble');
      expect(h.posts, hasLength(1), reason: '$trouble');
      expect(h.posts.single.type, 'application/json', reason: '$trouble');
      expect(prover.forgets, 0, reason: '$trouble');
    }

    await once(Answer.error(429, 'slow_down'), LinkTrouble.slowDown);
    await once(Answer.error(503, 'full'), LinkTrouble.full);
    // A 400 that is not `proof` is the old "offer the file" outcome, not a retry.
    await once(Answer.error(400, 'format'), LinkTrouble.unavailable);
  });
}
