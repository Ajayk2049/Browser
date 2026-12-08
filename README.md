<div align="center">
  <img src="assets/images/dab_icon.png" width="160" alt="Dab Browser app icon">

  <h1>Dab Browser</h1>

  <p><strong>Browse fast. Block the noise. Download everything.</strong></p>

  <p>
    A GeckoView-powered Android browser with a <strong>multi-threaded download manager</strong>,
    built-in YouTube downloader, any-site media grabber, BitTorrent client and one-tap
    <strong>uBlock Origin</strong> ad blocking — all wrapped in a Flutter UI built on Material 3, with Expressive-inspired shapes and motion.
  </p>

  <p>
    <img alt="Flutter" src="https://img.shields.io/badge/Flutter-3.41-02569B?style=for-the-badge&logo=flutter&logoColor=white" />
    <img alt="Dart" src="https://img.shields.io/badge/Dart-3.12+-0175C2?style=for-the-badge&logo=dart&logoColor=white" />
    <img alt="GeckoView" src="https://img.shields.io/badge/GeckoView-144-FF7139?style=for-the-badge&logo=firefox&logoColor=white" />
    <img alt="Kotlin" src="https://img.shields.io/badge/Kotlin-Native-7F52FF?style=for-the-badge&logo=kotlin&logoColor=white" />
    <img alt="Android" src="https://img.shields.io/badge/Android-7.0%2B-3DDC84?style=for-the-badge&logo=android&logoColor=white" />
    <img alt="Material 3" src="https://img.shields.io/badge/Material%203-Expressive--inspired-6750A4?style=for-the-badge&logo=materialdesign&logoColor=white" />
  </p>
</div>

---

## 🧭 At a Glance

| Highlight | Detail |
|---|---|
| 🌐 **Browser engine** | Mozilla GeckoView `144.0.20251027123126` with standard WebExtension support |
| 🎨 **Interface** | Flutter + Material 3 with an Expressive-inspired design layer, light/dark/system themes, Phosphor icons |
| ⬇️ **Download engine** | Native Kotlin, 1–16 parallel HTTP range connections per file |
| 🚦 **Concurrency** | 1–10 downloads at once, or Unlimited |
| 🎬 **Media protocols** | HTTP(S), HLS, DASH, YouTube adaptive streams, BitTorrent |
| 🛡️ **Privacy** | uBlock Origin opt-in, private tabs, Android Autofill, DNS-over-HTTPS downloads |
| 📱 **Platform** | Android 7.0+ (API 24+) · package `com.dab.browser` |
| 🧰 **Build** | Gradle Kotlin DSL · JVM 17 · R8 minify + resource shrinking |

---

## ✨ Feature Tour

### 🌐 Browser, Tabs & Navigation

Dab is a real GeckoView browser, not a WebView skin.

| | Feature | What it does |
|---|---|---|
| 🦊 | **GeckoView 144** | Mozilla's full browser engine brings desktop-grade rendering, modern web standards and standard WebExtensions to Android. |
| 🗂️ | **Tab management** | Separate normal and private tab pools, a live tab-count chip, a segmented tab sheet and normal-tab session restore after restart. |
| 🕶️ | **Private browsing** | Isolated private tabs, private home screen, private-tab notification, close-all-private action, no history entries and no Autofill credential-save prompts. |
| 🔎 | **Smart omnibox** | URL/query detection, instant local matches from bookmarks and history, live remote suggestions, and a suggestion toggle. |
| 🔀 | **Search engines** | Google, DuckDuckGo, Bing, Brave Search, Startpage and a custom engine URL. |
| 🖥️ | **Per-tab desktop mode** | Request desktop sites for one tab without changing the others; the menu switches between Desktop mode and Mobile mode. |
| 🔍 | **Find in page** | Debounced search with match counter and previous/next controls. |
| 👆 | **Long-press context menu** | Open link in new/private tab, copy link or link text, download link, share link, save media, copy media address and share media. |
| 📤 | **System share** | Share the current URL through the Android share sheet. |
| 🔄 | **Pull-to-refresh** | Native AndroidX swipe refresh, gated to the scroll container actually under the finger so nested comment/media scrollers keep their gestures; disabled during pinch-to-zoom. |
| ⛶ | **Fullscreen done right** | HTML5 video fullscreen auto-locks orientation from the media's aspect ratio; the browser menu also offers app-level immersive fullscreen. |
| 🔐 | **Autofill** | Native Android Autofill / password-manager integration, with credential commits suppressed inside private tabs. |
| 🛡️ | **Page security panel** | HTTPS status and per-site permission preferences. |
| 🏠 | **Home that feels yours** | “Explore & Discover” start page with quick links, bookmark cards, custom homepage URL, startup behaviour and new-tab behaviour. |

---

### ⬇️ Multi-Threaded Download Manager

The heart of Dab. Downloads are handled by a native Kotlin engine — not a Dart loop — with a foreground service, SQLite checkpoints and real segmented transfers.

| | Capability | Details |
|---|---|---|
| 🧵 | **Parallel segments** | Split one file across **1–16 bounded HTTP range connections**. Quick presets: 1, 2, 4, 6, 8, 10, 12, 16. |
| 🚦 | **Concurrent downloads** | Run **1–10 downloads simultaneously**, or move the slider to **Unlimited**. |
| 🎚️ | **Speed limits** | Global and per-task download caps; per-task torrent upload caps. Presets from 256 KB/s to 10 MB/s plus fine-grained slider values. |
| ⏯️ | **Queue & control** | Start now or queue, pause/resume individual tasks, pause/resume all, cancel, and delete the record or the file too. |
| 💾 | **True resume** | Segment offsets, downloaded byte counts and task metadata are persisted in SQLite (`downloads.db`, schema v8). Killing the app doesn't restart a download from zero. |
| 🛟 | **Range fallback** | If a server ignores or rejects `Range`, the engine automatically resets and continues as a single sequential stream instead of failing. |
| 🔗 | **Link healing** | Expired YouTube stream links are refreshed in the background and the download resumes from the same offset. |
| 📡 | **Smart probing** | Resolves the final URL, MIME type, filename, size and range support before starting; mirrors the same result into the task card. |
| 📋 | **Many ways to add** | Manual URL, clipboard shortcut, long-press link, browser download prompt, media grabber, magnet link or `.torrent` file. |
| 🧾 | **Download dossier** | Start sheet with file identity, exact bytes, resume support, free-space headroom, save-as with extension badge, source link, referer and advanced request details, plus Queue / Start actions. |
| 🪟 | **Download dashboard** | Monochrome task cards, segmented progress bars, speed/ETA/average speed, filters (All, Completed, Pending, Media, Documents, Archives), storage meter and file-type icons. |
| 🔔 | **Native notifications** | Foreground-service progress notification with wake-lock protection and per-task updates. |
| 🧩 | **Blob & MEGA streams** | Streams `blob:`, `data:` and MEGA service-worker responses directly from GeckoView into the Downloads folder. |
| 🧲 | **Torrent engine** | Magnet links and `.torrent` files through **libtorrent4j**, with download/upload limits, peer stats and a dedicated torrent details screen. |
| 🎞️ | **HLS & DASH** | Native playlist parser, multi-worker segment fetching, AES-128 HLS decryption, TS/fMP4 remuxing and A/V merging. |

> Downloads are sorted into category subfolders under **`Download/Dab Browser/`** (`Videos`, `Audio`, `Documents`, `Images`, `Torrents`, `Others`) on your device.

---

### ▶️ YouTube Downloads

No `yt-dlp`, no external binary — just a native, multi-stage pipeline.

| Stage | What happens |
|---|---|
| 1️⃣ **Resolve** | InnerTube clients and `youtube_explode_dart` run in background isolates. A native Kotlin BotGuard **PoToken** is minted and cached. |
| 2️⃣ **Sign** | A dedicated **n-challenge solver** runs the player JS + EJS modules inside an isolated offscreen WebView with networking and JS bridges blocked. Only the `n` value is rewritten; every other signed query parameter is preserved. |
| 3️⃣ **Fetch** | YouTube video is sliced into **8 MiB bounded ranges**; audio uses **1 MiB** slices. This sidesteps googlevideo pacing and raises real-world throughput. |
| 4️⃣ **Heal** | Adaptive URLs expire quickly. Dab detects `LINK_EXPIRED`, fetches fresh signed URLs, and resumes up to **24 refreshes** automatically. |
| 5️⃣ **Mux** | Video and audio are downloaded separately, then merged on-device with **MediaExtractor + MediaMuxer** into a playable MP4 — no FFmpeg dependency. |

Supports H.264 video up to **1080p60** (where offered) with m4a audio, direct `googlevideo.com` starts, and fresh-link recovery even after an app restart.

---

### 🎬 Any-Site Media Grabber

The bundled **Media Sniffer 2.6** extension watches real page traffic and surfaces downloadable media without leaving the current page.

- 📡 Captures direct video/audio files and **HLS / DASH** manifests across `<all_urls>`.
- 🧠 Filters out JSON, text, subtitles, images, scripts and other non-media noise.
- 🎚️ Expands HLS master playlists into individual quality variants.
- 🍪 Forwards the page's cookies and request headers so protected streams can download.
- 🔐 Decrypts **AES-128 HLS** segments and remuxes TS/fMP4 output to MP4.
- 🖼️ Isolates hover-preview trailers and thumbnail clips so they don't pollute the grabber list.
- 🕒 Uses a per-video stream cache to avoid repeated extraction work.
- 🟣 Shows a floating **“Finding streams…” / media count** pill on pages with playable media.
- 📥 Sends the selected quality straight into the download dossier with the correct referer, audio URL and byte size.

---

### 🧲 Torrent Client

- 🧲 Magnet links, `.torrent` files, and dedicated `TorrentHandlerActivity` handoff through **libtorrent4j 2.1.0-39**.
- ☑️ Selective file picking inside multi-file torrents and multi-file **FileProvider** sharing (`DownloadShareHelper`) once completed.
- 📥 Native download/upload speed limits, separate torrent confirmation toggle, pause, resume, cancel and file deletion.
- 🛑 Seeding stops automatically on completion, and the shared libtorrent session shuts down when the last torrent ends.
- 📊 Dedicated torrent details screen with info hash, trackers, peers, seeds, leechers, upload speed and transfer statistics.
- 🗂️ Integrates with the same download manager, task list, notifications and storage card.

---

### 🛡️ Privacy & Ad Blocking

| | Feature | Details |
|---|---|---|
| 🚫 | **uBlock Origin** | One-tap install during onboarding from the official AMO package. Enable, disable or remove it later in **Settings → Extensions**. |
| 🔧 | **Google Search Fixer** | Bundled extension that fixes the Google Search experience inside GeckoView. |
| 🧩 | **Extension marketplace** | Install and manage uBlock Origin, Privacy Badger, Dark Reader, and YouTube High Definition from a curated AMO list. |
| 🕶️ | **Private tabs** | Private history is not recorded, private Autofill saves are blocked, and all private tabs can be closed at once. |
| 🧹 | **Clear browsing data** | Erase history, cookies, DOM storage, network cache and image cache, with selectable time ranges. |
| 🌐 | **DNS-over-HTTPS** | The native downloader tries system DNS first, then falls back to Cloudflare DoH and Google DoH, caching successful and failed answers. |
| ☁️ | **Limited backups** | Android Auto Backup is restricted to bookmarks, quick links and preferences. History, tab sessions, site permissions, the download database and the Gecko profile are excluded. |
| 🔒 | **No root required** | GeckoView WebExtensions run inside the browser runtime, not through a rooted WebView hack. |

---

### 🗂️ Library & Personalization

- ⭐ **Bookmark folders** with create, rename and delete.
- 🔎 **Bookmark search**, multi-select mode, select all/deselect all, bulk move and bulk delete.
- 🕘 **History** grouped into time sections, searchable, individually removable, clear-all and capped at **500** entries for fast startup.
- ⚡ **Quick links** on the home page with add and long-press remove.
- 🏠 **Homepage controls**: open on startup, open custom homepage on new tabs, custom URL, top-sites grid and bookmark section toggles.
- 🎨 **Appearance**: light, dark or follow-system theme; text-size preference screen with live preview.
- 🔍 **Search settings**: default engine, custom engine, search suggestions and safe-search preferences.

---

### 🎨 New UI & Design System

Dab uses **Material 3** as its base and layers an **Expressive-inspired** design system on top: custom shapes, spring motion, hand-tuned surfaces, and a shared spacing/radius token scale.

| Screen | What's new |
|---|---|
| 🚀 **Onboarding** | Four steps: welcome, ad-block opt-in, search-engine choice, setup summary — with skip/back controls and a clean monochrome layout. |
| 🏠 **Home** | “Explore & Discover” hero, squircle quick-link grid, bookmark cards, private home variant. |
| 🧭 **Browser chrome** | Six-action bottom bar (Share, Home, Downloads, Tabs, New Tab, Menu), pill omnibox, animated spring menu, tab-count chip. |
| 📑 **Tabs** | Segmented normal/private tab sheet with favicons, close actions, new-tab controls. |
| ⬇️ **Download manager** | Bold black-and-white task cards, segmented chunk visualisation, filter chips, storage headroom card, speed-dial FAB. |
| 🧾 **Download start** | Mobile “dossier” bottom sheet with manifest strip, free-space meter, extension badge, collapsible advanced headers and a submit lock. |
| 🍞 **Toast** | Inverse-theme download-started toast with a two-line filename clamp and a pill “View” action. |
| ⚙️ **Settings** | Sectioned card layout for browsing, appearance, extensions/data and about — with circular back buttons and consistent typography. |
| 🎛️ **Performance sheets** | Matching compact sheets for download parts, concurrency and speed limits. |
| 📚 **Library** | Bookmark folder cards and grouped history rows with search pills and multi-select chrome. |
| 🔐 **Page tools** | Find-in-page bar, page security sheet, long-press context sheet and media grabber sheet. |
| ✨ **Motion** | Tokenised spring physics, predictive-back transitions, animated FAB expansion and expressive sheet transitions. |
| 🖼️ **Icons** | Phosphor icon set throughout, plus type-specific file icons (YouTube, video, PDF, image, ZIP, RAR, archive, disc, music and torrent). |

**File-type icon language:** ▶️ YouTube · 🎬 Video · 🎵 Audio · 🖼️ Image · 📄 PDF · 📝 Document · 📦 ZIP · 🗜️ RAR · 🗄️ Archive · 💿 Disc image · 🧲 Torrent

---

## 🧱 Tech Stack

| | Layer | Technology | Role |
|---|---|---|---|
| 🎨 | **UI framework** | Flutter 3.41 (stable channel) | Cross-platform app shell, rendering and widget system |
| 🎯 | **Language** | Dart `^3.12.0` | Type-safe, null-safe application logic |
| 🦊 | **Browser engine** | Mozilla **GeckoView 144** | Full mobile Firefox engine embedded as a native Android platform view |
| ⚙️ | **Native core** | Kotlin + JVM 17 | GeckoView integration, download engine, torrenting, media pipelines |
| 🧠 | **State management** | `flutter_riverpod` | Reactive state and provider composition |
| 🧭 | **Navigation** | `go_router` | Declarative routes and Android predictive back |
| 🌐 | **HTTP client** | `dio` (Dart) + OkHttp 4.12 (native) | API calls plus native probing and download workers |
| ☁️ | **DNS** | OkHttp DNS-over-HTTPS | Cloudflare/Google DoH with system fallback and caching |
| ⬇️ | **Download engine** | Custom Kotlin segmentation | Bounded range workers, SQLite resume, speed throttling, queueing |
| 🧲 | **Torrent** | `libtorrent4j` `2.1.0-39` | Magnet/BitTorrent downloads across ARM and ARM64 |
| 🎞️ | **Media pipeline** | Android `MediaExtractor` + `MediaMuxer` | Hardware A/V merge and TS/fMP4 remux without FFmpeg |
| ▶️ | **YouTube** | `youtube_explode_dart` + InnerTube + PoToken | Stream resolution, signature handling, adaptive downloads |
| 🧩 | **Extensions** | GeckoView `WebExtensionController` | Bundled Media Sniffer & Google Search Fixer, AMO installs |
| 💾 | **Persistence** | SQLite + JSON files | Download tasks/segments, bookmarks, history, settings, tabs |
| 📱 | **Android platform** | Foreground Service, SwipeRefreshLayout | Background downloads, pull-to-refresh |
| 🎛️ | **Design** | Material 3 + Expressive-inspired tokens | Custom shapes, radii, spring motion and screen-level styling |
| ✨ | **Icons** | `phosphoricons_flutter` | Consistent icon language across the entire app |
| 🗂️ | **Storage** | `path_provider` | App documents, internal persistence and external backup files |
| 🧪 | **Tooling** | `flutter_lints`, Gradle Kotlin DSL, R8 | Linting, native builds and release shrinking |

### 📦 Key Dependencies

```yaml
flutter_riverpod: ^2.6.1
go_router: ^14.8.1
dio: ^5.8.0+1
path_provider: ^2.1.5
phosphoricons_flutter: ^1.1.1
youtube_explode_dart: ^3.1.0
```

Native side:

```kotlin
geckoview:144.0.20251027123126
androidx.swiperefreshlayout:1.1.0
okhttp:4.12.0
okhttp-dnsoverhttps:4.12.0
libtorrent4j:2.1.0-39
```

---

## 🏗️ Architecture

Dab combines a Flutter UI layer with a native Kotlin Android core. UI state lives in Riverpod; operations cross a small platform-channel bridge into native engines.

```mermaid
flowchart LR
  subgraph Flutter["Flutter / Dart"]
    UI["Material 3 UI · custom design tokens"]
    RV["Riverpod state"]
    GR["GoRouter"]
    DS["DownloadService"]
    YT["YouTube + n-challenge resolver"]
    MS["MediaSnifferService"]
  end

  subgraph Bridge["Platform Channels"]
    MC["MethodChannel · com.dab/downloader"]
    EC["EventChannel · downloads/updates"]
  end

  subgraph Native["Android / Kotlin"]
    GV["GeckoView 144"]
    WE["WebExtension bridge"]
    DE["Segmented DownloadEngine"]
    PL["HLS / DASH PlaylistDownloadHelper"]
    MX["MediaExtractor + MediaMuxer"]
    TR["libtorrent4j TorrentEngine"]
    DB[("SQLite downloads.db")]
    FS["Foreground DownloadService"]
  end

  UI --> RV
  UI --> GR
  DS --> MC
  YT --> MC
  UI --> MC
  GV --> WE
  WE --> MS
  MS --> UI
  MC --> DE
  MC --> PL
  MC --> TR
  DE --> DB
  DE --> FS
  DE --> MX
  PL --> MX
  DE --> EC
  EC --> DS
```

### Download Pipeline

```mermaid
flowchart TD
    A["URL · clipboard · link · media grabber"] --> B{"Probe<br/>size · MIME · ranges"}
    B -->|Ranges supported| C["Split into 1–16 bounded segments"]
    B -->|No ranges| D["Single sequential stream"]
    C --> E["Parallel HTTP workers"]
    D --> E
    E --> F[".part files + SQLite checkpoints"]
    F --> G{"Media type?"}
    G -->|HLS / DASH| H["Playlist engine<br/>AES-128 + remux"]
    G -->|YouTube| I["Video track + audio track"]
    I --> J["MediaMuxer A/V merge"]
    H --> K["Final file"]
    J --> K
    K --> L["Download/Dab Browser"]
```

---

## ⚡ Performance Notes

- 🪶 **Active-tab rendering** — only the visible GeckoView session is attached; background tabs are paused to reduce memory and GPU pressure.
- 🧵 **Background isolates** — YouTube manifest parsing and JSON encoding run off the UI isolate.
- 💾 **Debounced persistence** — history writes are batched; history is capped at 500 entries with O(1) URL lookup.
- 🖼️ **Image-cache cap** — Flutter's image cache is limited to 10 MB.
- 🗃️ **Native SQLite snapshots** — download segments are checkpointed periodically so resume survives process death.
- ⚡ **Native SurfaceView** — GeckoView renders through the default native surface backend, avoiding per-frame texture allocation.
- 🔋 **Foreground-service downloads** — wake locks are scoped to active transfers and released when the queue is idle.
- 📦 **Release trimming** — R8 minification and resource shrinking are enabled for release builds.
- 🧹 **Request filtering** — the media sniffer observes main-frame/sub-frame, media, XHR and other traffic instead of every asset.

---

## 📂 Project Structure

```text
Dab-Browser/
├── android/
│   └── app/src/main/
│       ├── assets/extensions/
│       │   ├── google_search_fixer/        # Bundled Google Search Fixer
│       │   └── media_sniffer/              # Media Sniffer 2.6 + fullscreen/bg helpers
│       └── kotlin/com/dab/browser/
│           ├── MainActivity.kt             # Flutter bridge, channels & intent routing
│           ├── GeckoRuntimeProvider.kt     # Shared GeckoRuntime initialization
│           ├── GeckoPlatformView.kt        # GeckoView platform view + delegates
│           ├── BrowserMediaCoordinator.kt  # Background MediaSession & tab lifecycle
│           ├── BrowserMediaService.kt      # Media playback foreground service
│           ├── ExtensionManager.kt         # WebExtension install/update bridge
│           ├── ExternalAppLinkHandler.kt   # Non-browser App Link handoff
│           ├── DownloadEngine.kt           # Segmented HTTP download engine
│           ├── DownloadService.kt          # Foreground service + queue + notifications
│           ├── DownloadDatabase.kt         # SQLite tasks/segments (schema v8)
│           ├── DownloadHttpHelper.kt       # Probing, range validation, speed throttling
│           ├── DownloadShareHelper.kt      # FileProvider single/multi-file sharing
│           ├── PlaylistParser.kt           # HLS / DASH manifest parsing
│           ├── PlaylistDownloadHelper.kt   # Segment workers + AES-128 HLS
│           ├── MediaMuxerHelper.kt         # Hardware A/V mux and remux
│           ├── TorrentEngine.kt            # libtorrent4j magnet/torrent engine
│           ├── TorrentHandlerActivity.kt   # Dedicated magnet/.torrent entry activity
│           ├── TorrentMetadataHelper.kt    # Torrent/magnet file list inspection
│           ├── NChallengeSolver.kt         # Isolated YouTube n-challenge WebView
│           ├── PoTokenProvider.kt          # Native BotGuard PoToken minting
│           ├── AppUpdateInstaller.kt       # SHA-256 verification & APK installer
│           └── WebResponseDownloader.kt    # blob:/data:/MEGA stream downloads
│
├── lib/
│   ├── app.dart                            # MaterialApp.router + theming
│   ├── main.dart                           # ProviderScope + post-first-frame hydration
│   ├── config/                             # Dio client, app config, GoRouter
│   ├── features/
│   │   ├── browser/                        # Modular browser screen mixins, tabs, omnibox,
│   │   │                                   # bookmarks, history, media sniffer, YouTube resolver
│   │   ├── downloads/                      # Manager, dossier, task cards, category folders,
│   │   │                                   # torrent file picker, share modal, details, sheets
│   │   ├── onboarding/                     # Four-step first-run flow
│   │   └── settings/                       # Theme, homepage, search, extensions, downloads,
│   │                                       # clear-data, and GitHub Releases in-app updater
│   ├── theme/                              # AppTheme, shapes and design tokens
│   └── shared/                             # Shared models, utilities and widgets
│
├── assets/images/                          # App icon + splash mark
├── test/                                   # Widget and unit tests
├── UI mockup/                              # Figma source + app icon exports
├── analysis_options.yaml
└── pubspec.yaml
```

---

## 🚀 Getting Started

### 1. Prerequisites

| Requirement | Version |
|---|---|
| 🐦 **Flutter** | 3.41+ (Dart 3.12+) |
| 🤖 **Android SDK** | Android 7.0 (API 24) or newer |
| ☕ **JDK** | 17+ |
| 🔌 **Device / emulator** | Android device or emulator with hardware acceleration |

### 2. Clone the repository

```bash
git clone https://github.com/Ajayk2049/Dab-Browser.git
cd Dab-Browser
```

### 3. Install dependencies

```bash
flutter pub get
```

### 4. Run

```bash
flutter run
```

### 5. Build a release APK

```bash
flutter build apk --release --split-per-abi
```

The APKs are written under `build/app/outputs/flutter-apk/`. Release builds use R8 minification and resource shrinking, and are compiled without verbose network/probe logging.

> **Signing note:** add `android/key.properties` (see `android/key.properties.example`) or set the `DAB_KEYSTORE_*` environment variables before building. Without a keystore, release builds fall back to debug signing.

### 6. Publish an update manually

There is no CI release worker: builds are signed and uploaded by hand, and the in-app updater reads the **latest GitHub Release**.

1. Bump `version:` in `pubspec.yaml` (for example `1.0.1+2`). The number before `+` must match the release tag.
2. Build with `--split-per-abi` (recommended) or build a universal APK.
3. Create a GitHub Release with a tag such as `v1.0.1` and upload the APK files from `build/app/outputs/flutter-apk/`.
4. Publish the release. **Settings → About → Dab Browser** will then offer the update and install the ABI-matched APK.

> The updater compares the release tag against the installed version and prefers the APK matching the device ABI (falling back to a universal APK). Keep the tag and `pubspec.yaml` version in sync so the update is offered exactly once.

### 7. Verify the project

```bash
flutter analyze
flutter test
```

Native compile check:

```bash
# macOS / Linux
./android/gradlew -p android :app:compileDebugKotlin

# Windows
.\android\gradlew.bat -p android :app:compileDebugKotlin
```

---

## 🔐 Android Permissions

| Permission | Why Dab needs it |
|---|---|
| 🌐 `INTERNET` | Browser rendering and all downloads |
| 🔓 `WAKE_LOCK` | Keep active downloads running while the screen sleeps |
| 🛰️ `FOREGROUND_SERVICE` + `FOREGROUND_SERVICE_DATA_SYNC` | Long-running download notification and transfer service |
| 🔔 `POST_NOTIFICATIONS` | Download progress and private-tab notifications |
| 📁 `READ_EXTERNAL_STORAGE` / `WRITE_EXTERNAL_STORAGE` | Saving files to the public **Download/Dab Browser** folder on older Android versions |

---

## ⚠️ Known Limitations

- 📱 **Android only** — GeckoView is an Android browser engine.
- 🔒 **DRM-protected streams are not supported** — Widevine/PlayReady HLS and DASH content cannot be decrypted by the playlist engine.
- 🎯 **Range support varies** — some servers reject multi-part range requests; Dab automatically falls back to a single sequential stream.
- ▶️ **YouTube extraction is best-effort** — Google occasionally changes InnerTube clients, signatures or player JavaScript. The app includes PoToken, n-challenge solving and link refresh, but future changes may require updates.
- 🛡️ **Ad blocking is opt-in** — enable uBlock Origin during onboarding or from **Settings → Extensions**.
- 🧩 **Extension compatibility** — not every Firefox add-on is compatible with GeckoView's embedded WebExtension runtime.

---

## 🤝 Contributing

Contributions, bug reports and feature ideas are welcome.

1. Fork the repository and create a feature branch.
2. Follow the established design system: token-based spacing, Phosphor icons, Material 3 surfaces and Expressive-inspired shapes and spring motion.
3. Run `flutter analyze` and `flutter test` before opening a pull request.
4. Keep native engine changes covered by a compile check.
5. Open a PR with a clear description of the behavior change.

If you're reporting a download or site issue, include the URL type, Android version, and whether range requests were supported — it makes native debugging much faster.

---

## 🙌 Credits

- 🦊 [Mozilla GeckoView](https://mozilla.github.io/geckoview/) — the browser engine.
- 💙 [Flutter](https://flutter.dev) and [Dart](https://dart.dev) — the app framework and language.
- 🧠 [Riverpod](https://riverpod.dev) — state management.
- 🧲 [libtorrent4j](https://github.com/arvidn/libtorrent) — BitTorrent engine.
- ▶️ [youtube_explode_dart](https://pub.dev/packages/youtube_explode_dart) — YouTube manifest parsing.
- 🛡️ [uBlock Origin](https://github.com/gorhill/uBlock) and the AMO extension authors.
- ✨ [Phosphor Icons](https://phosphoricons.com) — the icon system.
- 👨‍💻 Built and maintained by [Ajay](https://github.com/Ajayk2049).

---

## 📜 License

Released under the [MIT License](https://opensource.org/license/mit).

Project branding and proprietary GeckoView integration components remain the property of their respective owners.
