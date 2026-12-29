import 'package:flutter/foundation.dart';

import '../../library/data/library_repository.dart';
import '../../library/domain/watch_progress.dart';
import '../data/vidy_url_builder.dart';

/// Handles Vidy postMessage events, throttles SQLite writes (~8s),
/// flushes immediately on pause/ended/exit, and marks completion at >= 90%.
class PlayerController {
  PlayerController({
    required this.request,
    required this.libraryRepository,
    DateTime Function()? now,
    this.onProgressPersisted,
    this.throttleInterval = const Duration(seconds: 8),
  }) : _now = now ?? DateTime.now;

  final PlaybackRequest request;
  final LibraryRepository libraryRepository;
  final DateTime Function() _now;
  final VoidCallback? onProgressPersisted;
  final Duration throttleInterval;

  int _lastPositionSeconds = 0;
  int _lastDurationSeconds = 0;
  bool _wasCompleted = false;
  DateTime? _lastSavedAt;
  Future<void>? _activeWrite;

  int get lastPositionSeconds => _lastPositionSeconds;
  int get lastDurationSeconds => _lastDurationSeconds;
  bool get wasCompleted => _wasCompleted;

  Future<void> handleVidyMessage(dynamic raw) async {
    if (raw is! Map) return;
    final payload = Map<String, dynamic>.from(raw);

    if (payload['type'] == 'MEDIA_DATA') {
      // Vidy's serialized local history; ignored because SQLite is authoritative.
      return;
    }

    final eventName = (payload['event'] as String?)?.toLowerCase();
    if (eventName == null || eventName.isEmpty) return;

    final current = (payload['currentTime'] as num?)?.round();
    final duration = (payload['duration'] as num?)?.round();

    if (current != null && current >= 0) {
      _lastPositionSeconds = current;
    }
    if (duration != null && duration > 0) {
      _lastDurationSeconds = duration;
    }

    switch (eventName) {
      case 'ended':
        _wasCompleted = true;
        await flush(forceEnded: true);
      case 'pause':
        if (_lastPositionSeconds > 0 || _wasCompleted) {
          await flush();
        }
      case 'timeupdate':
        final justCompleted = !_wasCompleted &&
            WatchProgress.isCompletedAt(
              _lastPositionSeconds,
              _lastDurationSeconds,
            );
        final elapsed = _lastSavedAt == null
            ? throttleInterval
            : _now().difference(_lastSavedAt!);
        if (justCompleted || elapsed >= throttleInterval) {
          if (_lastPositionSeconds > 0 || justCompleted) {
            await flush();
          }
        }
      default:
        break;
    }
  }

  Future<void> flushOnExit() async {
    if (_lastPositionSeconds > 0 || _wasCompleted) {
      await flush();
    }
  }

  Future<void> flush({bool forceEnded = false}) async {
    if (_activeWrite != null) {
      await _activeWrite;
    }

    final completed = _wasCompleted ||
        WatchProgress.isCompletedAt(
          _lastPositionSeconds,
          _lastDurationSeconds,
          ended: forceEnded,
        );
    _wasCompleted = completed;

    final progress = WatchProgress(
      id: WatchProgress.buildId(
        request.mediaType,
        request.tmdbId,
        season: request.seasonNumber,
        episode: request.episodeNumber,
      ),
      tmdbId: request.tmdbId,
      mediaType: request.mediaType,
      title: request.title,
      posterPath: request.posterPath,
      backdropPath: request.backdropPath,
      seasonNumber: request.seasonNumber,
      episodeNumber: request.episodeNumber,
      episodeName: request.episodeName,
      positionSeconds: _lastPositionSeconds,
      durationSeconds: _lastDurationSeconds,
      isCompleted: completed,
      updatedAt: _now().millisecondsSinceEpoch,
    );

    final writeFuture = libraryRepository.upsertWatchProgress(progress);
    _activeWrite = writeFuture;
    try {
      await writeFuture;
      _lastSavedAt = _now();
      onProgressPersisted?.call();
    } finally {
      if (identical(_activeWrite, writeFuture)) {
        _activeWrite = null;
      }
    }
  }
}
