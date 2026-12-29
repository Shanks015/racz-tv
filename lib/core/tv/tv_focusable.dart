import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/theme/tv_theme.dart';

/// Editorial Cinema D-pad focus wrapper:
/// 150ms scale to 1.05x, 1.0 vs 0.85 opacity, and a 2px #F4F1EA border with 3px offset gap.
class TvFocusable extends StatefulWidget {
  const TvFocusable({
    super.key,
    required this.child,
    this.onPressed,
    this.onFocusChange,
    this.focusNode,
    this.autofocus = false,
    this.focusScale = 1.05,
    this.unfocusedOpacity = 0.85,
    this.borderRadius = 4,
    this.gap = 3,
    this.focusBorderColor = TvColors.focusBorder,
    this.backgroundColor,
    this.focusedBackgroundColor,
    this.padding = EdgeInsets.zero,
  });

  final Widget child;
  final VoidCallback? onPressed;
  final ValueChanged<bool>? onFocusChange;
  final FocusNode? focusNode;
  final bool autofocus;
  final double focusScale;
  final double unfocusedOpacity;
  final double borderRadius;
  final double gap;
  final Color focusBorderColor;
  final Color? backgroundColor;
  final Color? focusedBackgroundColor;
  final EdgeInsetsGeometry padding;

  @override
  State<TvFocusable> createState() => _TvFocusableState();
}

class _TvFocusableState extends State<TvFocusable> {
  late final FocusNode _internalNode;
  bool _isFocused = false;

  FocusNode get _effectiveNode => widget.focusNode ?? _internalNode;

  @override
  void initState() {
    super.initState();
    _internalNode = FocusNode();
  }

  @override
  void dispose() {
    _internalNode.dispose();
    super.dispose();
  }

  void _handleActivate() {
    widget.onPressed?.call();
  }

  @override
  Widget build(BuildContext context) {
    final bg = _isFocused
        ? (widget.focusedBackgroundColor ?? widget.backgroundColor)
        : widget.backgroundColor;

    return CallbackShortcuts(
      bindings: widget.onPressed == null
          ? const <ShortcutActivator, VoidCallback>{}
          : <ShortcutActivator, VoidCallback>{
              const SingleActivator(
                LogicalKeyboardKey.select,
                includeRepeats: false,
              ): _handleActivate,
              const SingleActivator(
                LogicalKeyboardKey.enter,
                includeRepeats: false,
              ): _handleActivate,
              const SingleActivator(
                LogicalKeyboardKey.numpadEnter,
                includeRepeats: false,
              ): _handleActivate,
              const SingleActivator(
                LogicalKeyboardKey.gameButtonA,
                includeRepeats: false,
              ): _handleActivate,
            },
      child: Focus(
        focusNode: _effectiveNode,
        autofocus: widget.autofocus,
        onFocusChange: (focused) {
          if (_isFocused != focused) {
            setState(() => _isFocused = focused);
          }
          widget.onFocusChange?.call(focused);
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            _effectiveNode.requestFocus();
            _handleActivate();
          },
          child: AnimatedScale(
            scale: _isFocused ? widget.focusScale : 1.0,
            duration: const Duration(milliseconds: 150),
            curve: Curves.easeOutCubic,
            child: AnimatedOpacity(
              opacity: _isFocused ? 1.0 : widget.unfocusedOpacity,
              duration: const Duration(milliseconds: 150),
              curve: Curves.easeOutCubic,
              child: Container(
                padding: EdgeInsets.all(widget.gap),
                decoration: BoxDecoration(
                  borderRadius:
                      BorderRadius.circular(widget.borderRadius + widget.gap),
                  border: Border.all(
                    color: _isFocused
                        ? widget.focusBorderColor
                        : Colors.transparent,
                    width: 2,
                  ),
                ),
                child: Container(
                  padding: widget.padding,
                  decoration: bg != null
                      ? BoxDecoration(
                          color: bg,
                          borderRadius:
                              BorderRadius.circular(widget.borderRadius),
                        )
                      : null,
                  child: widget.child,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
