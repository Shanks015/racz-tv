import 'package:flutter/foundation.dart';

class NavigationDecision {
  const NavigationDecision({
    required this.allowed,
    this.reason,
  });

  final bool allowed;
  final String? reason;
}

/// Evaluates WebView navigation, subresource, download, and popup requests
/// for Vidy playback. Blocks third-party scripts/iframes, downloads, and
/// non-HTTP(S) links by default while allowing vidy.st, required DDoS-Guard
/// hosts, and HLS video segments/captions/stream APIs.
abstract final class VidyNavigationGuard {
  static const Set<String> _mainFrameHosts = {
    'localhost',
    'vidy.st',
  };

  /// Strict host allowlist for iframe subframes and executable scripts.
  static const Set<String> _scriptAndFrameHosts = {
    'localhost',
    'vidy.st',
    'ddos-guard.net',
  };

  /// Metadata / stream source JSON APIs used by vidy.st's Next.js player
  /// (never allowed for HTML document or script/iframe execution).
  static const Set<String> _streamApiHosts = {
    'wecollege.net',
  };

  static const Set<String> _blockedAdHosts = {
    'doubleclick.net',
    'googlesyndication.com',
    'googleadservices.com',
    'popads.net',
    'popcash.net',
    'propellerads.com',
    'adsterra.com',
    'exoclick.com',
    'juicyads.com',
    'trafficjunky.net',
    'gurlleviter.cyou',
  };

  static const Set<String> _blockedScriptPaths = {
    '/scripts/vidy.js',
  };

  static const Set<String> _suspiciousAdTlds = {
    '.cfd',
    '.rest',
    '.cyou',
  };

  static const Set<String> _downloadExtensions = {
    '.apk',
    '.xapk',
    '.apks',
    '.exe',
    '.msi',
    '.dmg',
    '.pkg',
    '.bat',
    '.cmd',
    '.ps1',
    '.vbs',
    '.sh',
    '.deb',
    '.rpm',
    '.ipa',
    '.zip',
    '.rar',
    '.7z',
    '.tar',
    '.gz',
  };

  static const Set<String> _scriptOrDocExtensions = {
    '.js',
    '.mjs',
    '.cjs',
    '.html',
    '.htm',
    '.php',
    '.asp',
    '.aspx',
    '.jsp',
  };

  static const Set<String> _blockedFetchDests = {
    'script',
    'iframe',
    'frame',
    'fencedframe',
    'document',
    'object',
    'embed',
    'worker',
    'sharedworker',
    'serviceworker',
  };

  /// Evaluates top-level and subframe (`<iframe>`) document navigations.
  static NavigationDecision evaluate({
    required Uri? uri,
    required bool isForMainFrame,
  }) {
    if (uri == null) {
      return const NavigationDecision(allowed: false, reason: 'null_uri');
    }

    final rawLower = uri.toString().trim().toLowerCase();
    if (rawLower == 'about:blank') {
      return isForMainFrame
          ? const NavigationDecision(allowed: true)
          : const NavigationDecision(
              allowed: false,
              reason: 'blank_subframe',
            );
    }

    final scheme = uri.scheme.toLowerCase();
    if (scheme != 'https' && scheme != 'http') {
      _logBlocked('Blocked non-http link', uri, isForMainFrame);
      return const NavigationDecision(allowed: false, reason: 'non_http_scheme');
    }

    final host = uri.host.toLowerCase();
    if (host.isEmpty) {
      return const NavigationDecision(allowed: false, reason: 'empty_host');
    }

    if (scheme == 'http' && host != 'localhost') {
      _logBlocked('Blocked insecure http navigation', uri, isForMainFrame);
      return const NavigationDecision(allowed: false, reason: 'insecure_http');
    }

    if (_matchesAnyDomain(host, _blockedAdHosts)) {
      _logBlocked('Blocked ad/phishing host', uri, isForMainFrame);
      return const NavigationDecision(allowed: false, reason: 'ad_host');
    }

    if (_hasAnyExtension(uri.path, _downloadExtensions)) {
      _logBlocked('Blocked file download navigation', uri, isForMainFrame);
      return const NavigationDecision(
        allowed: false,
        reason: 'download_blocked',
      );
    }

    if (isForMainFrame) {
      final allowedMain = _matchesAnyDomain(host, _mainFrameHosts);
      if (!allowedMain) {
        _logBlocked('Blocked main-frame redirect', uri, true);
        return const NavigationDecision(
          allowed: false,
          reason: 'external_main_frame',
        );
      }
      return const NavigationDecision(allowed: true);
    }

    // Strict default-deny for third-party iframes: only vidy.st, DDoS-Guard,
    // and localhost are permitted.
    if (!_matchesAnyDomain(host, _scriptAndFrameHosts)) {
      _logBlocked('Blocked third-party iframe', uri, false);
      return const NavigationDecision(
        allowed: false,
        reason: 'third_party_iframe',
      );
    }

    return const NavigationDecision(allowed: true);
  }

  /// Evaluates WebView subresource requests.
  ///
  /// Never allows third-party URLs merely because of their file extension or
  /// `/vd/` path; relies on first-party/infra allowlists, verified stream CDN
  /// hosts, and CORS `Origin`/`Referer` / `Sec-Fetch-Dest` metadata instead.
  static NavigationDecision evaluateResourceRequest({
    required Uri? uri,
    required bool isForMainFrame,
    Map<String, String>? headers,
    Set<String> allowedStreamHosts = const <String>{},
  }) {
    if (uri == null) {
      return const NavigationDecision(allowed: false, reason: 'null_uri');
    }

    final rawLower = uri.toString().trim().toLowerCase();
    if (rawLower == 'about:blank') {
      return const NavigationDecision(allowed: true);
    }

    final scheme = uri.scheme.toLowerCase();
    if (scheme == 'data' || scheme == 'blob') {
      if (!isForMainFrame &&
          !rawLower.startsWith('data:text/html') &&
          !rawLower.contains('javascript')) {
        return const NavigationDecision(allowed: true);
      }
      _logBlocked('Blocked non-http resource', uri, isForMainFrame);
      return const NavigationDecision(allowed: false, reason: 'non_http_scheme');
    }

    if (scheme != 'https' && scheme != 'http') {
      _logBlocked('Blocked non-http resource', uri, isForMainFrame);
      return const NavigationDecision(allowed: false, reason: 'non_http_scheme');
    }

    final host = uri.host.toLowerCase();
    if (host.isEmpty) {
      return const NavigationDecision(allowed: false, reason: 'empty_host');
    }

    if (scheme == 'http' && host != 'localhost') {
      _logBlocked('Blocked insecure resource', uri, isForMainFrame);
      return const NavigationDecision(allowed: false, reason: 'insecure_http');
    }

    if (_matchesAnyDomain(host, _blockedAdHosts) ||
        _suspiciousAdTlds.any(host.endsWith)) {
      _logBlocked('Blocked ad/phishing resource', uri, isForMainFrame);
      return const NavigationDecision(allowed: false, reason: 'ad_host');
    }

    if (_hasAnyExtension(uri.path, _downloadExtensions)) {
      _logBlocked('Blocked downloadable payload', uri, isForMainFrame);
      return const NavigationDecision(
        allowed: false,
        reason: 'download_blocked',
      );
    }

    final pathLower = uri.path.toLowerCase();
    if (pathLower.endsWith('/nrone')) {
      _logBlocked('Blocked ad beacon', uri, isForMainFrame);
      return const NavigationDecision(
        allowed: false,
        reason: 'ad_beacon_nrone',
      );
    }

    if (_matchesAnyDomain(host, {'vidy.st'})) {
      if (_blockedScriptPaths.contains(pathLower) ||
          pathLower.endsWith('/vidy.js')) {
        _logBlocked('Blocked vidy ad loader script', uri, isForMainFrame);
        return const NavigationDecision(
          allowed: false,
          reason: 'ad_loader_script',
        );
      }
      return const NavigationDecision(allowed: true);
    }

    if (_matchesAnyDomain(host, _scriptAndFrameHosts)) {
      return const NavigationDecision(allowed: true);
    }

    final dest = _headerValue(headers, 'sec-fetch-dest')?.toLowerCase() ?? '';
    final accept = _headerValue(headers, 'accept')?.toLowerCase() ?? '';
    final origin = _headerValue(headers, 'origin')?.toLowerCase() ?? '';
    final referer = _headerValue(headers, 'referer')?.toLowerCase() ?? '';

    // Block third-party scripts, iframes, and documents by default.
    if (isForMainFrame ||
        _blockedFetchDests.contains(dest) ||
        _hasAnyExtension(pathLower, _scriptOrDocExtensions) ||
        accept.contains('javascript') ||
        accept.contains('text/html') ||
        accept.contains('application/xhtml')) {
      _logBlocked(
        'Blocked third-party script/frame (dest=$dest)',
        uri,
        isForMainFrame,
      );
      return const NavigationDecision(
        allowed: false,
        reason: 'third_party_script_or_frame',
      );
    }

    if (_matchesAnyDomain(host, _streamApiHosts) &&
        _isFromVidyContext(origin, referer)) {
      return const NavigationDecision(allowed: true);
    }

    if (host == 'image.tmdb.org' &&
        _isFromVidyContext(origin, referer) &&
        (dest == 'image' || accept.contains('image/'))) {
      return const NavigationDecision(allowed: true);
    }

    final isVidyOrigin =
        origin == 'https://www.vidy.st' || origin == 'https://vidy.st';
    if (allowedStreamHosts.contains(host) &&
        _isFromVidyContext(origin, referer)) {
      return const NavigationDecision(allowed: true);
    }
    if (isVidyOrigin && _isFromVidyContext(origin, referer)) {
      return const NavigationDecision(allowed: true);
    }
    if ((dest == 'video' || dest == 'audio' || dest == 'track') &&
        _isFromVidyContext(origin, referer)) {
      return const NavigationDecision(allowed: true);
    }

    _logBlocked('Blocked unallowlisted third-party resource', uri, isForMainFrame);
    return const NavigationDecision(
      allowed: false,
      reason: 'third_party_blocked',
    );
  }

  static bool _isFromVidyContext(String origin, String referer) {
    final refererOk = referer.startsWith('https://www.vidy.st/') ||
        referer == 'https://www.vidy.st' ||
        referer.startsWith('https://vidy.st/') ||
        referer == 'https://vidy.st';
    final originOk = origin.isEmpty ||
        origin == 'https://www.vidy.st' ||
        origin == 'https://vidy.st';
    return originOk && (refererOk || origin.isNotEmpty);
  }

  static void logBlockedPopup(Uri? uri) {
    if (kDebugMode) {
      debugPrint(
        '[VidyGuard] Blocked popup window: ${uri?.toString() ?? "unknown"}',
      );
    }
  }

  static void logBlockedDownload(Uri? uri, {String? mimeType}) {
    if (kDebugMode) {
      debugPrint(
        '[VidyGuard] Blocked download (${mimeType ?? "unknown"}): ${uri?.toString() ?? "unknown"}',
      );
    }
  }

  static void _logBlocked(String message, Uri uri, bool isForMainFrame) {
    if (kDebugMode) {
      debugPrint('[VidyGuard] $message (mainFrame=$isForMainFrame): $uri');
    }
  }

  static bool _matchesAnyDomain(String host, Set<String> domains) {
    for (final domain in domains) {
      if (host == domain || host.endsWith('.$domain')) {
        return true;
      }
    }
    return false;
  }

  static bool _hasAnyExtension(String path, Set<String> extensions) {
    final lower = path.toLowerCase();
    for (final ext in extensions) {
      if (lower.endsWith(ext)) return true;
    }
    return false;
  }

  static String? _headerValue(Map<String, String>? headers, String target) {
    if (headers == null || headers.isEmpty) return null;
    for (final entry in headers.entries) {
      if (entry.key.toLowerCase() == target) {
        return entry.value;
      }
    }
    return null;
  }
}
