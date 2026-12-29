import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../catalog/data/models/media_item.dart';
import '../data/library_repository.dart';
import '../domain/watch_progress.dart';
import '../domain/watchlist_item.dart';

class WatchlistNotifier extends AsyncNotifier<List<WatchlistItem>> {
  @override
  Future<List<WatchlistItem>> build() {
    return ref.read(libraryRepositoryProvider).getWatchlist();
  }

  Future<bool> toggle(WatchlistItem item) async {
    final saved =
        await ref.read(libraryRepositoryProvider).toggleWatchlist(item);
    state = AsyncData(await ref.read(libraryRepositoryProvider).getWatchlist());
    return saved;
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(
      () => ref.read(libraryRepositoryProvider).getWatchlist(),
    );
  }

  Future<void> clearAll() async {
    await ref.read(libraryRepositoryProvider).clearWatchlist();
    state = const AsyncData([]);
  }
}

final watchlistProvider =
    AsyncNotifierProvider<WatchlistNotifier, List<WatchlistItem>>(
  WatchlistNotifier.new,
);

typedef TitleKey = ({MediaType type, int id});
typedef SeasonKey = ({int tmdbId, int seasonNumber});

final isInWatchlistProvider = Provider.family<bool, TitleKey>((ref, key) {
  final list = ref.watch(watchlistProvider).asData?.value;
  if (list == null) return false;
  final targetId = WatchlistItem.buildId(key.type, key.id);
  return list.any((item) => item.id == targetId);
});

final titleProgressProvider =
    FutureProvider.family<WatchProgress?, TitleKey>((ref, key) {
  return ref
      .read(libraryRepositoryProvider)
      .getLatestProgressForTitle(key.type, key.id);
});

final seasonProgressProvider =
    FutureProvider.family<Map<int, WatchProgress>, SeasonKey>((ref, key) {
  return ref
      .read(libraryRepositoryProvider)
      .getSeasonEpisodeProgress(key.tmdbId, key.seasonNumber);
});

final continueWatchingProvider =
    FutureProvider<List<WatchProgress>>((ref) {
  return ref.read(libraryRepositoryProvider).getContinueWatching();
});
