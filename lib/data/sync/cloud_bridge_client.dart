import 'dart:async';
import 'dart:convert';
import 'dart:io';
import '../../core/crypto/qr_pairing.dart';
import '../../core/crypto/sync_crypto.dart';
import '../../core/models/erp_models.dart';
import '../db/legacy_importer.dart';
import 'sync_merger.dart';

class CloudPingResult {
  final bool ok;
  final String message;
  final bool pendingFromPeer;
  final bool unifiedBridge;
  final bool supportsAtomicSync;
  final bool supportsCentralVault;
  final bool supportsTurboSync;
  final String? vaultUpdatedAt;
  final String? bridgeVersion;

  const CloudPingResult({
    required this.ok,
    required this.message,
    this.pendingFromPeer = false,
    this.unifiedBridge = false,
    this.supportsAtomicSync = false,
    this.supportsCentralVault = false,
    this.supportsTurboSync = false,
    this.vaultUpdatedAt,
    this.bridgeVersion,
  });
}

class CloudSyncOutcome {
  final bool ok;
  final String message;
  final String syncedAt;
  final bool pulledEnvelope;
  final bool shreddedPeerEnvelope;
  final bool pushedEnvelope;
  final bool vaultUpdated;
  final String? vaultUpdatedAt;
  final ErpDatabaseState? mergedState;
  final SyncMergeStats? mergeStats;
  final List<SyncDuplicateGroup> duplicateGroups;

  const CloudSyncOutcome({
    required this.ok,
    required this.message,
    required this.syncedAt,
    this.pulledEnvelope = false,
    this.shreddedPeerEnvelope = false,
    this.pushedEnvelope = false,
    this.vaultUpdated = false,
    this.vaultUpdatedAt,
    this.mergedState,
    this.mergeStats,
    this.duplicateGroups = const [],
  });
}

/// Wire-compatible REST client for LedgR_Cloud_Bridge (v2.0+ & v2.3.0 Turbo).
/// Handles Google Apps Script HTTP POST 302 redirects into GET script.googleusercontent.com.
class CloudBridgeClient {
  static const Duration requestTimeout = Duration(seconds: 18);
  static const Duration pingTimeout = Duration(seconds: 8);

  static Future<Map<String, dynamic>> postToBridge(
    String webAppUrl,
    Map<String, dynamic> body, {
    Duration timeout = requestTimeout,
  }) async {
    final trimmed = webAppUrl.trim();
    if (!QrPairingCodec.isValidAppsScriptUrl(trimmed)) {
      throw const FormatException(
        'Sync URL must be a valid https://script.google.com/... Web App URL.',
      );
    }

    final client = HttpClient()..connectionTimeout = timeout;
    try {
      final uri = Uri.parse(trimmed);
      final req = await client.postUrl(uri).timeout(timeout);
      req.followRedirects = false;
      req.headers.set(HttpHeaders.contentTypeHeader, 'text/plain;charset=utf-8');
      req.add(utf8.encode(jsonEncode(body)));

      var res = await req.close().timeout(timeout);

      // Google Apps Script returns 302 redirecting to script.googleusercontent.com
      var redirects = 0;
      while ((res.statusCode == 301 ||
              res.statusCode == 302 ||
              res.statusCode == 303 ||
              res.statusCode == 307 ||
              res.statusCode == 308) &&
          redirects < 5) {
        final location = res.headers.value(HttpHeaders.locationHeader);
        await res.drain<void>();
        if (location == null || location.isEmpty) break;
        final nextUri = uri.resolve(location);
        final nextReq = await client.getUrl(nextUri).timeout(timeout);
        nextReq.followRedirects = false;
        res = await nextReq.close().timeout(timeout);
        redirects += 1;
      }

      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw HttpException('Cloud Bridge returned HTTP ${res.statusCode}.');
      }

      final text = await res.transform(utf8.decoder).join().timeout(timeout);
      dynamic parsed;
      try {
        parsed = jsonDecode(text);
      } catch (_) {
        throw const FormatException(
          'Received HTML instead of JSON. Ensure Apps Script Web App Access is "Anyone".',
        );
      }

      if (parsed is! Map) {
        throw const FormatException('Invalid JSON payload from Cloud Bridge.');
      }
      final map = Map<String, dynamic>.from(parsed);
      if (map['ok'] != true) {
        throw Exception((map['error'] ?? 'Cloud Bridge rejected the request.').toString());
      }
      return map;
    } on TimeoutException {
      throw TimeoutException('Cloud Bridge timed out. Check your internet connection.');
    } finally {
      client.close(force: true);
    }
  }

  static Future<CloudPingResult> ping(GmailSyncConfig config) async {
    final url = config.webAppUrl.trim();
    if (url.isEmpty) {
      return const CloudPingResult(
        ok: false,
        message: 'Paste or scan your Google Apps Script Web App URL first.',
      );
    }
    final secret = SyncCrypto.resolveEffectiveSyncKey(url, config.secretKey);
    if (secret.length < 4) {
      return const CloudPingResult(ok: false, message: 'Invalid Apps Script Web App URL.');
    }

    try {
      final res = await postToBridge(
        url,
        {
          'action': 'ping',
          'secret': secret,
          'role': config.deviceRole.name,
        },
        timeout: pingTimeout,
      );
      final pending = res['pendingFromPeer'] == true;
      final peerLabel = config.deviceRole == SyncDeviceRole.android ? 'Desktop PC' : 'Android';
      final version = res['version']?.toString();
      return CloudPingResult(
        ok: true,
        pendingFromPeer: pending,
        unifiedBridge: res['unifiedBridge'] == true ||
            res['supportsUpdates'] == true ||
            res['service'] == 'LedgR_Cloud_Bridge',
        supportsAtomicSync: res['supportsAtomicSync'] == true,
        supportsCentralVault: res['supportsCentralVault'] == true,
        supportsTurboSync: res['supportsTurboSync'] == true,
        vaultUpdatedAt: res['vaultUpdatedAt']?.toString(),
        bridgeVersion: version,
        message: pending
            ? 'Connected! Update from $peerLabel is ready to merge.'
            : 'Connected to LedgR Cloud Bridge · AES-256-GCM active.',
      );
    } catch (e) {
      return CloudPingResult(ok: false, message: e.toString());
    }
  }

  static Future<CloudSyncOutcome> syncTwoWay({
    required GmailSyncConfig config,
    required ErpDatabaseState localDb,
    required bool canPush,
    bool pullOnly = false,
    bool saveVault = true,
  }) async {
    final syncedAt = DateTime.now().toUtc().toIso8601String();
    final url = config.webAppUrl.trim();
    final secret = SyncCrypto.resolveEffectiveSyncKey(url, config.secretKey);

    if (!config.enabled || url.isEmpty || secret.isEmpty) {
      return CloudSyncOutcome(
        ok: false,
        message: 'Cloud Sync is not configured yet.',
        syncedAt: syncedAt,
      );
    }

    final shouldPush = canPush && !pullOnly;
    final shouldSaveVault = shouldPush && saveVault;
    var workingDb = localDb;
    var pulledEnvelope = false;
    var shreddedPeer = false;
    var pushedEnvelope = false;
    var vaultUpdated = false;
    String? vaultUpdatedAt;
    SyncMergeStats? mergeStats;
    var duplicateGroups = const <SyncDuplicateGroup>[];

    try {
      EncryptedSyncEnvelope? outgoing;
      if (shouldPush) {
        final cleanJson = jsonEncode(SyncMerger.sanitizeForSyncTransfer(workingDb).toJson());
        outgoing = await SyncCrypto.encryptSyncPayload(
          cleanJson,
          secret,
          senderRole: config.deviceRole,
          senderDeviceId: config.deviceId,
          exportedAt: syncedAt,
        );
      }

      try {
        final atomicRes = await postToBridge(url, {
          'action': 'sync',
          'secret': secret,
          'role': config.deviceRole.name,
          'autoShred': config.autoShred,
          'push': shouldPush,
          'saveVault': shouldSaveVault,
          if (outgoing != null) 'envelope': outgoing.toJson(),
        });

        pushedEnvelope = atomicRes['pushed'] == true;
        shreddedPeer = atomicRes['shreddedPeer'] == true;
        vaultUpdated = atomicRes['vaultUpdated'] == true;
        vaultUpdatedAt = atomicRes['vaultUpdatedAt']?.toString();

        if (atomicRes['hasEnvelope'] == true && atomicRes['envelope'] is Map) {
          final env = EncryptedSyncEnvelope.fromJson(
            Map<String, dynamic>.from(atomicRes['envelope'] as Map),
          );
          final decryptedJson = await SyncCrypto.decryptSyncPayload(env, secret);
          final remoteState = LegacyJsonImporter.parseAndMigrateJson(decryptedJson);
          final merged = SyncMerger.mergeDatabaseStates(workingDb, remoteState);
          workingDb = merged.mergedState;
          mergeStats = merged.stats;
          duplicateGroups = merged.duplicateGroups;
          pulledEnvelope = true;

          // If concurrent edits or voucher renumbering occurred, publish reconciled state cleanly
          if (shouldPush &&
              (merged.stats.totalChanges > 0 || merged.stats.vouchersRenumbered > 0)) {
            final reconciledJson =
                jsonEncode(SyncMerger.sanitizeForSyncTransfer(workingDb).toJson());
            final reconciledEnv = await SyncCrypto.encryptSyncPayload(
              reconciledJson,
              secret,
              senderRole: config.deviceRole,
              senderDeviceId: config.deviceId,
              exportedAt: DateTime.now().toUtc().toIso8601String(),
            );
            final pushReconciled = await postToBridge(url, {
              'action': 'push',
              'secret': secret,
              'role': config.deviceRole.name,
              'saveVault': true,
              'envelope': reconciledEnv.toJson(),
            });
            pushedEnvelope = true;
            if (pushReconciled['vaultUpdated'] == true) {
              vaultUpdated = true;
              vaultUpdatedAt = pushReconciled['vaultUpdatedAt']?.toString() ?? vaultUpdatedAt;
            }
          }
        }
      } catch (err) {
        final msg = err.toString().toLowerCase();
        if (!msg.contains('unknown action')) rethrow;

        // Legacy v2.0 fallback: pull -> parallel(shred, push)
        final pullRes = await postToBridge(url, {
          'action': 'pull',
          'secret': secret,
          'role': config.deviceRole.name,
        });
        if (pullRes['hasEnvelope'] == true && pullRes['envelope'] is Map) {
          final env = EncryptedSyncEnvelope.fromJson(
            Map<String, dynamic>.from(pullRes['envelope'] as Map),
          );
          final decryptedJson = await SyncCrypto.decryptSyncPayload(env, secret);
          final remoteState = LegacyJsonImporter.parseAndMigrateJson(decryptedJson);
          final merged = SyncMerger.mergeDatabaseStates(workingDb, remoteState);
          workingDb = merged.mergedState;
          mergeStats = merged.stats;
          duplicateGroups = merged.duplicateGroups;
          pulledEnvelope = true;

          if (config.autoShred) {
            await postToBridge(url, {
              'action': 'shred',
              'secret': secret,
              'role': config.deviceRole.name,
            });
            shreddedPeer = true;
          }
        }

        if (shouldPush) {
          final finalEnv = await SyncCrypto.encryptSyncPayload(
            jsonEncode(SyncMerger.sanitizeForSyncTransfer(workingDb).toJson()),
            secret,
            senderRole: config.deviceRole,
            senderDeviceId: config.deviceId,
            exportedAt: DateTime.now().toUtc().toIso8601String(),
          );
          await postToBridge(url, {
            'action': 'push',
            'secret': secret,
            'role': config.deviceRole.name,
            'saveVault': shouldSaveVault,
            'envelope': finalEnv.toJson(),
          });
          pushedEnvelope = true;
        }
      }

      final parts = <String>[];
      if (pulledEnvelope && mergeStats != null) {
        parts.add(
          mergeStats.totalChanges > 0
              ? 'Merged ${mergeStats.totalChanges} remote change(s)'
              : 'Checked remote (no new delta)',
        );
      }
      if (pushedEnvelope) parts.add('Pushed snapshot');
      if (vaultUpdated) parts.add('Vault updated');

      return CloudSyncOutcome(
        ok: true,
        message: parts.isEmpty ? 'Already in sync.' : parts.join(' · '),
        syncedAt: syncedAt,
        pulledEnvelope: pulledEnvelope,
        shreddedPeerEnvelope: shreddedPeer,
        pushedEnvelope: pushedEnvelope,
        vaultUpdated: vaultUpdated,
        vaultUpdatedAt: vaultUpdatedAt,
        mergedState: pulledEnvelope ? workingDb : null,
        mergeStats: mergeStats,
        duplicateGroups: duplicateGroups,
      );
    } catch (e) {
      return CloudSyncOutcome(
        ok: false,
        message: e.toString().replaceFirst('Exception: ', ''),
        syncedAt: syncedAt,
      );
    }
  }

  static Future<CloudSyncOutcome> pullCentralVault({
    required GmailSyncConfig config,
    required ErpDatabaseState localDb,
  }) async {
    final syncedAt = DateTime.now().toUtc().toIso8601String();
    final url = config.webAppUrl.trim();
    final secret = SyncCrypto.resolveEffectiveSyncKey(url, config.secretKey);
    if (url.isEmpty || secret.isEmpty) {
      return CloudSyncOutcome(
        ok: false,
        message: 'Configure Cloud Bridge URL first.',
        syncedAt: syncedAt,
      );
    }

    try {
      final res = await postToBridge(url, {
        'action': 'vault_pull',
        'secret': secret,
        'role': config.deviceRole.name,
      });

      if (res['hasVault'] != true || res['envelope'] is! Map) {
        return CloudSyncOutcome(
          ok: false,
          message: 'No Central Vault found yet. Sync from your PC first to seed the Vault.',
          syncedAt: syncedAt,
        );
      }

      final env = EncryptedSyncEnvelope.fromJson(
        Map<String, dynamic>.from(res['envelope'] as Map),
      );
      final jsonText = await SyncCrypto.decryptSyncPayload(env, secret);
      final remote = LegacyJsonImporter.parseAndMigrateJson(jsonText);
      final merged = SyncMerger.mergeDatabaseStates(localDb, remote);

      return CloudSyncOutcome(
        ok: true,
        message: 'Restored & merged from Drive Central Vault (${merged.stats.totalChanges} change(s)).',
        syncedAt: syncedAt,
        pulledEnvelope: true,
        vaultUpdatedAt: res['vaultUpdatedAt']?.toString(),
        mergedState: merged.mergedState,
        mergeStats: merged.stats,
        duplicateGroups: merged.duplicateGroups,
      );
    } catch (e) {
      return CloudSyncOutcome(
        ok: false,
        message: e.toString().replaceFirst('Exception: ', ''),
        syncedAt: syncedAt,
      );
    }
  }
}
