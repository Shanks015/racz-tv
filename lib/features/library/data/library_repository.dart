import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite/sqflite.dart';

import '../../../core/storage/app_database.dart';
import '../../catalog/data/models/media_item.dart';
import '../domain/watch_progress.dart';
import '../domain/watchlist_item.dart';

class LibraryRepository {
  LibraryRepository(this._appDb);

  final AppDatabase _appDb;

  Future<List<WatchlistItem>> getWatchlist() async {
    final db = await _appDb.database;
    final rows = await db.query('watchlist', orderBy: 'added_at DESC');
    return rows.map(WatchlistItem.fromMap).toList(growable: false);
  }

  Future<bool> isInWatchlist(MediaType type, int tmdbId) async {
    final db = await _appDb.database;
    final id = WatchlistItem.buildId(type, tmdbId);
    final rows = await db.query(
      'watchlist',
      columns: const ['id'],
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  /// Inserts or removes [item] and returns true if now saved.
  Future<bool> toggleWatchlist(WatchlistItem item) async {
    final db = await _appDb.database;
    final existing = await db.query(
      'watchlist',
      columns: const ['id'],
      where: 'id = ?',
      whereArgs: [item.id],
      limit: 1,
    );
    if (existing.isNotEmpty) {
      await db.delete('watchlist', where: 'id = ?', whereArgs: [item.id]);
      return false;
    }
    await db.insert(
      'watchlist',
      item.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    return true;
  }

  Future<void> clearWatchlist() async {
    final db = await _appDb.database;
    await db.delete('watchlist');
  }

  Future<void> upsertWatchProgress(WatchProgress progress) async {
    final db = await _appDb.database;
    await db.insert(
      'watch_progress',
      progress.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<WatchProgress?> getLatestProgressForTitle(
    MediaType type,
    int tmdbId,
  ) async {
    final db = await _appDb.database;
    final rows = await db.query(
      'watch_progress',
      where: 'tmdb_id = ? AND media_type = ?',
      whereArgs: [tmdbId, type.apiSegment],
      orderBy: 'updated_at DESC',
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return WatchProgress.fromMap(rows.first);
  }

  Future<Map<int, WatchProgress>> getSeasonEpisodeProgress(
    int tmdbId,
    int seasonNumber,
  ) async {
    final db = await _appDb.database;
    final rows = await db.query(
      'watch_progress',
      where: 'tmdb_id = ? AND media_type = ? AND season_number = ?',
      whereArgs: [tmdbId, MediaType.tv.apiSegment, seasonNumber],
    );
    final result = <int, WatchProgress>{};
    for (final row in rows) {
      final item = WatchProgress.fromMap(row);
      final ep = item.episodeNumber;
      if (ep != null) {
        result[ep] = item;
      }
    }
    return result;
  }

  Future<List<WatchProgress>> getContinueWatching({int limit = 20}) async {
    final db = await _appDb.database;
    final rows = await db.query(
      'watch_progress',
      where: 'is_completed = 0 AND position_seconds > 0',
      orderBy: 'updated_at DESC',
      limit: limit,
    );
    return rows.map(WatchProgress.fromMap).toList(growable: false);
  }

  Future<void> clearWatchHistory() async {
    final db = await _appDb.database;
    await db.delete('watch_progress');
  }
}

final libraryRepositoryProvider = Provider<LibraryRepository>((ref) {
  return LibraryRepository(ref.watch(appDatabaseProvider));
});
