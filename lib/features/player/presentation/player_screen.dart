import 'dart:async';
import 'dart:collection';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../../app/theme/overscan.dart';
import '../../../app/theme/tv_theme.dart';
import '../../../core/tv/tv_focusable.dart';
import '../../library/data/library_repository.dart';
import '../../library/presentation/library_providers.dart';
import '../data/vidy_html_shell.dart';
import '../data/vidy_js_controls.dart';
import '../data/vidy_navigation_guard.dart';
import '../data/vidy_url_builder.dart';
import 'player_controller.dart';

enum _PlayerInputMode { playback, menu }

class PlayerScreen extends ConsumerStatefulWidget {
  const PlayerScreen({super.key, required this.request});

  final PlaybackRequest request;

  @override
  ConsumerState<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends ConsumerState<PlayerScreen> {
  final FocusNode _playerRootNode = FocusNode(debugLabel: 'player_root');
  final FocusNode _closePopupNode = FocusNode(debugLabel: 'player_close_popup');
  final FocusNode _fitNode = FocusNode(debugLabel: 'player_fit');
  final FocusNode _reloadNode = FocusNode(debugLabel: 'player_reload');
  final FocusNode _exitNode = FocusNode(debugLabel: 'player_exit');

  static const MethodChannel _nativeGuardChannel = MethodChannel(
    'com.racz.tv/webview_guard',
  );

  late final PlayerController _playerController;
  late final Uri _embedUri;
  final Stopwatch _loadWatch = Stopwatch();
  bool _loggedStartup = false;

  InAppWebViewController? _webViewController;
  Timer? _barTimer;
  Timer? _menuIdleTimer;
  Timer? _selectLongPressTimer;
  Timer? _seekDebounceTimer;
  bool _selectLongPressTriggered = false;
  int _pendingSeekOffset = 0;
  double? _seekBaseSeconds;
  double _seekDurationSeconds = 0;
  bool _seekSyncedFromVideo = false;
  int _seekBurstId = 0;
  _PlayerInputMode _inputMode = _PlayerInputMode.playback;
  bool _isMenuFocusOnSeek = false;
  bool _isMenuInOverlay = false;
  bool _fillVideo = false;
  bool _showBar = false;
  bool _isLoading = true;
  bool _isExiting = false;

  @override
  void initState() {
    super.initState();
    _loadWatch.start();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    _embedUri = VidyUrlBuilder.build(widget.request);
    _playerController = PlayerController(
      request: widget.request,
      libraryRepository: ref.read(libraryRepositoryProvider),
      onProgressPersisted: _invalidateLibraryProviders,
    );
    WakelockPlus.enable();
  }

  @override
  void dispose() {
    _barTimer?.cancel();
    _menuIdleTimer?.cancel();
    _selectLongPressTimer?.cancel();
    _seekDebounceTimer?.cancel();
    _playerRootNode.dispose();
    _closePopupNode.dispose();
    _fitNode.dispose();
    _reloadNode.dispose();
    _exitNode.dispose();
    _teardownWebView();
    WakelockPlus.disable();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    super.dispose();
  }

  void _invalidateLibraryProviders() {
    if (!mounted) return;
    ref.invalidate(continueWatchingProvider);
    ref.invalidate(
      titleProgressProvider((
        type: widget.request.mediaType,
        id: widget.request.tmdbId,
      )),
    );
    final season = widget.request.seasonNumber;
    if (season != null) {
      ref.invalidate(
        seasonProgressProvider((
          tmdbId: widget.request.tmdbId,
          seasonNumber: season,
        )),
      );
    }
  }

  Future<void> _attachNativeGuard(InAppWebViewController controller) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      final rawId = controller.getViewId();
      final viewId = rawId is int ? rawId : int.tryParse('$rawId');
      await _nativeGuardChannel.invokeMethod<bool>(
        'attachNativeGuard',
        <String, dynamic>{'viewId': viewId},
      );
    } catch (_) {
      // Ignored in tests or platforms without native guard channel.
    }
  }

  void _teardownWebView() {
    final controller = _webViewController;
    _webViewController = null;
    if (controller == null) return;
    try {
      controller.removeJavaScriptHandler(handlerName: 'onVidyMessage');
      controller.removeJavaScriptHandler(handlerName: 'onVidyPerf');
      controller.stopLoading();
      controller.loadUrl(
        urlRequest: URLRequest(url: WebUri('about:blank')),
      );
    } catch (_) {
      // Native WebView may already be torn down during route disposal.
    }
  }

  void _scheduleBarHide() {
    _barTimer?.cancel();
    _barTimer = Timer(const Duration(seconds: 5), () {
      if (!mounted) return;
      if (_showBar) {
        _hideBar();
      }
    });
  }

  void _cancelSelectLongPress() {
    _selectLongPressTimer?.cancel();
    _selectLongPressTimer = null;
    _selectLongPressTriggered = false;
  }

  void _showTopBar({bool fromLongPress = false}) {
    _cancelSelectLongPress();
    _selectLongPressTriggered = fromLongPress;
    if (_inputMode == _PlayerInputMode.menu) {
      _exitMenuMode();
    }
    setState(() => _showBar = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _reloadNode.canRequestFocus) {
        _reloadNode.requestFocus();
      }
    });
    _scheduleBarHide();
  }

  void _hideBar() {
    _barTimer?.cancel();
    if (_showBar) {
      setState(() => _showBar = false);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _playerRootNode.canRequestFocus) {
        _playerRootNode.requestFocus();
      }
    });
    _scheduleMenuIdleHide();
  }

  Future<void> _dismissPlayerPopup() async {
    _hideBar();
    await _webViewController?.evaluateJavascript(
      source: VidyJsControls.clickPopupCloseScript,
    );
  }

  Future<void> _toggleVideoFit() async {
    _scheduleBarHide();
    setState(() => _fillVideo = !_fillVideo);
    await _webViewController?.evaluateJavascript(
      source: VidyJsControls.setVideoFitScript(cover: _fillVideo),
    );
  }

  Future<void> _showWebControlsAndRestartIdle() async {
    _scheduleMenuIdleHide();
    await _webViewController?.evaluateJavascript(
      source: VidyJsControls.showControlsScript,
    );
  }

  void _logVidyFocus(dynamic rawJson) {
    if (!kDebugMode || rawJson == null) return;
    try {
      final parsed = rawJson is String ? jsonDecode(rawJson) : rawJson;
      if (parsed is Map) {
        debugPrint(
          '[VidyFocus] action=${parsed['action']} tag=${parsed['tag']} className="${parsed['className']}" text="${parsed['text']}" rect=${parsed['rect']} isSeek=${parsed['isSeek']} overlay=${parsed['overlay'] != null} (${parsed['overlay']}) count=${parsed['count']}',
        );
        final candidates = parsed['candidates'];
        if (candidates is List && candidates.isNotEmpty) {
          debugPrint('[VidyFocus] candidates=${candidates.join(' | ')}');
        }
        return;
      }
    } catch (_) {}
    debugPrint('[VidyFocus] $rawJson');
  }

  int _extractCount(dynamic rawJson) {
    if (rawJson is num) return rawJson.toInt();
    if (rawJson is String) {
      try {
        final decoded = jsonDecode(rawJson);
        if (decoded is Map && decoded['count'] is num) {
          return (decoded['count'] as num).toInt();
        }
      } catch (_) {}
    }
    return -1;
  }

  void _cancelMenuIdleTimer() {
    _menuIdleTimer?.cancel();
    _menuIdleTimer = null;
  }

  void _scheduleMenuIdleHide() {
    _cancelMenuIdleTimer();
    if (_showBar || _isExiting) return;
    if (_inputMode == _PlayerInputMode.menu && _isMenuInOverlay) return;
    _menuIdleTimer = Timer(const Duration(seconds: 2), _onMenuIdleTimeout);
  }

  void _syncMenuIdleTimerFromResult(dynamic rawJson) {
    if (!mounted || _inputMode != _PlayerInputMode.menu || _showBar) {
      _isMenuFocusOnSeek = false;
      _isMenuInOverlay = false;
      _scheduleMenuIdleHide();
      return;
    }
    final map = _parseFocusMap(rawJson);
    _isMenuFocusOnSeek = map?['isSeek'] == true;
    _isMenuInOverlay = map != null && map['overlay'] != null;
    if (_isMenuInOverlay) {
      _cancelMenuIdleTimer();
    } else {
      _scheduleMenuIdleHide();
    }
  }

  Future<void> _onMenuIdleTimeout() async {
    _menuIdleTimer = null;
    if (!mounted || _showBar || _isExiting) {
      return;
    }
    if (_inputMode == _PlayerInputMode.menu && _isMenuInOverlay) {
      return;
    }
    if (_pendingSeekOffset != 0 || _seekBaseSeconds != null) {
      _scheduleMenuIdleHide();
      return;
    }
    final controller = _webViewController;
    if (controller == null) return;
    final raw = await controller.evaluateJavascript(
      source: VidyJsControls.autoHideIfIdleScript,
    );
    if (!mounted) return;
    final parsed = _parseFocusMap(raw);
    if (parsed?['hidden'] == true) {
      _isMenuFocusOnSeek = false;
      _isMenuInOverlay = false;
      if (_inputMode == _PlayerInputMode.menu) {
        setState(() => _inputMode = _PlayerInputMode.playback);
        if (_playerRootNode.canRequestFocus) {
          _playerRootNode.requestFocus();
        }
      }
      if (kDebugMode) {
        debugPrint('[VidyFocus] action=auto_hide overlay=false mode=playback');
      }
    } else if (kDebugMode) {
      debugPrint(
        '[VidyFocus] action=auto_hide_skipped reason=${parsed?['reason']}',
      );
    }
  }

  Future<void> _enterMenuMode() async {
    _cancelSelectLongPress();
    _cancelMenuIdleTimer();
    await _commitPendingSeek();
    if (!mounted) return;
    if (_showBar) {
      _barTimer?.cancel();
      setState(() => _showBar = false);
    }
    setState(() => _inputMode = _PlayerInputMode.menu);
    final controller = _webViewController;
    if (controller == null) return;
    await controller.evaluateJavascript(source: VidyJsControls.wakeControlsScript);
    await Future<void>.delayed(const Duration(milliseconds: 140));
    if (!mounted || _inputMode != _PlayerInputMode.menu) return;
    var res = await controller.evaluateJavascript(
      source: VidyJsControls.enterMenuScript,
    );
    _logVidyFocus(res);
    if (_extractCount(res) == 0) {
      await controller.evaluateJavascript(
        source: VidyJsControls.wakeControlsScript,
      );
      await Future<void>.delayed(const Duration(milliseconds: 140));
      if (!mounted || _inputMode != _PlayerInputMode.menu) return;
      res = await controller.evaluateJavascript(
        source: VidyJsControls.enterMenuScript,
      );
      _logVidyFocus(res);
    }
    _syncMenuIdleTimerFromResult(res);
  }

  Future<void> _exitMenuMode() async {
    _cancelMenuIdleTimer();
    await _commitPendingSeek();
    _isMenuFocusOnSeek = false;
    _isMenuInOverlay = false;
    if (_inputMode != _PlayerInputMode.menu) return;
    setState(() => _inputMode = _PlayerInputMode.playback);
    await _webViewController?.evaluateJavascript(
      source: VidyJsControls.exitMenuScript,
    );
    if (mounted && _playerRootNode.canRequestFocus) {
      _playerRootNode.requestFocus();
    }
    _scheduleMenuIdleHide();
  }

  Future<void> _handleMenuBack() async {
    _cancelMenuIdleTimer();
    await _commitPendingSeek();
    final controller = _webViewController;
    if (controller == null) {
      await _exitMenuMode();
      return;
    }
    final dismissed = await controller.evaluateJavascript(
      source: VidyJsControls.dismissOverlayScript,
    );
    if (dismissed == true) {
      await Future<void>.delayed(const Duration(milliseconds: 150));
      if (!mounted || _inputMode != _PlayerInputMode.menu) return;
      final rescanRes = await controller.evaluateJavascript(
        source: VidyJsControls.rescanMenuScript,
      );
      _logVidyFocus(rescanRes);
      _syncMenuIdleTimerFromResult(rescanRes);
      return;
    }
    await _exitMenuMode();
  }

  void _scrubMenuSeekBar(int deltaSeconds) {
    _scheduleMenuIdleHide();
    _webViewController?.evaluateJavascript(
      source: VidyJsControls.wakeControlsScript,
    );
    _seekBy(deltaSeconds);
  }

  Future<void> _moveMenu(String direction) async {
    _scheduleMenuIdleHide();
    await _commitPendingSeek();
    final controller = _webViewController;
    if (controller == null) return;
    // Keep auto-hidden controls awake while navigating Menu mode.
    await controller.evaluateJavascript(source: VidyJsControls.wakeControlsScript);
    if (!mounted || _inputMode != _PlayerInputMode.menu) return;
    final res = await controller.evaluateJavascript(
      source: VidyJsControls.moveMenuScript(direction),
    );
    _logVidyFocus(res);
    _syncMenuIdleTimerFromResult(res);
  }

  Map<String, dynamic>? _parseFocusMap(dynamic rawJson) {
    if (rawJson == null) return null;
    try {
      final parsed = rawJson is String ? jsonDecode(rawJson) : rawJson;
      if (parsed is Map) {
        return Map<String, dynamic>.from(parsed);
      }
    } catch (_) {}
    return null;
  }

  Future<void> _clickMenuAndRescan() async {
    _scheduleMenuIdleHide();
    await _commitPendingSeek();
    final controller = _webViewController;
    if (controller == null) return;
    final clickRes = await controller.evaluateJavascript(
      source: VidyJsControls.clickMenuScript,
    );
    _logVidyFocus(clickRes);
    await Future<void>.delayed(const Duration(milliseconds: 200));
    if (!mounted || _inputMode != _PlayerInputMode.menu) return;
    var rescanRes = await controller.evaluateJavascript(
      source: VidyJsControls.rescanMenuScript,
    );
    final clickMap = _parseFocusMap(clickRes);
    final rescanMap = _parseFocusMap(rescanRes);
    if (clickMap?['action'] == 'click_submenu' &&
        (rescanMap == null ||
            rescanMap['overlay'] == null ||
            rescanMap['action'] == 'rescan_parent')) {
      await Future<void>.delayed(const Duration(milliseconds: 160));
      if (!mounted || _inputMode != _PlayerInputMode.menu) return;
      rescanRes = await controller.evaluateJavascript(
        source: VidyJsControls.rescanMenuScript,
      );
    }
    _logVidyFocus(rescanRes);
    _syncMenuIdleTimerFromResult(rescanRes);
  }

  double _clampedTargetSeconds() {
    final base =
        _seekBaseSeconds ?? _playerController.lastPositionSeconds.toDouble();
    final dur = _seekDurationSeconds > 0
        ? _seekDurationSeconds
        : _playerController.lastDurationSeconds.toDouble();
    final raw = base + _pendingSeekOffset;
    if (dur > 0) {
      return raw.clamp(0.0, dur);
    }
    return raw < 0 ? 0.0 : raw;
  }

  Future<void> _syncVideoClockForSeek(int burstId) async {
    final controller = _webViewController;
    if (controller == null) return;
    try {
      final raw = await controller.evaluateJavascript(
        source: '''
(function () {
  var v = document.querySelector("video");
  if (!v) return null;
  return JSON.stringify({
    currentTime: Number.isFinite(v.currentTime) ? v.currentTime : 0,
    duration: Number.isFinite(v.duration) && v.duration > 0 ? v.duration : 0
  });
})();
''',
      );
      if (!mounted || burstId != _seekBurstId || raw == null) return;
      final decoded = raw is String ? jsonDecode(raw) : raw;
      if (decoded is Map) {
        final cur = (decoded['currentTime'] as num?)?.toDouble();
        final dur = (decoded['duration'] as num?)?.toDouble();
        setState(() {
          if (cur != null && cur >= 0) {
            _seekBaseSeconds = cur;
            _seekSyncedFromVideo = true;
          }
          if (dur != null && dur > 0) {
            _seekDurationSeconds = dur;
          }
        });
      }
    } catch (_) {}
  }

  void _seekBy(int deltaSeconds) {
    if (_seekBaseSeconds == null) {
      _seekBurstId++;
      _seekBaseSeconds = _playerController.lastPositionSeconds.toDouble();
      _seekDurationSeconds = _playerController.lastDurationSeconds.toDouble();
      _seekSyncedFromVideo = false;
      _syncVideoClockForSeek(_seekBurstId);
    }
    setState(() {
      _pendingSeekOffset += deltaSeconds;
    });
    _seekDebounceTimer?.cancel();
    _seekDebounceTimer = Timer(
      const Duration(milliseconds: 400),
      () => _commitPendingSeek(wakeMenu: true),
    );
  }

  Future<void> _commitPendingSeek({bool wakeMenu = false}) async {
    _seekDebounceTimer?.cancel();
    _seekDebounceTimer = null;

    if (_seekBaseSeconds == null && _pendingSeekOffset == 0) return;

    final offset = _pendingSeekOffset;
    final synced = _seekSyncedFromVideo;
    final target = _clampedTargetSeconds();
    final knownDuration = _seekDurationSeconds > 0
        ? _seekDurationSeconds
        : _playerController.lastDurationSeconds.toDouble();

    _seekBurstId++;
    _pendingSeekOffset = 0;
    _seekBaseSeconds = null;
    _seekDurationSeconds = 0;
    _seekSyncedFromVideo = false;
    if (mounted) {
      setState(() {});
    }

    if (offset == 0) return;

    var committedTime = target;
    var committedDuration = knownDuration;
    final controller = _webViewController;
    if (controller != null) {
      final expr = synced
          ? target.toStringAsFixed(3)
          : '(v.currentTime || 0) + ($offset)';
      try {
        final raw = await controller.evaluateJavascript(
          source: '''
(function () {
  var v = document.querySelector("video");
  if (!v) return null;
  var dur = Number.isFinite(v.duration) && v.duration > 0 ? v.duration : 0;
  var nextRaw = $expr;
  var next = dur > 0 ? Math.max(0, Math.min(dur, nextRaw)) : Math.max(0, nextRaw);
  v.currentTime = next;
  return JSON.stringify({ currentTime: next, duration: dur });
})();
''',
        );
        if (raw != null) {
          final decoded = raw is String ? jsonDecode(raw) : raw;
          if (decoded is Map) {
            final t = (decoded['currentTime'] as num?)?.toDouble();
            final d = (decoded['duration'] as num?)?.toDouble();
            if (t != null && t >= 0) committedTime = t;
            if (d != null && d > 0) committedDuration = d;
          }
        }
      } catch (_) {}
    }

    await _playerController.handleVidyMessage({
      'event': 'seeked',
      'currentTime': committedTime,
      'duration': committedDuration,
    });
    if (wakeMenu &&
        mounted &&
        _inputMode == _PlayerInputMode.menu &&
        !_isExiting) {
      await _webViewController?.evaluateJavascript(
        source: VidyJsControls.wakeControlsScript,
      );
      _scheduleMenuIdleHide();
    }
  }

  String _formatSeekTime(int totalSeconds) {
    final safe = totalSeconds < 0 ? 0 : totalSeconds;
    final h = safe ~/ 3600;
    final m = (safe % 3600) ~/ 60;
    final s = safe % 60;
    final mm = h > 0 ? m.toString().padLeft(2, '0') : m.toString();
    final ss = s.toString().padLeft(2, '0');
    return h > 0 ? '$h:$mm:$ss' : '$mm:$ss';
  }

  Future<void> _togglePlayPause() async {
    await _webViewController?.evaluateJavascript(
      source: VidyJsControls.togglePlayPauseScript,
    );
  }

  Future<void> _saveAndExit() async {
    if (_isExiting) return;
    _isExiting = true;
    _cancelMenuIdleTimer();
    await _commitPendingSeek();
    await _playerController.flushOnExit();
    _invalidateLibraryProviders();
    _teardownWebView();
    if (mounted) {
      context.pop();
    }
  }

  Future<void> _reloadEmbed() async {
    _hideBar();
    final controller = _webViewController;
    if (controller == null) return;
    setState(() => _isLoading = true);
    await controller.loadUrl(
      urlRequest: URLRequest(url: WebUri(_embedUri.toString())),
    );
  }

  KeyEventResult _handleRemoteKey(KeyEvent event) {
    final key = event.logicalKey;

    if (_selectLongPressTriggered && _isActivateKey(key)) {
      if (event is KeyRepeatEvent) {
        return KeyEventResult.handled;
      }
      if (event is KeyUpEvent) {
        _selectLongPressTriggered = false;
        return KeyEventResult.handled;
      }
    }

    if (_inputMode == _PlayerInputMode.playback &&
        !_showBar &&
        _isActivateKey(key)) {
      if (event is KeyDownEvent) {
        _cancelSelectLongPress();
        _selectLongPressTimer = Timer(const Duration(milliseconds: 600), () {
          _selectLongPressTimer = null;
          if (!mounted || _showBar || _inputMode != _PlayerInputMode.playback) {
            return;
          }
          _showTopBar(fromLongPress: true);
        });
        return KeyEventResult.handled;
      }
      if (event is KeyRepeatEvent) {
        return KeyEventResult.handled;
      }
      if (event is KeyUpEvent) {
        final triggeredBar = _selectLongPressTriggered;
        _cancelSelectLongPress();
        if (!triggeredBar) {
          _showWebControlsAndRestartIdle();
          _togglePlayPause();
        }
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }

    // Let Android system Back (KEYCODE_BACK / LogicalKeyboardKey.goBack) flow
    // cleanly through PopScope.onPopInvokedWithResult so KeyUp never leaks to
    // the route beneath PlayerScreen and double-pops DetailScreen.
    if (key == LogicalKeyboardKey.escape) {
      if (event is KeyDownEvent) {
        _cancelSelectLongPress();
        if (_inputMode == _PlayerInputMode.menu) {
          _handleMenuBack();
        } else if (_showBar) {
          _hideBar();
        } else {
          _saveAndExit();
        }
      }
      return KeyEventResult.handled;
    }

    if (event is! KeyDownEvent) return KeyEventResult.ignored;

    // While top bar is open, let Flutter bar buttons handle arrows and OK normally.
    if (_showBar) {
      if (key == LogicalKeyboardKey.arrowDown) {
        _hideBar();
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.arrowLeft) {
        _scheduleBarHide();
        if (_exitNode.hasFocus) {
          _reloadNode.requestFocus();
        } else if (_reloadNode.hasFocus) {
          _fitNode.requestFocus();
        } else if (_fitNode.hasFocus) {
          _closePopupNode.requestFocus();
        }
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.arrowRight) {
        _scheduleBarHide();
        if (_closePopupNode.hasFocus) {
          _fitNode.requestFocus();
        } else if (_fitNode.hasFocus) {
          _reloadNode.requestFocus();
        } else if (_reloadNode.hasFocus) {
          _exitNode.requestFocus();
        }
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }

    if (_inputMode == _PlayerInputMode.menu) {
      if (key == LogicalKeyboardKey.arrowLeft) {
        if (_isMenuFocusOnSeek && !_isMenuInOverlay) {
          _scrubMenuSeekBar(-10);
        } else {
          _moveMenu('left');
        }
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.arrowRight) {
        if (_isMenuFocusOnSeek && !_isMenuInOverlay) {
          _scrubMenuSeekBar(10);
        } else {
          _moveMenu('right');
        }
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.arrowUp) {
        _moveMenu('up');
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.arrowDown) {
        _moveMenu('down');
        return KeyEventResult.handled;
      }
      if (_isActivateKey(key)) {
        _clickMenuAndRescan();
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }

    // Playback mode (default).
    if (key == LogicalKeyboardKey.arrowLeft) {
      _showWebControlsAndRestartIdle();
      _seekBy(-10);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowRight) {
      _showWebControlsAndRestartIdle();
      _seekBy(10);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.mediaPlayPause) {
      _showWebControlsAndRestartIdle();
      _togglePlayPause();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowDown ||
        key == LogicalKeyboardKey.arrowUp) {
      _enterMenuMode();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.contextMenu ||
        key == LogicalKeyboardKey.info) {
      _showTopBar();
      return KeyEventResult.handled;
    }

    return KeyEventResult.ignored;
  }

  bool _isActivateKey(LogicalKeyboardKey key) {
    return key == LogicalKeyboardKey.select ||
        key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter ||
        key == LogicalKeyboardKey.gameButtonA;
  }

  @override
  Widget build(BuildContext context) {
    final hPad = TvOverscan.horizontal(context);
    final vPad = TvOverscan.vertical(context);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          if (_inputMode == _PlayerInputMode.menu) {
            _handleMenuBack();
          } else if (_showBar) {
            _hideBar();
          } else {
            _saveAndExit();
          }
        }
      },
      child: Focus(
        focusNode: _playerRootNode,
        autofocus: true,
        onKeyEvent: (_, event) => _handleRemoteKey(event),
        child: Scaffold(
          backgroundColor: TvColors.background,
          body: Stack(
            fit: StackFit.expand,
            children: [
              // ExcludeFocus keeps keyboard focus in Flutter so each key press runs once.
              Positioned.fill(
                child: ExcludeFocus(
                  child: SizedBox.expand(
                    child: InAppWebView(
                  initialUserScripts: UnmodifiableListView<UserScript>([
                    UserScript(
                      source: VidyHtmlShell.adGuardScript,
                      injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
                      forMainFrameOnly: false,
                    ),
                    UserScript(
                      source: VidyHtmlShell.bridgeScript,
                      injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
                      forMainFrameOnly: true,
                    ),
                    if (kDebugMode)
                      UserScript(
                        source: VidyHtmlShell.perfMonitorScript,
                        injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
                        forMainFrameOnly: true,
                      ),
                  ]),
                  initialSettings: InAppWebViewSettings(
                    javaScriptEnabled: true,
                    domStorageEnabled: true,
                    databaseEnabled: true,
                    mediaPlaybackRequiresUserGesture: false,
                    allowsInlineMediaPlayback: true,
                    thirdPartyCookiesEnabled: true,
                    supportMultipleWindows: true,
                    javaScriptCanOpenWindowsAutomatically: false,
                    useOnDownloadStart: true,
                    useShouldInterceptRequest: false,
                    useHybridComposition: true,
                    useWideViewPort: true,
                    loadWithOverviewMode: true,
                    transparentBackground: false,
                  ),
                  onWebViewCreated: (controller) async {
                    _webViewController = controller;
                    controller.addJavaScriptHandler(
                      handlerName: 'onVidyMessage',
                      callback: (args) {
                        if (args.isNotEmpty) {
                          _playerController.handleVidyMessage(args.first);
                        }
                        return null;
                      },
                    );
                    if (kDebugMode) {
                      controller.addJavaScriptHandler(
                        handlerName: 'onVidyPerf',
                        callback: (args) {
                          if (args.isNotEmpty && args.first is Map) {
                            final m = Map<String, dynamic>.from(args.first as Map);
                            final kind = m['kind'];
                            if (kind == 'first_playing' && !_loggedStartup) {
                              _loggedStartup = true;
                              debugPrint(
                                '[VidyPerf] variant=hc_true event=startup startupMs=${_loadWatch.elapsedMilliseconds} url=$_embedUri res=${m['videoWidth']}x${m['videoHeight']} t=${m['currentTime']}',
                              );
                            } else {
                              final total = (m['total'] as num?)?.toInt() ?? 0;
                              final dropped = (m['dropped'] as num?)?.toInt() ?? 0;
                              final pct = total > 0
                                  ? (dropped * 100 / total).toStringAsFixed(2)
                                  : '0.00';
                              debugPrint(
                                '[VidyPerf] variant=hc_true event=$kind playMs=${m['playElapsedMs']} waiting=${m['waitingCount']} stalled=${m['stalledCount']} waitMs=${m['totalWaitingMs']} dropped=$dropped/$total ($pct%) t=${m['currentTime']} paused=${m['paused']} ready=${m['readyState']} subs=${m['textTracks']} audioBytes=${m['audioDecoded']} muted=${m['muted']}',
                              );
                            }
                          }
                          return null;
                        },
                      );
                    }
                    await _attachNativeGuard(controller);
                    if (!mounted || _webViewController != controller) return;
                    await controller.loadUrl(
                      urlRequest: URLRequest(url: WebUri(_embedUri.toString())),
                    );
                  },
                  onLoadStart: (_, url) {
                    if (kDebugMode) {
                      debugPrint('[VidyWebView] onLoadStart: $url');
                    }
                  },
                  onLoadStop: (controller, url) async {
                    await controller.evaluateJavascript(
                      source: VidyJsControls.setVideoFitScript(cover: _fillVideo),
                    );
                    if (kDebugMode) {
                      debugPrint('[VidyWebView] onLoadStop: $url');
                      final videoInfo = await controller.evaluateJavascript(
                        source: VidyJsControls.checkVideoPresenceScript,
                      );
                      debugPrint('[VidyVideoCheck] $videoInfo');
                    }
                    if (mounted && _isLoading) {
                      setState(() => _isLoading = false);
                    }
                    _scheduleMenuIdleHide();
                  },
                  onConsoleMessage: (_, msg) {
                    if (kDebugMode) {
                      debugPrint(
                        '[VidyConsole:${msg.messageLevel.name()}] ${msg.message}',
                      );
                    }
                  },
                  onReceivedError: (_, request, error) {
                    if (kDebugMode) {
                      debugPrint(
                        '[VidyError] ${error.type} (${error.description}) url=${request.url} mainFrame=${request.isForMainFrame}',
                      );
                    }
                  },
                  onReceivedHttpError: (_, request, response) {
                    if (kDebugMode) {
                      debugPrint(
                        '[VidyHttpError] ${response.statusCode} ${response.reasonPhrase} url=${request.url} mainFrame=${request.isForMainFrame}',
                      );
                    }
                  },
                  onCreateWindow: (_, createWindowAction) async {
                    VidyNavigationGuard.logBlockedPopup(
                      createWindowAction.request.url?.uriValue,
                    );
                    return false;
                  },
                  onDownloadStarting: (_, downloadRequest) {
                    VidyNavigationGuard.logBlockedDownload(
                      downloadRequest.url.uriValue,
                      mimeType: downloadRequest.mimeType,
                    );
                    return null;
                  },
                  shouldOverrideUrlLoading: (_, navigationAction) async {
                    final decision = VidyNavigationGuard.evaluate(
                      uri: navigationAction.request.url?.uriValue,
                      isForMainFrame: navigationAction.isForMainFrame,
                    );
                    if (!decision.allowed && kDebugMode) {
                      debugPrint(
                        '[VidyGuard] Navigation cancelled (${decision.reason}): ${navigationAction.request.url}',
                      );
                    }
                    return decision.allowed
                        ? NavigationActionPolicy.ALLOW
                        : NavigationActionPolicy.CANCEL;
                  },
                    ),
                  ),
                ),
              ),
              if (_isLoading)
                Container(
                  color: TvColors.background,
                  alignment: Alignment.center,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const CircularProgressIndicator(color: TvColors.accent),
                      const SizedBox(height: 16),
                      Text(
                        widget.request.title,
                        style: TvTypography.pageTitle(context, size: 24),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        widget.request.displaySubtitle,
                        style: TvTypography.metadata(),
                      ),
                    ],
                  ),
                ),
              if (_showBar)
                Align(
                  alignment: Alignment.topCenter,
                  child: Container(
                    width: double.infinity,
                    padding: EdgeInsets.fromLTRB(hPad, vPad, hPad, 12),
                    decoration: const BoxDecoration(
                      color: TvColors.background,
                      border: Border(
                        bottom: BorderSide(
                          color: TvColors.borderSubtle,
                          width: 1,
                        ),
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Down: dismiss  ·  Back: save & exit',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TvTypography.metadata(),
                          ),
                        ),
                        const SizedBox(width: 16),
                        TvFocusable(
                          focusNode: _closePopupNode,
                          onPressed: _dismissPlayerPopup,
                          onFocusChange: (f) {
                            if (f) _scheduleBarHide();
                          },
                          backgroundColor: TvColors.surface,
                          focusedBackgroundColor: TvColors.surfaceElevated,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          child: const Text('Close ×'),
                        ),
                        const SizedBox(width: 10),
                        TvFocusable(
                          focusNode: _fitNode,
                          onPressed: _toggleVideoFit,
                          onFocusChange: (f) {
                            if (f) _scheduleBarHide();
                          },
                          backgroundColor: TvColors.surface,
                          focusedBackgroundColor: TvColors.surfaceElevated,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          child: Text(
                            _fillVideo ? 'Fit / Fill: Fill' : 'Fit / Fill: Fit',
                          ),
                        ),
                        const SizedBox(width: 10),
                        TvFocusable(
                          focusNode: _reloadNode,
                          onPressed: _reloadEmbed,
                          onFocusChange: (f) {
                            if (f) _scheduleBarHide();
                          },
                          backgroundColor: TvColors.surface,
                          focusedBackgroundColor: TvColors.surfaceElevated,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          child: const Text('Reload'),
                        ),
                        const SizedBox(width: 10),
                        TvFocusable(
                          focusNode: _exitNode,
                          onPressed: _saveAndExit,
                          onFocusChange: (f) {
                            if (f) _scheduleBarHide();
                          },
                          backgroundColor: TvColors.surface,
                          focusedBackgroundColor: TvColors.surfaceElevated,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          child: const Text('Save & Exit'),
                        ),
                      ],
                    ),
                  ),
                ),
              if (_seekBaseSeconds != null && _pendingSeekOffset != 0)
                IgnorePointer(
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: Padding(
                      padding: EdgeInsets.only(
                        bottom: _inputMode == _PlayerInputMode.menu
                            ? vPad + 165
                            : vPad + 40,
                      ),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: TvColors.surface.withValues(alpha: 0.94),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: TvColors.borderSubtle,
                            width: 1,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _formatSeekTime(_clampedTargetSeconds().round()),
                              style: TvTypography.pageTitle(context, size: 22),
                            ),
                            if ((_seekDurationSeconds > 0
                                    ? _seekDurationSeconds
                                    : _playerController.lastDurationSeconds
                                        .toDouble()) >
                                0) ...[
                              Text(
                                ' / ${_formatSeekTime((_seekDurationSeconds > 0 ? _seekDurationSeconds : _playerController.lastDurationSeconds.toDouble()).round())}',
                                style: TvTypography.metadata(),
                              ),
                            ],
                            const SizedBox(width: 14),
                            Text(
                              _pendingSeekOffset > 0
                                  ? '+${_pendingSeekOffset}s'
                                  : '${_pendingSeekOffset}s',
                              style: TvTypography.sectionHeading(size: 16)
                                  .copyWith(color: TvColors.accent),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
