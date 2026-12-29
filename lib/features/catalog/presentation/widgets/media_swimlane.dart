import 'package:flutter/material.dart';

import '../../../../app/theme/overscan.dart';
import '../../../../app/theme/tv_theme.dart';
import '../../../../core/tv/tv_horizontal_list.dart';
import '../../../../core/tv/tv_nav_rail.dart';
import '../../data/models/media_item.dart';
import 'media_cards.dart';

/// Horizontal editorial swimlane with the next poster peeking on the right edge.
class MediaSwimlane extends StatelessWidget {
  const MediaSwimlane({
    super.key,
    required this.title,
    required this.items,
    required this.onSelect,
    this.onRowFocused,
    this.clampStart = false,
  });

  final String title;
  final List<MediaItem> items;
  final ValueChanged<MediaItem> onSelect;
  final VoidCallback? onRowFocused;
  final bool clampStart;

  static const double _cardWidth = 144;
  static const double _cardGap = 14;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();

    final horizontalPad = TvOverscan.horizontal(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.symmetric(horizontal: horizontalPad),
          child: Text(
            title,
            style: TvTypography.sectionHeading(),
          ),
        ),
        const SizedBox(height: 8),
        TvHorizontalList(
          height: 252,
          itemCount: items.length,
          separatorWidth: _cardGap,
          estimatedItemExtent: _cardWidth + _cardGap,
          clampStart: clampStart,
          clampEnd: true,
          onExitLeft: clampStart
              ? null
              : () => TvNavRailScope.of(context)?.focusSelected(),
          onRowFocused: onRowFocused,
          padding: EdgeInsets.fromLTRB(
            horizontalPad,
            12,
            horizontalPad * 0.5,
            12,
          ),
          debugLabelPrefix: 'swimlane',
          itemBuilder: (context, index, focusNode) {
            final item = items[index];
            return Center(
              child: TvPosterCard(
                item: item,
                focusNode: focusNode,
                width: _cardWidth,
                onPressed: () => onSelect(item),
              ),
            );
          },
        ),
      ],
    );
  }
}
