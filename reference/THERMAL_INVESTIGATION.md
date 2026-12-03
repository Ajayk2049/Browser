# Thermal Investigation — 5.5 GB Torrent Download

**Date:** 2026-12-03  
**Heat event device:** a modern phone with vapour-chamber cooling (not available for ADB inspection)  
**Test device:** ASUS Zenfone Max Pro M1 (`X00TD`, Snapdragon 636), LineageOS/Android 17, no vapour chamber  
**Scenario:** 5.4 GB torrent downloaded through Dab Browser while other apps were in use; download completed successfully; phone felt hot shortly afterwards.

---

## Executive summary

The heat is **mostly explained by the workload itself** — 5.4 GB of sustained Wi-Fi traffic, flash writes, libtorrent peer traffic, and charging — but there are **two real app-side defects** that kept the phone busy after the download finished:

1. **The torrent was never stopped or removed when it completed.** `TorrentEngine` set `COMPLETED` and exited its progress loop, but left the torrent seeding indefinitely. The shared libtorrent session was also never stopped. So after the notification said "complete", the app could keep uploading, reading pieces from storage and running DHT/tracker/peer activity for as long as the process lived.
2. **The download notification/UI was refreshed every 500 ms** (about 7,200 updates per hour), adding avoidable SystemUI/binder/CPU churn over a long download.

There was also a **fake `TorrentSeedingWorker`** that pretended to seed with random numbers. It was not scheduled, but it was dead/misleading code.

**These issues have now been fixed** (see "Fixes applied") and validated on the ASUS test device with a legal 2.73 GB Sintel torrent. After completion the wakelock was released within a second, upload dropped to 0 B/s, the app returned to 0 % CPU, and no libtorrent threads/session remained.

The device-side evidence originally available showed **no active heat source** (battery 32 °C, CPU zones 34–42 °C, thermal status 0, torrent session idle, no app wakelock). The exact 5.4 GB task was on the other phone and could not be replayed; findings were based on source code and retained battery/thermal history.

---

## Device telemetry snapshot

Captured over ADB at investigation time:

| Signal | Value |
|---|---|
| Battery | 58 %, 32 °C, AC powered |
| Battery history max | 40 °C (recent days); 35–37 °C around the 3.16 GB download on 11-19 while charging |
| SoC thermal zones | CPU cores 34.7–42.4 °C, GPU 39.5 °C, battery 32 °C |
| Thermal status | 0 (none) |
| App processes | `com.dab.browser` + `:gpu`, `:tab38`, `:crashhelper` alive; 0.0 % CPU |
| App wakelock | None held |
| `DownloadService` | Bound, not foreground |
| WorkManager seeding jobs | None (fake worker removed) |
| Downloads DB | 0 tasks before and after the validation run |
| Large files in `Download/Dab Browser` | 3.16 GB `.mkv` from 11-19; the 2.73 GB test file was deleted afterwards |
| App state | Cached/frozen by Android after screen off |

These values are normal. They confirm the phone cooled down and that no torrent/session activity is running now; they do not capture the hot moment.

---

## Findings

### P0 — Completed torrents kept seeding, and the libtorrent session never stopped (fixed)

**Files:** `android/app/src/main/kotlin/com/dab/browser/TorrentEngine.kt`, `TorrentSessionManager.kt`, `DownloadService.kt`

`TorrentEngine`'s loop ended as soon as the torrent reported finished/seeding:

```kotlin
val isDone = status.isFinished || state == TorrentStatus.State.FINISHED ||
    state == TorrentStatus.State.SEEDING || (task.totalBytes > 0 && done >= task.totalBytes)
if (isDone) {
    completed = true
    ...
    task.status = DownloadStatus.COMPLETED
    task.speedBytesPerSec = 0L
    ...
}
```

Nothing called `th.pause()`, `th.saveResumeData()`, or `session.remove(th)` at that point. The handle stayed in `activeTorrentEngines`, and `TorrentSessionManager.session` kept running because `TorrentSessionManager.stop()` was never called anywhere in the project.

Consequences while the process is alive (screen on, app foreground/background, or before Android freezes it):

- libtorrent continued **seeding** the torrent, reading pieces from storage and uploading to peers.
- DHT, LSD, tracker announces and peer connections remained active.
- The torrent UI showed `COMPLETED` and stopped updating upload speed, so the user had **no indication that seeding was still happening**.
- If several torrents were downloaded over time, completed handles accumulated and all of them could seed.

Default limits are unlimited: `globalUploadLimitBytesPerSec = 0`, per-task `uploadLimitBytesPerSec = 0`, and `TorrentEngine` only applies a limit when it is greater than zero. The upload-limit controls exist, but the default is no cap.

**Assessment:** high confidence, primary app-side cause of post-download warmth. Even a modest upload rate keeps Wi-Fi, storage and CPU active; a popular 5.5 GB torrent can produce sustained reads/upload after completion.

**Fix applied:**
- On completion, `TorrentEngine` pauses and removes the handle, sets upload speed to 0, and clears the engine from `activeTorrentEngines`.
- `TorrentSessionManager` now reference-counts active engines (`acquire()` / `release()`) and stops the session when the last torrent ends.
- If seeding is ever wanted as a feature, it should be explicit opt-in with a capped upload rate and a time/ratio limit, plus a visible "Seeding" state.

### P0/P1 — `activeTorrentEngines` was only cleaned up on delete, never on completion (fixed)

**File:** `DownloadService.kt` (lines 24, 134–144, 281–286)

The engine map entry was removed in `deleteDownload()` but not when the task completed. `checkAutoStop()` released the foreground notification and wakelock because no task was `DOWNLOADING/CONNECTING`, but the map still held the engine + libtorrent handle. The service stopped being foreground while the torrent continued seeding.

**Fix applied:** completed/failed torrents are removed from `activeTorrentEngines`; session teardown is handled by the engine's `finally` block.

### P1 — Notification and progress churn at 2 Hz (fixed)

**Files:** `TorrentEngine.kt` (line 153), `DownloadService.kt` (lines 32–47, 306–314)

`TorrentEngine` polls every 500 ms and calls `onProgressUpdate`. `dispatchProgress` throttled at 250 ms and called `updateNotification`, which called `notificationManager.notify()` on every accepted update. That was 2 notification updates per second, or ~7,200 per hour, for the entire download.

This was not the main heat source, but on a Snapdragon 636 it is measurable SystemUI/binder/Flutter work across a long download. It also kept the Flutter progress listener busy while the app was in the background.

**Fix applied:** notifications are now throttled to 2 s (status changes still update immediately); the in-app UI keeps its 250 ms cadence.

### P1 — Fake `TorrentSeedingWorker` (removed)

**Files:** `TorrentSeedingWorker.kt`, `MainActivity.kt` (161–162), `lib/features/downloads/services/download_service.dart` (309–310)

The worker did not talk to libtorrent at all. It fabricated upload traffic:

```kotlin
val isPeerRequesting = (0..10).random() > 6
val uploadSpeed = if (isPeerRequesting) (50_000L..300_000L).random() else 0L
...
delay(1000)
```

It looped for 120 seconds, promoted/demoted a `dataSync` foreground service, and could retry on failure. It was **not scheduled**, so it was not the cause of the observed heat, but it was misleading (README mentioned scheduled background torrent work) and would have shown fake upload notifications if wired up.

**Fix applied:** the worker, its method-channel handlers, the Dart helpers and the now-unused WorkManager dependency were removed. No fake seeding remains.

### Medium — Post-download file verification / media scanning

- The app never calls `saveResumeData`. If the process is killed or restarted mid-torrent (app updates, low memory, user swipe-away), libtorrent has to re-verify existing pieces on the next start. Rechecking several GB is a storage/CPU-heavy operation and generates heat. The UI maps `CHECKING_FILES` to `CONNECTING`, so it looks like a slow connection rather than verification.
- A completed video in public `Download/` is scanned by Android MediaProvider, which may extract metadata/thumbnails. For a multi-GB video this is a short, system-side CPU/GPU burst after completion. This is outside the app's direct control, but explains warmth right after a large file lands.

**Fix:** save resume data periodically and on completion; show a "Verifying" state; optionally keep very large downloads in an app-specific folder until complete, then publish to Downloads.

### Expected / not a bug — sustained load and charging

A 5.4 GB torrent is inherently heavy: sustained Wi-Fi Rx/Tx, TLS/tracker traffic, dozens of peer connections, piece hashing and flash writes, plus the download service's partial wakelock and dataSync foreground service. On an 8-year-old Snapdragon 636 with no vapour chamber, that workload plus charging will heat the body even with perfect software. Battery history shows the device often sits at 35–40 °C while charging/using; the SoC and body can be noticeably hotter than the battery sensor.

The modern phone that actually ran the 5.4 GB download has better cooling, but the sustained radio/storage/CPU load and any post-completion seeding still apply. The app should not add avoidable work on top of that; the fixes above remove the avoidable part but cannot make multi-GB sustained I/O + Wi-Fi + charging cool.

---

## Fixes applied

**Torrent lifecycle**
- `TorrentEngine.kt`: on completion, pause the handle, remove it from the libtorrent session, clear the reference and set upload speed to 0.
- `TorrentEngine.kt`: the engine session is wrapped in `try/finally` so every exit path (complete, pause, cancel, failure) releases the session.
- `TorrentSessionManager.kt`: reference-counted `acquire()` / `release()`; the libtorrent session (DHT, trackers, peer sockets) stops when the last active torrent ends and restarts lazily on the next one.
- `DownloadService.kt`: completed/failed torrent engines are removed from `activeTorrentEngines` instead of accumulating.

**Background churn**
- `DownloadService.kt`: foreground notifications are throttled to 2 s; status changes still update immediately. The in-app progress UI keeps its 250 ms cadence.

**Dead code**
- Deleted `TorrentSeedingWorker.kt` (fake random uploads, 1 Hz wake loop, unnecessary `dataSync` foreground service).
- Removed its `MainActivity` handlers, the unused Dart `scheduleTorrentSeeding` / `stopTorrentSeeding` helpers, and the `androidx.work` dependency.
- Updated README claims about scheduled background torrent work.

---

## Validation on the ASUS test device (fixed build)

The copyrighted magnet supplied for the original 5.4 GB release was **not** used. A legal Blender open-movie torrent (Sintel, CC-BY) of **2.73 GB** was used instead; it exercises the same libtorrent download → completion → session teardown path.

| Signal | Result |
|---|---|
| Torrent | 2.73 GB Sintel, 61 seeders / 1 leecher |
| During download | CPU core 48.2 °C, GPU 47.5 °C, battery 34 °C at ~120 MB; app process 67.7 % CPU |
| Completion | 100 %, finished in 1 m 0 s |
| Wakelock | `DabBrowser::DownloadWakeLock` acquired 12:35:30, released 12:36:31 (~61 s) |
| Post-completion UI | `Completed`, upload `0 B/s`, 0 seeders / 0 leechers |
| Post-completion process | 0.0 % CPU; no libtorrent threads remained; CPU cores 39.5–40.8 °C |
| Cleanup | Task and 2.73 GB file deleted after the test |

The old code path (seeding after `COMPLETED`) is still inferred from the source rather than re-run, because the installed build was replaced with the fixed build before the validation. The test confirms the corrected lifecycle: the wakelock is released, the session closes, and nothing keeps uploading.

---

## What is *not* the cause

- **App wakelock left held:** the download wakelock is released on completion and is not held now.
- **Foreground service still running:** `DownloadService` stopped its foreground notification on completion; it is bound but not foreground.
- **WorkManager seeding job:** none; the fake worker has been deleted.
- **Runaway Flutter UI:** app processes were at 0 % CPU and frozen when idle.
- **CPU/thermal throttling state:** thermal status was 0 when idle; no evidence of a stuck thermal state.

---

## Remaining recommendations

The heat-causing defects are fixed. Optional follow-ups:

1. **Add "Verifying" / opt-in "Seeding" states** if rechecking or seeding is ever exposed. Seeding must be explicit, capped by upload rate and time/ratio.
2. **Save resume data** periodically and on pause to avoid a full multi-GB file recheck after a process kill or app update.
3. **Optional thermal guard:** listen to `PowerManager.OnThermalStatusChangedListener` and reduce peer count/speed or pause at moderate/severe thermal status. Useful on older hardware.
4. **Consider a default torrent upload cap** (e.g. 100–250 KB/s) for users who opt into seeding; unlimited upload on a phone radio is expensive.

---

## Re-running the validation (optional)

Use a legal torrent of similar size, not the copyrighted release. If a 5.4 GB comparison is needed:

1. Start on the charger, screen on, and record `dumpsys battery`, thermal zones and `dumpsys thermalservice`.
2. Sample every 30 s: `adb shell top -H -p <pid>`, thermal zones, and `dumpsys netstats detail` for UID 10213.
3. After completion, keep the app open for 5 minutes. The fixed build should show upload `0 B/s`, 0 seeders/leechers, 0 % CPU, no libtorrent threads, and the wakelock released.
4. Repeat with the charger disconnected to separate charging heat from download heat.

---

## Limitations

The heat event happened on a different, modern phone that was not available for ADB inspection. The ASUS device did not contain the 5.4 GB task or file, and its battery stats for that event had rotated/reset. The exact peak temperature therefore cannot be attributed from telemetry. The code-level defects were confirmed by source inspection and the corrected lifecycle was validated on the ASUS with a legal 2.73 GB torrent. A 5.4 GB run on the ASUS would quantify the thermal load further but is not needed to establish the fixes.
