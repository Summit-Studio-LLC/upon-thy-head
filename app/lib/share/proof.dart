import 'dart:async';

import 'package:flutter/services.dart';

/// Proof that a request to make a link comes from this app (website/PROTOCOL.md §4, "Proof of the
/// app"): Apple's App Attest on iPhone and iPad, Google's Play Integrity (standard request) on
/// Android, on `upon_thy_head/proof` (ios/Runner/Proof.swift, android …/ProofChannel.kt). Each create
/// is proven on its own, bound to a fresh challenge and the locked bytes. On iOS the native side
/// keeps one attested key and the service's key pass for it in the Keychain, so a phone attests a
/// key once and then only signs assertions with it. Nothing here is logged: no challenge, key id,
/// attestation, assertion, key pass or token.
abstract class AppProver {
  /// Proof for [clientData] (the binding of a challenge to the locked bytes), as the fields of the
  /// create's `proof` besides `challenge`:
  ///  - iOS, a new key: `platform`, `keyId`, `attestation`
  ///  - iOS, the kept key: `platform`, `keyId`, `key` (its key pass), `assertion`
  ///  - Android: `platform`, `token`
  /// or null where none can be had: the simulator, a phone without App Attest, Android with no Cloud
  /// project to ask with ([androidProject] null), Play not installed or refusing.
  Future<Map<String, String>?> prove(String clientData, {String? androidProject});

  /// Keep the key pass the service gave for the newly attested key [keyId] (iOS; nothing on Android).
  Future<void> keep({required String keyId, required String key, required DateTime expires});

  /// Forget the kept key [keyId] and its key pass, so the next proof attests a new key. A key kept
  /// since under another id is left alone.
  Future<void> forget(String keyId);
}

class NativeAppProver implements AppProver {
  const NativeAppProver();
  static const _channel = MethodChannel('upon_thy_head/proof');

  @override
  Future<Map<String, String>?> prove(String clientData, {String? androidProject}) async {
    try {
      final r = await _channel.invokeMapMethod<String, String>('prove', {'clientData': clientData, 'project': androidProject});
      return r == null || r.isEmpty ? null : r;
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  @override
  Future<void> keep({required String keyId, required String key, required DateTime expires}) async {
    try {
      await _channel.invokeMethod<void>('keep', {'keyId': keyId, 'key': key, 'expires': expires.millisecondsSinceEpoch ~/ 1000});
    } on PlatformException {
      // a key pass not kept only means a new key is attested next time
    } on MissingPluginException {
      // the same
    }
  }

  @override
  Future<void> forget(String keyId) async {
    try {
      await _channel.invokeMethod<void>('forget', {'keyId': keyId});
    } on PlatformException {
      // nothing kept to forget
    } on MissingPluginException {
      // the same
    }
  }
}
