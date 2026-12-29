import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../app/theme/overscan.dart';
import '../../../app/theme/tv_theme.dart';
import '../../../core/network/tmdb_image.dart';
import '../../../core/tv/tv_focusable.dart';
import '../../../core/tv/tv_horizontal_list.dart';
import '../../library/domain/watch_progress.dart';
import '../../library/presentation/library_providers.dart';
import '../../player/data/vidy_url_builder.dart';
import '../data/models/media_detail.dart';
import '../data/models/media_item.dart';
import 'catalog_providers.dart';
import 'widgets/media_cards.dart';
import 'widgets/media_swimlane.dart';

class DetailScreen extends ConsumerStatefulWidget {
  const DetailScreen({
    super.key,
    required this.mediaType,
    required this.id,
  });

  final MediaType mediaType;
  final int id;

  @override
  ConsumerState<DetailScreen> createState() => _DetailScreenState();
}

class _DetailScreenState extends ConsumerState<DetailScreen> {
  final ScrollController _scrollController = ScrollController();
  final FocusNode _heroPlayNode = FocusNode(debugLabel: 'detail_hero_play');
  final GlobalKey _seasonsRowKey = GlobalKey();
  final GlobalKey _episodesRowKey = GlobalKey();
  final GlobalKey _castRowKey = GlobalKey();
  final GlobalKey _recsRowKey = GlobalKey();

  int? _selectedSeason;
  String _activeRowId = 'hero';
  bool _initialFocusRequested = false;

  @override
  void dispose() {
    _scrollController.dispose();
    _heroPlayNode.dispose();
    super.dispose();
  }

  void _ensureHeroFocus() {
    if (_initialFocusRequested) return;
    _initialFocusRequested = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted &&
          _heroPlayNode.canRequestFocus &&
          _heroPlayNode.context != null) {
        _heroPlayNode.requestFocus();
      }
    });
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
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
    );
  }

  void _scrollToKey(GlobalKey key) {
    final ctx = key.currentContext;
    if (ctx == null) return;
    Scrollable.ensureVisible(
      ctx,
      alignment: 0.22,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
    );
  }

  void _launchPlayer(
    BuildContext context, {
    required MediaDetail detail,
    int? season,
    int? episode,
    String? episodeName,
    int resumeSeconds = 0,
  }) {
    context.push(
      '/player',
      extra: PlaybackRequest(
        tmdbId: detail.id,
        mediaType: detail.mediaType,
        title: detail.title,
        posterPath: detail.posterPath,
        backdropPath: detail.backdropPath,
        seasonNumber: detail.mediaType == MediaType.tv ? (season ?? 1) : null,
        episodeNumber: detail.mediaType == MediaType.tv ? (episode ?? 1) : null,
        episodeName: episodeName,
        resumeSeconds: resumeSeconds,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final key = (type: widget.mediaType, id: widget.id);
    final detailAsync = ref.watch(mediaDetailProvider(key));
    final inWatchlist = ref.watch(isInWatchlistProvider(key));
    final progressAsync = ref.watch(titleProgressProvider(key));

    ref.listen(mediaDetailProvider(key), (prev, next) {
      if (next.hasValue && !_initialFocusRequested) {
        _ensureHeroFocus();
      }
    });
    if (detailAsync.hasValue && !_initialFocusRequested) {
      _ensureHeroFocus();
    }

    return Scaffold(
      backgroundColor: TvColors.background,
      body: detailAsync.when(
        loading: () => const Center(
          child: CircularProgressIndicator(color: TvColors.accent),
        ),
        error: (error, _) => _DetailError(
          message: error.toString(),
          onRetry: () => ref.invalidate(mediaDetailProvider(key)),
          onBack: () => context.pop(),
        ),
        data: (detail) {
          final activeSeason = _resolveSelectedSeason(detail);
          final progress = progressAsync.asData?.value;

          return SingleChildScrollView(
            controller: _scrollController,
            padding: const EdgeInsets.only(bottom: 48),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _DetailHero(
                  detail: detail,
                  progress: progress,
                  inWatchlist: inWatchlist,
                  playFocusNode: _heroPlayNode,
                  onCtaFocused: () => _onRowEntered('hero'),
                  onPlay: () {
                    final resumeSec =
                        (progress != null && !progress.isCompleted)
                            ? progress.positionSeconds
                            : 0;
                    _launchPlayer(
                      context,
                      detail: detail,
                      season: progress?.seasonNumber ?? activeSeason ?? 1,
                      episode: progress?.episodeNumber ?? 1,
                      episodeName: progress?.episodeName,
                      resumeSeconds: resumeSec,
                    );
                  },
                  onToggleWatchlist: () async {
                    await ref
                        .read(watchlistProvider.notifier)
                        .toggle(detail.toWatchlistItem());
                  },
                  onBack: () => context.pop(),
                ),
                if (detail.mediaType == MediaType.tv &&
                    detail.seasons.isNotEmpty &&
                    activeSeason != null) ...[
                  const SizedBox(height: 12),
                  _SeasonsSection(
                    tvId: detail.id,
                    detail: detail,
                    seasons: detail.seasons,
                    selectedSeason: activeSeason,
                    seasonsRowKey: _seasonsRowKey,
                    episodesRowKey: _episodesRowKey,
                    onSelectSeason: (seasonNumber) {
                      setState(() => _selectedSeason = seasonNumber);
                    },
                    onSeasonsFocused: () =>
                        _onRowEntered('seasons', rowKey: _seasonsRowKey),
                    onEpisodesFocused: () =>
                        _onRowEntered('episodes', rowKey: _episodesRowKey),
                    onSelectEpisode: (episode, epProgress) {
                      final resumeSec =
                          (epProgress != null && !epProgress.isCompleted)
                              ? epProgress.positionSeconds
                              : 0;
                      _launchPlayer(
                        context,
                        detail: detail,
                        season: episode.seasonNumber,
                        episode: episode.episodeNumber,
                        episodeName: episode.name,
                        resumeSeconds: resumeSec,
                      );
                    },
                  ),
                ],
                if (detail.cast.isNotEmpty) ...[
                  const SizedBox(height: 28),
                  KeyedSubtree(
                    key: _castRowKey,
                    child: _CastStrip(
                      cast: detail.cast,
                      onRowFocused: () =>
                          _onRowEntered('cast', rowKey: _castRowKey),
                    ),
                  ),
                ],
                if (detail.recommendations.isNotEmpty) ...[
                  const SizedBox(height: 28),
                  KeyedSubtree(
                    key: _recsRowKey,
                    child: MediaSwimlane(
                      title: 'More Like This',
                      items: detail.recommendations,
                      clampStart: true,
                      onRowFocused: () =>
                          _onRowEntered('recs', rowKey: _recsRowKey),
                      onSelect: (rec) => context.push(
                        '/detail/${rec.mediaType.apiSegment}/${rec.id}',
                      ),
                    ),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  int? _resolveSelectedSeason(MediaDetail detail) {
    if (detail.seasons.isEmpty) return null;
    if (_selectedSeason != null &&
        detail.seasons.any((s) => s.seasonNumber == _selectedSeason)) {
      return _selectedSeason;
    }
    return detail.seasons.first.seasonNumber;
  }
}

class _DetailHero extends StatelessWidget {
  const _DetailHero({
    required this.detail,
    required this.progress,
    required this.inWatchlist,
    required this.playFocusNode,
    required this.onPlay,
    required this.onToggleWatchlist,
    required this.onBack,
    this.onCtaFocused,
  });

  final MediaDetail detail;
  final WatchProgress? progress;
  final bool inWatchlist;
  final FocusNode playFocusNode;
  final VoidCallback onPlay;
  final VoidCallback onToggleWatchlist;
  final VoidCallback onBack;
  final VoidCallback? onCtaFocused;

  String _playLabel() {
    final p = progress;
    if (detail.mediaType == MediaType.movie) {
      if (p != null && !p.isCompleted && p.positionSeconds > 0) {
        return 'Resume · ${p.formattedPosition}';
      }
      return 'Watch Now';
    }

    if (p != null &&
        !p.isCompleted &&
        p.positionSeconds > 0 &&
        p.seasonNumber != null &&
        p.episodeNumber != null) {
      return 'Resume S${p.seasonNumber} E${p.episodeNumber} · ${p.formattedPosition}';
    }
    final firstSeason =
        detail.seasons.isNotEmpty ? detail.seasons.first.seasonNumber : 1;
    return 'Watch S$firstSeason E1';
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final heroHeight = (size.height * 0.60).clamp(340.0, 460.0);
    final hPad = TvOverscan.horizontal(context);
    final vPad = TvOverscan.vertical(context);
    final backdropUrl = TmdbImage.backdrop(detail.backdropPath, size: 'w1280');
    final meta = detail.metadataLine();
    final genres = detail.genreLine();

    return SizedBox(
      height: heroHeight,
      width: double.infinity,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (backdropUrl != null)
            CachedNetworkImage(
              imageUrl: backdropUrl,
              fit: BoxFit.cover,
              alignment: Alignment.topCenter,
              placeholder: (_, _) => Container(color: TvColors.background),
              errorWidget: (_, _, _) => Container(color: TvColors.background),
            )
          else
            Container(color: TvColors.surface),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                stops: [0.0, 0.50, 0.88],
                colors: [
                  TvColors.background,
                  Color(0xC70B0B0C),
                  Color(0x000B0B0C),
                ],
              ),
            ),
          ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.bottomCenter,
                end: Alignment.topCenter,
                stops: [0.0, 0.36, 0.75],
                colors: [
                  TvColors.background,
                  Color(0x990B0B0C),
                  Color(0x000B0B0C),
                ],
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.only(
              left: hPad,
              right: hPad,
              top: vPad,
              bottom: 28,
            ),
            child: Align(
              alignment: Alignment.bottomLeft,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: size.width * 0.62),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          detail.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TvTypography.heroTitle(context, size: 42),
                        ),
                        if (meta.isNotEmpty || genres.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          Text(
                            [
                              if (meta.isNotEmpty) meta,
                              if (genres.isNotEmpty) genres,
                            ].join('  ·  '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TvTypography.metadata(),
                          ),
                        ],
                        if (detail.overview.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          Text(
                            detail.overview,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 22),
                  Wrap(
                      spacing: 14,
                      runSpacing: 10,
                      children: [
                        TvFocusable(
                          focusNode: playFocusNode,
                          autofocus: true,
                          onPressed: onPlay,
                          onFocusChange: (focused) {
                            if (focused) onCtaFocused?.call();
                          },
                          focusScale: 1.05,
                          unfocusedOpacity: 0.94,
                          borderRadius: 4,
                          gap: 3,
                          backgroundColor: TvColors.accent,
                          focusedBackgroundColor: TvColors.accent,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 22,
                            vertical: 11,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.play_arrow_rounded,
                                size: 20,
                                color: TvColors.background,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                _playLabel(),
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -0.1,
                                  color: TvColors.background,
                                ),
                              ),
                            ],
                          ),
                        ),
                        TvFocusable(
                          onPressed: onToggleWatchlist,
                          onFocusChange: (focused) {
                            if (focused) onCtaFocused?.call();
                          },
                          focusScale: 1.05,
                          unfocusedOpacity: 0.85,
                          borderRadius: 4,
                          gap: 3,
                          backgroundColor: TvColors.surface,
                          focusedBackgroundColor: TvColors.surfaceElevated,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 11,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                inWatchlist
                                    ? Icons.bookmark_rounded
                                    : Icons.bookmark_outline_rounded,
                                size: 18,
                                color: inWatchlist
                                    ? TvColors.accent
                                    : TvColors.textPrimary,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                inWatchlist
                                    ? 'In Watchlist'
                                    : 'Save to Watchlist',
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: -0.1,
                                  color: TvColors.textPrimary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        TvFocusable(
                          onPressed: onBack,
                          onFocusChange: (focused) {
                            if (focused) onCtaFocused?.call();
                          },
                          focusScale: 1.05,
                          unfocusedOpacity: 0.85,
                          borderRadius: 4,
                          gap: 3,
                          backgroundColor: TvColors.surface,
                          focusedBackgroundColor: TvColors.surfaceElevated,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 11,
                          ),
                          child: Text(
                            'Back',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              letterSpacing: -0.1,
                              color: TvColors.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SeasonsSection extends ConsumerWidget {
  const _SeasonsSection({
    required this.tvId,
    required this.detail,
    required this.seasons,
    required this.selectedSeason,
    required this.seasonsRowKey,
    required this.episodesRowKey,
    required this.onSelectSeason,
    required this.onSeasonsFocused,
    required this.onEpisodesFocused,
    required this.onSelectEpisode,
  });

  final int tvId;
  final MediaDetail detail;
  final List<SeasonSummary> seasons;
  final int selectedSeason;
  final GlobalKey seasonsRowKey;
  final GlobalKey episodesRowKey;
  final ValueChanged<int> onSelectSeason;
  final VoidCallback onSeasonsFocused;
  final VoidCallback onEpisodesFocused;
  final void Function(EpisodeItem episode, WatchProgress? progress)
      onSelectEpisode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hPad = TvOverscan.horizontal(context);
    final seasonKey = (tmdbId: tvId, seasonNumber: selectedSeason);
    final episodesAsync = ref.watch(seasonEpisodesProvider(seasonKey));
    final progressMap =
        ref.watch(seasonProgressProvider(seasonKey)).asData?.value ?? const {};

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        KeyedSubtree(
          key: seasonsRowKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: EdgeInsets.symmetric(horizontal: hPad),
                child: Text('Episodes', style: TvTypography.sectionHeading()),
              ),
              const SizedBox(height: 8),
              TvHorizontalList(
                height: 54,
                itemCount: seasons.length,
                separatorWidth: 10,
                estimatedItemExtent: 108,
                clampStart: true,
                clampEnd: true,
                onRowFocused: onSeasonsFocused,
                padding: EdgeInsets.symmetric(horizontal: hPad, vertical: 4),
                debugLabelPrefix: 'season_tab',
                itemBuilder: (context, index, focusNode) {
                  final season = seasons[index];
                  final isSelected = season.seasonNumber == selectedSeason;
                  return Center(
                    child: TvFocusable(
                      focusNode: focusNode,
                      onPressed: () => onSelectSeason(season.seasonNumber),
                      focusScale: 1.03,
                      unfocusedOpacity: isSelected ? 1.0 : 0.78,
                      borderRadius: 4,
                      gap: 2,
                      backgroundColor: Colors.transparent,
                      focusedBackgroundColor: TvColors.surface,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 5,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            season.name,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 13.5,
                              height: 1.2,
                              fontWeight: isSelected
                                  ? FontWeight.w700
                                  : FontWeight.w400,
                              color: isSelected
                                  ? TvColors.textPrimary
                                  : TvColors.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Container(
                            height: 2,
                            width: 22,
                            color: isSelected
                                ? TvColors.accent
                                : Colors.transparent,
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        KeyedSubtree(
          key: episodesRowKey,
          child: episodesAsync.when(
            loading: () => SizedBox(
              height: 248,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: EdgeInsets.symmetric(horizontal: hPad),
                itemCount: 4,
                separatorBuilder: (_, _) => const SizedBox(width: 14),
                itemBuilder: (_, _) => SizedBox(
                  width: 276,
                  child: AspectRatio(
                    aspectRatio: 16 / 9,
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
            error: (e, _) => Padding(
              padding: EdgeInsets.symmetric(horizontal: hPad),
              child: Text(
                'Unable to load episodes: $e',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
            data: (episodes) => TvHorizontalList(
              height: 248,
              itemCount: episodes.length,
              separatorWidth: 14,
              estimatedItemExtent: 290,
              clampStart: true,
              clampEnd: true,
              onRowFocused: onEpisodesFocused,
              padding: EdgeInsets.fromLTRB(hPad, 8, hPad * 0.5, 8),
              debugLabelPrefix: 'episode_card',
              itemBuilder: (cardCtx, index, focusNode) {
                final ep = episodes[index];
                final epProgress = progressMap[ep.episodeNumber];
                final imageUrl = TmdbImage.backdrop(
                  ep.stillPath ?? detail.backdropPath,
                  size: 'w780',
                );
                return TvLandscapeCard(
                  focusNode: focusNode,
                  title: '${ep.shortCode}  ·  ${ep.name}',
                  subtitle: ep.metadataLine(),
                  imageUrl: imageUrl,
                  progress: epProgress?.fraction ?? 0.0,
                  onPressed: () => onSelectEpisode(ep, epProgress),
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

class _CastStrip extends StatelessWidget {
  const _CastStrip({
    required this.cast,
    required this.onRowFocused,
  });

  final List<CastMember> cast;
  final VoidCallback onRowFocused;

  @override
  Widget build(BuildContext context) {
    final hPad = TvOverscan.horizontal(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.symmetric(horizontal: hPad),
          child: Text('Cast', style: TvTypography.sectionHeading()),
        ),
        const SizedBox(height: 12),
        TvHorizontalList(
          height: 104,
          itemCount: cast.length,
          separatorWidth: 12,
          estimatedItemExtent: 246,
          clampStart: true,
          clampEnd: true,
          onRowFocused: onRowFocused,
          padding: EdgeInsets.fromLTRB(hPad, 6, hPad * 0.5, 6),
          debugLabelPrefix: 'cast_card',
          itemBuilder: (context, index, focusNode) {
            final member = cast[index];
            final profileUrl = TmdbImage.profile(member.profilePath);
            return TvFocusable(
              focusNode: focusNode,
              onPressed: () {},
              focusScale: 1.03,
              unfocusedOpacity: 0.85,
              borderRadius: 4,
              gap: 3,
              backgroundColor: TvColors.surface,
              focusedBackgroundColor: TvColors.surfaceElevated,
              padding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 10,
              ),
              child: SizedBox(
                width: 210,
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: Container(
                        width: 44,
                        height: 54,
                        color: TvColors.surfaceElevated,
                        child: profileUrl != null
                            ? CachedNetworkImage(
                                imageUrl: profileUrl,
                                fit: BoxFit.cover,
                              )
                            : const Icon(
                                Icons.person_outline_rounded,
                                color: TvColors.textSecondary,
                                size: 22,
                              ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            member.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          if (member.character.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              member.character,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodyMedium,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

class _DetailError extends StatelessWidget {
  const _DetailError({
    required this.message,
    required this.onRetry,
    required this.onBack,
  });

  final String message;
  final VoidCallback onRetry;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: TvOverscan.symmetric(context),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Unable to load title',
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
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TvFocusable(
                    autofocus: true,
                    onPressed: onRetry,
                    backgroundColor: TvColors.accent,
                    focusedBackgroundColor: TvColors.accent,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 10,
                    ),
                    child: const Text(
                      'Retry',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: TvColors.background,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  TvFocusable(
                    onPressed: onBack,
                    backgroundColor: TvColors.surface,
                    focusedBackgroundColor: TvColors.surfaceElevated,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 10,
                    ),
                    child: const Text('Back'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
