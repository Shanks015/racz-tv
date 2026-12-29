import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/config_provider.dart';
import '../../library/presentation/library_providers.dart';
import '../data/models/genre.dart';
import '../data/models/media_detail.dart';
import '../data/models/media_item.dart';
import '../data/models/paginated_media.dart';
import '../data/tmdb_repository.dart';

class HomeFeedData {
  const HomeFeedData({
    required this.hero,
    required this.trending,
    required this.popularMovies,
    required this.topRatedMovies,
    required this.popularTv,
    required this.topRatedTv,
  });

  final MediaItem? hero;
  final List<MediaItem> trending;
  final List<MediaItem> popularMovies;
  final List<MediaItem> topRatedMovies;
  final List<MediaItem> popularTv;
  final List<MediaItem> topRatedTv;
}

class HomeFeedNotifier extends AsyncNotifier<HomeFeedData> {
  @override
  Future<HomeFeedData> build() async {
    // Re-fetch automatically when TMDB API key configuration changes.
    ref.watch(appConfigProvider);
    return _load();
  }

  Future<HomeFeedData> _load() async {
    final repo = ref.read(tmdbRepositoryProvider);
    final results = await Future.wait<PaginatedMedia>([
      repo.getTrending(),
      repo.getPopular(MediaType.movie),
      repo.getTopRated(MediaType.movie),
      repo.getPopular(MediaType.tv),
      repo.getTopRated(MediaType.tv),
    ]);

    final trending = results[0].items;
    MediaItem? hero = trending.cast<MediaItem?>().firstWhere(
          (item) => item?.backdropPath != null && item!.backdropPath!.isNotEmpty,
          orElse: () => trending.isNotEmpty ? trending.first : null,
        );

    if (hero != null) {
      try {
        final runtime = await repo.fetchRuntimeMinutes(hero.mediaType, hero.id);
        if (runtime != null) {
          hero = hero.copyWith(runtimeMinutes: runtime);
        }
      } catch (_) {
        // Non-fatal: hero metadata gracefully falls back to mediaType label.
      }
    }

    return HomeFeedData(
      hero: hero,
      trending: trending,
      popularMovies: results[1].items,
      topRatedMovies: results[2].items,
      popularTv: results[3].items,
      topRatedTv: results[4].items,
    );
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(_load);
  }
}

final homeFeedProvider =
    AsyncNotifierProvider<HomeFeedNotifier, HomeFeedData>(
  HomeFeedNotifier.new,
);

final genresProvider =
    FutureProvider.family<List<Genre>, MediaType>((ref, type) async {
  ref.watch(appConfigProvider);
  return ref.read(tmdbRepositoryProvider).getGenres(type);
});

class BrowseState {
  const BrowseState({
    this.items = const [],
    this.selectedGenreId,
    this.page = 1,
    this.hasMore = true,
    this.isLoading = true,
    this.isLoadingMore = false,
    this.error,
  });

  final List<MediaItem> items;
  final int? selectedGenreId;
  final int page;
  final bool hasMore;
  final bool isLoading;
  final bool isLoadingMore;
  final Object? error;

  BrowseState copyWith({
    List<MediaItem>? items,
    int? Function()? selectedGenreId,
    int? page,
    bool? hasMore,
    bool? isLoading,
    bool? isLoadingMore,
    Object? Function()? error,
  }) {
    return BrowseState(
      items: items ?? this.items,
      selectedGenreId:
          selectedGenreId != null ? selectedGenreId() : this.selectedGenreId,
      page: page ?? this.page,
      hasMore: hasMore ?? this.hasMore,
      isLoading: isLoading ?? this.isLoading,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      error: error != null ? error() : this.error,
    );
  }
}

class BrowseNotifier extends Notifier<BrowseState> {
  BrowseNotifier(this.mediaType);

  final MediaType mediaType;

  @override
  BrowseState build() {
    ref.watch(appConfigProvider);
    Future.microtask(() => loadInitial());
    return const BrowseState();
  }

  Future<void> loadInitial({int? genreId, bool keepGenre = true}) async {
    final activeGenre = keepGenre ? (genreId ?? state.selectedGenreId) : genreId;
    state = BrowseState(
      selectedGenreId: activeGenre,
      isLoading: true,
    );
    try {
      final result = await ref.read(tmdbRepositoryProvider).discover(
            mediaType,
            genreId: activeGenre,
            page: 1,
          );
      state = BrowseState(
        items: result.items,
        selectedGenreId: activeGenre,
        page: result.page,
        hasMore: result.hasMore,
        isLoading: false,
      );
    } catch (e) {
      state = BrowseState(
        selectedGenreId: activeGenre,
        isLoading: false,
        error: e,
      );
    }
  }

  Future<void> selectGenre(int? genreId) async {
    if (genreId == state.selectedGenreId && !state.isLoading) return;
    await loadInitial(genreId: genreId, keepGenre: false);
  }

  Future<void> loadNextPage() async {
    if (state.isLoading || state.isLoadingMore || !state.hasMore) return;
    state = state.copyWith(isLoadingMore: true);
    try {
      final nextPage = state.page + 1;
      final result = await ref.read(tmdbRepositoryProvider).discover(
            mediaType,
            genreId: state.selectedGenreId,
            page: nextPage,
          );
      state = state.copyWith(
        items: [...state.items, ...result.items],
        page: result.page,
        hasMore: result.hasMore,
        isLoadingMore: false,
      );
    } catch (_) {
      state = state.copyWith(isLoadingMore: false);
    }
  }
}

final browseProvider =
    NotifierProvider.family<BrowseNotifier, BrowseState, MediaType>(
  BrowseNotifier.new,
);

final mediaDetailProvider =
    FutureProvider.family<MediaDetail, TitleKey>((ref, key) async {
  ref.watch(appConfigProvider);
  return ref.read(tmdbRepositoryProvider).getDetail(key.type, key.id);
});

final seasonEpisodesProvider =
    FutureProvider.family<List<EpisodeItem>, SeasonKey>((ref, key) async {
  ref.watch(appConfigProvider);
  return ref
      .read(tmdbRepositoryProvider)
      .getSeasonEpisodes(key.tmdbId, key.seasonNumber);
});
