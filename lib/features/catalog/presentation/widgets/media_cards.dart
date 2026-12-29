import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../../app/theme/tv_theme.dart';
import '../../../../core/network/tmdb_image.dart';
import '../../../../core/tv/tv_focusable.dart';
import '../../data/models/media_item.dart';

/// Artwork-only 2:3 movie/TV poster with 4px radius and Editorial Cinema focus frame.
class TvPosterCard extends StatelessWidget {
  const TvPosterCard({
    super.key,
    required this.item,
    required this.onPressed,
    this.onFocused,
    this.focusNode,
    this.autofocus = false,
    this.width,
  });

  final MediaItem item;
  final VoidCallback onPressed;
  final ValueChanged<BuildContext>? onFocused;
  final FocusNode? focusNode;
  final bool autofocus;
  final double? width;

  @override
  Widget build(BuildContext context) {
    final posterUrl = TmdbImage.poster(item.posterPath, size: 'w342');

    final card = AspectRatio(
      aspectRatio: 2 / 3,
      child: Builder(
        builder: (cardContext) {
          return TvFocusable(
            focusNode: focusNode,
            autofocus: autofocus,
            onPressed: onPressed,
            focusScale: 1.05,
            unfocusedOpacity: 0.85,
            borderRadius: 4,
            gap: 3,
            onFocusChange: (focused) {
              if (focused) {
                onFocused?.call(cardContext);
              }
            },
            child: SizedBox.expand(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: Container(
                  color: TvColors.surface,
                  child: posterUrl != null
                      ? CachedNetworkImage(
                          imageUrl: posterUrl,
                          fit: BoxFit.cover,
                          fadeInDuration: const Duration(milliseconds: 180),
                          placeholder: (_, _) =>
                              Container(color: TvColors.surface),
                          errorWidget: (_, _, _) =>
                              _PosterFallback(title: item.title),
                        )
                      : _PosterFallback(title: item.title),
                ),
              ),
            ),
          );
        },
      ),
    );

    if (width != null) {
      return SizedBox(width: width, child: card);
    }
    return card;
  }
}

class _PosterFallback extends StatelessWidget {
  const _PosterFallback({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: TvColors.surface,
      padding: const EdgeInsets.all(12),
      alignment: Alignment.bottomLeft,
      child: Text(
        title,
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: TvColors.textSecondary,
              fontWeight: FontWeight.w600,
            ),
      ),
    );
  }
}

/// 16:9 landscape card with 4px radius and thin 2px #E5A93B bottom progress bar.
class TvLandscapeCard extends StatelessWidget {
  const TvLandscapeCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.imageUrl,
    required this.progress,
    required this.onPressed,
    this.onFocused,
    this.focusNode,
    this.width = 276,
  });

  final String title;
  final String subtitle;
  final String? imageUrl;
  final double progress;
  final VoidCallback onPressed;
  final ValueChanged<BuildContext>? onFocused;
  final FocusNode? focusNode;
  final double width;

  @override
  Widget build(BuildContext context) {
    final clamped = progress.clamp(0.0, 1.0);

    return SizedBox(
      width: width,
      child: Builder(
        builder: (cardContext) {
          return TvFocusable(
            focusNode: focusNode,
            onPressed: onPressed,
            focusScale: 1.05,
            unfocusedOpacity: 0.85,
            borderRadius: 4,
            gap: 3,
            onFocusChange: (focused) {
              if (focused) {
                onFocused?.call(cardContext);
              }
            },
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                AspectRatio(
                  aspectRatio: 16 / 9,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Container(
                          color: TvColors.surface,
                          child: imageUrl != null
                              ? CachedNetworkImage(
                                  imageUrl: imageUrl!,
                                  fit: BoxFit.cover,
                                  placeholder: (_, _) =>
                                      Container(color: TvColors.surface),
                                  errorWidget: (_, _, _) =>
                                      const SizedBox.shrink(),
                                )
                              : const SizedBox.shrink(),
                        ),
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          height: 2,
                          child: Container(
                            color: TvColors.borderSubtle,
                            alignment: Alignment.centerLeft,
                            child: FractionallySizedBox(
                              widthFactor: clamped,
                              child: Container(color: TvColors.accent),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                if (subtitle.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}
