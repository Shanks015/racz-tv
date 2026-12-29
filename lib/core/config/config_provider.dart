import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../storage/preferences_service.dart';
import 'app_config.dart';

const String _envTmdbApiKey = String.fromEnvironment('TMDB_API_KEY');

/// Overridden in `main.dart` after `SharedPreferences.getInstance()`.
final sharedPreferencesProvider = Provider<SharedPreferences>((ref) {
  throw UnimplementedError('sharedPreferencesProvider must be overridden');
});

final preferencesServiceProvider = Provider<PreferencesService>((ref) {
  return PreferencesService(ref.watch(sharedPreferencesProvider));
});

class AppConfigNotifier extends Notifier<AppConfig> {
  @override
  AppConfig build() {
    final prefs = ref.watch(preferencesServiceProvider);
    return AppConfig(
      buildTimeTmdbKey: _envTmdbApiKey,
      overrideTmdbKey: prefs.getTmdbKeyOverride(),
    );
  }

  Future<void> setTmdbKeyOverride(String? key) async {
    final prefs = ref.read(preferencesServiceProvider);
    await prefs.setTmdbKeyOverride(key);
    final sanitized = (key?.trim() ?? '').isEmpty ? null : key!.trim();
    state = state.copyWith(overrideTmdbKey: () => sanitized);
  }

  Future<void> clearTmdbKeyOverride() async {
    await setTmdbKeyOverride(null);
  }
}

final appConfigProvider = NotifierProvider<AppConfigNotifier, AppConfig>(
  AppConfigNotifier.new,
);
