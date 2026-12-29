/// Helpers for building TMDB CDN image URLs.
abstract final class TmdbImage {
  static const String _baseUrl = 'https://image.tmdb.org/t/p';

  static String? poster(String? path, {String size = 'w342'}) =>
      _build(path, size);

  static String? backdrop(String? path, {String size = 'w1280'}) =>
      _build(path, size);

  static String? profile(String? path, {String size = 'w185'}) =>
      _build(path, size);

  static String? _build(String? path, String size) {
    final cleaned = path?.trim() ?? '';
    if (cleaned.isEmpty) return null;
    final normalized = cleaned.startsWith('/') ? cleaned : '/$cleaned';
    return '$_baseUrl/$size$normalized';
  }
}
