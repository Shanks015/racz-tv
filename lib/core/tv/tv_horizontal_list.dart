import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Horizontal TV ListView with deterministic index-based Left/Right traversal,
/// horizontal-only scroll tracking (no outer vertical bounce), and edge clamping.
class TvHorizontalList extends StatefulWidget {
  const TvHorizontalList({
    super.key,
    required this.height,
    required this.itemCount,
    required this.itemBuilder,
    required this.padding,
    this.separatorWidth = 14,
    this.clampStart = true,
    this.clampEnd = true,
    this.onExitLeft,
    this.onRowFocused,
    this.estimatedItemExtent,
    this.debugLabelPrefix = 'h_item',
  });

  final double height;
  final int itemCount;
  final Widget Function(
    BuildContext context,
    int index,
    FocusNode focusNode,
  ) itemBuilder;
  final EdgeInsetsGeometry padding;
  final double separatorWidth;
  final bool clampStart;
  final bool clampEnd;
  final VoidCallback? onExitLeft;
  final VoidCallback? onRowFocused;
  final double? estimatedItemExtent;
  final String debugLabelPrefix;

  @override
  State<TvHorizontalList> createState() => _TvHorizontalListState();
}

class _TvHorizontalListState extends State<TvHorizontalList> {
  final GlobalKey _listKey = GlobalKey();
  final ScrollController _scrollController = ScrollController();
  late List<FocusNode> _nodes;

  @override
  void initState() {
    super.initState();
    _nodes = _buildNodes(widget.itemCount);
  }

  @override
  void didUpdateWidget(covariant TvHorizontalList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.itemCount != widget.itemCount) {
      for (final node in _nodes) {
        node.dispose();
      }
      _nodes = _buildNodes(widget.itemCount);
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    for (final node in _nodes) {
      node.dispose();
    }
    super.dispose();
  }

  List<FocusNode> _buildNodes(int count) {
    return List<FocusNode>.generate(
      count,
      (i) => FocusNode(debugLabel: '${widget.debugLabelPrefix}_$i'),
    );
  }

  double get _horizontalMargin {
    final resolved = widget.padding.resolve(Directionality.of(context));
    return resolved.left;
  }

  void _focusIndex(int targetIndex) {
    if (targetIndex < 0 || targetIndex >= _nodes.length) return;
    final targetNode = _nodes[targetIndex];
    if (targetNode.canRequestFocus && targetNode.context != null) {
      targetNode.requestFocus();
      _ensureHorizontalVisible(targetIndex);
      return;
    }

    // Bring off-screen item into cacheExtent first, then focus it.
    if (_scrollController.hasClients && widget.estimatedItemExtent != null) {
      final margin = _horizontalMargin;
      final target = (targetIndex * widget.estimatedItemExtent! - margin * 0.25)
          .clamp(0.0, _scrollController.position.maxScrollExtent);
      _scrollController.jumpTo(target);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || targetIndex >= _nodes.length) return;
        final node = _nodes[targetIndex];
        if (node.canRequestFocus) {
          node.requestFocus();
          _ensureHorizontalVisible(targetIndex);
        }
      });
    }
  }

  void _ensureHorizontalVisible(int index) {
    if (!_scrollController.hasClients || index < 0 || index >= _nodes.length) {
      return;
    }
    final margin = _horizontalMargin;
    final itemCtx = _nodes[index].context;
    final listCtx = _listKey.currentContext;

    if (itemCtx != null && listCtx != null) {
      final itemBox = itemCtx.findRenderObject() as RenderBox?;
      final listBox = listCtx.findRenderObject() as RenderBox?;
      if (itemBox != null &&
          listBox != null &&
          itemBox.hasSize &&
          listBox.hasSize) {
        final itemLeft =
            itemBox.localToGlobal(Offset.zero, ancestor: listBox).dx;
        final itemRight = itemLeft + itemBox.size.width;
        final viewWidth = listBox.size.width;
        final rightMargin = margin * 0.5;

        double delta = 0;
        if (itemLeft < margin) {
          delta = itemLeft - margin;
        } else if (itemRight > viewWidth - rightMargin) {
          delta = itemRight - (viewWidth - rightMargin);
        }

        if (delta.abs() > 1) {
          final target = (_scrollController.offset + delta).clamp(
            0.0,
            _scrollController.position.maxScrollExtent,
          );
          _scrollController.animateTo(
            target,
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
          );
        }
        return;
      }
    }

    if (widget.estimatedItemExtent != null) {
      final target = (index * widget.estimatedItemExtent! - margin * 0.25)
          .clamp(0.0, _scrollController.position.maxScrollExtent);
      _scrollController.animateTo(
        target,
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      key: _listKey,
      height: widget.height,
      child: ListView.separated(
        controller: _scrollController,
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        padding: widget.padding,
        itemCount: widget.itemCount,
        separatorBuilder: (_, _) => SizedBox(width: widget.separatorWidth),
        itemBuilder: (context, index) {
          final node = _nodes[index];
          return Focus(
            skipTraversal: true,
            canRequestFocus: false,
            onFocusChange: (focused) {
              if (focused) {
                widget.onRowFocused?.call();
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) _ensureHorizontalVisible(index);
                });
              }
            },
            onKeyEvent: (_, event) {
              if (event is! KeyDownEvent) return KeyEventResult.ignored;

              if (event.logicalKey == LogicalKeyboardKey.arrowRight) {
                if (index < widget.itemCount - 1) {
                  _focusIndex(index + 1);
                  return KeyEventResult.handled;
                }
                return widget.clampEnd
                    ? KeyEventResult.handled
                    : KeyEventResult.ignored;
              }

              if (event.logicalKey == LogicalKeyboardKey.arrowLeft) {
                if (index > 0) {
                  _focusIndex(index - 1);
                  return KeyEventResult.handled;
                }
                if (widget.onExitLeft != null) {
                  widget.onExitLeft!();
                  return KeyEventResult.handled;
                }
                return widget.clampStart
                    ? KeyEventResult.handled
                    : KeyEventResult.ignored;
              }

              return KeyEventResult.ignored;
            },
            child: widget.itemBuilder(context, index, node),
          );
        },
      ),
    );
  }
}
