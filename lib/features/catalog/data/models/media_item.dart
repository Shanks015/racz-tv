enum MediaType {
  movie,
  tv;

  String get apiSegment => name;

  String get displayLabel => switch (this) {
        MediaType.movie => 'Movie',
        MediaType.tv => 'Series',
      };

  static MediaType? tryParse(String? raw) {
    return switch (raw?.toLowerCase()) {
      'movie' => MediaType.movie,
      'tv' => MediaType.tv,
      _ => null,
    };
  }
}

class MediaItem {
  const MediaItem({
    required this.id,
    required this.mediaType,
    required this.title,
    required this.overview,
    this.posterPath,
    this.backdropPath,
    this.releaseDate,
    this.voteAverage = 0.0,
    this.genreIds = const [],
    this.runtimeMinutes,
  });

  final int id;
  final MediaType mediaType;
  final String title;
  final String overview;
  final String? posterPath;
  final String? backdropPath;
  final String? releaseDate;
  final double voteAverage;
  final List<int> genreIds;
  final int? runtimeMinutes;

  String? get year {
    final date = releaseDate?.trim() ?? '';
    if (date.length < 4) return null;
    return date.substring(0, 4);
  }

  String? get formattedRuntime {
    final mins = runtimeMinutes;
    if (mins == null || mins <= 0) return null;
    final hours = mins ~/ 60;
    final rem = mins % 60;
    if (hours > 0 && rem > 0) return '${hours}h ${rem}m';
    if (hours > 0) return '${hours}h';
    return '${rem}m';
  }

  String? get formattedRating =>
      voteAverage > 0 ? voteAverage.toStringAsFixed(1) : null;

  /// Clean inline metadata separated by middots (e.g. "2024  ·  2h 14m  ·  8.4").
  String metadataLine({bool includeTypeIfNoRuntime = true}) {
    final parts = <String>[];
    final y = year;
    if (y != null) parts.add(y);

    final rt = formattedRuntime;
    if (rt != null) {
      parts.add(rt);
    } else if (includeTypeIfNoRuntime) {
      parts.add(mediaType.displayLabel);
    }

    final rating = formattedRating;
    if (rating != null) parts.add(rating);

    return parts.join('  ·  ');
  }

  MediaItem copyWith({int? runtimeMinutes}) {
    return MediaItem(
      id: id,
      mediaType: mediaType,
      title: title,
      overview: overview,
      posterPath: posterPath,
      backdropPath: backdropPath,
      releaseDate: releaseDate,
      voteAverage: voteAverage,
      genreIds: genreIds,
      runtimeMinutes: runtimeMinutes ?? this.runtimeMinutes,
    );
  }

  static MediaItem? tryFromJson(
    Map<String, dynamic> json, {
    MediaType? fallbackType,
  }) {
    final rawType = json['media_type'] as String?;
    if (rawType == 'person') return null;

    final resolvedType = MediaType.tryParse(rawType) ??
        fallbackType ??
        (json.containsKey('first_air_date') || json.containsKey('name')
            ? MediaType.tv
            : MediaType.movie);

    final id = (json['id'] as num?)?.toInt();
    if (id == null) return null;

    final title =
        (json['title'] as String?) ?? (json['name'] as String?) ?? 'Untitled';
    final overview = (json['overview'] as String?) ?? '';
    final releaseDate =
        (json['release_date'] as String?) ?? (json['first_air_date'] as String?);
    final voteAverage = (json['vote_average'] as num?)?.toDouble() ?? 0.0;
    final genreIds = (json['genre_ids'] as List<dynamic>?)
            ?.whereType<num>()
            .map((e) => e.toInt())
            .toList(growable: false) ??
        const <int>[];

    return MediaItem(
      id: id,
      mediaType: resolvedType,
      title: title,
      overview: overview,
      posterPath: json['poster_path'] as String?,
      backdropPath: json['backdrop_path'] as String?,
      releaseDate: releaseDate,
      voteAverage: voteAverage,
      genreIds: genreIds,
    );
  }
}
