package com.dab.browser

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.graphics.Bitmap
import android.media.MediaMetadata
import android.media.session.MediaSession
import android.media.session.PlaybackState
import android.os.Build
import android.os.IBinder

/**
 * mediaPlayback foreground service hosting the system MediaSession and
 * lockscreen/notification media controls for active GeckoSession playback.
 */
class BrowserMediaService : Service() {

    companion object {
        const val CHANNEL_ID = "dab_media_playback"
        const val NOTIF_ID = 9005
        const val ACTION_UPDATE = "com.dab.browser.MEDIA_UPDATE"
        const val ACTION_PLAY = "com.dab.browser.MEDIA_PLAY"
        const val ACTION_PAUSE = "com.dab.browser.MEDIA_PAUSE"
        const val ACTION_STOP = "com.dab.browser.MEDIA_STOP"
    }

    private var mediaSession: MediaSession? = null
    private lateinit var notificationManager: NotificationManager
    private var lastMetadataKey: String = ""

    override fun onCreate() {
        super.onCreate()
        notificationManager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        ensureChannel()
        mediaSession = MediaSession(this, "DabBrowserMedia").apply {
            setCallback(object : MediaSession.Callback() {
                override fun onPlay() = BrowserMediaCoordinator.dispatchPlay()
                override fun onPause() = BrowserMediaCoordinator.dispatchPause()
                override fun onStop() = BrowserMediaCoordinator.dispatchStop()
                override fun onSeekTo(pos: Long) = BrowserMediaCoordinator.dispatchSeekTo(pos)
            })
            isActive = true
        }
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val action = intent?.action
        when (action) {
            ACTION_PLAY -> BrowserMediaCoordinator.dispatchPlay()
            ACTION_PAUSE -> BrowserMediaCoordinator.dispatchPause()
            ACTION_STOP -> {
                BrowserMediaCoordinator.dispatchStop()
                renderNotification(forceForeground = true)
                stopForegroundCompat(remove = true)
                stopSelf()
                return START_NOT_STICKY
            }
        }
        renderNotification(forceForeground = action == ACTION_PLAY)
        return START_NOT_STICKY
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onDestroy() {
        try {
            mediaSession?.isActive = false
            mediaSession?.release()
        } catch (_: Exception) {}
        mediaSession = null
        stopForegroundCompat(remove = true)
        super.onDestroy()
    }

    private fun renderNotification(forceForeground: Boolean = false) {
        val snap = BrowserMediaCoordinator.snapshot()
        if (!snap.hasActiveMedia) {
            if (forceForeground) {
                val fallback = buildFallbackForegroundNotification()
                startForegroundCompat(fallback)
            }
            stopForegroundCompat(remove = true)
            stopSelf()
            return
        }

        val session = mediaSession ?: return
        val displayTitle = when {
            snap.isPrivate -> "Private tab media"
            snap.title.isNotBlank() -> snap.title
            else -> "Playing media"
        }
        val displayArtist = if (snap.isPrivate) "Dab Browser" else snap.artist.ifBlank { "Dab Browser" }
        val displayArt: Bitmap? = if (snap.isPrivate) null else snap.artwork

        val metaKey = "$displayTitle|$displayArtist|${snap.durationMs}|${System.identityHashCode(displayArt)}"
        if (metaKey != lastMetadataKey) {
            lastMetadataKey = metaKey
            val metaBuilder = MediaMetadata.Builder()
                .putString(MediaMetadata.METADATA_KEY_TITLE, displayTitle)
                .putString(MediaMetadata.METADATA_KEY_ARTIST, displayArtist)
            if (snap.durationMs > 0L) {
                metaBuilder.putLong(MediaMetadata.METADATA_KEY_DURATION, snap.durationMs)
            }
            if (displayArt != null) {
                metaBuilder.putBitmap(MediaMetadata.METADATA_KEY_ALBUM_ART, displayArt)
            }
            session.setMetadata(metaBuilder.build())
        }

        val playbackActions = PlaybackState.ACTION_PLAY or
            PlaybackState.ACTION_PAUSE or
            PlaybackState.ACTION_PLAY_PAUSE or
            PlaybackState.ACTION_STOP or
            PlaybackState.ACTION_SEEK_TO
        val stateCode = if (snap.isPlaying) PlaybackState.STATE_PLAYING else PlaybackState.STATE_PAUSED
        session.setPlaybackState(
            PlaybackState.Builder()
                .setActions(playbackActions)
                .setState(stateCode, snap.positionMs.coerceAtLeast(0L), if (snap.isPlaying) 1.0f else 0.0f)
                .build()
        )

        val openIntent = PendingIntent.getActivity(
            this,
            9010,
            Intent(this, MainActivity::class.java).apply { flags = Intent.FLAG_ACTIVITY_SINGLE_TOP },
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val toggleAction = if (snap.isPlaying) {
            Notification.Action.Builder(
                android.R.drawable.ic_media_pause,
                "Pause",
                servicePendingIntent(ACTION_PAUSE, 9011)
            ).build()
        } else {
            Notification.Action.Builder(
                android.R.drawable.ic_media_play,
                "Play",
                servicePendingIntent(ACTION_PLAY, 9012)
            ).build()
        }
        val stopAction = Notification.Action.Builder(
            android.R.drawable.ic_menu_close_clear_cancel,
            "Stop",
            servicePendingIntent(ACTION_STOP, 9013)
        ).build()

        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }

        val notification = builder
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle(displayTitle)
            .setContentText(displayArtist)
            .setContentIntent(openIntent)
            .setOngoing(snap.isPlaying)
            .setOnlyAlertOnce(true)
            .addAction(toggleAction)
            .addAction(stopAction)
            .apply {
                if (displayArt != null) setLargeIcon(displayArt)
                if (BrowserBehaviorStore.mediaControlsEnabled) {
                    style = Notification.MediaStyle()
                        .setMediaSession(session.sessionToken)
                        .setShowActionsInCompactView(0, 1)
                }
            }
            .build()

        if (snap.isPlaying || forceForeground) {
            try {
                startForegroundCompat(notification)
            } catch (_: Exception) {
                notificationManager.notify(NOTIF_ID, notification)
            }
        } else {
            stopForegroundCompat(remove = false)
            notificationManager.notify(NOTIF_ID, notification)
        }
    }

    private fun startForegroundCompat(notification: Notification) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(NOTIF_ID, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK)
        } else {
            startForeground(NOTIF_ID, notification)
        }
    }

    private fun buildFallbackForegroundNotification(): Notification {
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }
        return builder
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle("Media Playback")
            .setContentText("Dab Browser")
            .build()
    }

    private fun servicePendingIntent(action: String, code: Int): PendingIntent {
        val intent = Intent(this, BrowserMediaService::class.java).apply { this.action = action }
        val flags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            PendingIntent.getForegroundService(this, code, intent, flags)
        } else {
            PendingIntent.getService(this, code, intent, flags)
        }
    }

    private fun stopForegroundCompat(remove: Boolean) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            stopForeground(if (remove) STOP_FOREGROUND_REMOVE else STOP_FOREGROUND_DETACH)
        } else {
            @Suppress("DEPRECATION")
            stopForeground(remove)
        }
    }

    private fun ensureChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val ch = NotificationChannel(
                CHANNEL_ID,
                "Media Playback",
                NotificationManager.IMPORTANCE_LOW
            ).apply { setShowBadge(false) }
            notificationManager.createNotificationChannel(ch)
        }
    }
}
