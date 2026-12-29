import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../app/theme/overscan.dart';
import '../../../../app/theme/tv_theme.dart';
import '../../../../core/network/tmdb_image.dart';
import '../../../../core/tv/tv_focusable.dart';
import '../../data/models/media_item.dart';

/// Full-bleed edge-to-edge hero backdrop fading smoothly into #0B0B0C on left and bottom.
class HeroBanner extends StatelessWidget {
  const HeroBanner({
    super.key,
    required this.item,
    required this.onPlay,
    required this.onDetails,
    this.onCtaFocused,
  });

  final MediaItem item;
  final VoidCallback onPlay;
  final VoidCallback onDetails;
  final VoidCallback? onCtaFocused;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final heroHeight = (size.height * 0.62).clamp(360.0, 480.0);
    final horizontalPad = TvOverscan.horizontal(context);
    final verticalPad = TvOverscan.vertical(context);
    final backdropUrl = TmdbImage.backdrop(item.backdropPath, size: 'w1280');
    final meta = item.metadataLine();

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

          // Left fade into #0B0B0C for high-contrast editorial typography.
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                stops: [0.0, 0.45, 0.85],
                colors: [
                  TvColors.background,
                  Color(0xB80B0B0C),
                  Color(0x000B0B0C),
                ],
              ),
            ),
          ),

          // Bottom fade seamlessly melting into the first swimlane.
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.bottomCenter,
                end: Alignment.topCenter,
                stops: [0.0, 0.35, 0.72],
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
              left: horizontalPad,
              right: horizontalPad,
              top: verticalPad,
              bottom: 32,
            ),
            child: Align(
              alignment: Alignment.bottomLeft,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: size.width * 0.52),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TvTypography.heroTitle(context, size: 44),
                    ),
                    if (meta.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Text(
                        meta,
                        style: TvTypography.metadata(
                          color: TvColors.textSecondary,
                        ),
                      ),
                    ],
                    if (item.overview.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Text(
                        item.overview,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ],
                    const SizedBox(height: 22),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TvFocusable(
                          autofocus: true,
                          onPressed: onPlay,
                          onFocusChange: (focused) {
                            if (focused) onCtaFocused?.call();
                          },
                          focusScale: 1.05,
                          unfocusedOpacity: 0.92,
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
                                'Watch Now',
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
                        const SizedBox(width: 14),
                        TvFocusable(
                          onPressed: onDetails,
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
                            horizontal: 20,
                            vertical: 11,
                          ),
                          child: Text(
                            'Details',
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
          ),
        ],
      ),
    );
  }
}
