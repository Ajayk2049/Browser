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
    @Volatile var isInPipMode: Boolean = false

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
        isAppForeground = foreground
        syncServiceState()
    }

    fun setFullscreen(session: GeckoSession, fullScreen: Boolean) {
        if (activeGeckoSession === session || fullScreen) {
            isFullscreenVideo = fullScreen
        }
    }

    fun onBehaviorSettingsChanged() {
        mainHandler.post {
            registeredViews.forEach { it.applyMediaPreferences() }
            ExtensionManager.notifyBackgroundPlayChanged(BrowserBehaviorStore.backgroundPlayEnabled)
            syncServiceState()
        }
    }

    fun canEnterPip(): Boolean =
        BrowserBehaviorStore.pipEnabled && isPlaying && isFullscreenVideo

    fun shouldKeepSessionAliveOnPause(session: GeckoSession): Boolean =
        isInPipMode || (BrowserBehaviorStore.backgroundPlayEnabled && isPlaying && activeGeckoSession === session)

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

    fun dispatchPlay() { mainHandler.post { activeMediaSession?.play() } }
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
                syncServiceState()
            }

            override fun onDeactivated(session: GeckoSession, mediaSession: MediaSession) {
                if (activeGeckoSession === session) {
                    clearActiveMedia()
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
                        syncServiceState()
                    }
                }
                syncServiceState()
            }

            override fun onPlay(session: GeckoSession, mediaSession: MediaSession) {
                activeGeckoSession = session
                activeMediaSession = mediaSession
                hasActiveMedia = true
                isPlaying = true
                isPrivate = privateMode
                syncServiceState()
            }

            override fun onPause(session: GeckoSession, mediaSession: MediaSession) {
                if (activeGeckoSession === session) {
                    isPlaying = false
                    syncServiceState()
                }
            }

            override fun onStop(session: GeckoSession, mediaSession: MediaSession) {
                if (activeGeckoSession === session) {
                    isPlaying = false
                    clearActiveMedia()
                }
            }

            override fun onPositionState(
                session: GeckoSession,
                mediaSession: MediaSession,
                state: MediaSession.PositionState
            ) {
                if (activeGeckoSession !== session) return
                durationMs = if (state.duration.isFinite() && state.duration > 0) (state.duration * 1000).toLong() else -1L
                positionMs = if (state.position.isFinite() && state.position >= 0) (state.position * 1000).toLong() else 0L
                syncServiceState()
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
        syncServiceState()
    }

    private fun syncServiceState() {
        val ctx = appContext ?: return
        val needsNotification = hasActiveMedia && (
            BrowserBehaviorStore.mediaControlsEnabled ||
                (BrowserBehaviorStore.backgroundPlayEnabled && isPlaying && !isAppForeground)
            )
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
