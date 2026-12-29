import 'package:shared_preferences/shared_preferences.dart';

/// Persists lightweight user settings such as runtime TMDB key overrides.
class PreferencesService {
  PreferencesService(this._prefs);

  final SharedPreferences _prefs;

  static const String _kTmdbKeyOverride = 'tmdb_key_override';

  String? getTmdbKeyOverride() {
    final value = _prefs.getString(_kTmdbKeyOverride)?.trim();
    if (value == null || value.isEmpty) return null;
    return value;
  }

  Future<void> setTmdbKeyOverride(String? key) async {
    final trimmed = key?.trim() ?? '';
    if (trimmed.isEmpty) {
      await _prefs.remove(_kTmdbKeyOverride);
    } else {
      await _prefs.setString(_kTmdbKeyOverride, trimmed);
    }
  }
}
