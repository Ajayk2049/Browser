package com.dab.browser

import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.os.Handler
import android.os.Looper
import androidx.core.content.ContextCompat
import org.mozilla.geckoview.GeckoSession
import org.mozilla.geckoview.MediaSession
import java.util.concurrent.CopyOnWriteArraySet

/**
 * Coordinates GeckoSession MediaSession delegates across tabs, drives
 * BrowserMediaService notification controls, enforces background playback
 * behavior, and provides aspect-ratio/eligibility for PiP.
 */
object BrowserMediaCoordinator {

    data class Snapshot(
        val hasActiveMedia: Boolean,
        val isPlaying: Boolean,
        val isPrivate: Boolean,
        val title: String,
        val artist: String,
        val artwork: Bitmap?,
        val durationMs: Long,
        val positionMs: Long,
        val isFullscreenVideo: Boolean,
        val videoWidth: Int,
        val videoHeight: Int
    )

    private val mainHandler = Handler(Looper.getMainLooper())
    private val registeredViews = CopyOnWriteArraySet<GeckoPlatformView>()
    @Volatile private var appContext: Context? = null
    @Volatile private var activeGeckoSession: GeckoSession? = null
    @Volatile private var activeMediaSession: MediaSession? = null
    @Volatile private var hasActiveMedia: Boolean = false
    @Volatile private var isPlaying: Boolean = false
    @Volatile private var isPrivate: Boolean = false
    @Volatile private var title: String = ""
    @Volatile private var artist: String = ""
    @Volatile private var artwork: Bitmap? = null
    @Volatile private var durationMs: Long = -1L
    @Volatile private var positionMs: Long = 0L
    @Volatile private var isFullscreenVideo: Boolean = false
    @Volatile private var videoWidth: Int = 0
    @Volatile private var videoHeight: Int = 0
    @Volatile private var isAppForeground: Boolean = true
    @Volatile var isActivityResumed: Boolean = true
        private set
    @Volatile var isInPipMode: Boolean = false
        private set
    @Volatile var onPipStateRefreshNeeded: (() -> Unit)? = null
    @Volatile private var lastServiceKey: String = ""
    @Volatile private var lastPositionSyncAtMs: Long = 0L
    @Volatile private var lastSyncedPosMs: Long = -1L
    @Volatile private var lastPipKey: String = ""
    @Volatile private var pipTransitionGraceUntilMs: Long = 0L

    fun register(view: GeckoPlatformView, context: Context) {
        appContext = context.applicationContext
        registeredViews.add(view)
        view.applyMediaPreferences()
    }

    fun unregister(view: GeckoPlatformView, session: GeckoSession) {
        registeredViews.remove(view)
        if (activeGeckoSession === session) {
            clearActiveMedia()
        }
    }

    fun setAppForeground(context: Context, foreground: Boolean) {
        appContext = context.applicationContext
        if (isAppForeground == foreground) return
        isAppForeground = foreground
        syncServiceState(force = true)
    }

    fun setFullscreen(session: GeckoSession, fullScreen: Boolean) {
        if (activeGeckoSession === session || fullScreen) {
            isFullscreenVideo = fullScreen
            ExtensionManager.notifyBackgroundPlayChanged(shouldKeepPageVisible(), isInPipMode)
            refreshPipStateIfChanged()
        }
    }

    private fun runOnMain(block: () -> Unit) {
        if (Looper.myLooper() == Looper.getMainLooper()) block() else mainHandler.post(block)
    }

    fun setPipMode(inPip: Boolean) {
        if (inPip) {
            pipTransitionGraceUntilMs = android.os.SystemClock.uptimeMillis() + 2000L
        }
        val changed = isInPipMode != inPip
        isInPipMode = inPip
        if (!changed && !inPip) return
        android.util.Log.d("NavPerf", "BrowserMediaCoordinator setPipMode=$inPip playing=$isPlaying fs=$isFullscreenVideo")
        runOnMain {
            registeredViews.forEach { it.onPipModeChanged(inPip) }
            ExtensionManager.notifyBackgroundPlayChanged(shouldKeepPageVisible(), isInPipMode)
            syncServiceState(force = true)
            refreshPipStateIfChanged()
        }
    }

    fun onActivityResumed() {
        isActivityResumed = true
        if (isAppForeground) return
        isAppForeground = true
        runOnMain {
            registeredViews.forEach { it.onActivityResumed() }
            ExtensionManager.notifyBackgroundPlayChanged(shouldKeepPageVisible(), isInPipMode)
            syncServiceState(force = true)
        }
    }

    fun onActivityPaused() {
        isActivityResumed = false
        if (BrowserBehaviorStore.backgroundPlayEnabled && hasActiveMedia && isPlaying) {
            syncServiceState(force = true)
        }
    }

    fun onActivityStopped() {
        if (!isAppForeground && !isInPipMode) return
        isActivityResumed = false
        isAppForeground = false
        isInPipMode = false
        runOnMain {
            registeredViews.forEach { it.onActivityStopped() }
            ExtensionManager.notifyBackgroundPlayChanged(shouldKeepPageVisible(), false)
            syncServiceState(force = true)
            refreshPipStateIfChanged()
            GeckoRuntimeProvider.flushDeferredPauseIfNeeded()
        }
    }

    fun shouldSuppressRuntimePause(): Boolean =
        BrowserBehaviorStore.backgroundPlayEnabled && hasActiveMedia

    fun shouldKeepPageVisible(): Boolean =
        BrowserBehaviorStore.backgroundPlayEnabled

    fun onBehaviorSettingsChanged() {
        runOnMain {
            registeredViews.forEach { it.applyMediaPreferences() }
            ExtensionManager.notifyBackgroundPlayChanged(shouldKeepPageVisible(), false)
            syncServiceState(force = true)
            refreshPipStateIfChanged()
            if (!isAppForeground && !shouldSuppressRuntimePause()) {
                GeckoRuntimeProvider.flushDeferredPauseIfNeeded()
            }
        }
    }

    fun canEnterPip(): Boolean = false

    fun shouldKeepSessionAliveOnPause(session: GeckoSession): Boolean {
        return BrowserBehaviorStore.backgroundPlayEnabled &&
            activeGeckoSession === session &&
            (isPlaying || hasActiveMedia)
    }

    private fun refreshPipStateIfChanged() {
        val key = "${canEnterPip()}|$isPlaying|$videoWidth|$videoHeight"
        if (key == lastPipKey) return
        lastPipKey = key
        runOnMain {
            registeredViews.forEach { it.applyMediaPreferences() }
        }
        onPipStateRefreshNeeded?.invoke()
    }

    fun pipAspectRatio(): Pair<Int, Int>? {
        if (videoWidth <= 0 || videoHeight <= 0) return null
        return videoWidth to videoHeight
    }

    fun snapshot(): Snapshot = Snapshot(
        hasActiveMedia = hasActiveMedia,
        isPlaying = isPlaying,
        isPrivate = isPrivate,
        title = title,
        artist = artist,
        artwork = artwork,
        durationMs = durationMs,
        positionMs = positionMs,
        isFullscreenVideo = isFullscreenVideo,
        videoWidth = videoWidth,
        videoHeight = videoHeight
    )

    fun dispatchPlay() {
        mainHandler.post {
            if (BrowserBehaviorStore.backgroundPlayEnabled) {
                GeckoRuntimeProvider.resumeForBackgroundMedia()
                activeGeckoSession?.let { s ->
                    if (s.isOpen) {
                        s.setActive(true)
                        s.setPriorityHint(GeckoSession.PRIORITY_HIGH)
                    }
                }
            }
            activeMediaSession?.play()
        }
    }
    fun dispatchPause() { mainHandler.post { activeMediaSession?.pause() } }
    fun dispatchStop() {
        mainHandler.post {
            activeMediaSession?.stop()
            clearActiveMedia()
        }
    }
    fun dispatchSeekTo(posMs: Long) { mainHandler.post { activeMediaSession?.seekTo(posMs / 1000.0, true) } }

    fun createDelegate(
        context: Context,
        geckoSession: GeckoSession,
        privateMode: Boolean
    ): MediaSession.Delegate {
        appContext = context.applicationContext
        return object : MediaSession.Delegate {
            override fun onActivated(session: GeckoSession, mediaSession: MediaSession) {
                activeGeckoSession = session
                activeMediaSession = mediaSession
                hasActiveMedia = true
                isPrivate = privateMode
                syncServiceState(force = true)
            }

            override fun onDeactivated(session: GeckoSession, mediaSession: MediaSession) {
                if (activeGeckoSession === session) {
                    clearActiveMedia()
                    refreshPipStateIfChanged()
                }
            }

            override fun onMetadata(
                session: GeckoSession,
                mediaSession: MediaSession,
                meta: MediaSession.Metadata
            ) {
                if (activeGeckoSession !== session) activeGeckoSession = session
                activeMediaSession = mediaSession
                isPrivate = privateMode
                title = meta.title ?: ""
                artist = meta.artist ?: meta.album ?: ""
                artwork = null
                meta.artwork?.getBitmap(256)?.accept { bmp ->
                    if (activeGeckoSession === session) {
                        artwork = bmp
                        syncServiceState(force = true)
                    }
                }
                syncServiceState(force = true)
            }

            override fun onPlay(session: GeckoSession, mediaSession: MediaSession) {
                activeGeckoSession = session
                activeMediaSession = mediaSession
                hasActiveMedia = true
                isPlaying = true
                isPrivate = privateMode
                syncServiceState(force = true)
                refreshPipStateIfChanged()
            }

            override fun onPause(session: GeckoSession, mediaSession: MediaSession) {
                if (activeGeckoSession === session) {
                    isPlaying = false
                    syncServiceState(force = true)
                    refreshPipStateIfChanged()
                }
            }

            override fun onStop(session: GeckoSession, mediaSession: MediaSession) {
                if (activeGeckoSession === session) {
                    isPlaying = false
                    clearActiveMedia()
                    refreshPipStateIfChanged()
                }
            }

            override fun onPositionState(
                session: GeckoSession,
                mediaSession: MediaSession,
                state: MediaSession.PositionState
            ) {
                if (activeGeckoSession !== session) return
                val newDur = if (state.duration.isFinite() && state.duration > 0) (state.duration * 1000).toLong() else -1L
                val newPos = if (state.position.isFinite() && state.position >= 0) (state.position * 1000).toLong() else 0L
                val durationChanged = newDur != durationMs
                durationMs = newDur
                positionMs = newPos
                val now = android.os.SystemClock.uptimeMillis()
                val jumped = kotlin.math.abs(newPos - lastSyncedPosMs) >= 4000L
                if (durationChanged || (jumped && now - lastPositionSyncAtMs >= 3000L)) {
                    lastPositionSyncAtMs = now
                    lastSyncedPosMs = newPos
                    syncServiceState(force = true)
                }
            }

            override fun onFullscreen(
                session: GeckoSession,
                mediaSession: MediaSession,
                enabled: Boolean,
                meta: MediaSession.ElementMetadata?
            ) {
                activeGeckoSession = session
                isFullscreenVideo = enabled
                if (meta != null && meta.width > 0 && meta.height > 0) {
                    videoWidth = meta.width.toInt()
                    videoHeight = meta.height.toInt()
                }
                ExtensionManager.notifyBackgroundPlayChanged(shouldKeepPageVisible(), isInPipMode)
                refreshPipStateIfChanged()
            }
        }
    }

    private fun clearActiveMedia() {
        hasActiveMedia = false
        isPlaying = false
        isFullscreenVideo = false
        activeGeckoSession = null
        activeMediaSession = null
        title = ""
        artist = ""
        artwork = null
        durationMs = -1L
        positionMs = 0L
        videoWidth = 0
        videoHeight = 0
        syncServiceState(force = true)
        if (!isAppForeground) {
            GeckoRuntimeProvider.flushDeferredPauseIfNeeded()
        }
    }

    private fun syncServiceState(force: Boolean = false) {
        val ctx = appContext ?: return
        val needsNotification = hasActiveMedia && (
            BrowserBehaviorStore.mediaControlsEnabled ||
                BrowserBehaviorStore.backgroundPlayEnabled
            )
        val key = "$needsNotification|$isPlaying|$isPrivate|$title|$artist|$durationMs|${artwork != null}"
        if (!force && key == lastServiceKey) return
        lastServiceKey = key
        val intent = Intent(ctx, BrowserMediaService::class.java).apply {
            action = BrowserMediaService.ACTION_UPDATE
        }
        try {
            if (needsNotification) {
                if (isPlaying) {
                    ContextCompat.startForegroundService(ctx, intent)
                } else {
                    ctx.startService(intent)
                }
            } else {
                ctx.stopService(intent)
            }
        } catch (_: Exception) {}
    }
}
