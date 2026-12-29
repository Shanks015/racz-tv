import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/overscan.dart';
import '../../../app/theme/tv_theme.dart';
import '../../../core/tv/tv_focusable.dart';
import '../../../core/tv/tv_keyboard.dart';
import '../../../core/tv/tv_nav_rail.dart';
import '../../catalog/data/models/media_item.dart';
import '../../catalog/presentation/widgets/media_cards.dart';
import 'search_providers.dart';

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final TextEditingController _controller = TextEditingController();
  final FocusNode _searchTriggerNode = FocusNode(debugLabel: 'search_trigger');
  final FocusNode _keyboardNode = FocusNode(debugLabel: 'search_keyboard');
  final FocusNode _clearButtonNode = FocusNode(debugLabel: 'search_clear');
  final FocusNode _firstResultNode = FocusNode(debugLabel: 'search_first_result');

  bool _isEditing = false;
  MediaItem? _focusedItem;

  @override
  void dispose() {
    _controller.dispose();
    _searchTriggerNode.dispose();
    _keyboardNode.dispose();
    _clearButtonNode.dispose();
    _firstResultNode.dispose();
    super.dispose();
  }

  void _enterEditMode() {
    SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
    setState(() => _isEditing = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _keyboardNode.requestFocus();
    });
  }

  void _exitEditMode({bool focusResults = false}) {
    if (!_isEditing) return;
    _keyboardNode.unfocus();
    SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
    setState(() => _isEditing = false);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (focusResults &&
          _firstResultNode.canRequestFocus &&
          _firstResultNode.context != null) {
        _firstResultNode.requestFocus();
      } else {
        _searchTriggerNode.requestFocus();
      }
    });
  }

  void _focusFirstResult() {
    if (_firstResultNode.canRequestFocus && _firstResultNode.context != null) {
      _firstResultNode.requestFocus();
    }
  }

  @override
  Widget build(BuildContext context) {
    final searchState = ref.watch(searchProvider);
    final hPad = TvOverscan.horizontal(context);
    final vPad = TvOverscan.vertical(context);
    const gridBuffer = 12.0;
    final outerHPad = math.max(0.0, hPad - gridBuffer);

    final label = searchState.isShowingTrending
        ? 'Trending Today'
        : 'Results for "${searchState.query.trim()}"';
    final focusedMeta = _focusedItem == null
        ? label
        : '$label  ·  ${_focusedItem!.title}  ·  ${_focusedItem!.metadataLine()}';

    return PopScope(
      canPop: !_isEditing,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _isEditing) {
          _exitEditMode(focusResults: false);
        }
      },
      child: Padding(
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
                  Text('Search', style: TvTypography.pageTitle(context)),
                  SizedBox(height: _isEditing ? 10 : 16),
                  Row(
                    children: [
                      Expanded(
                        child: _isEditing
                            ? _buildActiveQueryBar(context)
                            : _buildTriggerControl(context, searchState),
                      ),
                      if (!_isEditing && _controller.text.isNotEmpty) ...[
                        const SizedBox(width: 12),
                        Focus(
                          skipTraversal: true,
                          canRequestFocus: false,
                          onKeyEvent: (_, event) {
                            if (event is KeyDownEvent &&
                                event.logicalKey ==
                                    LogicalKeyboardKey.arrowDown &&
                                searchState.items.isNotEmpty) {
                              _focusFirstResult();
                              return KeyEventResult.handled;
                            }
                            return KeyEventResult.ignored;
                          },
                          child: TvFocusable(
                            focusNode: _clearButtonNode,
                            onPressed: () {
                              _controller.clear();
                              setState(() {
                                _focusedItem = null;
                                _isEditing = false;
                              });
                              ref
                                  .read(searchProvider.notifier)
                                  .updateQuery('');
                              _searchTriggerNode.requestFocus();
                            },
                            backgroundColor: TvColors.surface,
                            focusedBackgroundColor: TvColors.surfaceElevated,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 12,
                            ),
                            child: const Text('Clear'),
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (_isEditing) ...[
                    const SizedBox(height: 10),
                    TvKeyboardPanel(
                      controller: _controller,
                      focusNode: _keyboardNode,
                      submitLabel: 'Search',
                      onChanged: (value) {
                        setState(() => _focusedItem = null);
                        ref.read(searchProvider.notifier).updateQuery(value);
                      },
                      onSubmit: () {
                        ref
                            .read(searchProvider.notifier)
                            .submitNow(_controller.text);
                        _exitEditMode(
                          focusResults: searchState.items.isNotEmpty,
                        );
                      },
                      onClose: () => _exitEditMode(focusResults: false),
                      onExitDown: () {
                        if (searchState.items.isNotEmpty) {
                          _exitEditMode(focusResults: true);
                        }
                      },
                    ),
                  ],
                  SizedBox(height: _isEditing ? 10 : 16),
                  Text(
                    focusedMeta,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TvTypography.metadata(),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 4),
            Expanded(
              child: ClipRect(
                child: _buildResults(context, searchState, gridBuffer),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Highlightable non-IME search trigger so D-pad Up never pops the keyboard unexpectedly.
  Widget _buildTriggerControl(BuildContext context, SearchState searchState) {
    final hasQuery = _controller.text.trim().isNotEmpty;

    return Focus(
      skipTraversal: true,
      canRequestFocus: false,
      onKeyEvent: (_, event) {
        if (event is! KeyDownEvent) return KeyEventResult.ignored;
        if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
          if (searchState.items.isNotEmpty) {
            _focusFirstResult();
            return KeyEventResult.handled;
          }
        } else if (event.logicalKey == LogicalKeyboardKey.arrowLeft) {
          TvNavRailScope.of(context)?.focusSelected();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: TvFocusable(
        focusNode: _searchTriggerNode,
        autofocus: true,
        onPressed: _enterEditMode,
        focusScale: 1.01,
        unfocusedOpacity: 0.9,
        borderRadius: 4,
        gap: 3,
        backgroundColor: TvColors.surface,
        focusedBackgroundColor: TvColors.surfaceElevated,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        child: Row(
          children: [
            const Icon(
              Icons.search_rounded,
              color: TvColors.textSecondary,
              size: 20,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                hasQuery ? _controller.text : 'Search movies and series...',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                      color: hasQuery
                          ? TvColors.textPrimary
                          : TvColors.textSecondary,
                    ),
              ),
            ),
            Text(
              'Select to type',
              style: TvTypography.metadata(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActiveQueryBar(BuildContext context) {
    final hasQuery = _controller.text.isNotEmpty;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _keyboardNode.requestFocus(),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        decoration: BoxDecoration(
          color: TvColors.surfaceElevated,
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: TvColors.textPrimary, width: 2),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.search_rounded,
              color: TvColors.accent,
              size: 20,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Row(
                children: [
                  Flexible(
                    child: Text(
                      hasQuery
                          ? _controller.text
                          : 'Use the keyboard below to search...',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                            color: hasQuery
                                ? TvColors.textPrimary
                                : TvColors.textSecondary,
                          ),
                    ),
                  ),
                  Container(
                    width: 2,
                    height: 18,
                    margin: const EdgeInsets.only(left: 2),
                    color: TvColors.accent,
                  ),
                ],
              ),
            ),
            Text(
              'Back to close',
              style: TvTypography.metadata(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildResults(
    BuildContext context,
    SearchState state,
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
        itemCount: 10,
        itemBuilder: (_, _) => Container(
          decoration: BoxDecoration(
            color: TvColors.surface,
            borderRadius: BorderRadius.circular(4),
          ),
        ),
      );
    }

    if (state.error != null) {
      return Center(
        child: Text(
          state.error.toString(),
          style: Theme.of(context).textTheme.bodyMedium,
        ),
      );
    }

    if (state.items.isEmpty) {
      return Center(
        child: Text(
          'No matching titles found.',
          style: Theme.of(context).textTheme.bodyMedium,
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
          focusNode: index == 0 ? _firstResultNode : null,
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
          },
        );
      },
    );
  }
}
