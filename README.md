# Racz TV

An Android TV streaming interface built with Flutter, using the **TMDB API** for catalog metadata, **SQLite** for local Watchlist and Continue Watching progress, and **`flutter_inappwebview`** with a native Android request guard and D-pad remote control layer for playback.

## Features

- **Editorial Cinema Android TV UI**: Matte dark palette (`#0B0B0C` / `#141416`), `Fraunces` display titles and `Plus Jakarta Sans` metadata, overscan-safe layout (`~5%` horizontal / `~4%` vertical), high-contrast `#F4F1EA` / `#E5A93B` D-pad focus states, and a collapsible left navigation rail.
- **TMDB Catalog & Discovery**:
  - Home hero spotlight, **Continue Watching** swimlane, and curated movie/series rows (`en-US`, `include_adult=false`).
  - Dedicated **Movies** and **TV Shows** tabs with genre filtering.
  - **Detail Screen** with cast, recommendations, season selector, and episode list.
  - DNS-over-HTTPS fallback (`TmdbDnsResolver`) in [tmdb_dio_client.dart](lib/core/network/tmdb_dio_client.dart) for environments with unreliable system DNS.
- **TV-Native D-Pad Search & Settings Input**:
  - Built-in inline D-pad QWERTY keyboard ([tv_keyboard.dart](lib/core/tv/tv_keyboard.dart)) supporting Shift, numbers/symbols, live search results, and USB/Bluetooth hardware keyboards without relying on flaky Android TV soft IME routing.
- **Local Library & Continue Watching**:
  - SQLite persistence via `sqflite` ([app_database.dart](lib/core/storage/app_database.dart), [library_repository.dart](lib/features/library/data/library_repository.dart)).
  - Throttled playback progress sync (`~8s` intervals), immediate flush on pause/exit, and automatic completion at `>= 90%` or `ended`.
- **Hardened WebView Playback**:
  - Native Kotlin `WebViewClient` subresource filtering ([RaczNativeWebViewGuard.kt](android/app/src/main/kotlin/com/racz/tv/racz_tv/RaczNativeWebViewGuard.kt)) on Android's IO thread to avoid Dart round-trips during segment streaming.
  - Blocks popups (`onCreateWindow -> false`), file downloads (`onDownloadStarting`), non-HTTP schemes, external main-frame redirects, `/scripts/vidy.js`, third-party scripts/iframes, and injected overlays (`MutationObserver`).
  - D-pad JavaScript controller ([vidy_js_controls.dart](lib/features/player/data/vidy_js_controls.dart)) with debounced `±10s` seeking, menu/submenu navigation (`Quality`, `Audio & Subtitles`, `Episodes`), `Fit / Fill` aspect toggle, and auto-hide HUD.

## Requirements

- **Flutter SDK**: Dart `^3.12.2`
- **Android**: `minSdk 24` (Android 7.0+) with Android TV Leanback launcher support (`android.software.leanback`, `LEANBACK_LAUNCHER`, TV banner `@drawable/tv_banner`)
- **TMDB Credentials**: A TMDB v3 API Key or v4 Read Access Token (auto-detected by `AppConfig`)

## Getting Started

### 1. Install dependencies

```powershell
flutter pub get
```

### 2. Configure TMDB API key

Pass your TMDB v3 key or v4 Bearer token at build time via `--dart-define`:

```powershell
flutter run -d <device-id> --dart-define=TMDB_API_KEY="YOUR_TMDB_KEY_OR_TOKEN"
```

You can also set, change, or clear a local override key anytime inside **Settings -> TMDB API Credential** in the app (persisted via `SharedPreferences`).

### 3. Build & Install Release APK on Android TV

```powershell
flutter build apk --release --dart-define=TMDB_API_KEY="YOUR_TMDB_KEY_OR_TOKEN"
adb connect <tv-ip>:5555
adb -s <tv-ip>:5555 install -r build/app/outputs/flutter-apk/app-release.apk
```

## Player Remote Controls

- **Playback mode (default)**:
  - **Left / Right**: Debounced `±10s` seek
  - **OK / Play-Pause**: Toggle play/pause
  - **Up / Down**: Wake player controls and enter **Menu mode**
  - **Menu / Info / Long-press OK**: Toggle native top bar (`Close ×`, `Fit / Fill`, `Reload`, `Save & Exit`)
  - **Back**: Save progress and exit player
- **Menu mode**:
  - **D-pad Arrows**: Move `#E5A93B` highlight across player buttons, seek bar, Quality, Audio & Subtitles, and Episodes drawer
  - **OK**: Activate focused control or scrub play/pause on the seek bar
  - **Back**: Dismiss open submenu/drawer one level at a time, then return to Playback mode

## Project Structure

```text
android/app/src/main/kotlin/com/racz/tv/racz_tv/
  MainActivity.kt                 # Native guard MethodChannel bridge
  RaczNativeWebViewGuard.kt       # Native IO-thread WebViewClient resource filter
lib/
  main.dart                       # App entrypoint & ProviderScope setup
  app/
    router.dart                   # GoRouter routes & TV shell focus management
    theme/                        # Editorial Cinema theme & overscan helpers
  core/
    config/                       # AppConfig (--dart-define + override precedence)
    network/                      # Dio TMDB client, DoH DNS resolver, image URLs
    storage/                      # SQLite schema & SharedPreferences wrapper
    tv/                           # TvFocusable, TvNavRail, TvKeyboardPanel, horizontal list
  features/
    catalog/                      # Home, Browse (Movies/TV), Detail screens & TMDB repo
    library/                      # Watchlist screen & Watchlist/Progress models/repo
    player/                       # PlayerScreen, controller, JS controls, guards & URL builder
    search/                       # Search screen & debounced TMDB search provider
    settings/                     # TMDB override, clear storage/cache & app version
```
