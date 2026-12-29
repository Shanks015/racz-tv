import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/config_provider.dart';
import '../../catalog/data/models/media_item.dart';
import '../../catalog/data/tmdb_repository.dart';

class SearchState {
  const SearchState({
    this.query = '',
    this.items = const [],
    this.isLoading = false,
    this.error,
  });

  final String query;
  final List<MediaItem> items;
  final bool isLoading;
  final Object? error;

  bool get isShowingTrending => query.trim().isEmpty;
}

class SearchNotifier extends Notifier<SearchState> {
  Timer? _debounce;

  @override
  SearchState build() {
    ref.watch(appConfigProvider);
    ref.onDispose(() => _debounce?.cancel());
    Future.microtask(_loadTrending);
    return const SearchState(isLoading: true);
  }

  Future<void> _loadTrending() async {
    try {
      final result = await ref.read(tmdbRepositoryProvider).getTrending();
      if (state.query.trim().isEmpty) {
        state = SearchState(query: '', items: result.items, isLoading: false);
      }
    } catch (e) {
      if (state.query.trim().isEmpty) {
        state = SearchState(query: '', isLoading: false, error: e);
      }
    }
  }

  void updateQuery(String raw) {
    _debounce?.cancel();
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      state = const SearchState(query: '', isLoading: true);
      _loadTrending();
      return;
    }

    state = SearchState(
      query: raw,
      items: state.items,
      isLoading: true,
    );

    _debounce = Timer(const Duration(milliseconds: 400), () {
      _executeSearch(trimmed);
    });
  }

  Future<void> submitNow(String raw) async {
    _debounce?.cancel();
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      state = const SearchState(query: '', isLoading: true);
      await _loadTrending();
      return;
    }
    state = SearchState(query: raw, items: state.items, isLoading: true);
    await _executeSearch(trimmed);
  }

  Future<void> _executeSearch(String trimmed) async {
    try {
      final result =
          await ref.read(tmdbRepositoryProvider).searchMulti(trimmed);
      if (state.query.trim() == trimmed) {
        state = SearchState(
          query: state.query,
          items: result.items,
          isLoading: false,
        );
      }
    } catch (e) {
      if (state.query.trim() == trimmed) {
        state = SearchState(
          query: state.query,
          isLoading: false,
          error: e,
        );
      }
    }
  }
}

final searchProvider = NotifierProvider<SearchNotifier, SearchState>(
  SearchNotifier.new,
);
