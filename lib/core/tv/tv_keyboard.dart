import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/theme/tv_theme.dart';

class _KeySpec {
  const _KeySpec(
    this.value, {
    String? label,
    this.flex = 1,
    this.isAction = false,
    this.isAccent = false,
  }) : label = label ?? value;

  final String value;
  final String label;
  final int flex;
  final bool isAction;
  final bool isAccent;
}

/// Editorial Cinema inline D-pad QWERTY keyboard for Android TV remotes.
///
/// Uses Flutter's own [Focus] and [KeyEvent] handling instead of Android's
/// system IME `TextField`, avoiding Flutter/Android TV Gboard focus routing bugs
/// while keeping live search results visible on screen.
class TvKeyboardPanel extends StatefulWidget {
  const TvKeyboardPanel({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.onChanged,
    required this.onSubmit,
    required this.onClose,
    this.onExitDown,
    this.submitLabel = 'Search',
    this.initialNumeric = false,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<String> onChanged;
  final VoidCallback onSubmit;
  final VoidCallback onClose;
  final VoidCallback? onExitDown;
  final String submitLabel;
  final bool initialNumeric;

  @override
  State<TvKeyboardPanel> createState() => _TvKeyboardPanelState();
}

class _TvKeyboardPanelState extends State<TvKeyboardPanel> {
  static const String _kShift = '__SHIFT__';
  static const String _kBackspace = '__BACKSPACE__';
  static const String _kMode = '__MODE__';
  static const String _kSpace = '__SPACE__';
  static const String _kClear = '__CLEAR__';
  static const String _kSubmit = '__SUBMIT__';

  int _row = 0;
  int _col = 0;
  int? _savedUpperCol;
  bool _shifted = false;
  late bool _numericMode = widget.initialNumeric;

  List<List<_KeySpec>> _rows() {
    if (_numericMode) {
      return [
        const [
          _KeySpec('1'),
          _KeySpec('2'),
          _KeySpec('3'),
          _KeySpec('4'),
          _KeySpec('5'),
          _KeySpec('6'),
          _KeySpec('7'),
          _KeySpec('8'),
          _KeySpec('9'),
          _KeySpec('0'),
        ],
        const [
          _KeySpec('-'),
          _KeySpec('_'),
          _KeySpec('.'),
          _KeySpec(':'),
          _KeySpec('/'),
          _KeySpec('@'),
          _KeySpec('&'),
          _KeySpec('!'),
          _KeySpec('?'),
          _KeySpec('*'),
        ],
        const [
          _KeySpec(_kShift, label: '⇧', isAction: true),
          _KeySpec(','),
          _KeySpec(';'),
          _KeySpec('('),
          _KeySpec(')'),
          _KeySpec('['),
          _KeySpec(']'),
          _KeySpec('='),
          _KeySpec('#'),
          _KeySpec(_kBackspace, label: '⌫', isAction: true),
        ],
        [
          const _KeySpec(_kMode, label: 'ABC', flex: 2, isAction: true),
          const _KeySpec(_kSpace, label: 'Space', flex: 4, isAction: true),
          const _KeySpec(_kClear, label: 'Clear', flex: 2, isAction: true),
          _KeySpec(
            _kSubmit,
            label: widget.submitLabel,
            flex: 2,
            isAction: true,
            isAccent: true,
          ),
        ],
      ];
    }

    String ch(String lower) => _shifted ? lower.toUpperCase() : lower;

    return [
      [
        _KeySpec(ch('q')),
        _KeySpec(ch('w')),
        _KeySpec(ch('e')),
        _KeySpec(ch('r')),
        _KeySpec(ch('t')),
        _KeySpec(ch('y')),
        _KeySpec(ch('u')),
        _KeySpec(ch('i')),
        _KeySpec(ch('o')),
        _KeySpec(ch('p')),
      ],
      [
        _KeySpec(ch('a')),
        _KeySpec(ch('s')),
        _KeySpec(ch('d')),
        _KeySpec(ch('f')),
        _KeySpec(ch('g')),
        _KeySpec(ch('h')),
        _KeySpec(ch('j')),
        _KeySpec(ch('k')),
        _KeySpec(ch('l')),
        const _KeySpec('-'),
      ],
      [
        _KeySpec(_kShift, label: _shifted ? 'SHIFT' : '⇧', isAction: true),
        _KeySpec(ch('z')),
        _KeySpec(ch('x')),
        _KeySpec(ch('c')),
        _KeySpec(ch('v')),
        _KeySpec(ch('b')),
        _KeySpec(ch('n')),
        _KeySpec(ch('m')),
        const _KeySpec('.'),
        const _KeySpec(_kBackspace, label: '⌫', isAction: true),
      ],
      [
        const _KeySpec(_kMode, label: '123', flex: 2, isAction: true),
        const _KeySpec(_kSpace, label: 'Space', flex: 4, isAction: true),
        const _KeySpec(_kClear, label: 'Clear', flex: 2, isAction: true),
        _KeySpec(
          _kSubmit,
          label: widget.submitLabel,
          flex: 2,
          isAction: true,
          isAccent: true,
        ),
      ],
    ];
  }

  void _appendText(String value) {
    final next = widget.controller.text + value;
    widget.controller.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: next.length),
    );
    widget.onChanged(next);
  }

  void _backspace() {
    final current = widget.controller.text;
    if (current.isEmpty) return;
    final next = current.substring(0, current.length - 1);
    widget.controller.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: next.length),
    );
    widget.onChanged(next);
  }

  void _clear() {
    if (widget.controller.text.isEmpty) return;
    widget.controller.clear();
    widget.onChanged('');
  }

  void _activateKey(_KeySpec key) {
    switch (key.value) {
      case _kShift:
        setState(() => _shifted = !_shifted);
        return;
      case _kBackspace:
        _backspace();
        return;
      case _kMode:
        setState(() {
          _numericMode = !_numericMode;
          _shifted = false;
        });
        return;
      case _kSpace:
        _appendText(' ');
        return;
      case _kClear:
        _clear();
        return;
      case _kSubmit:
        widget.onSubmit();
        return;
      default:
        _appendText(key.value);
        return;
    }
  }

  int _bottomColForUpperCol(int upperCol) {
    if (upperCol <= 1) return 0;
    if (upperCol <= 5) return 1;
    if (upperCol <= 7) return 2;
    return 3;
  }

  int _upperColForBottomCol(int bottomCol) {
    switch (bottomCol) {
      case 0:
        return 0;
      case 1:
        return 4;
      case 2:
        return 6;
      default:
        return 8;
    }
  }

  void _moveVertical(int delta) {
    final rows = _rows();
    if (delta < 0) {
      if (_row == 0) return;
      if (_row == rows.length - 1) {
        final targetCol = _savedUpperCol ?? _upperColForBottomCol(_col);
        setState(() {
          _row = rows.length - 2;
          _col = targetCol.clamp(0, rows[_row].length - 1);
          _savedUpperCol = null;
        });
        return;
      }
      setState(() {
        _row -= 1;
        _col = _col.clamp(0, rows[_row].length - 1);
      });
      return;
    }

    if (_row == rows.length - 1) {
      widget.onExitDown?.call();
      return;
    }
    if (_row == rows.length - 2) {
      _savedUpperCol = _col;
      setState(() {
        _row = rows.length - 1;
        _col = _bottomColForUpperCol(_col);
      });
      return;
    }
    setState(() {
      _row += 1;
      _col = _col.clamp(0, rows[_row].length - 1);
    });
  }

  void _moveHorizontal(int delta) {
    final rows = _rows();
    final rowLen = rows[_row].length;
    final nextCol = (_col + delta).clamp(0, rowLen - 1);
    if (nextCol == _col) return;
    setState(() {
      _col = nextCol;
      if (_row == rows.length - 1) {
        _savedUpperCol = null;
      }
    });
  }

  KeyEventResult _handleKeyEvent(KeyEvent event) {
    final isDown = event is KeyDownEvent;
    final isRepeat = event is KeyRepeatEvent;
    if (!isDown && !isRepeat) return KeyEventResult.ignored;

    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowLeft) {
      _moveHorizontal(-1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowRight) {
      _moveHorizontal(1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowUp) {
      _moveVertical(-1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowDown) {
      _moveVertical(1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.backspace) {
      _backspace();
      return KeyEventResult.handled;
    }

    if (isDown) {
      if (key == LogicalKeyboardKey.select ||
          key == LogicalKeyboardKey.enter ||
          key == LogicalKeyboardKey.numpadEnter ||
          key == LogicalKeyboardKey.gameButtonA) {
        final rows = _rows();
        _activateKey(rows[_row][_col]);
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.escape ||
          key == LogicalKeyboardKey.goBack) {
        widget.onClose();
        return KeyEventResult.handled;
      }

      // Support physical USB/Bluetooth keyboards and ADB text injection too.
      final ch = event.character;
      if (ch != null && ch.isNotEmpty) {
        final code = ch.codeUnitAt(0);
        if (code >= 32 && code <= 126) {
          _appendText(ch);
          return KeyEventResult.handled;
        }
      }
    }

    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows();
    return Focus(
      focusNode: widget.focusNode,
      autofocus: true,
      onKeyEvent: (_, event) => _handleKeyEvent(event),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: TvColors.surface,
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: TvColors.borderSubtle),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var r = 0; r < rows.length; r++) ...[
              if (r > 0) const SizedBox(height: 6),
              Row(
                children: [
                  for (var c = 0; c < rows[r].length; c++) ...[
                    if (c > 0) const SizedBox(width: 6),
                    Expanded(
                      flex: rows[r][c].flex,
                      child: _TvKeyTile(
                        spec: rows[r][c],
                        selected: r == _row && c == _col,
                        onTap: () {
                          widget.focusNode.requestFocus();
                          setState(() {
                            _row = r;
                            _col = c;
                          });
                          _activateKey(rows[r][c]);
                        },
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _TvKeyTile extends StatelessWidget {
  const _TvKeyTile({
    required this.spec,
    required this.selected,
    required this.onTap,
  });

  final _KeySpec spec;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final Color bg;
    final Color fg;
    if (selected) {
      bg = spec.isAccent ? TvColors.accent : TvColors.surfaceElevated;
      fg = spec.isAccent ? TvColors.background : TvColors.textPrimary;
    } else if (spec.isAccent) {
      bg = TvColors.accent.withValues(alpha: 0.16);
      fg = TvColors.accent;
    } else if (spec.isAction) {
      bg = TvColors.surfaceElevated.withValues(alpha: 0.65);
      fg = TvColors.textPrimary;
    } else {
      bg = TvColors.background;
      fg = TvColors.textPrimary.withValues(alpha: 0.9);
    }

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 90),
        height: 34,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(4),
          border: Border.all(
            color: selected ? TvColors.focusBorder : TvColors.borderSubtle,
            width: selected ? 2 : 1,
          ),
        ),
        child: Text(
          spec.label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: spec.isAction ? 13 : 15,
            fontWeight: selected || spec.isAccent
                ? FontWeight.w700
                : FontWeight.w500,
            color: fg,
          ),
        ),
      ),
    );
  }
}
