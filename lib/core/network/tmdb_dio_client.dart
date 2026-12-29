import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/app_config.dart';
import '../config/config_provider.dart';

class _DnsCacheEntry {
  const _DnsCacheEntry(this.addresses, this.expiresAt);

  final List<InternetAddress> addresses;
  final DateTime expiresAt;
}

/// Resolves TMDB API hosts via DNS-over-HTTPS (`1.1.1.1` / `8.8.8.8`) so
/// ISP DNS sinkholes (e.g., returning blocked IPs for `api.themoviedb.org`)
/// do not break catalog loading while keeping full TLS SNI & cert verification.
class TmdbDnsResolver {
  TmdbDnsResolver({
    this.cacheTtl = const Duration(minutes: 3),
    this.lookupOverride,
  });

  final Duration cacheTtl;
  final Future<List<InternetAddress>> Function(String host)? lookupOverride;
  final Map<String, _DnsCacheEntry> _cache = {};
  final Map<String, Future<List<InternetAddress>>> _inflight = {};

  static final List<Uri Function(String host)> _dohEndpoints = [
    (host) => Uri.https('1.1.1.1', '/dns-query', {'name': host, 'type': 'A'}),
    (host) => Uri.https('8.8.8.8', '/resolve', {'name': host, 'type': 'A'}),
    (host) => Uri.https('dns.google', '/resolve', {'name': host, 'type': 'A'}),
  ];

  /// Extracts valid IPv4 A records from a standard DoH JSON payload.
  static List<InternetAddress> parseDoHResponse(Map<String, dynamic> json) {
    final answers = json['Answer'] as List<dynamic>? ?? const [];
    final addresses = <InternetAddress>[];
    for (final entry in answers) {
      if (entry is! Map) continue;
      if (entry['type'] != 1) continue;
      final rawIp = entry['data'];
      if (rawIp is! String) continue;
      final parsed = InternetAddress.tryParse(rawIp.trim());
      if (parsed != null && parsed.type == InternetAddressType.IPv4) {
        addresses.add(parsed);
      }
    }
    return addresses;
  }

  Future<List<InternetAddress>> resolve(String host) {
    final cached = _cache[host];
    final now = DateTime.now();
    if (cached != null && now.isBefore(cached.expiresAt)) {
      return Future.value(cached.addresses);
    }

    final existing = _inflight[host];
    if (existing != null) return existing;

    final future = (lookupOverride?.call(host) ?? _queryDoH(host)).then((ips) {
      if (ips.isNotEmpty) {
        _cache[host] = _DnsCacheEntry(ips, DateTime.now().add(cacheTtl));
      }
      return ips;
    }).whenComplete(() {
      _inflight.remove(host);
    });

    _inflight[host] = future;
    return future;
  }

  void invalidate(String host) {
    _cache.remove(host);
  }

  Future<List<InternetAddress>> _queryDoH(String host) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 4);
    try {
      for (final buildUri in _dohEndpoints) {
        try {
          final request = await client.getUrl(buildUri(host));
          request.headers.set('Accept', 'application/dns-json');
          final response =
              await request.close().timeout(const Duration(seconds: 4));
          if (response.statusCode != HttpStatus.ok) {
            await response.drain<void>();
            continue;
          }
          final body = await utf8.decodeStream(response);
          final decoded = jsonDecode(body);
          if (decoded is Map<String, dynamic>) {
            final parsed = parseDoHResponse(decoded);
            if (parsed.isNotEmpty) {
              if (kDebugMode) {
                debugPrint('[TmdbDoH] Resolved $host -> $parsed');
              }
              return parsed;
            }
          }
        } catch (_) {
          // Try next DoH endpoint.
        }
      }
      return const [];
    } finally {
      client.close();
    }
  }

  Future<ConnectionTask<Socket>> connectionFactory(
    Uri uri,
    String? proxyHost,
    int? proxyPort,
  ) async {
    final targetPort = uri.hasPort
        ? uri.port
        : (uri.scheme == 'https' ? 443 : 80);

    if (proxyHost != null) {
      return Socket.startConnect(proxyHost, proxyPort ?? targetPort);
    }

    if (uri.scheme != 'https' || uri.host != 'api.themoviedb.org') {
      final task = await Socket.startConnect(uri.host, targetPort);
      if (uri.scheme != 'https') return task;
      return ConnectionTask.fromSocket(
        task.socket.then(
          (plain) => SecureSocket.secure(plain, host: uri.host),
        ),
        task.cancel,
      );
    }

    final ips = await resolve(uri.host);
    var cancelled = false;
    Socket? activePlain;

    return ConnectionTask.fromSocket(
      () async {
        for (final addr in ips) {
          if (cancelled) {
            throw const SocketException('Connection cancelled');
          }
          try {
            final plain = await Socket.connect(
              addr,
              targetPort,
              timeout: const Duration(seconds: 5),
            );
            activePlain = plain;
            if (cancelled) {
              plain.destroy();
              throw const SocketException('Connection cancelled');
            }
            return await SecureSocket.secure(plain, host: uri.host);
          } catch (_) {
            if (cancelled) rethrow;
          }
        }

        // Fall back to OS DNS if all DoH targets fail or DoH was unreachable.
        invalidate(uri.host);
        final plain = await Socket.connect(
          uri.host,
          targetPort,
          timeout: const Duration(seconds: 8),
        );
        activePlain = plain;
        if (cancelled) {
          plain.destroy();
          throw const SocketException('Connection cancelled');
        }
        return SecureSocket.secure(plain, host: uri.host);
      }(),
      () {
        cancelled = true;
        activePlain?.destroy();
      },
    );
  }
}

/// Injects TMDB v3 `api_key` or v4 `Bearer` header plus default `en-US` and `include_adult` flags.
class TmdbAuthInterceptor extends Interceptor {
  TmdbAuthInterceptor(this._readConfig);

  final AppConfig Function() _readConfig;

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    final config = _readConfig();

    if (!config.hasValidKey) {
      handler.reject(
        DioException(
          requestOptions: options,
          type: DioExceptionType.cancel,
          message:
              'TMDB API key is missing. Pass --dart-define=TMDB_API_KEY=... or set it in Settings.',
        ),
      );
      return;
    }

    options.headers['Accept'] = 'application/json';
    options.queryParameters.putIfAbsent('language', () => config.language);
    options.queryParameters.putIfAbsent(
      'include_adult',
      () => config.includeAdult,
    );

    switch (config.authType) {
      case TmdbAuthType.v4BearerToken:
        options.headers['Authorization'] = 'Bearer ${config.effectiveTmdbKey}';
        options.queryParameters.remove('api_key');
      case TmdbAuthType.v3ApiKey:
        options.headers.remove('Authorization');
        options.queryParameters['api_key'] = config.effectiveTmdbKey;
      case TmdbAuthType.none:
        break;
    }

    handler.next(options);
  }
}

final tmdbDnsResolverProvider = Provider<TmdbDnsResolver>((ref) {
  return TmdbDnsResolver();
});

final tmdbDioProvider = Provider<Dio>((ref) {
  final resolver = ref.watch(tmdbDnsResolverProvider);
  final dio = Dio(
    BaseOptions(
      baseUrl: AppConfig.tmdbBaseUrl,
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 15),
    ),
  );

  dio.httpClientAdapter = IOHttpClientAdapter(
    createHttpClient: () => HttpClient()
      ..connectionTimeout = const Duration(seconds: 10)
      ..connectionFactory = resolver.connectionFactory,
  );

  dio.interceptors.add(
    TmdbAuthInterceptor(() => ref.read(appConfigProvider)),
  );

  return dio;
});
