import '../../catalog/data/models/media_item.dart';

class WatchProgress {
  const WatchProgress({
    required this.id,
    required this.tmdbId,
    required this.mediaType,
    required this.title,
    this.posterPath,
    this.backdropPath,
    this.seasonNumber,
    this.episodeNumber,
    this.episodeName,
    this.positionSeconds = 0,
    this.durationSeconds = 0,
    this.isCompleted = false,
    required this.updatedAt,
  });

  final String id;
  final int tmdbId;
  final MediaType mediaType;
  final String title;
  final String? posterPath;
  final String? backdropPath;
  final int? seasonNumber;
  final int? episodeNumber;
  final String? episodeName;
  final int positionSeconds;
  final int durationSeconds;
  final bool isCompleted;
  final int updatedAt;

  static String buildId(
    MediaType type,
    int tmdbId, {
    int? season,
    int? episode,
  }) {
    if (type == MediaType.tv && season != null && episode != null) {
      return 'tv:$tmdbId:s$season:e$episode';
    }
    return '${type.apiSegment}:$tmdbId';
  }

  static bool isCompletedAt(
    int positionSeconds,
    int durationSeconds, {
    bool ended = false,
  }) {
    if (ended) return true;
    if (durationSeconds <= 0) return false;
    return (positionSeconds / durationSeconds) >= 0.90;
  }

  double get fraction {
    if (durationSeconds <= 0) return 0.0;
    return (positionSeconds / durationSeconds).clamp(0.0, 1.0);
  }

  String get formattedPosition {
    if (positionSeconds < 60) return '${positionSeconds}s';
    final mins = positionSeconds ~/ 60;
    if (mins < 60) return '${mins}m';
    final hours = mins ~/ 60;
    final rem = mins % 60;
    return rem > 0 ? '${hours}h ${rem}m' : '${hours}h';
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'tmdb_id': tmdbId,
      'media_type': mediaType.apiSegment,
      'title': title,
      'poster_path': posterPath,
      'backdrop_path': backdropPath,
      'season_number': seasonNumber,
      'episode_number': episodeNumber,
      'episode_name': episodeName,
      'position_seconds': positionSeconds,
      'duration_seconds': durationSeconds,
      'is_completed': isCompleted ? 1 : 0,
      'updated_at': updatedAt,
    };
  }

  factory WatchProgress.fromMap(Map<String, dynamic> map) {
    return WatchProgress(
      id: map['id'] as String,
      tmdbId: (map['tmdb_id'] as num).toInt(),
      mediaType:
          MediaType.tryParse(map['media_type'] as String?) ?? MediaType.movie,
      title: map['title'] as String,
      posterPath: map['poster_path'] as String?,
      backdropPath: map['backdrop_path'] as String?,
      seasonNumber: (map['season_number'] as num?)?.toInt(),
      episodeNumber: (map['episode_number'] as num?)?.toInt(),
      episodeName: map['episode_name'] as String?,
      positionSeconds: (map['position_seconds'] as num?)?.toInt() ?? 0,
      durationSeconds: (map['duration_seconds'] as num?)?.toInt() ?? 0,
      isCompleted: ((map['is_completed'] as num?)?.toInt() ?? 0) == 1,
      updatedAt: (map['updated_at'] as num).toInt(),
    );
  }
}
