import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

/// Manages the local SQLite database for Continue Watching and Watchlist data.
class AppDatabase {
  AppDatabase({this.customDbPath, this.factory});

  static const String dbName = 'racz_tv.db';
  static const int dbVersion = 1;

  final String? customDbPath;
  final DatabaseFactory? factory;

  Database? _db;

  Future<Database> get database async {
    final existing = _db;
    if (existing != null && existing.isOpen) return existing;

    final dbPath = customDbPath ??
        p.join((await getApplicationDocumentsDirectory()).path, dbName);
    final dbFactory = factory ?? databaseFactory;
    _db = await dbFactory.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: dbVersion,
        onCreate: _onCreate,
      ),
    );
    return _db!;
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE watch_progress (
        id TEXT PRIMARY KEY,
        tmdb_id INTEGER NOT NULL,
        media_type TEXT NOT NULL,
        title TEXT NOT NULL,
        poster_path TEXT,
        backdrop_path TEXT,
        season_number INTEGER,
        episode_number INTEGER,
        episode_name TEXT,
        position_seconds INTEGER NOT NULL DEFAULT 0,
        duration_seconds INTEGER NOT NULL DEFAULT 0,
        is_completed INTEGER NOT NULL DEFAULT 0,
        updated_at INTEGER NOT NULL
      )
    ''');

    await db.execute('''
      CREATE INDEX idx_watch_progress_active
        ON watch_progress (is_completed, updated_at DESC)
    ''');

    await db.execute('''
      CREATE TABLE watchlist (
        id TEXT PRIMARY KEY,
        tmdb_id INTEGER NOT NULL,
        media_type TEXT NOT NULL,
        title TEXT NOT NULL,
        poster_path TEXT,
        backdrop_path TEXT,
        vote_average REAL,
        release_year TEXT,
        added_at INTEGER NOT NULL
      )
    ''');
  }

  Future<void> close() async {
    final db = _db;
    _db = null;
    if (db != null && db.isOpen) {
      await db.close();
    }
  }
}

final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});
