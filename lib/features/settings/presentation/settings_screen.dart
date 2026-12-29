import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../../app/theme/overscan.dart';
import '../../../app/theme/tv_theme.dart';
import '../../../core/config/app_config.dart';
import '../../../core/config/config_provider.dart';
import '../../../core/tv/tv_focusable.dart';
import '../../../core/tv/tv_keyboard.dart';
import '../../library/data/library_repository.dart';
import '../../library/presentation/library_providers.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({
    super.key,
    this.onResetWebViewCache,
  });

  /// Injectable hook for clearing WebView cookies and cache in tests.
  final Future<void> Function()? onResetWebViewCache;

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  final TextEditingController _keyController = TextEditingController();
  final FocusNode _editButtonNode = FocusNode(debugLabel: 'settings_edit_key');
  final FocusNode _keyKeyboardNode = FocusNode(
    debugLabel: 'settings_key_keyboard',
  );
  final FocusNode _saveKeyButtonNode = FocusNode(
    debugLabel: 'settings_save_key',
  );

  bool _isEditingKey = false;
  String _appVersion = '1.0.0+1';
  String? _statusMessage;

  @override
  void initState() {
    super.initState();
    _loadAppVersion();
  }

  @override
  void dispose() {
    _keyController.dispose();
    _editButtonNode.dispose();
    _keyKeyboardNode.dispose();
    _saveKeyButtonNode.dispose();
    super.dispose();
  }

  Future<void> _loadAppVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (!mounted) return;
      setState(() {
        _appVersion = '${info.version}+${info.buildNumber}';
      });
    } catch (_) {
      // Fallback version retained when platform channel is unavailable (e.g. VM tests).
    }
  }

  void _enterKeyEditMode(AppConfig config) {
    _keyController.text = config.overrideTmdbKey ?? '';
    SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
    setState(() {
      _isEditingKey = true;
      _statusMessage = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _keyKeyboardNode.requestFocus();
    });
  }

  void _exitKeyEditMode() {
    _keyKeyboardNode.unfocus();
    SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
    setState(() => _isEditingKey = false);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _editButtonNode.requestFocus();
    });
  }

  Future<void> _saveTmdbKey() async {
    final value = _keyController.text.trim();
    await ref.read(appConfigProvider.notifier).setTmdbKeyOverride(value);
    _exitKeyEditMode();
    if (!mounted) return;
    setState(() {
      _statusMessage = value.isEmpty
          ? 'Cleared override; using build-time TMDB key.'
          : 'Saved custom TMDB credential.';
    });
  }

  Future<void> _clearKeyOverride() async {
    await ref.read(appConfigProvider.notifier).clearTmdbKeyOverride();
    if (!mounted) return;
    setState(() {
      _statusMessage = 'Reverted to build-time TMDB key.';
    });
  }

  Future<bool> _confirmAction({
    required String title,
    required String body,
    required String confirmLabel,
  }) async {
    final confirmed = await showDialog<bool>(
      context: context,
      barrierColor: const Color(0xCC0B0B0C),
      builder: (dialogCtx) {
        return Dialog(
          backgroundColor: TvColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(4),
            side: const BorderSide(color: TvColors.borderSubtle, width: 1),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: TvTypography.pageTitle(dialogCtx, size: 22)),
                  const SizedBox(height: 10),
                  Text(body, style: Theme.of(dialogCtx).textTheme.bodyMedium),
                  const SizedBox(height: 20),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TvFocusable(
                        onPressed: () => Navigator.of(dialogCtx).pop(true),
                        backgroundColor: TvColors.accent,
                        focusedBackgroundColor: TvColors.accent,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 10,
                        ),
                        child: Text(
                          confirmLabel,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            color: TvColors.background,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      TvFocusable(
                        autofocus: true,
                        onPressed: () => Navigator.of(dialogCtx).pop(false),
                        backgroundColor: TvColors.surfaceElevated,
                        focusedBackgroundColor: TvColors.surfaceElevated,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 10,
                        ),
                        child: const Text('Cancel'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
    return confirmed ?? false;
  }

  Future<void> _clearWatchlist() async {
    final ok = await _confirmAction(
      title: 'Clear Watchlist',
      body: 'Remove all saved movies and series from your local Watchlist?',
      confirmLabel: 'Clear Watchlist',
    );
    if (!ok) return;
    await ref.read(watchlistProvider.notifier).clearAll();
    if (!mounted) return;
    setState(() => _statusMessage = 'Watchlist cleared.');
  }

  Future<void> _clearWatchHistory() async {
    final ok = await _confirmAction(
      title: 'Clear Watch History',
      body:
          'Reset all Continue Watching positions and episode progress stored on this device?',
      confirmLabel: 'Clear History',
    );
    if (!ok) return;
    await ref.read(libraryRepositoryProvider).clearWatchHistory();
    ref.invalidate(continueWatchingProvider);
    ref.invalidate(titleProgressProvider);
    ref.invalidate(seasonProgressProvider);
    if (!mounted) return;
    setState(() => _statusMessage = 'Watch history cleared.');
  }

  Future<void> _resetWebViewCache() async {
    try {
      if (widget.onResetWebViewCache != null) {
        await widget.onResetWebViewCache!();
      } else {
        await CookieManager.instance().deleteAllCookies();
        await InAppWebViewController.clearAllCache(includeDiskFiles: true);
      }
      if (!mounted) return;
      setState(() => _statusMessage = 'WebView cache and cookies reset.');
    } catch (e) {
      if (!mounted) return;
      setState(() => _statusMessage = 'Unable to clear WebView cache: $e');
    }
  }

  String _authSummary(AppConfig config) {
    final typeLabel = switch (config.authType) {
      TmdbAuthType.v4BearerToken => 'v4 Bearer Token',
      TmdbAuthType.v3ApiKey => 'v3 API Key',
      TmdbAuthType.none => 'Not Configured',
    };
    if (!config.hasValidKey) return typeLabel;
    final key = config.effectiveTmdbKey;
    final tail = key.length > 4 ? key.substring(key.length - 4) : key;
    final source = config.isUsingOverride ? 'Custom Override' : 'Build-time';
    return '$typeLabel  ·  $source (••••$tail)';
  }

  @override
  Widget build(BuildContext context) {
    final config = ref.watch(appConfigProvider);
    final watchlistCount =
        ref.watch(watchlistProvider).asData?.value.length ?? 0;
    final continueCount =
        ref.watch(continueWatchingProvider).asData?.value.length ?? 0;

    return PopScope(
      canPop: !_isEditingKey,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _isEditingKey) {
          _exitKeyEditMode();
        }
      },
      child: SingleChildScrollView(
        padding: TvOverscan.symmetric(context),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Settings', style: TvTypography.pageTitle(context)),
              const SizedBox(height: 8),
              Text(
                'TMDB credentials, local library storage, and playback cache',
                style: TvTypography.metadata(),
              ),
              if (_statusMessage != null) ...[
                const SizedBox(height: 16),
                Text(
                  _statusMessage!,
                  style: TvTypography.metadata(color: TvColors.accent),
                ),
              ],
              const SizedBox(height: 28),
              Text('TMDB API Credential', style: TvTypography.sectionHeading()),
              const SizedBox(height: 8),
              Text(
                _authSummary(config),
                style: TvTypography.metadata(),
              ),
              const SizedBox(height: 14),
              if (_isEditingKey)
                _buildKeyEditor(context)
              else
                Wrap(
                  spacing: 12,
                  runSpacing: 10,
                  children: [
                    TvFocusable(
                      focusNode: _editButtonNode,
                      autofocus: true,
                      onPressed: () => _enterKeyEditMode(config),
                      backgroundColor: TvColors.surface,
                      focusedBackgroundColor: TvColors.surfaceElevated,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 11,
                      ),
                      child: Text(
                        config.isUsingOverride
                            ? 'Edit TMDB Override'
                            : 'Set TMDB Key / Token',
                      ),
                    ),
                    if (config.isUsingOverride)
                      TvFocusable(
                        onPressed: _clearKeyOverride,
                        backgroundColor: TvColors.surface,
                        focusedBackgroundColor: TvColors.surfaceElevated,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 11,
                        ),
                        child: const Text('Revert to Build Key'),
                      ),
                  ],
                ),
              const SizedBox(height: 28),
              const Divider(color: TvColors.borderSubtle, height: 1),
              const SizedBox(height: 26),
              Text('Library & Playback', style: TvTypography.sectionHeading()),
              const SizedBox(height: 14),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  TvFocusable(
                    onPressed: _clearWatchlist,
                    backgroundColor: TvColors.surface,
                    focusedBackgroundColor: TvColors.surfaceElevated,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 11,
                    ),
                    child: Text('Clear Watchlist ($watchlistCount)'),
                  ),
                  TvFocusable(
                    onPressed: _clearWatchHistory,
                    backgroundColor: TvColors.surface,
                    focusedBackgroundColor: TvColors.surfaceElevated,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 11,
                    ),
                    child: Text('Clear Watch History ($continueCount)'),
                  ),
                  TvFocusable(
                    onPressed: _resetWebViewCache,
                    backgroundColor: TvColors.surface,
                    focusedBackgroundColor: TvColors.surfaceElevated,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 11,
                    ),
                    child: const Text('Reset WebView Cache & Cookies'),
                  ),
                ],
              ),
              const SizedBox(height: 28),
              const Divider(color: TvColors.borderSubtle, height: 1),
              const SizedBox(height: 24),
              Text('About', style: TvTypography.sectionHeading()),
              const SizedBox(height: 8),
              Text(
                'Racz TV $_appVersion  ·  Locale ${config.language}  ·  Adult Content: ${config.includeAdult ? 'On' : 'Off'}  ·  vidy.st (#${AppConfig.vidyAccentHex})',
                style: TvTypography.metadata(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildKeyEditor(BuildContext context) {
    final hasText = _keyController.text.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _keyKeyboardNode.requestFocus(),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            decoration: BoxDecoration(
              color: TvColors.surfaceElevated,
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: TvColors.textPrimary, width: 2),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    hasText
                        ? _keyController.text
                        : 'Type TMDB v3 API key or v4 Bearer token...',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                          color: hasText
                              ? TvColors.textPrimary
                              : TvColors.textSecondary,
                        ),
                  ),
                ),
                Container(
                  width: 2,
                  height: 18,
                  margin: const EdgeInsets.only(left: 4),
                  color: TvColors.accent,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        TvKeyboardPanel(
          controller: _keyController,
          focusNode: _keyKeyboardNode,
          submitLabel: 'Save Key',
          onChanged: (_) => setState(() {}),
          onSubmit: _saveTmdbKey,
          onClose: _exitKeyEditMode,
          onExitDown: () => _saveKeyButtonNode.requestFocus(),
        ),
        const SizedBox(height: 12),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            TvFocusable(
              focusNode: _saveKeyButtonNode,
              onPressed: _saveTmdbKey,
              backgroundColor: TvColors.accent,
              focusedBackgroundColor: TvColors.accent,
              padding: const EdgeInsets.symmetric(
                horizontal: 18,
                vertical: 10,
              ),
              child: const Text(
                'Save Key',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: TvColors.background,
                ),
              ),
            ),
            const SizedBox(width: 12),
            TvFocusable(
              onPressed: _exitKeyEditMode,
              backgroundColor: TvColors.surface,
              focusedBackgroundColor: TvColors.surfaceElevated,
              padding: const EdgeInsets.symmetric(
                horizontal: 18,
                vertical: 10,
              ),
              child: const Text('Cancel'),
            ),
          ],
        ),
      ],
    );
  }
}
