import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/overscan.dart';
import '../../../app/theme/tv_theme.dart';
import '../../../core/tv/tv_focusable.dart';
import '../../../core/tv/tv_nav_rail.dart';
import '../../catalog/data/models/media_item.dart';
import '../../catalog/presentation/widgets/media_cards.dart';
import 'library_providers.dart';

class WatchlistScreen extends ConsumerStatefulWidget {
  const WatchlistScreen({super.key});

  @override
  ConsumerState<WatchlistScreen> createState() => _WatchlistScreenState();
}

class _WatchlistScreenState extends ConsumerState<WatchlistScreen> {
  MediaItem? _focusedItem;

  @override
  Widget build(BuildContext context) {
    final watchlistAsync = ref.watch(watchlistProvider);
    final hPad = TvOverscan.horizontal(context);
    final vPad = TvOverscan.vertical(context);
    const gridBuffer = 12.0;
    final outerHPad = math.max(0.0, hPad - gridBuffer);

    final items = watchlistAsync.asData?.value ?? const [];
    final activeItem = _focusedItem ??
        (items.isNotEmpty ? items.first.toMediaItem() : null);
    final activeMeta = activeItem == null
        ? 'Your saved films and series'
        : '${activeItem.title}  ·  ${activeItem.metadataLine()}';

    return Padding(
      padding: EdgeInsets.only(left: outerHPad, right: outerHPad, top: vPad),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            color: TvColors.background,
            padding: const EdgeInsets.symmetric(horizontal: gridBuffer),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Watchlist', style: TvTypography.pageTitle(context)),
                const SizedBox(height: 8),
                Text(
                  activeMeta,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TvTypography.metadata(),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Expanded(
            child: ClipRect(
              child: watchlistAsync.when(
                loading: () => const SizedBox.shrink(),
                error: (e, _) => Center(
                  child: Text(
                    e.toString(),
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ),
                data: (saved) {
                  if (saved.isEmpty) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'Your watchlist is empty.',
                              style: TvTypography.sectionHeading(),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Open any movie or series and select Save to Watchlist.',
                              style: Theme.of(context).textTheme.bodyMedium,
                            ),
                            const SizedBox(height: 20),
                            TvFocusable(
                              autofocus: true,
                              onPressed: () =>
                                  TvNavRailScope.of(context)?.focusSelected(),
                              backgroundColor: TvColors.surface,
                              focusedBackgroundColor: TvColors.surfaceElevated,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 20,
                                vertical: 10,
                              ),
                              child: const Text('Browse Catalog'),
                            ),
                          ],
                        ),
                      ),
                    );
                  }

                  return GridView.builder(
                    clipBehavior: Clip.hardEdge,
                    padding: const EdgeInsets.fromLTRB(
                      gridBuffer,
                      gridBuffer,
                      gridBuffer,
                      36,
                    ),
                    gridDelegate:
                        const SliverGridDelegateWithMaxCrossAxisExtent(
                      maxCrossAxisExtent: 164,
                      childAspectRatio: 2 / 3,
                      crossAxisSpacing: 16,
                      mainAxisSpacing: 18,
                    ),
                    itemCount: saved.length,
                    itemBuilder: (context, index) {
                      final media = saved[index].toMediaItem();
                      return TvPosterCard(
                        item: media,
                        autofocus: index == 0,
                        onPressed: () => context.push(
                          '/detail/${media.mediaType.apiSegment}/${media.id}',
                        ),
                        onFocused: (cardContext) {
                          if (_focusedItem?.id != media.id ||
                              _focusedItem?.mediaType != media.mediaType) {
                            setState(() => _focusedItem = media);
                          }
                          Scrollable.ensureVisible(
                            cardContext,
                            alignment: 0.3,
                            duration: const Duration(milliseconds: 180),
                            curve: Curves.easeOutCubic,
                          );
                        },
                      );
                    },
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}
