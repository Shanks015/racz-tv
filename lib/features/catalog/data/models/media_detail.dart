import 'package:racz_tv/features/library/domain/watchlist_item.dart';
import 'genre.dart';
import 'media_item.dart';

class CastMember {
  const CastMember({
    required this.id,
    required this.name,
    required this.character,
    this.profilePath,
  });

  final int id;
  final String name;
  final String character;
  final String? profilePath;

  factory CastMember.fromJson(Map<String, dynamic> json) {
    return CastMember(
      id: (json['id'] as num).toInt(),
      name: (json['name'] as String?) ?? '',
      character: (json['character'] as String?) ?? '',
      profilePath: json['profile_path'] as String?,
    );
  }
}

class SeasonSummary {
  const SeasonSummary({
    required this.id,
    required this.seasonNumber,
    required this.name,
    required this.episodeCount,
    this.posterPath,
    this.airDate,
  });

  final int id;
  final int seasonNumber;
  final String name;
  final int episodeCount;
  final String? posterPath;
  final String? airDate;

  factory SeasonSummary.fromJson(Map<String, dynamic> json) {
    final number = (json['season_number'] as num?)?.toInt() ?? 0;
    return SeasonSummary(
      id: (json['id'] as num?)?.toInt() ?? number,
      seasonNumber: number,
      name: (json['name'] as String?) ?? 'Season $number',
      episodeCount: (json['episode_count'] as num?)?.toInt() ?? 0,
      posterPath: json['poster_path'] as String?,
      airDate: json['air_date'] as String?,
    );
  }
}

class EpisodeItem {
  const EpisodeItem({
    required this.id,
    required this.seasonNumber,
    required this.episodeNumber,
    required this.name,
    required this.overview,
    this.stillPath,
    this.runtimeMinutes,
    this.airDate,
    this.voteAverage = 0.0,
  });

  final int id;
  final int seasonNumber;
  final int episodeNumber;
  final String name;
  final String overview;
  final String? stillPath;
  final int? runtimeMinutes;
  final String? airDate;
  final double voteAverage;

  String get shortCode =>
      'E${episodeNumber.toString().padLeft(2, '0')}';

  String get fullCode =>
      'S${seasonNumber.toString().padLeft(2, '0')}E${episodeNumber.toString().padLeft(2, '0')}';

  String metadataLine() {
    final parts = <String>[shortCode];
    final rt = runtimeMinutes;
    if (rt != null && rt > 0) parts.add('${rt}m');
    if (voteAverage > 0) parts.add(voteAverage.toStringAsFixed(1));
    return parts.join('  ·  ');
  }

  factory EpisodeItem.fromJson(Map<String, dynamic> json) {
    return EpisodeItem(
      id: (json['id'] as num).toInt(),
      seasonNumber: (json['season_number'] as num?)?.toInt() ?? 1,
      episodeNumber: (json['episode_number'] as num?)?.toInt() ?? 1,
      name: (json['name'] as String?) ?? 'Episode',
      overview: (json['overview'] as String?) ?? '',
      stillPath: json['still_path'] as String?,
      runtimeMinutes: (json['runtime'] as num?)?.toInt(),
      airDate: json['air_date'] as String?,
      voteAverage: (json['vote_average'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

class MediaDetail {
  const MediaDetail({
    required this.id,
    required this.mediaType,
    required this.title,
    required this.tagline,
    required this.overview,
    this.posterPath,
    this.backdropPath,
    this.releaseDate,
    this.runtimeMinutes,
    this.voteAverage = 0.0,
    this.genres = const [],
    this.cast = const [],
    this.recommendations = const [],
    this.seasons = const [],
    this.numberOfSeasons,
  });

  final int id;
  final MediaType mediaType;
  final String title;
  final String tagline;
  final String overview;
  final String? posterPath;
  final String? backdropPath;
  final String? releaseDate;
  final int? runtimeMinutes;
  final double voteAverage;
  final List<Genre> genres;
  final List<CastMember> cast;
  final List<MediaItem> recommendations;
  final List<SeasonSummary> seasons;
  final int? numberOfSeasons;

  String? get year {
    final date = releaseDate?.trim() ?? '';
    if (date.length < 4) return null;
    return date.substring(0, 4);
  }

  String metadataLine() {
    final parts = <String>[];
    if (year != null) parts.add(year!);

    if (mediaType == MediaType.movie) {
      final mins = runtimeMinutes;
      if (mins != null && mins > 0) {
        final h = mins ~/ 60;
        final m = mins % 60;
        parts.add(h > 0 ? (m > 0 ? '${h}h ${m}m' : '${h}h') : '${m}m');
      }
    } else if (numberOfSeasons != null && numberOfSeasons! > 0) {
      parts.add(
        numberOfSeasons == 1 ? '1 Season' : '$numberOfSeasons Seasons',
      );
    }

    if (voteAverage > 0) {
      parts.add(voteAverage.toStringAsFixed(1));
    }
    return parts.join('  ·  ');
  }

  String genreLine() => genres.take(4).map((g) => g.name).join('  ·  ');

  WatchlistItem toWatchlistItem() {
    return WatchlistItem(
      id: WatchlistItem.buildId(mediaType, id),
      tmdbId: id,
      mediaType: mediaType,
      title: title,
      posterPath: posterPath,
      backdropPath: backdropPath,
      voteAverage: voteAverage,
      releaseYear: year,
      addedAt: DateTime.now().millisecondsSinceEpoch,
    );
  }

  factory MediaDetail.fromJson(MediaType type, Map<String, dynamic> json) {
    final rawGenres = json['genres'] as List<dynamic>? ?? const [];
    final genres = rawGenres
        .whereType<Map<String, dynamic>>()
        .map(Genre.fromJson)
        .toList(growable: false);

    final rawCast =
        (json['credits'] as Map<String, dynamic>?)?['cast'] as List<dynamic>? ??
            const [];
    final cast = rawCast
        .whereType<Map<String, dynamic>>()
        .map(CastMember.fromJson)
        .where((c) => c.name.isNotEmpty)
        .take(12)
        .toList(growable: false);

    final rawRecs =
        (json['recommendations'] as Map<String, dynamic>?)?['results']
                as List<dynamic>? ??
            const [];
    final recommendations = rawRecs
        .whereType<Map<String, dynamic>>()
        .map((m) => MediaItem.tryFromJson(m, fallbackType: type))
        .whereType<MediaItem>()
        .take(15)
        .toList(growable: false);

    final rawSeasons = json['seasons'] as List<dynamic>? ?? const [];
    final seasons = rawSeasons
        .whereType<Map<String, dynamic>>()
        .map(SeasonSummary.fromJson)
        .where((s) => s.episodeCount > 0)
        .toList()
      ..sort((a, b) {
        // Put numbered seasons (1..N) before Season 0 (Specials).
        if (a.seasonNumber == 0 && b.seasonNumber != 0) return 1;
        if (b.seasonNumber == 0 && a.seasonNumber != 0) return -1;
        return a.seasonNumber.compareTo(b.seasonNumber);
      });

    int? runtime;
    if (type == MediaType.movie) {
      runtime = (json['runtime'] as num?)?.toInt();
    } else {
      final epTimes = json['episode_run_time'] as List<dynamic>?;
      if (epTimes != null && epTimes.isNotEmpty) {
        runtime = (epTimes.first as num?)?.toInt();
      }
    }

    return MediaDetail(
      id: (json['id'] as num).toInt(),
      mediaType: type,
      title: (json['title'] as String?) ??
          (json['name'] as String?) ??
          'Untitled',
      tagline: (json['tagline'] as String?) ?? '',
      overview: (json['overview'] as String?) ?? '',
      posterPath: json['poster_path'] as String?,
      backdropPath: json['backdrop_path'] as String?,
      releaseDate: (json['release_date'] as String?) ??
          (json['first_air_date'] as String?),
      runtimeMinutes: runtime,
      voteAverage: (json['vote_average'] as num?)?.toDouble() ?? 0.0,
      genres: genres,
      cast: cast,
      recommendations: recommendations,
      seasons: seasons,
      numberOfSeasons: (json['number_of_seasons'] as num?)?.toInt(),
    );
  }
}
