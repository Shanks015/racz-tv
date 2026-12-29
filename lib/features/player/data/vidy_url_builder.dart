import '../../../core/config/app_config.dart';
import '../../catalog/data/models/media_item.dart';

class PlaybackRequest {
  const PlaybackRequest({
    required this.tmdbId,
    required this.mediaType,
    required this.title,
    this.posterPath,
    this.backdropPath,
    this.seasonNumber,
    this.episodeNumber,
    this.episodeName,
    this.resumeSeconds = 0,
  });

  final int tmdbId;
  final MediaType mediaType;
  final String title;
  final String? posterPath;
  final String? backdropPath;
  final int? seasonNumber;
  final int? episodeNumber;
  final String? episodeName;
  final int resumeSeconds;

  String get displaySubtitle {
    if (mediaType == MediaType.tv &&
        seasonNumber != null &&
        episodeNumber != null) {
      final code =
          'S${seasonNumber.toString().padLeft(2, '0')}E${episodeNumber.toString().padLeft(2, '0')}';
      final epName = episodeName?.trim() ?? '';
      return epName.isNotEmpty ? '$code  ·  $epName' : code;
    }
    return 'Movie';
  }
}

/// Builds verified https://www.vidy.st embed URLs (no /embed/ prefix).
abstract final class VidyUrlBuilder {
  static Uri build(PlaybackRequest request) {
    final path = switch (request.mediaType) {
      MediaType.movie => '/movie/${request.tmdbId}',
      MediaType.tv =>
        '/tv/${request.tmdbId}/${request.seasonNumber ?? 1}/${request.episodeNumber ?? 1}',
    };

    final query = <String, String>{
      'color': AppConfig.vidyAccentHex,
      'autoplay': 'true',
      if (request.resumeSeconds > 0) 'progress': '${request.resumeSeconds}',
      if (request.mediaType == MediaType.tv) ...{
        'nextEpisode': 'true',
        'episodeSelector': 'true',
        'autoplayNextEpisode': 'true',
      },
    };

    return Uri.parse('${AppConfig.vidyBaseUrl}$path')
        .replace(queryParameters: query);
  }
}
