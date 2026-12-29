import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../core/tv/tv_nav_rail.dart';
import '../features/catalog/data/models/media_item.dart';
import '../features/catalog/presentation/browse_screen.dart';
import '../features/catalog/presentation/detail_screen.dart';
import '../features/catalog/presentation/home_screen.dart';
import '../features/library/presentation/watchlist_screen.dart';
import '../features/player/data/vidy_url_builder.dart';
import '../features/player/presentation/player_screen.dart';
import '../features/search/presentation/search_screen.dart';
import '../features/settings/presentation/settings_screen.dart';
import 'theme/tv_theme.dart';

final GoRouter appRouter = GoRouter(
  initialLocation: '/',
  routes: [
    ShellRoute(
      builder: (context, state, child) {
        return _TvShell(
          currentRoute: state.matchedLocation,
          onNavigate: (route) {
            if (state.matchedLocation != route) {
              context.go(route);
            }
          },
          child: child,
        );
      },
      routes: [
        GoRoute(
          path: '/',
          pageBuilder: (context, state) => const NoTransitionPage(
            child: HomeScreen(),
          ),
        ),
        GoRoute(
          path: '/search',
          pageBuilder: (context, state) => const NoTransitionPage(
            child: SearchScreen(),
          ),
        ),
        GoRoute(
          path: '/movies',
          pageBuilder: (context, state) => const NoTransitionPage(
            child: BrowseScreen(mediaType: MediaType.movie),
          ),
        ),
        GoRoute(
          path: '/tv',
          pageBuilder: (context, state) => const NoTransitionPage(
            child: BrowseScreen(mediaType: MediaType.tv),
          ),
        ),
        GoRoute(
          path: '/watchlist',
          pageBuilder: (context, state) => const NoTransitionPage(
            child: WatchlistScreen(),
          ),
        ),
        GoRoute(
          path: '/settings',
          pageBuilder: (context, state) => const NoTransitionPage(
            child: SettingsScreen(),
          ),
        ),
      ],
    ),
    GoRoute(
      path: '/detail/:type/:id',
      pageBuilder: (context, state) {
        final type = MediaType.tryParse(state.pathParameters['type']) ??
            MediaType.movie;
        final id = int.tryParse(state.pathParameters['id'] ?? '') ?? 0;
        return MaterialPage<void>(
          key: state.pageKey,
          child: DetailScreen(mediaType: type, id: id),
        );
      },
    ),
    GoRoute(
      path: '/player',
      pageBuilder: (context, state) {
        final request = state.extra as PlaybackRequest;
        return MaterialPage<void>(
          key: state.pageKey,
          child: PlayerScreen(request: request),
        );
      },
    ),
  ],
);

class _TvShell extends StatefulWidget {
  const _TvShell({
    required this.currentRoute,
    required this.onNavigate,
    required this.child,
  });

  final String currentRoute;
  final ValueChanged<String> onNavigate;
  final Widget child;

  @override
  State<_TvShell> createState() => _TvShellState();
}

class _TvShellState extends State<_TvShell> {
  final TvNavRailController _railController = TvNavRailController();
  final FocusNode _contentGroupNode = FocusNode(
    debugLabel: 'tv_shell_content',
    skipTraversal: true,
    canRequestFocus: false,
  );

  FocusNode? _lastContentNode;
  Timer? _contentFocusRetryTimer;
  bool _pendingFocusContent = false;

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_onFocusChange);
  }

  @override
  void didUpdateWidget(covariant _TvShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.currentRoute != widget.currentRoute) {
      _lastContentNode = null;
    }
  }

  @override
  void dispose() {
    _contentFocusRetryTimer?.cancel();
    FocusManager.instance.removeListener(_onFocusChange);
    _contentGroupNode.dispose();
    super.dispose();
  }

  void _cancelPendingContentFocus() {
    _pendingFocusContent = false;
    _contentFocusRetryTimer?.cancel();
    _contentFocusRetryTimer = null;
  }

  void _onFocusChange() {
    final primary = FocusManager.instance.primaryFocus;
    if (primary != null &&
        !_railController.containsNode(primary) &&
        _contentGroupNode.descendants.contains(primary)) {
      _lastContentNode = primary;
      _cancelPendingContentFocus();
    }
  }

  bool _isValidContentNode(FocusNode? node) {
    if (node == null || !node.canRequestFocus || node.skipTraversal) {
      return false;
    }
    final ctx = node.context;
    if (ctx == null || !ctx.mounted) return false;
    if (_railController.containsNode(node)) return false;
    final ro = ctx.findRenderObject();
    if (ro is! RenderBox || !ro.attached || ro.size.isEmpty) {
      return false;
    }
    return true;
  }

  bool _focusTopLeftContentNode() {
    final candidates = <FocusNode>[];
    for (final node in _contentGroupNode.descendants) {
      if (_isValidContentNode(node)) {
        candidates.add(node);
      }
    }
    if (candidates.isEmpty) return false;

    candidates.sort((a, b) {
      final ra = a.context!.findRenderObject() as RenderBox;
      final rb = b.context!.findRenderObject() as RenderBox;
      final pa = ra.localToGlobal(Offset.zero);
      final pb = rb.localToGlobal(Offset.zero);
      final rowA = (pa.dy / 24).round();
      final rowB = (pb.dy / 24).round();
      if (rowA != rowB) return rowA.compareTo(rowB);
      return pa.dx.compareTo(pb.dx);
    });

    candidates.first.requestFocus();
    return true;
  }

  bool _moveFocusFromRailToContent({bool preferLast = true}) {
    if (preferLast) {
      final last = _lastContentNode;
      if (_isValidContentNode(last) &&
          _contentGroupNode.descendants.contains(last)) {
        last!.requestFocus();
        return true;
      }
      _lastContentNode = null;

      final primary = FocusManager.instance.primaryFocus;
      final moved =
          primary?.focusInDirection(TraversalDirection.right) ?? false;
      final nowPrimary = FocusManager.instance.primaryFocus;
      if (moved &&
          _isValidContentNode(nowPrimary) &&
          _contentGroupNode.descendants.contains(nowPrimary)) {
        return true;
      }
    }

    return _focusTopLeftContentNode();
  }

  void _handleRailNavigate(String route) {
    final switchingRoute = widget.currentRoute != route;
    if (switchingRoute) {
      _lastContentNode = null;
    }
    widget.onNavigate(route);
    _cancelPendingContentFocus();
    _pendingFocusContent = true;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_pendingFocusContent) return;
      if (_moveFocusFromRailToContent(preferLast: !switchingRoute)) {
        _cancelPendingContentFocus();
        return;
      }
      // Retry briefly when navigating to an async-loading route so focus moves
      // into content once the first control mounts, unless user interacts in rail.
      var attempts = 0;
      _contentFocusRetryTimer = Timer.periodic(
        const Duration(milliseconds: 120),
        (timer) {
          attempts++;
          if (!mounted || !_pendingFocusContent || attempts > 12) {
            _cancelPendingContentFocus();
            return;
          }
          if (_moveFocusFromRailToContent(preferLast: false)) {
            _cancelPendingContentFocus();
          }
        },
      );
    });
  }

  bool _handleDirectionalFocus(DirectionalFocusIntent intent) {
    final primary = FocusManager.instance.primaryFocus;
    final inRail = _railController.containsNode(primary);

    if (inRail) {
      switch (intent.direction) {
        case TraversalDirection.up:
          _cancelPendingContentFocus();
          return _railController.moveVertical(-1);
        case TraversalDirection.down:
          _cancelPendingContentFocus();
          return _railController.moveVertical(1);
        case TraversalDirection.left:
          _cancelPendingContentFocus();
          return true;
        case TraversalDirection.right:
          _cancelPendingContentFocus();
          return _moveFocusFromRailToContent(preferLast: true);
      }
    }

    if (intent.direction == TraversalDirection.left) {
      final moved = primary?.focusInDirection(TraversalDirection.left) ?? false;
      final nowInRail = _railController.containsNode(
        FocusManager.instance.primaryFocus,
      );
      if (!moved || nowInRail) {
        _railController.focusSelected();
        return true;
      }
      return true;
    }

    return primary?.focusInDirection(intent.direction) ?? false;
  }

  @override
  Widget build(BuildContext context) {
    return TvNavRailScope(
      controller: _railController,
      child: Scaffold(
        backgroundColor: TvColors.background,
        body: Actions(
          actions: <Type, Action<Intent>>{
            DirectionalFocusIntent: CallbackAction<DirectionalFocusIntent>(
              onInvoke: _handleDirectionalFocus,
            ),
          },
          child: Row(
            children: [
              TvNavRail(
                controller: _railController,
                currentRoute: widget.currentRoute,
                onNavigate: _handleRailNavigate,
              ),
              Expanded(
                child: Focus(
                  focusNode: _contentGroupNode,
                  skipTraversal: true,
                  canRequestFocus: false,
                  child: widget.child,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
