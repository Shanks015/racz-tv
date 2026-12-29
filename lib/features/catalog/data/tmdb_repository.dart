import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/tmdb_dio_client.dart';
import 'models/genre.dart';
import 'models/media_detail.dart';
import 'models/media_item.dart';
import 'models/paginated_media.dart';

class TmdbRepository {
  TmdbRepository(this._dio);

  final Dio _dio;

  Future<PaginatedMedia> getTrending({int page = 1}) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/trending/all/day',
      queryParameters: {'page': page},
    );
    return _parsePaginated(response.data);
  }

  Future<PaginatedMedia> getPopular(MediaType type, {int page = 1}) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/${type.apiSegment}/popular',
      queryParameters: {'page': page},
    );
    return _parsePaginated(response.data, fallbackType: type);
  }

  Future<PaginatedMedia> getTopRated(MediaType type, {int page = 1}) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/${type.apiSegment}/top_rated',
      queryParameters: {'page': page},
    );
    return _parsePaginated(response.data, fallbackType: type);
  }

  Future<List<Genre>> getGenres(MediaType type) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/genre/${type.apiSegment}/list',
    );
    final rawList = response.data?['genres'] as List<dynamic>? ?? const [];
    return rawList
        .whereType<Map<String, dynamic>>()
        .map(Genre.fromJson)
        .where((g) => g.name.isNotEmpty)
        .toList(growable: false);
  }

  Future<PaginatedMedia> discover(
    MediaType type, {
    int? genreId,
    int page = 1,
    String sortBy = 'popularity.desc',
  }) async {
    final params = <String, dynamic>{
      'page': page,
      'sort_by': sortBy,
      'vote_count.gte': 50,
    };
    if (genreId != null) {
      params['with_genres'] = genreId;
    }
    final response = await _dio.get<Map<String, dynamic>>(
      '/discover/${type.apiSegment}',
      queryParameters: params,
    );
    return _parsePaginated(response.data, fallbackType: type);
  }

  Future<PaginatedMedia> searchMulti(String query, {int page = 1}) async {
    final cleaned = query.trim();
    if (cleaned.isEmpty) {
      return const PaginatedMedia(items: [], page: 1, totalPages: 1);
    }
    final response = await _dio.get<Map<String, dynamic>>(
      '/search/multi',
      queryParameters: {
        'query': cleaned,
        'page': page,
      },
    );
    return _parsePaginated(response.data);
  }

  /// Hydrates movie runtime or TV episode runtime for hero metadata display.
  Future<int?> fetchRuntimeMinutes(MediaType type, int id) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/${type.apiSegment}/$id',
    );
    final data = response.data;
    if (data == null) return null;

    if (type == MediaType.movie) {
      return (data['runtime'] as num?)?.toInt();
    }
    final episodeRunTime = data['episode_run_time'] as List<dynamic>?;
    if (episodeRunTime != null && episodeRunTime.isNotEmpty) {
      return (episodeRunTime.first as num?)?.toInt();
    }
    return null;
  }

  Future<MediaDetail> getDetail(MediaType type, int id) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/${type.apiSegment}/$id',
      queryParameters: {
        'append_to_response': 'credits,recommendations',
      },
    );
    return MediaDetail.fromJson(type, response.data ?? const {});
  }

  Future<List<EpisodeItem>> getSeasonEpisodes(
    int tvId,
    int seasonNumber,
  ) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/tv/$tvId/season/$seasonNumber',
    );
    final rawEpisodes = response.data?['episodes'] as List<dynamic>? ?? const [];
    return rawEpisodes
        .whereType<Map<String, dynamic>>()
        .map(EpisodeItem.fromJson)
        .toList(growable: false);
  }

  PaginatedMedia _parsePaginated(
    Map<String, dynamic>? data, {
    MediaType? fallbackType,
  }) {
    if (data == null) {
      return const PaginatedMedia(items: [], page: 1, totalPages: 1);
    }
    final rawResults = data['results'] as List<dynamic>? ?? const [];
    final items = rawResults
        .whereType<Map<String, dynamic>>()
        .map((json) => MediaItem.tryFromJson(json, fallbackType: fallbackType))
        .whereType<MediaItem>()
        .toList(growable: false);

    return PaginatedMedia(
      items: items,
      page: (data['page'] as num?)?.toInt() ?? 1,
      totalPages: (data['total_pages'] as num?)?.toInt() ?? 1,
    );
  }
}

final tmdbRepositoryProvider = Provider<TmdbRepository>((ref) {
  return TmdbRepository(ref.watch(tmdbDioProvider));
});
