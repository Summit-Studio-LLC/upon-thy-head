import CryptoKit
import DeviceCheck
import Flutter
import Foundation
import Security

/// Proof that a request to make a link comes from this app, for lib/share/proof.dart, on
/// `upon_thy_head/proof` (website/PROTOCOL.md §4, "Proof of the app"). Apple's App Attest: attest
/// a key once, then sign each later request with an assertion from that key. The key id and the
/// service's key pass are kept here in the Keychain, on this device only, and only after the
/// service has accepted the attestation.
/// Nothing here logs client data, a key id, a key pass, an attestation, an assertion or an error.
///
///  - `prove` {clientData, project?} → {platform: "ios", keyId, attestation (base64)} for a new
///    key, or {platform: "ios", keyId, key, assertion (base64)} when the kept key still has more
///    than a day left, or nil where App Attest is not supported (the simulator) or fails.
///    `project` is for Android and is ignored here.
///  - `keep` {keyId, key, expires} replaces the Keychain item with the key pass the service gave
///  - `forget` {keyId} deletes that item if it still holds that key, so the next proof attests a new
///    key (a key kept since, by another create, is left alone)
enum ProofChannel {
  static let service = "dev.summitstudio.uponThyHead.proof"

  static func register(messenger: FlutterBinaryMessenger) {
    // the previous version kept a pass under the account "pass"; drop it on the way up
    SecItemDelete(itemQuery(account: "pass") as CFDictionary)
    let c = FlutterMethodChannel(name: "upon_thy_head/proof", binaryMessenger: messenger)
    c.setMethodCallHandler(handle)
  }

  static func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    switch call.method {
    case "prove":
      #if targetEnvironment(simulator)
      // App Attest does not exist on the simulator. Nil means no proof, not an error.
      result(nil)
      #else
      let a = call.arguments as? [String: Any] ?? [:]
      guard let clientData = a["clientData"] as? String else { return result(nil) }
      prove(clientData) { answer in DispatchQueue.main.async { result(answer) } }
      #endif
    case "keep":
      let a = call.arguments as? [String: Any] ?? [:]
      guard let keyId = a["keyId"] as? String, let key = a["key"] as? String, let expires = unixSeconds(a["expires"]) else {
        return result(nil)
      }
      store(keyId: keyId, key: key, expires: expires)
      result(nil)
    case "forget":
      let a = call.arguments as? [String: Any] ?? [:]
      if let keyId = a["keyId"] as? String { forget(keyId) }
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  #if !targetEnvironment(simulator)
  private static func prove(_ clientData: String, done: @escaping ([String: String]?) -> Void) {
    let attest = DCAppAttestService.shared
    guard attest.isSupported else { return done(nil) }
    let hash = Data(SHA256.hash(data: Data(clientData.utf8)))
    if let kept = readKept(), kept.expires > Int(Date().timeIntervalSince1970) + 24 * 60 * 60 {
      attest.generateAssertion(kept.keyId, clientDataHash: hash) { assertion, error in
        if let error = error {
          // the key is gone, for example after a reinstall or a restore: drop it and attest a new one now
          if isInvalidKey(error) {
            forget(kept.keyId)
            attestNewKey(attest, hash: hash, done: done)
            return
          }
          return done(nil)
        }
        guard let assertion = assertion else { return done(nil) }
        done(["platform": "ios", "keyId": kept.keyId, "key": kept.key, "assertion": assertion.base64EncodedString()])
      }
      return
    }
    attestNewKey(attest, hash: hash, done: done)
  }

  // Nothing is stored here, and a key already kept is left in place. The new key is kept only
  // when the service accepts it (`keep`); a failed attestation must not throw the old one away.
  private static func attestNewKey(_ attest: DCAppAttestService, hash: Data, done: @escaping ([String: String]?) -> Void) {
    attest.generateKey { keyId, error in
      guard let keyId = keyId, error == nil else { return done(nil) }
      attest.attestKey(keyId, clientDataHash: hash) { attestation, error in
        guard let attestation = attestation, error == nil else { return done(nil) }
        done(["platform": "ios", "keyId": keyId, "attestation": attestation.base64EncodedString()])
      }
    }
  }

  private static func isInvalidKey(_ error: Error) -> Bool {
    if let dc = error as? DCError, dc.code == .invalidKey { return true }
    let ns = error as NSError
    return ns.domain == DCError.errorDomain && ns.code == DCError.Code.invalidKey.rawValue
  }

  private struct Kept {
    let keyId: String
    let key: String
    let expires: Int
  }

  private static func readKept() -> Kept? {
    guard let data = keptData(),
          let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
          let keyId = json["keyId"] as? String,
          let key = json["key"] as? String,
          let expires = unixSeconds(json["expires"]) else { return nil }
    return Kept(keyId: keyId, key: key, expires: expires)
  }
  #endif

  /// Delete the kept item only while it still holds [keyId]: an answer that arrives late about an
  /// older key must not throw away a newer one.
  private static func forget(_ keyId: String) {
    guard let data = keptData(),
          let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
          json["keyId"] as? String == keyId else { return }
    SecItemDelete(itemQuery(account: "key") as CFDictionary)
  }

  private static func keptData() -> Data? {
    var q = itemQuery(account: "key")
    q[kSecReturnData as String] = true
    q[kSecMatchLimit as String] = kSecMatchLimitOne
    var out: CFTypeRef?
    guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess else { return nil }
    return out as? Data
  }

  private static func itemQuery(account: String) -> [String: Any] {
    [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: account]
  }

  private static func store(keyId: String, key: String, expires: Int) {
    let body: [String: Any] = ["keyId": keyId, "key": key, "expires": expires]
    guard let data = try? JSONSerialization.data(withJSONObject: body) else { return }
    let q = itemQuery(account: "key")
    SecItemDelete(q as CFDictionary)
    var add = q
    add[kSecValueData as String] = data
    // this device only, so a backup never restores the key onto another phone
    add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
    SecItemAdd(add as CFDictionary, nil)
  }

  /// A Dart int arrives as an Int or an NSNumber. A bool is an NSNumber too, and is not a time.
  private static func unixSeconds(_ value: Any?) -> Int? {
    if let n = value as? Int { return n }
    guard let n = value as? NSNumber else { return nil }
    if CFGetTypeID(n) == CFBooleanGetTypeID() { return nil }
    return Int(truncatingIfNeeded: n.int64Value)
  }
}
