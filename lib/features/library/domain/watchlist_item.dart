import '../../catalog/data/models/media_item.dart';

class WatchlistItem {
  const WatchlistItem({
    required this.id,
    required this.tmdbId,
    required this.mediaType,
    required this.title,
    this.posterPath,
    this.backdropPath,
    this.voteAverage,
    this.releaseYear,
    required this.addedAt,
  });

  final String id;
  final int tmdbId;
  final MediaType mediaType;
  final String title;
  final String? posterPath;
  final String? backdropPath;
  final double? voteAverage;
  final String? releaseYear;
  final int addedAt;

  static String buildId(MediaType type, int tmdbId) =>
      '${type.apiSegment}:$tmdbId';

  MediaItem toMediaItem() {
    return MediaItem(
      id: tmdbId,
      mediaType: mediaType,
      title: title,
      overview: '',
      posterPath: posterPath,
      backdropPath: backdropPath,
      releaseDate: releaseYear != null ? '$releaseYear-01-01' : null,
      voteAverage: voteAverage ?? 0.0,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'tmdb_id': tmdbId,
      'media_type': mediaType.apiSegment,
      'title': title,
      'poster_path': posterPath,
      'backdrop_path': backdropPath,
      'vote_average': voteAverage,
      'release_year': releaseYear,
      'added_at': addedAt,
    };
  }

  factory WatchlistItem.fromMap(Map<String, dynamic> map) {
    return WatchlistItem(
      id: map['id'] as String,
      tmdbId: (map['tmdb_id'] as num).toInt(),
      mediaType:
          MediaType.tryParse(map['media_type'] as String?) ?? MediaType.movie,
      title: map['title'] as String,
      posterPath: map['poster_path'] as String?,
      backdropPath: map['backdrop_path'] as String?,
      voteAverage: (map['vote_average'] as num?)?.toDouble(),
      releaseYear: map['release_year'] as String?,
      addedAt: (map['added_at'] as num).toInt(),
    );
  }
}
