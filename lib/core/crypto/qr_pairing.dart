import 'dart:convert';

class PairingQrPayload {
  final String webAppUrl;
  final String? secretKey;
  final String? updateUrl;

  const PairingQrPayload({
    required this.webAppUrl,
    this.secretKey,
    this.updateUrl,
  });
}

class QrPairingCodec {
  QrPairingCodec._();

  static const String prefix = 'LEDGR-SYNC-V1:';

  static bool isValidAppsScriptUrl(String url) {
    final uri = Uri.tryParse(url.trim());
    if (uri == null || uri.scheme.toLowerCase() != 'https') return false;
    final host = uri.host.toLowerCase();
    return host == 'script.google.com' || host == 'script.googleusercontent.com';
  }

  static String encode({
    required String webAppUrl,
    String? secretKey,
    String? updateUrl,
  }) {
    final cleanUrl = webAppUrl.trim();
    final cleanKey = (secretKey ?? '').trim();
    final cleanUp = (updateUrl ?? '').trim();

    if (cleanKey.isEmpty && cleanUp.isEmpty) {
      return cleanUrl;
    }

    final map = <String, dynamic>{
      'u': cleanUrl,
      if (cleanKey.isNotEmpty) 'k': cleanKey,
      if (cleanUp.isNotEmpty) 'up': cleanUp,
    };
    final b64 = base64Encode(utf8.encode(jsonEncode(map)));
    return '$prefix$b64';
  }

  static PairingQrPayload? decode(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;

    if (trimmed.startsWith(prefix)) {
      final b64 = trimmed.substring(prefix.length).trim();
      try {
        final normalized = base64.normalize(b64);
        final decoded = utf8.decode(base64Decode(normalized));
        final parsed = jsonDecode(decoded);
        if (parsed is Map) {
          final url = (parsed['u'] ?? '').toString().trim();
          if (!isValidAppsScriptUrl(url)) return null;
          return PairingQrPayload(
            webAppUrl: url,
            secretKey: parsed['k']?.toString(),
            updateUrl: parsed['up']?.toString(),
          );
        }
      } catch (_) {
        return null;
      }
      return null;
    }

    if (isValidAppsScriptUrl(trimmed)) {
      return PairingQrPayload(webAppUrl: trimmed);
    }

    // Fallback: raw JSON payload
    try {
      final parsed = jsonDecode(trimmed);
      if (parsed is Map) {
        final url = (parsed['u'] ?? parsed['webAppUrl'] ?? '').toString().trim();
        if (!isValidAppsScriptUrl(url)) return null;
        return PairingQrPayload(
          webAppUrl: url,
          secretKey: (parsed['k'] ?? parsed['secretKey'])?.toString(),
          updateUrl: (parsed['up'] ?? parsed['updateUrl'])?.toString(),
        );
      }
    } catch (_) {
      return null;
    }
    return null;
  }
}
