import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../../app/theme.dart';
import '../../core/crypto/qr_pairing.dart';
import '../../data/repositories/erp_repository.dart';

class CloudSyncSheet extends ConsumerStatefulWidget {
  const CloudSyncSheet({super.key});

  @override
  ConsumerState<CloudSyncSheet> createState() => _CloudSyncSheetState();
}

class _CloudSyncSheetState extends ConsumerState<CloudSyncSheet> {
  late TextEditingController _urlCtrl;
  late TextEditingController _keyCtrl;
  String? _statusMsg;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final cfg = ref.read(erpControllerProvider).db.settings.gmailSync;
    _urlCtrl = TextEditingController(text: cfg?.webAppUrl ?? '');
    _keyCtrl = TextEditingController(text: cfg?.secretKey ?? '');
  }

  @override
  void dispose() {
    _urlCtrl.dispose();
    _keyCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveConfig() async {
    await ref.read(erpControllerProvider.notifier).configureCloudSync(
          webAppUrl: _urlCtrl.text,
          secretKey: _keyCtrl.text,
          enabled: _urlCtrl.text.trim().isNotEmpty,
        );
  }

  Future<void> _openQrScanner() async {
    if (!(Platform.isAndroid || Platform.isIOS)) {
      // Desktop fallback: paste QR payload string directly
      final pasteCtrl = TextEditingController();
      final applied = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Paste Pairing QR / URL'),
          content: TextField(
            controller: pasteCtrl,
            decoration: const InputDecoration(
              hintText: 'LEDGR-SYNC-V1:... or https://script.google.com/.../exec',
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Apply')),
          ],
        ),
      );
      if (applied == true) {
        final decoded = await ref
            .read(erpControllerProvider.notifier)
            .applyScannedPairingQr(pasteCtrl.text);
        if (decoded != null && mounted) {
          setState(() {
            _urlCtrl.text = decoded.webAppUrl;
            _keyCtrl.text = decoded.secretKey ?? '';
            _statusMsg = 'Paired via QR payload! Ready to sync.';
          });
        } else if (mounted) {
          setState(() => _statusMsg = 'Invalid LedgR QR or Apps Script URL.');
        }
      }
      return;
    }

    final scanned = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => const _QrCameraScanPage()),
    );
    if (scanned == null || !mounted) return;
    final decoded =
        await ref.read(erpControllerProvider.notifier).applyScannedPairingQr(scanned);
    if (!mounted) return;
    if (decoded != null) {
      setState(() {
        _urlCtrl.text = decoded.webAppUrl;
        _keyCtrl.text = decoded.secretKey ?? '';
        _statusMsg = 'Paired from QR! Pulling/syncing cleanly...';
      });
      final outcome = await ref.read(erpControllerProvider.notifier).syncNowManual();
      if (mounted) setState(() => _statusMsg = outcome.message);
    } else {
      setState(() => _statusMsg = 'Scanned code is not a valid LedgR Cloud Bridge QR.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final appState = ref.watch(erpControllerProvider);
    final cfg = appState.db.settings.gmailSync;
    final pairingQrData = QrPairingCodec.isValidAppsScriptUrl(_urlCtrl.text)
        ? QrPairingCodec.encode(webAppUrl: _urlCtrl.text, secretKey: _keyCtrl.text)
        : '';

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: 16,
          right: 16,
          top: 16,
          bottom: 20 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  const Icon(Icons.cloud_sync_rounded, color: LedgRColors.cobalt),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Cloud Bridge Sync & QR Pair',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                    ),
                  ),
                  IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close)),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Wire-compatible with LedgR Desktop (PBKDF2 100k + AES-256-GCM + Drive Central Vault).',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _urlCtrl,
                decoration: const InputDecoration(
                  labelText: 'Apps Script Web App URL (/exec)',
                  hintText: 'https://script.google.com/macros/s/.../exec',
                ),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _keyCtrl,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Custom Passphrase (optional — leave blank for 1-Link Auto-Key)',
                ),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: LedgRColors.cobalt),
                    onPressed: _openQrScanner,
                    icon: const Icon(Icons.qr_code_scanner_rounded, size: 18),
                    label: Text(Platform.isAndroid ? 'Scan PC QR' : 'Paste QR Link'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _busy
                        ? null
                        : () async {
                            setState(() => _busy = true);
                            await _saveConfig();
                            final res = await ref
                                .read(erpControllerProvider.notifier)
                                .pingCloudBridge();
                            if (mounted) {
                              setState(() {
                                _busy = false;
                                _statusMsg = res.message;
                              });
                            }
                          },
                    icon: const Icon(Icons.wifi_tethering_rounded, size: 18),
                    label: const Text('Test Link'),
                  ),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: LedgRColors.emerald),
                    onPressed: _busy
                        ? null
                        : () async {
                            setState(() => _busy = true);
                            await _saveConfig();
                            final res = await ref
                                .read(erpControllerProvider.notifier)
                                .syncNowManual();
                            if (mounted) {
                              setState(() {
                                _busy = false;
                                _statusMsg = res.message;
                              });
                            }
                          },
                    icon: const Icon(Icons.sync_rounded, size: 18),
                    label: const Text('Sync Now'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _busy
                        ? null
                        : () async {
                            setState(() => _busy = true);
                            await _saveConfig();
                            final res = await ref
                                .read(erpControllerProvider.notifier)
                                .syncNowManual(pullVaultOnly: true);
                            if (mounted) {
                              setState(() {
                                _busy = false;
                                _statusMsg = res.message;
                              });
                            }
                          },
                    icon: const Icon(Icons.cloud_download_rounded, size: 18),
                    label: const Text('Pull Drive Vault'),
                  ),
                ],
              ),
              if (_statusMsg != null || cfg?.lastSyncSummary != null) ...[
                const SizedBox(height: 12),
                LedgRGlassCard(
                  padding: const EdgeInsets.all(10),
                  child: Text(
                    _statusMsg ?? cfg!.lastSyncSummary!,
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
              if (pairingQrData.isNotEmpty) ...[
                const SizedBox(height: 16),
                Center(
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: QrImageView(
                      data: pairingQrData,
                      version: QrVersions.auto,
                      size: 168,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Center(
                  child: TextButton.icon(
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: pairingQrData));
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Copied LEDGR-SYNC-V1 pairing code.')),
                      );
                    },
                    icon: const Icon(Icons.copy_rounded, size: 16),
                    label: const Text('Copy Pairing Payload'),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _QrCameraScanPage extends StatefulWidget {
  const _QrCameraScanPage();

  @override
  State<_QrCameraScanPage> createState() => _QrCameraScanPageState();
}

class _QrCameraScanPageState extends State<_QrCameraScanPage> {
  final MobileScannerController _controller = MobileScannerController(
    detectionSpeed: DetectionSpeed.noDuplicates,
    facing: CameraFacing.back,
    formats: const [BarcodeFormat.qrCode],
  );
  bool _handled = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _pasteFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim() ?? '';
    if (!mounted) return;
    if (text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Clipboard is empty. Copy the LEDGR-SYNC-V1 code or URL first.')),
      );
      return;
    }
    _handled = true;
    Navigator.pop(context, text);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Scan LedgR Sync QR'),
        actions: [
          IconButton(
            tooltip: 'Toggle Flash',
            icon: const Icon(Icons.flash_on_rounded),
            onPressed: () => _controller.toggleTorch(),
          ),
          IconButton(
            tooltip: 'Switch Camera',
            icon: const Icon(Icons.cameraswitch_rounded),
            onPressed: () => _controller.switchCamera(),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: MobileScanner(
                controller: _controller,
                errorBuilder: (context, error, child) {
                  final details = error.errorDetails?.message;
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.videocam_off_rounded, size: 48, color: Colors.orangeAccent),
                          const SizedBox(height: 12),
                          Text(
                            'Camera unavailable (${error.errorCode.name})',
                            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                            textAlign: TextAlign.center,
                          ),
                          if (details != null && details.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Text(
                              details,
                              style: const TextStyle(fontSize: 12, color: Colors.grey),
                              textAlign: TextAlign.center,
                            ),
                          ],
                          const SizedBox(height: 16),
                          Wrap(
                            spacing: 10,
                            runSpacing: 10,
                            alignment: WrapAlignment.center,
                            children: [
                              FilledButton.icon(
                                onPressed: () => _controller.start(),
                                icon: const Icon(Icons.refresh_rounded, size: 18),
                                label: const Text('Retry Camera'),
                              ),
                              OutlinedButton.icon(
                                onPressed: _pasteFromClipboard,
                                icon: const Icon(Icons.content_paste_rounded, size: 18),
                                label: const Text('Paste Pairing Code'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                },
                onDetect: (capture) {
                  if (_handled) return;
                  for (final b in capture.barcodes) {
                    final raw = b.rawValue;
                    if (raw != null && raw.trim().isNotEmpty) {
                      _handled = true;
                      Navigator.pop(context, raw.trim());
                      break;
                    }
                  }
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _pasteFromClipboard,
                  icon: const Icon(Icons.content_paste_rounded, size: 18),
                  label: const Text('Paste LEDGR-SYNC-V1 / URL from Clipboard'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
