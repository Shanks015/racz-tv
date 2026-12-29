/// Supported TMDB authentication formats.
enum TmdbAuthType {
  none,
  v3ApiKey,
  v4BearerToken,
}

/// Immutable runtime configuration resolved from `--dart-define` and local overrides.
class AppConfig {
  const AppConfig({
    required this.buildTimeTmdbKey,
    this.overrideTmdbKey,
    this.language = defaultLanguage,
    this.includeAdult = false,
  });

  static const String defaultLanguage = 'en-US';
  static const String tmdbBaseUrl = 'https://api.themoviedb.org/3';
  static const String vidyBaseUrl = 'https://www.vidy.st';
  static const String vidyAccentHex = 'E5A93B';

  final String buildTimeTmdbKey;
  final String? overrideTmdbKey;
  final String language;
  final bool includeAdult;

  /// Returns the active TMDB credential, preferring the in-app override if non-empty.
  String get effectiveTmdbKey {
    final override = overrideTmdbKey?.trim() ?? '';
    if (override.isNotEmpty) return override;
    return buildTimeTmdbKey.trim();
  }

  bool get isUsingOverride => (overrideTmdbKey?.trim() ?? '').isNotEmpty;

  /// Detects v4 JWT Read Access Tokens (dot-separated segments) vs v3 API keys.
  TmdbAuthType get authType {
    final key = effectiveTmdbKey;
    if (key.isEmpty) return TmdbAuthType.none;
    if (key.contains('.')) return TmdbAuthType.v4BearerToken;
    return TmdbAuthType.v3ApiKey;
  }

  bool get hasValidKey => authType != TmdbAuthType.none;

  AppConfig copyWith({
    String? buildTimeTmdbKey,
    String? Function()? overrideTmdbKey,
    String? language,
    bool? includeAdult,
  }) {
    return AppConfig(
      buildTimeTmdbKey: buildTimeTmdbKey ?? this.buildTimeTmdbKey,
      overrideTmdbKey:
          overrideTmdbKey != null ? overrideTmdbKey() : this.overrideTmdbKey,
      language: language ?? this.language,
      includeAdult: includeAdult ?? this.includeAdult,
    );
  }
}
