import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'package:cryptography/cryptography.dart';
import 'package:flutter/services.dart';
import '../models/erp_models.dart';

class EncryptedSyncEnvelope {
  final int v;
  final String alg;
  final String? envelopeId;
  final String salt;
  final String iv;
  final String ciphertext;
  final SyncDeviceRole senderRole;
  final String senderDeviceId;
  final String exportedAt;

  const EncryptedSyncEnvelope({
    required this.v,
    required this.alg,
    this.envelopeId,
    required this.salt,
    required this.iv,
    required this.ciphertext,
    required this.senderRole,
    required this.senderDeviceId,
    required this.exportedAt,
  });

  factory EncryptedSyncEnvelope.fromJson(Map<String, dynamic> json) =>
      EncryptedSyncEnvelope(
        v: (json['v'] is num) ? (json['v'] as num).toInt() : 1,
        alg: (json['alg'] ?? 'AES-256-GCM').toString(),
        envelopeId: json['envelopeId']?.toString(),
        salt: (json['salt'] ?? '').toString(),
        iv: (json['iv'] ?? '').toString(),
        ciphertext: (json['ciphertext'] ?? '').toString(),
        senderRole: (json['senderRole'] ?? 'desktop').toString().toSyncDeviceRole(),
        senderDeviceId: (json['senderDeviceId'] ?? '').toString(),
        exportedAt: (json['exportedAt'] ?? '').toString(),
      );

  Map<String, dynamic> toJson() => {
        'v': v,
        'alg': alg,
        if (envelopeId != null) 'envelopeId': envelopeId,
        'salt': salt,
        'iv': iv,
        'ciphertext': ciphertext,
        'senderRole': senderRole.name,
        'senderDeviceId': senderDeviceId,
        'exportedAt': exportedAt,
      };
}

/// Wire-compatible cryptography module matching ledgr_desktop/src/services/sync/gmailSyncCrypto.ts:
/// - PBKDF2-HMAC-SHA256 (100,000 iterations, 16-byte salt -> 256-bit key)
/// - AES-256-GCM (12-byte IV, 16-byte authentication tag appended to ciphertext)
class SyncCrypto {
  SyncCrypto._();

  static const MethodChannel _nativeChannel = MethodChannel('com.ledgr.erp/crypto');

  static const int pbkdf2Iterations = 100000;
  static const int saltBytesLength = 16;
  static const int ivBytesLength = 12;
  static const int macBytesLength = 16;

  static String? extractAppsScriptDeploymentId(String url) {
    final match = RegExp(r'/macros/s/([^/?#]+)', caseSensitive: false).firstMatch(url);
    return match?.group(1);
  }

  /// Resolves the effective AES-256 sync passphrase for a Cloud Bridge URL.
  /// Matches gmailSyncCrypto.ts resolveEffectiveSyncKey byte-for-byte.
  static String resolveEffectiveSyncKey(String webAppUrl, [String? manualKey]) {
    final explicit = (manualKey ?? '').trim();
    if (explicit.isNotEmpty) return explicit;
    final depId = extractAppsScriptDeploymentId(webAppUrl.trim());
    if (depId == null || depId.isEmpty) return '';
    return 'ledgr-auto-aes256-v1::$depId::7f9e2b4c8d1a';
  }

  static Uint8List _randomBytes(int length) {
    final rnd = Random.secure();
    return Uint8List.fromList(List<int>.generate(length, (_) => rnd.nextInt(256)));
  }

  static Future<SecretKey> _deriveAesKey(String passphrase, List<int> salt) async {
    final pbkdf2 = Pbkdf2(
      macAlgorithm: Hmac.sha256(),
      iterations: pbkdf2Iterations,
      bits: 256,
    );
    return pbkdf2.deriveKeyFromPassword(
      password: passphrase,
      nonce: salt,
    );
  }

  static Future<EncryptedSyncEnvelope> encryptSyncPayload(
    String plaintextJson,
    String passphrase, {
    required SyncDeviceRole senderRole,
    required String senderDeviceId,
    required String exportedAt,
    bool runInIsolate = true,
  }) async {
    final salt = _randomBytes(saltBytesLength);
    final iv = _randomBytes(ivBytesLength);
    final envelopeIdBytes = _randomBytes(8);
    final envelopeId =
        envelopeIdBytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    final clearBytes = Uint8List.fromList(utf8.encode(plaintextJson));

    // Fast path on Android: hardware/Conscrypt C implementation via SecretKeyFactory + AES/GCM/NoPadding (<50ms)
    if (Platform.isAndroid) {
      try {
        final combined = await _nativeChannel.invokeMethod<Uint8List>(
          'encryptAesGcm',
          <String, dynamic>{
            'passphrase': passphrase,
            'plainBytes': clearBytes,
            'salt': salt,
            'iv': iv,
            'iterations': pbkdf2Iterations,
          },
        );
        if (combined != null && combined.isNotEmpty) {
          return EncryptedSyncEnvelope(
            v: 1,
            alg: 'AES-256-GCM',
            envelopeId: envelopeId,
            salt: base64Encode(salt),
            iv: base64Encode(iv),
            ciphertext: base64Encode(combined),
            senderRole: senderRole,
            senderDeviceId: senderDeviceId,
            exportedAt: exportedAt,
          );
        }
      } on MissingPluginException {
        // Unit test or headless engine fallback to pure Dart below.
      } on PlatformException catch (e) {
        if (e.code != 'UNSUPPORTED_ALG') {
          throw FormatException(e.message ?? 'Native encryption failed.');
        }
      }
    }

    Future<EncryptedSyncEnvelope> task() async {
      final secretKey = await _deriveAesKey(passphrase, salt);
      final cipher = AesGcm.with256bits();

      final secretBox = await cipher.encrypt(
        clearBytes,
        secretKey: secretKey,
        nonce: iv,
      );

      // WebCrypto AES-GCM appends the 16-byte auth tag immediately after ciphertext bytes.
      final combined = Uint8List(secretBox.cipherText.length + secretBox.mac.bytes.length)
        ..setRange(0, secretBox.cipherText.length, secretBox.cipherText)
        ..setRange(
          secretBox.cipherText.length,
          secretBox.cipherText.length + secretBox.mac.bytes.length,
          secretBox.mac.bytes,
        );

      return EncryptedSyncEnvelope(
        v: 1,
        alg: 'AES-256-GCM',
        envelopeId: envelopeId,
        salt: base64Encode(salt),
        iv: base64Encode(iv),
        ciphertext: base64Encode(combined),
        senderRole: senderRole,
        senderDeviceId: senderDeviceId,
        exportedAt: exportedAt,
      );
    }

    if (runInIsolate) {
      return Isolate.run(task);
    }
    return task();
  }

  static Future<String> decryptSyncPayload(
    EncryptedSyncEnvelope envelope,
    String passphrase, {
    bool runInIsolate = true,
  }) async {
    if (envelope.v != 1 || envelope.alg != 'AES-256-GCM') {
      throw const FormatException('Unsupported encrypted envelope version or algorithm.');
    }
    final salt = base64Decode(envelope.salt);
    final iv = base64Decode(envelope.iv);
    final combined = base64Decode(envelope.ciphertext);

    if (combined.length < macBytesLength) {
      throw const FormatException('Encrypted payload is truncated.');
    }

    // Fast path on Android: hardware/Conscrypt C implementation via SecretKeyFactory + AES/GCM/NoPadding (<50ms)
    if (Platform.isAndroid) {
      try {
        final plainBytes = await _nativeChannel.invokeMethod<Uint8List>(
          'decryptAesGcm',
          <String, dynamic>{
            'passphrase': passphrase,
            'combined': combined,
            'salt': salt,
            'iv': iv,
            'iterations': pbkdf2Iterations,
          },
        );
        if (plainBytes != null) {
          return utf8.decode(plainBytes);
        }
      } on MissingPluginException {
        // Unit test or headless engine fallback to pure Dart below.
      } on PlatformException catch (e) {
        if (e.code != 'UNSUPPORTED_ALG') {
          throw FormatException(e.message ?? 'Decryption failed (check passphrase).');
        }
      }
    }

    Future<String> task() async {
      final splitIdx = combined.length - macBytesLength;
      final cipherBytes = combined.sublist(0, splitIdx);
      final macBytes = combined.sublist(splitIdx);

      final secretKey = await _deriveAesKey(passphrase, salt);
      final cipher = AesGcm.with256bits();
      final box = SecretBox(cipherBytes, nonce: iv, mac: Mac(macBytes));
      final clear = await cipher.decrypt(box, secretKey: secretKey);
      return utf8.decode(clear);
    }

    if (runInIsolate) {
      return Isolate.run(task);
    }
    return task();
  }
}
