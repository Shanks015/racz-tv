import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../app/theme/overscan.dart';
import '../../app/theme/tv_theme.dart';
import 'tv_focusable.dart';

class TvNavItem {
  const TvNavItem({
    required this.route,
    required this.label,
    required this.icon,
    required this.selectedIcon,
  });

  final String route;
  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

/// Exposes deterministic focus control for [TvNavRail] from the shell.
class TvNavRailController {
  TvNavRailState? _state;

  bool get hasFocus => _state?._hasRailFocus ?? false;

  void focusSelected() => _state?.focusSelected();

  bool moveVertical(int delta) => _state?.moveVertical(delta) ?? false;

  bool containsNode(FocusNode? node) => _state?.containsNode(node) ?? false;
}

/// Provides [TvNavRailController] to descendant screens for explicit Left-to-rail jumps.
class TvNavRailScope extends InheritedWidget {
  const TvNavRailScope({
    super.key,
    required this.controller,
    required super.child,
  });

  final TvNavRailController controller;

  static TvNavRailController? of(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<TvNavRailScope>()
        ?.controller;
  }

  @override
  bool updateShouldNotify(covariant TvNavRailScope oldWidget) {
    return controller != oldWidget.controller;
  }
}

/// Borderless, collapsible Editorial Cinema left navigation rail.
class TvNavRail extends StatefulWidget {
  const TvNavRail({
    super.key,
    required this.currentRoute,
    required this.onNavigate,
    required this.controller,
  });

  final String currentRoute;
  final ValueChanged<String> onNavigate;
  final TvNavRailController controller;

  static const double collapsedWidth = 84;
  static const double expandedWidth = 228;

  static const List<TvNavItem> items = [
    TvNavItem(
      route: '/',
      label: 'Home',
      icon: Icons.home_outlined,
      selectedIcon: Icons.home_rounded,
    ),
    TvNavItem(
      route: '/search',
      label: 'Search',
      icon: Icons.search_rounded,
      selectedIcon: Icons.search_rounded,
    ),
    TvNavItem(
      route: '/movies',
      label: 'Movies',
      icon: Icons.movie_outlined,
      selectedIcon: Icons.movie_rounded,
    ),
    TvNavItem(
      route: '/tv',
      label: 'TV Shows',
      icon: Icons.tv_outlined,
      selectedIcon: Icons.tv_rounded,
    ),
    TvNavItem(
      route: '/watchlist',
      label: 'Watchlist',
      icon: Icons.bookmark_outline_rounded,
      selectedIcon: Icons.bookmark_rounded,
    ),
    TvNavItem(
      route: '/settings',
      label: 'Settings',
      icon: Icons.settings_outlined,
      selectedIcon: Icons.settings_rounded,
    ),
  ];

  @override
  State<TvNavRail> createState() => TvNavRailState();
}

class TvNavRailState extends State<TvNavRail> {
  late final List<FocusNode> _itemNodes;
  bool _hasRailFocus = false;

  @override
  void initState() {
    super.initState();
    _itemNodes = List<FocusNode>.generate(
      TvNavRail.items.length,
      (i) => FocusNode(debugLabel: 'rail_${TvNavRail.items[i].route}'),
    );
    widget.controller._state = this;
  }

  @override
  void didUpdateWidget(covariant TvNavRail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller._state = null;
      widget.controller._state = this;
    }
  }

  @override
  void dispose() {
    if (widget.controller._state == this) {
      widget.controller._state = null;
    }
    for (final node in _itemNodes) {
      node.dispose();
    }
    super.dispose();
  }

  void focusSelected() {
    final idx = TvNavRail.items.indexWhere(
      (item) => item.route == widget.currentRoute,
    );
    final target = _itemNodes[idx >= 0 ? idx : 0];
    if (target.canRequestFocus) {
      target.requestFocus();
    }
  }

  bool moveVertical(int delta) {
    final focusedIdx = _itemNodes.indexWhere((n) => n.hasFocus);
    if (focusedIdx < 0) return false;
    final nextIdx = focusedIdx + delta;
    if (nextIdx >= 0 && nextIdx < _itemNodes.length) {
      _itemNodes[nextIdx].requestFocus();
      return true;
    }
    return true; // Clamp inside rail without escaping to content.
  }

  bool containsNode(FocusNode? node) {
    if (node == null) return false;
    return _itemNodes.any((n) => n == node || n.descendants.contains(node));
  }

  @override
  Widget build(BuildContext context) {
    final verticalPad = TvOverscan.vertical(context);

    // Use Focus (not FocusScope) so content D-pad Left can traverse directly in.
    return Focus(
      skipTraversal: true,
      canRequestFocus: false,
      onFocusChange: (hasFocus) {
        if (_hasRailFocus != hasFocus) {
          setState(() => _hasRailFocus = hasFocus);
        }
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        width: _hasRailFocus
            ? TvNavRail.expandedWidth
            : TvNavRail.collapsedWidth,
        decoration: BoxDecoration(
          gradient: _hasRailFocus
              ? const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0xF50B0B0C),
                    Color(0xEB141416),
                    Color(0xF50B0B0C),
                  ],
                )
              : const LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  colors: [
                    Color(0xF00B0B0C),
                    Color(0xB80B0B0C),
                  ],
                ),
        ),
        padding: EdgeInsets.symmetric(
          vertical: verticalPad,
          horizontal: 10,
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final showLabels = constraints.maxWidth >= 148;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _BrandWordmark(expanded: showLabels),
                const SizedBox(height: 30),
                Expanded(
                  child: ListView.separated(
                    itemCount: TvNavRail.items.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 6),
                    itemBuilder: (context, index) {
                      final item = TvNavRail.items[index];
                      final selected = widget.currentRoute == item.route;
                      return _RailButton(
                        item: item,
                        focusNode: _itemNodes[index],
                        selected: selected,
                        showLabel: showLabels,
                        onPressed: () => widget.onNavigate(item.route),
                      );
                    },
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _BrandWordmark extends StatelessWidget {
  const _BrandWordmark({required this.expanded});

  final bool expanded;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      child: Row(
        mainAxisAlignment:
            expanded ? MainAxisAlignment.start : MainAxisAlignment.center,
        children: [
          Flexible(
            child: Text(
              'RACZ',
              maxLines: 1,
              overflow: TextOverflow.clip,
              softWrap: false,
              style: GoogleFonts.plusJakartaSans(
                fontSize: expanded ? 18 : 13,
                fontWeight: FontWeight.w700,
                letterSpacing: expanded ? 4.0 : 2.2,
                color: TvColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RailButton extends StatelessWidget {
  const _RailButton({
    required this.item,
    required this.focusNode,
    required this.selected,
    required this.showLabel,
    required this.onPressed,
  });

  final TvNavItem item;
  final FocusNode focusNode;
  final bool selected;
  final bool showLabel;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return TvFocusable(
      focusNode: focusNode,
      onPressed: onPressed,
      focusScale: 1.03,
      unfocusedOpacity: selected ? 1.0 : 0.85,
      borderRadius: 4,
      gap: 3,
      backgroundColor:
          selected ? TvColors.surface : Colors.transparent,
      focusedBackgroundColor: TvColors.surfaceElevated,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      child: Row(
        mainAxisAlignment:
            showLabel ? MainAxisAlignment.start : MainAxisAlignment.center,
        children: [
          Icon(
            selected ? item.selectedIcon : item.icon,
            size: 21,
            color: selected ? TvColors.accent : TvColors.textSecondary,
          ),
          if (showLabel) ...[
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                item.label,
                maxLines: 1,
                overflow: TextOverflow.fade,
                softWrap: false,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 14,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  letterSpacing: -0.1,
                  color: selected
                      ? TvColors.textPrimary
                      : TvColors.textSecondary,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
