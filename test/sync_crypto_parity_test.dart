import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledgr_flutter/core/crypto/qr_pairing.dart';
import 'package:ledgr_flutter/core/crypto/sync_crypto.dart';
import 'package:ledgr_flutter/core/models/erp_models.dart';

void main() {
  group('SyncCrypto & QrPairingCodec', () {
    test('auto-key derivation matches LedgR Desktop deployment ID contract', () {
      const url = 'https://script.google.com/macros/s/AKfycbxTestDeploy123/exec';
      expect(
        SyncCrypto.resolveEffectiveSyncKey(url, ''),
        'ledgr-auto-aes256-v1::AKfycbxTestDeploy123::7f9e2b4c8d1a',
      );
      expect(SyncCrypto.resolveEffectiveSyncKey(url, 'custom-secret'), 'custom-secret');
    });

    test('PBKDF2 100k + AES-256-GCM encrypt/decrypt round-trip succeeds', () async {
      const payload = '{"ledgers":[{"id":"LED-01"}],"total":1234.56}';
      const secret = 'ledgr-auto-aes256-v1::AKfycbxTestDeploy123::7f9e2b4c8d1a';

      final env = await SyncCrypto.encryptSyncPayload(
        payload,
        secret,
        senderRole: SyncDeviceRole.android,
        senderDeviceId: 'dev-test-01',
        exportedAt: '2026-12-13T10:00:00.000Z',
        runInIsolate: false,
      );

      expect(env.v, 1);
      expect(env.alg, 'AES-256-GCM');
      final decrypted = await SyncCrypto.decryptSyncPayload(
        env,
        secret,
        runInIsolate: false,
      );
      expect(decrypted, payload);
    });

    test('QR pairing codec encodes and decodes LEDGR-SYNC-V1 and raw URLs', () {
      const url = 'https://script.google.com/macros/s/AKfycbxQrTest/exec';
      expect(QrPairingCodec.encode(webAppUrl: url), url);

      final encodedWithKey = QrPairingCodec.encode(
        webAppUrl: url,
        secretKey: 'my-key',
      );
      expect(encodedWithKey.startsWith(QrPairingCodec.prefix), true);

      final decoded = QrPairingCodec.decode(encodedWithKey);
      expect(decoded, isNotNull);
      expect(decoded!.webAppUrl, url);
      expect(decoded.secretKey, 'my-key');

      expect(QrPairingCodec.decode('http://insecure.example.com/exec'), isNull);
    });

    test('decrypts genuine Node/WebCrypto PBKDF2-100k AES-256-GCM vector byte-for-byte', () async {
      final saltB64 = base64Encode(List<int>.generate(16, (i) => i + 1));
      final ivB64 = base64Encode(List<int>.generate(12, (i) => i + 11));
      final env = EncryptedSyncEnvelope(
        v: 1,
        alg: 'AES-256-GCM',
        salt: saltB64,
        iv: ivB64,
        ciphertext: '7Qka++2/C2TZnGiJRM84u7h1HmBs8Kil787JHAeRePLMUrs/7UX0awKeilMlTg==',
        senderRole: SyncDeviceRole.desktop,
        senderDeviceId: 'pc-1',
        exportedAt: '2026-12-13T00:00:00.000Z',
      );
      final decrypted = await SyncCrypto.decryptSyncPayload(
        env,
        'ledgr-auto-aes256-v1::AKfycbxTestDeploy123::7f9e2b4c8d1a',
        runInIsolate: false,
      );
      expect(decrypted, '{"v":"from-desktop-webcrypto"}');
    });
  });
}
