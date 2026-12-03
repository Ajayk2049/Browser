package com.dab.browser

import org.libtorrent4j.SessionManager

/**
 * Shared singleton manager for libtorrent4j session.
 * Manages DHT, peer connections, and tracker alerts.
 */
object TorrentSessionManager {
    val session = SessionManager()
    @Volatile private var isStarted = false
    @Volatile private var activeUsers = 0

    @Synchronized
    fun ensureStarted() {
        if (!isStarted) {
            session.start()
            isStarted = true
        }
    }

    /** Called once per running TorrentEngine. Starts the session if needed. */
    @Synchronized
    fun acquire() {
        activeUsers++
        ensureStarted()
    }

    /**
     * Called exactly once when a TorrentEngine's job ends. Stops the session
     * (and closes all peer/DHT sockets) when the last torrent finishes, so a
     * completed download cannot keep seeding in the background.
     */
    @Synchronized
    fun release() {
        activeUsers = (activeUsers - 1).coerceAtLeast(0)
        if (activeUsers == 0) stop()
    }

    @Synchronized
    fun stop() {
        if (isStarted) {
            try { session.stop() } catch (_: Exception) {}
            isStarted = false
        }
    }
}
