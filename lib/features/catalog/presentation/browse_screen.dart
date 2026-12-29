import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../app/theme/overscan.dart';
import '../../../app/theme/tv_theme.dart';
import '../../../core/tv/tv_focusable.dart';
import '../../../core/tv/tv_nav_rail.dart';
import '../data/models/genre.dart';
import '../data/models/media_item.dart';
import 'catalog_providers.dart';
import 'widgets/media_cards.dart';

class BrowseScreen extends ConsumerStatefulWidget {
  const BrowseScreen({super.key, required this.mediaType});

  final MediaType mediaType;

  @override
  ConsumerState<BrowseScreen> createState() => _BrowseScreenState();
}

class _BrowseScreenState extends ConsumerState<BrowseScreen> {
  final FocusNode _firstPosterNode = FocusNode(debugLabel: 'browse_first_poster');
  MediaItem? _focusedItem;

  @override
  void dispose() {
    _firstPosterNode.dispose();
    super.dispose();
  }

  void _focusGridStart() {
    if (_firstPosterNode.canRequestFocus && _firstPosterNode.context != null) {
      _firstPosterNode.requestFocus();
    }
  }

  @override
  Widget build(BuildContext context) {
    final browseState = ref.watch(browseProvider(widget.mediaType));
    final genresAsync = ref.watch(genresProvider(widget.mediaType));
    final hPad = TvOverscan.horizontal(context);
    final vPad = TvOverscan.vertical(context);
    const gridBuffer = 12.0;
    final outerHPad = math.max(0.0, hPad - gridBuffer);
    final title = widget.mediaType == MediaType.movie ? 'Movies' : 'TV Shows';

    final activeItem = _focusedItem ??
        (browseState.items.isNotEmpty ? browseState.items.first : null);
    final activeMeta = activeItem == null
        ? ''
        : '${activeItem.title}  ·  ${activeItem.metadataLine()}';

    return Padding(
      padding: EdgeInsets.only(left: outerHPad, right: outerHPad, top: vPad),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            color: TvColors.background,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: gridBuffer),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(title, style: TvTypography.pageTitle(context)),
                      if (activeMeta.isNotEmpty) ...[
                        const SizedBox(width: 24),
                        Expanded(
                          child: Text(
                            activeMeta,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TvTypography.metadata(),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  height: 64,
                  child: genresAsync.when(
                    loading: () => const SizedBox.shrink(),
                    error: (_, _) => const SizedBox.shrink(),
                    data: (genres) => _GenreBar(
                      genres: genres,
                      selectedGenreId: browseState.selectedGenreId,
                      horizontalBuffer: gridBuffer,
                      onEnterRail: () =>
                          TvNavRailScope.of(context)?.focusSelected(),
                      onMoveDown:
                          browseState.items.isNotEmpty ? _focusGridStart : null,
                      onSelect: (genreId) {
                        setState(() => _focusedItem = null);
                        ref
                            .read(browseProvider(widget.mediaType).notifier)
                            .selectGenre(genreId);
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Expanded(
            child: ClipRect(
              child: _buildBody(context, browseState, gridBuffer),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    BrowseState state,
    double gridBuffer,
  ) {
    if (state.isLoading && state.items.isEmpty) {
      return GridView.builder(
        padding: EdgeInsets.fromLTRB(gridBuffer, gridBuffer, gridBuffer, 36),
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 164,
          childAspectRatio: 2 / 3,
          crossAxisSpacing: 16,
          mainAxisSpacing: 18,
        ),
        itemCount: 12,
        itemBuilder: (_, _) => Container(
          decoration: BoxDecoration(
            color: TvColors.surface,
            borderRadius: BorderRadius.circular(4),
          ),
        ),
      );
    }

    if (state.error != null && state.items.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Unable to load titles',
              style: TvTypography.sectionHeading(),
            ),
            const SizedBox(height: 8),
            Text(
              state.error.toString(),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 18),
            TvFocusable(
              autofocus: true,
              onPressed: () => ref
                  .read(browseProvider(widget.mediaType).notifier)
                  .loadInitial(),
              backgroundColor: TvColors.accent,
              focusedBackgroundColor: TvColors.accent,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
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
      );
    }

    return GridView.builder(
      clipBehavior: Clip.hardEdge,
      padding: EdgeInsets.fromLTRB(gridBuffer, gridBuffer, gridBuffer, 36),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 164,
        childAspectRatio: 2 / 3,
        crossAxisSpacing: 16,
        mainAxisSpacing: 18,
      ),
      itemCount: state.items.length,
      itemBuilder: (context, index) {
        final item = state.items[index];
        return TvPosterCard(
          item: item,
          focusNode: index == 0 ? _firstPosterNode : null,
          onPressed: () => context.push(
            '/detail/${item.mediaType.apiSegment}/${item.id}',
          ),
          onFocused: (cardContext) {
            if (_focusedItem?.id != item.id) {
              setState(() => _focusedItem = item);
            }
            Scrollable.ensureVisible(
              cardContext,
              alignment: 0.3,
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOutCubic,
            );
            if (index >= state.items.length - 6) {
              ref.read(browseProvider(widget.mediaType).notifier).loadNextPage();
            }
          },
        );
      },
    );
  }
}

class _GenreBar extends StatefulWidget {
  const _GenreBar({
    required this.genres,
    required this.selectedGenreId,
    required this.horizontalBuffer,
    required this.onEnterRail,
    required this.onSelect,
    this.onMoveDown,
  });

  final List<Genre> genres;
  final int? selectedGenreId;
  final double horizontalBuffer;
  final VoidCallback onEnterRail;
  final VoidCallback? onMoveDown;
  final ValueChanged<int?> onSelect;

  @override
  State<_GenreBar> createState() => _GenreBarState();
}

class _GenreBarState extends State<_GenreBar> {
  final ScrollController _scrollController = ScrollController();
  late List<FocusNode> _chipNodes;

  int get _entryCount => widget.genres.length + 1;

  @override
  void initState() {
    super.initState();
    _chipNodes = List<FocusNode>.generate(
      _entryCount,
      (i) => FocusNode(debugLabel: 'genre_chip_$i'),
    );
  }

  @override
  void didUpdateWidget(covariant _GenreBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.genres.length != widget.genres.length) {
      for (final node in _chipNodes) {
        node.dispose();
      }
      _chipNodes = List<FocusNode>.generate(
        _entryCount,
        (i) => FocusNode(debugLabel: 'genre_chip_$i'),
      );
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    for (final node in _chipNodes) {
      node.dispose();
    }
    super.dispose();
  }

  void _focusChip(int index) {
    if (index < 0 || index >= _chipNodes.length) return;
    final node = _chipNodes[index];
    node.requestFocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = node.context;
      if (ctx != null && ctx.mounted) {
        Scrollable.ensureVisible(
          ctx,
          alignment: 0.2,
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final entries = <(int?, String)>[
      (null, 'All'),
      ...widget.genres.map((g) => (g.id, g.name)),
    ];

    return ListView.separated(
      controller: _scrollController,
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      padding: EdgeInsets.symmetric(
        horizontal: widget.horizontalBuffer,
        vertical: 6,
      ),
      itemCount: entries.length,
      separatorBuilder: (_, _) => const SizedBox(width: 10),
      itemBuilder: (context, index) {
        final entry = entries[index];
        final isSelected = entry.$1 == widget.selectedGenreId;
        return Center(
          child: Focus(
            skipTraversal: true,
            canRequestFocus: false,
            onKeyEvent: (_, event) {
              if (event is! KeyDownEvent) return KeyEventResult.ignored;
              if (event.logicalKey == LogicalKeyboardKey.arrowLeft) {
                if (index == 0) {
                  widget.onEnterRail();
                } else {
                  _focusChip(index - 1);
                }
                return KeyEventResult.handled;
              }
              if (event.logicalKey == LogicalKeyboardKey.arrowRight) {
                if (index < entries.length - 1) {
                  _focusChip(index + 1);
                }
                return KeyEventResult.handled;
              }
              if (event.logicalKey == LogicalKeyboardKey.arrowDown &&
                  widget.onMoveDown != null) {
                widget.onMoveDown!();
                return KeyEventResult.handled;
              }
              return KeyEventResult.ignored;
            },
            child: TvFocusable(
              focusNode: _chipNodes[index],
              autofocus: index == 0,
              onPressed: () => widget.onSelect(entry.$1),
              onFocusChange: (focused) {
                if (focused) {
                  final ctx = _chipNodes[index].context;
                  if (ctx != null) {
                    Scrollable.ensureVisible(
                      ctx,
                      alignment: 0.2,
                      duration: const Duration(milliseconds: 160),
                    );
                  }
                }
              },
              focusScale: 1.03,
              unfocusedOpacity: isSelected ? 1.0 : 0.75,
              borderRadius: 4,
              gap: 2,
              backgroundColor: Colors.transparent,
              focusedBackgroundColor: TvColors.surface,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    entry.$2,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 13.5,
                      height: 1.2,
                      fontWeight: isSelected ? FontWeight.w700 : FontWeight.w400,
                      letterSpacing: -0.1,
                      color: isSelected
                          ? TvColors.textPrimary
                          : TvColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Container(
                    height: 2,
                    width: 20,
                    color: isSelected ? TvColors.accent : Colors.transparent,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
