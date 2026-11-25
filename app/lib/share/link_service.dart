import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart' show kDebugMode;

import 'link_format.dart';
import 'proof.dart';

/// The link service (website/PROTOCOL.md §4): create, read and stop a locked copy. It only ever
/// sees the locked bytes, a link's id, and (to stop one) its stop token in the Authorization header.
/// The key is never handed to this file. Nothing here is logged: no address, no body, no token.
///
/// Every failure is one of a few plain outcomes the screens have words for; a raw error never
/// reaches the person. Anything the service would not say (no service there yet, a page that is not
/// ours, a cut connection) counts as "cannot be reached", which the screens treat as no internet:
/// so until the site is live the release app falls back to sending the file.
abstract class LinkService {
  Future<CreateResult> create(Uint8List locked);
  Future<ReadResult> read(String id);
  Future<StopResult> stop(String id, String stopToken);
}

/// Why the service did not do what was asked.
enum LinkTrouble {
  /// No connection at all, or nothing there that answers as the service does.
  offline,

  /// Too many from this network just now (429).
  slowDown,

  /// Everyone together has used the day's links (503 full).
  full,

  /// Over 64 KiB (413).
  tooBig,

  /// The service is there but cannot do it now (503 unavailable), or answered something the app
  /// should never have caused (415, 400, 401, 403, 404): offered the file.
  unavailable,
}

sealed class CreateResult {
  const CreateResult();
}

class Created extends CreateResult {
  const Created({required this.id, required this.expires, required this.stop});
  final String id;
  final DateTime expires;
  final String stop;
}

class CreateFailed extends CreateResult {
  const CreateFailed(this.trouble);
  final LinkTrouble trouble;
}

sealed class ReadResult {
  const ReadResult();
}

class ReadCopy extends ReadResult {
  const ReadCopy(this.locked);
  final Uint8List locked;
}

/// 410: stopped, expired, or never there (the service does not tell them apart).
class ReadGone extends ReadResult {
  const ReadGone();
}

class ReadFailed extends ReadResult {
  const ReadFailed(this.trouble);
  final LinkTrouble trouble;
}

enum StopResult {
  /// 204, or 410 (already gone): stopped.
  stopped,

  /// No connection, or no service: the link is left as it is.
  offline,

  /// The service is there but did not stop it (429, 503, or a token it does not know).
  failed,
}

final _token = RegExp(r'^[A-Za-z0-9_-]{43}$');

/// When a key pass stops being good: an ISO time in UTC, to the second or finer.
DateTime? _keyExpiry(Object? v) {
  if (v is! String || !RegExp(r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d{1,9})?Z$').hasMatch(v)) return null;
  return DateTime.tryParse(v)?.toUtc();
}

/// The proof channel's keep and forget answer at once; a native side that never answers must not
/// hold up a link that is already made, or its retry.
const _keyCallLimit = Duration(seconds: 2);

/// A key pass is the service's own signed string: printable, no spaces, not huge.
final _keyPass = RegExp(r'^[\x21-\x7e]{1,2048}$');

DateTime? _utc(Object? v) {
  if (v is! String || !RegExp(r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z$').hasMatch(v)) return null;
  return DateTime.tryParse(v)?.toUtc();
}

/// The service over HTTPS (or plain HTTP to this Mac in tests), with dart:io's client: no cookies,
/// no device information, nothing but the request itself.
///
/// Making a link carries proof that the request comes from this app (PROTOCOL.md §4, "Proof of the
/// app") when one can be had: a fresh challenge for each create, and the phone's proof bound to it
/// and to the locked bytes. Getting proof is given at most [proofTimeout] in all; with none in time,
/// or none at all, the link is asked for without proof, which the service accepts until it is told
/// to require proof. [prover] is the native one for the real service (https://uponthyhead.app) and
/// none for any other address unless given (tests), so a build pointed at the website on this Mac,
/// over http or https, never sends proof or a key pass there.
class HttpLinkService implements LinkService {
  HttpLinkService({
    String base = linkService,
    this.timeout = const Duration(seconds: 20),
    AppProver? prover,
    this.proofTimeout = const Duration(seconds: 6),
  })  : _base = Uri.parse(base),
        prover = prover ?? (_isRealService(Uri.parse(base)) ? const NativeAppProver() : null);

  static bool _isRealService(Uri u) => u.scheme == 'https' && u.host == 'uponthyhead.app' && !u.hasPort;

  final Uri _base;
  final Duration timeout;
  final AppProver? prover;
  final Duration proofTimeout;

  /// A challenge from the service and the phone's proof for [locked] bound to it, as the create's
  /// `proof` object; null when the service offers no challenge for a create or the phone has none.
  /// [late] says the create has stopped waiting: a challenge that arrives after that is not proven,
  /// so no native work (an attestation, a key dropped) is started that nobody will use.
  Future<Map<String, String>?> _proof(AppProver p, Uint8List locked, bool Function() late) async {
    final c = await _send('POST', _at('/api/proof/challenge').replace(queryParameters: {'for': 'create'}));
    if (c == null || c.status != 200 || !_isJson(c.headers)) return null;
    final j = jsonDecode(utf8.decode(c.body));
    if (j is! Map || j['create'] != true) return null;
    final challenge = j['challenge'];
    if (challenge is! String || challenge.isEmpty || challenge.length > 1024 || challenge.contains('\n')) return null;
    final android = j['android'];
    final project = android is Map && android['project'] is String ? android['project'] as String : null;
    if (late()) return null;
    final fields = await p.prove(binding(challenge, locked), androidProject: project);
    if (fields == null) return null;
    return {...fields, 'challenge': challenge};
  }

  /// What the proof signs: the request, the challenge, and the digest of the exact bytes sent.
  static String binding(String challenge, Uint8List locked) =>
      'POST /api/b\n$challenge\n${base64UrlEncode(sha256.convert(locked).bytes).replaceAll('=', '')}';

  Uri _at(String path) => _base.replace(path: path);

  /// Plain HTTP only in a debug build (the website on this Mac in tests). A release or profile build
  /// given an http address never sends to it: it answers as with no internet. Dart's own HTTP client
  /// does not follow Android's network security config, so this is the rule for the app's requests;
  /// the manifest refuses plain HTTP for the rest of the app in release builds.
  bool get _allowed => _base.scheme == 'https' || (kDebugMode && _base.scheme == 'http');

  HttpClient _client() => HttpClient()
    ..connectionTimeout = const Duration(seconds: 10)
    ..userAgent = 'UponThyHead'
    ..autoUncompress = true;

  Future<({int status, Uint8List body, HttpHeaders headers})?> _send(String method, Uri url,
      {Uint8List? body, Map<String, String> headers = const {}}) async {
    if (!_allowed) return null;
    final client = _client();
    try {
      return await () async {
        final req = await client.openUrl(method, url);
        req.followRedirects = false;
        headers.forEach(req.headers.set);
        if (body != null) {
          req.contentLength = body.length;
          req.add(body);
        }
        final res = await req.close();
        final out = BytesBuilder(copy: false);
        await for (final chunk in res) {
          out.add(chunk);
          if (out.length > linkMaxBytes + 4096) break; // nothing from the service is this large
        }
        return (status: res.statusCode, body: out.takeBytes(), headers: res.headers);
      }()
          .timeout(timeout);
    } on SocketException {
      return null;
    } on HandshakeException {
      return null;
    } on HttpException {
      return null;
    } on TimeoutException {
      return null;
    } on OSError {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  /// The error code in a JSON error body, or '' when the body is not the service's.
  static String _error(Uint8List body) {
    try {
      final j = jsonDecode(utf8.decode(body));
      return j is Map && j['error'] is String ? j['error'] as String : '';
    } catch (_) {
      return '';
    }
  }

  static bool _isJson(HttpHeaders h) => h.contentType?.mimeType == 'application/json';

  /// A refusal the service would give, or offline when the answer is not the service's at all.
  static LinkTrouble _trouble(int status, Uint8List body, HttpHeaders h) {
    final e = _isJson(h) ? _error(body) : '';
    if (e.isEmpty) return LinkTrouble.offline;
    return switch ((status, e)) {
      (429, _) => LinkTrouble.slowDown,
      (503, 'full') => LinkTrouble.full,
      (413, _) => LinkTrouble.tooBig,
      _ => LinkTrouble.unavailable,
    };
  }

  @override
  Future<CreateResult> create(Uint8List locked) async {
    if (locked.length > linkMaxBytes) return const CreateFailed(LinkTrouble.tooBig);
    // the bytes proven are the bytes sent, even if the caller's buffer changes meanwhile
    final copy = Uint8List.fromList(locked);
    final p = prover;
    final spent = Stopwatch(); // time spent getting proof, across both tries
    // At most one try again with a fresh challenge, whatever the refusal, so a create never spins
    // and never spends more than two challenges.
    var refused = false; // a proof was refused as a replay or as not proving anything
    for (var attempt = 0; p != null; attempt++) {
      final left = proofTimeout - spent.elapsed;
      Map<String, String>? proof;
      if (left > Duration.zero) {
        var stopped = false;
        spent.start();
        try {
          proof = await _proof(p, copy, () => stopped).timeout(left, onTimeout: () {
            stopped = true;
            return null;
          });
        } catch (_) {
          proof = null; // an answer that is not the service's: no proof
        }
        stopped = true;
        spent.stop();
      }
      if (proof == null) {
        // A refused proof that cannot be tried again is the end ("could not make a link"), never a
        // quiet fall back to a create without proof. Anything else without proof is sent without.
        if (refused) return const CreateFailed(LinkTrouble.unavailable);
        break;
      }
      final r = await _send('POST', _at('/api/b'),
          body: Uint8List.fromList(utf8.encode(jsonEncode({'locked': base64Encode(copy), 'proof': proof}))),
          headers: {'Content-Type': 'application/json'});
      if (r == null) return const CreateFailed(LinkTrouble.offline);
      final e = r.status >= 400 && _isJson(r.headers) ? _error(r.body) : '';
      // the kept key is no longer taken (its pass ran out, the secret changed, Apple's key is gone):
      // forget it, so the next proof attests a new key
      final keyRefused = r.status == 401 && e == 'key';
      final keyId = proof['keyId'];
      if (keyRefused && keyId != null) {
        try {
          await p.forget(keyId).timeout(_keyCallLimit);
        } catch (_) {}
      }
      final proofRefused = (r.status == 409 && e == 'replay') || (r.status == 400 && e == 'proof');
      if (keyRefused || proofRefused) {
        if (attempt > 0) return const CreateFailed(LinkTrouble.unavailable);
        refused = proofRefused;
        continue;
      }
      return _created(r, p, proof);
    }
    final r = await _send('POST', _at('/api/b'), body: copy, headers: {'Content-Type': 'application/octet-stream'});
    return _created(r, p, null);
  }

  /// The service's answer to a create. For a newly attested key, keep the key pass it gave, so later
  /// links are proven by an assertion with that key instead of a new attestation.
  Future<CreateResult> _created(
      ({int status, Uint8List body, HttpHeaders headers})? r, AppProver? p, Map<String, String>? proof) async {
    if (r == null) return const CreateFailed(LinkTrouble.offline);
    if (r.status == 201 && _isJson(r.headers)) {
      try {
        final j = jsonDecode(utf8.decode(r.body));
        if (j is Map) {
          final id = j['id'], stop = j['stop'], expires = _utc(j['expires']);
          if (id is String && isLinkId(id) && stop is String && _token.hasMatch(stop) && expires != null) {
            final keyId = proof?['keyId'], key = j['key'], keyExpires = _keyExpiry(j['keyExpires']);
            if (p != null && proof != null && proof.containsKey('attestation') && keyId != null && key is String &&
                _keyPass.hasMatch(key) && keyExpires != null) {
              try {
                await p.keep(keyId: keyId, key: key, expires: keyExpires).timeout(_keyCallLimit);
              } catch (_) {
                // the link is made all the same; a key pass not kept only means a new key next time
              }
            }
            return Created(id: id, expires: expires, stop: stop);
          }
        }
      } catch (_) {}
      return const CreateFailed(LinkTrouble.offline);
    }
    return CreateFailed(_trouble(r.status, r.body, r.headers));
  }

  @override
  Future<ReadResult> read(String id) async {
    if (!isLinkId(id)) return const ReadGone();
    final r = await _send('GET', _at('/api/b/$id'));
    if (r == null) return const ReadFailed(LinkTrouble.offline);
    if (r.status == 200 && r.headers.contentType?.mimeType == 'application/octet-stream') return ReadCopy(r.body);
    if (r.status == 410 && _isJson(r.headers)) return const ReadGone();
    return ReadFailed(_trouble(r.status, r.body, r.headers));
  }

  @override
  Future<StopResult> stop(String id, String stopToken) async {
    final r = await _send('DELETE', _at('/api/b/$id'), headers: {'Authorization': 'Bearer $stopToken'});
    if (r == null) return StopResult.offline;
    if (r.status == 204) return StopResult.stopped;
    if (r.status == 410 && _isJson(r.headers)) return StopResult.stopped;
    return _trouble(r.status, r.body, r.headers) == LinkTrouble.offline ? StopResult.offline : StopResult.failed;
  }
}
