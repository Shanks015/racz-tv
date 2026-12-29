import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/overscan.dart';
import '../../../app/theme/tv_theme.dart';
import '../../../core/network/tmdb_image.dart';
import '../../../core/tv/tv_focusable.dart';
import '../../../core/tv/tv_horizontal_list.dart';
import '../../../core/tv/tv_nav_rail.dart';
import '../../library/domain/watch_progress.dart';
import '../../library/presentation/library_providers.dart';
import '../../player/data/vidy_url_builder.dart';
import '../data/models/media_item.dart';
import 'catalog_providers.dart';
import 'widgets/hero_banner.dart';
import 'widgets/media_cards.dart';
import 'widgets/media_swimlane.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  final ScrollController _scrollController = ScrollController();
  final GlobalKey _continueRowKey = GlobalKey();
  final List<GlobalKey> _rowKeys = List<GlobalKey>.generate(
    5,
    (_) => GlobalKey(),
  );

  String _activeRowId = 'hero';

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _onRowEntered(String rowId, {GlobalKey? rowKey}) {
    if (_activeRowId == rowId) return;
    _activeRowId = rowId;
    if (rowId == 'hero') {
      _scrollToTop();
    } else if (rowKey != null) {
      _scrollToKey(rowKey);
    }
  }

  void _scrollToTop() {
    if (!_scrollController.hasClients) return;
    _scrollController.animateTo(
      0,
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
    );
  }

  void _scrollToKey(GlobalKey key) {
    final ctx = key.currentContext;
    if (ctx == null) return;
    Scrollable.ensureVisible(
      ctx,
      alignment: 0.28,
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final feedAsync = ref.watch(homeFeedProvider);
    final continueItems =
        ref.watch(continueWatchingProvider).asData?.value ?? const [];

    return feedAsync.when(
      loading: () => const _HomeSkeleton(),
      error: (error, _) => _HomeError(
        message: error.toString(),
        onRetry: () => ref.read(homeFeedProvider.notifier).refresh(),
      ),
      data: (feed) {
        final rows = <(String, List<MediaItem>)>[
          ('Trending Today', feed.trending),
          ('Popular Movies', feed.popularMovies),
          ('Top Rated Movies', feed.topRatedMovies),
          ('Popular Series', feed.popularTv),
          ('Top Rated Series', feed.topRatedTv),
        ];

        return SingleChildScrollView(
          controller: _scrollController,
          padding: const EdgeInsets.only(bottom: 48),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (feed.hero != null)
                HeroBanner(
                  item: feed.hero!,
                  onCtaFocused: () => _onRowEntered('hero'),
                  onPlay: () {
                    final heroProgress = continueItems
                        .cast<WatchProgress?>()
                        .firstWhere(
                          (p) =>
                              p?.tmdbId == feed.hero!.id &&
                              p?.mediaType == feed.hero!.mediaType,
                          orElse: () => null,
                        );
                    context.push(
                      '/player',
                      extra: PlaybackRequest(
                        tmdbId: feed.hero!.id,
                        mediaType: feed.hero!.mediaType,
                        title: feed.hero!.title,
                        posterPath: feed.hero!.posterPath,
                        backdropPath: feed.hero!.backdropPath,
                        seasonNumber: heroProgress?.seasonNumber ??
                            (feed.hero!.mediaType == MediaType.tv ? 1 : null),
                        episodeNumber: heroProgress?.episodeNumber ??
                            (feed.hero!.mediaType == MediaType.tv ? 1 : null),
                        episodeName: heroProgress?.episodeName,
                        resumeSeconds: heroProgress?.positionSeconds ?? 0,
                      ),
                    );
                  },
                  onDetails: () => context.push(
                    '/detail/${feed.hero!.mediaType.apiSegment}/${feed.hero!.id}',
                  ),
                ),
              const SizedBox(height: 8),
              if (continueItems.isNotEmpty) ...[
                KeyedSubtree(
                  key: _continueRowKey,
                  child: _ContinueWatchingSwimlane(
                    items: continueItems,
                    onRowFocused: () =>
                        _onRowEntered('continue', rowKey: _continueRowKey),
                    onSelect: (progress) => context.push(
                      '/player',
                      extra: PlaybackRequest(
                        tmdbId: progress.tmdbId,
                        mediaType: progress.mediaType,
                        title: progress.title,
                        posterPath: progress.posterPath,
                        backdropPath: progress.backdropPath,
                        seasonNumber: progress.seasonNumber,
                        episodeNumber: progress.episodeNumber,
                        episodeName: progress.episodeName,
                        resumeSeconds: progress.positionSeconds,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
              ],
              for (int i = 0; i < rows.length; i++) ...[
                KeyedSubtree(
                  key: _rowKeys[i],
                  child: MediaSwimlane(
                    title: rows[i].$1,
                    items: rows[i].$2,
                    onRowFocused: () =>
                        _onRowEntered('row_$i', rowKey: _rowKeys[i]),
                    onSelect: (item) => context.push(
                      '/detail/${item.mediaType.apiSegment}/${item.id}',
                    ),
                  ),
                ),
                const SizedBox(height: 24),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _ContinueWatchingSwimlane extends StatelessWidget {
  const _ContinueWatchingSwimlane({
    required this.items,
    required this.onRowFocused,
    required this.onSelect,
  });

  final List<WatchProgress> items;
  final VoidCallback onRowFocused;
  final ValueChanged<WatchProgress> onSelect;

  @override
  Widget build(BuildContext context) {
    final hPad = TvOverscan.horizontal(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.symmetric(horizontal: hPad),
          child: Text(
            'Continue Watching',
            style: TvTypography.sectionHeading(),
          ),
        ),
        const SizedBox(height: 8),
        TvHorizontalList(
          height: 242,
          itemCount: items.length,
          separatorWidth: 14,
          estimatedItemExtent: 290,
          clampStart: false,
          clampEnd: true,
          onExitLeft: () => TvNavRailScope.of(context)?.focusSelected(),
          onRowFocused: onRowFocused,
          padding: EdgeInsets.fromLTRB(hPad, 8, hPad * 0.5, 8),
          debugLabelPrefix: 'continue_card',
          itemBuilder: (context, index, focusNode) {
            final item = items[index];
            final imageUrl = TmdbImage.backdrop(
                  item.backdropPath ?? item.posterPath,
                  size: 'w780',
                );
            final subtitle = item.mediaType == MediaType.tv &&
                    item.seasonNumber != null &&
                    item.episodeNumber != null
                ? 'S${item.seasonNumber} E${item.episodeNumber}  ·  ${item.formattedPosition}'
                : 'Resume  ·  ${item.formattedPosition}';

            return TvLandscapeCard(
              focusNode: focusNode,
              title: item.title,
              subtitle: subtitle,
              imageUrl: imageUrl,
              progress: item.fraction,
              onPressed: () => onSelect(item),
            );
          },
        ),
      ],
    );
  }
}

class _HomeSkeleton extends StatelessWidget {
  const _HomeSkeleton();

  @override
  Widget build(BuildContext context) {
    final hPad = TvOverscan.horizontal(context);
    final vPad = TvOverscan.vertical(context);

    return Padding(
      padding: EdgeInsets.symmetric(horizontal: hPad, vertical: vPad),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 140),
          Container(
            width: 340,
            height: 38,
            decoration: BoxDecoration(
              color: TvColors.surface,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          const SizedBox(height: 14),
          Container(
            width: 200,
            height: 16,
            decoration: BoxDecoration(
              color: TvColors.surface,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          const SizedBox(height: 56),
          Expanded(
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: 7,
              separatorBuilder: (_, _) => const SizedBox(width: 14),
              itemBuilder: (_, _) => SizedBox(
                width: 144,
                child: AspectRatio(
                  aspectRatio: 2 / 3,
                  child: Container(
                    decoration: BoxDecoration(
                      color: TvColors.surface,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HomeError extends StatelessWidget {
  const _HomeError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: TvOverscan.symmetric(context),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 540),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Unable to load catalog',
                style: TvTypography.pageTitle(context),
              ),
              const SizedBox(height: 10),
              Text(
                message,
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 20),
              TvFocusable(
                autofocus: true,
                onPressed: onRetry,
                backgroundColor: TvColors.accent,
                focusedBackgroundColor: TvColors.accent,
                padding: const EdgeInsets.symmetric(
                  horizontal: 22,
                  vertical: 11,
                ),
                child: const Text(
                  'Retry',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: TvColors.background,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
