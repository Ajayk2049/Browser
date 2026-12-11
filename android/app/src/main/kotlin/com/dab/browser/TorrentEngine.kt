package com.dab.browser

import android.content.Context
import kotlinx.coroutines.*
import org.libtorrent4j.Priority
import org.libtorrent4j.Sha1Hash
import org.libtorrent4j.TorrentHandle
import org.libtorrent4j.TorrentInfo
import org.libtorrent4j.TorrentStatus
import org.libtorrent4j.swig.torrent_flags_t
import java.io.File
import java.net.URLDecoder
import java.util.concurrent.atomic.AtomicBoolean

/**
 * Real BitTorrent & Magnet engine powered by libtorrent4j.
 * Complies with rules.md §13, §26.5, §29.2 (< 300 lines).
 */
class TorrentEngine(
    private val context: Context,
    val task: DownloadTask,
    private val onProgressUpdate: (DownloadTask) -> Unit
) {
    private val scope = CoroutineScope(Dispatchers.IO + SupervisorJob())
    private val isPaused = AtomicBoolean(false)
    private val isCanceled = AtomicBoolean(false)
    private var torrentJob: Job? = null
    private var handle: TorrentHandle? = null

    data class MagnetInfo(
        val infoHash: String,
        val displayName: String,
        val trackers: List<String>,
        val exactSize: Long = -1L
    )

    private fun markActiveStarted() { if (task.activeStartMs == 0L) task.activeStartMs = System.currentTimeMillis() }
    private fun commitActiveElapsed() {
        if (task.activeStartMs > 0L) {
            task.elapsedMs += (System.currentTimeMillis() - task.activeStartMs).coerceAtLeast(0L)
            task.activeStartMs = 0L
        }
    }

    fun start() {
        if (task.status == DownloadStatus.DOWNLOADING) return
        isPaused.set(false); isCanceled.set(false); markActiveStarted()
        task.status = DownloadStatus.CONNECTING; onProgressUpdate(task)

        torrentJob = scope.launch {
            try {
                executeTorrent()
            } catch (_: CancellationException) {
            } catch (e: Exception) {
                try { handle?.pause() } catch (_: Exception) {}
                handle = null
                commitActiveElapsed()
                task.status = DownloadStatus.FAILED
                task.errorMessage = e.message ?: "Torrent error"
                task.speedBytesPerSec = 0L
                task.uploadSpeedBytesPerSec = 0L
                onProgressUpdate(task)
            }
        }
    }

    fun pause() {
        isPaused.set(true); handle?.pause(); torrentJob?.cancel()
        commitActiveElapsed()
        task.status = DownloadStatus.PAUSED; task.speedBytesPerSec = 0L; task.uploadSpeedBytesPerSec = 0L
        onProgressUpdate(task)
    }

    fun cancel() {
        isCanceled.set(true); torrentJob?.cancel()
        commitActiveElapsed()
        val h = handle
        if (h != null && h.isValid) {
            try { TorrentSessionManager.session.remove(h) } catch (_: Exception) {}
        }
        task.status = DownloadStatus.CANCELED; task.speedBytesPerSec = 0L; task.uploadSpeedBytesPerSec = 0L
        try {
            val dest = File(task.destinationPath)
            if (dest.exists()) dest.deleteRecursively()
            val part = File("${task.destinationPath}.part")
            if (part.exists()) part.delete()
        } catch (_: Exception) {}
        onProgressUpdate(task)
    }

    fun setSpeedLimit(bytesPerSec: Long) {
        val h = handle
        if (h != null && h.isValid) {
            try { h.setDownloadLimit(if (bytesPerSec > 0) bytesPerSec.toInt() else 0) } catch (_: Exception) {}
        }
    }

    fun setUploadLimit(bytesPerSec: Long) {
        val h = handle
        if (h != null && h.isValid) {
            try { h.setUploadLimit(if (bytesPerSec > 0) bytesPerSec.toInt() else 0) } catch (_: Exception) {}
        }
    }

    private suspend fun executeTorrent() = withContext(Dispatchers.IO) {
        TorrentSessionManager.acquire()
        try {
            executeTorrentSession()
        } finally {
            // Stops the libtorrent session (DHT, trackers, peer sockets) when
            // the last active torrent ends, so completed tasks cannot seed
            // indefinitely in the background.
            TorrentSessionManager.release()
        }
    }

    private suspend fun executeTorrentSession() = withContext(Dispatchers.IO) {
        val session = TorrentSessionManager.session

        val destFile = File(task.destinationPath)
        val saveDir = destFile.parentFile ?: File("/storage/emulated/0/Download/Dab Browser")
        saveDir.mkdirs()

        val selectedSet = parseSelectedIndices(task.selectedFileIndicesJson)
        val cachedMag = if (task.url.startsWith("magnet:", true)) {
            TorrentMetadataHelper.cachedMagnetFile(context, task.url)
        } else null
        val resolvedTi = when {
            cachedMag != null -> runCatching { TorrentInfo(cachedMag) }.getOrNull()
            !task.url.startsWith("magnet:", true) -> TorrentMetadataHelper.resolveTorrentInfo(context, task.url, task.referer)?.first
            else -> null
        }

        val sha1: Sha1Hash? = resolvedTi?.infoHash() ?: run {
            val magnet = parseMagnet(task.url)
            if (magnet.infoHash.length == 40) {
                try { Sha1Hash.parseHex(magnet.infoHash) } catch (_: Exception) { null }
            } else null
        }

        var prioritiesApplied = false
        var th = if (sha1 != null) session.find(sha1) else null
        if (th == null || !th.isValid) {
            if (resolvedTi != null) {
                val priorities = if (selectedSet != null) {
                    Array(resolvedTi.numFiles()) { idx -> if (selectedSet.contains(idx)) Priority.DEFAULT else Priority.IGNORE }
                } else null
                if (priorities != null) {
                    session.download(resolvedTi, saveDir, null, priorities, null, torrent_flags_t())
                    prioritiesApplied = true
                } else {
                    session.download(resolvedTi, saveDir)
                }
            } else if (task.url.startsWith("magnet:", true)) {
                session.download(task.url, saveDir, torrent_flags_t())
            } else {
                throw Exception("Could not open torrent metadata")
            }

            for (i in 0 until 60) {
                if (isPaused.get() || isCanceled.get()) return@withContext
                delay(250)
                if (sha1 != null) th = session.find(sha1)
                if (th != null && th.isValid) break
            }
        }

        if (th == null || !th.isValid) throw Exception("Failed to start torrent session")
        handle = th
        val dlLimit = if (task.speedLimitBytesPerSec > 0) task.speedLimitBytesPerSec else DownloadService.globalSpeedLimitBytesPerSec
        val ulLimit = if (task.uploadLimitBytesPerSec > 0) task.uploadLimitBytesPerSec else DownloadService.globalUploadLimitBytesPerSec
        if (dlLimit > 0) {
            try { th.setDownloadLimit(dlLimit.toInt()) } catch (_: Exception) {}
        }
        if (ulLimit > 0) {
            try { th.setUploadLimit(ulLimit.toInt()) } catch (_: Exception) {}
        }
        th.resume()

        task.status = DownloadStatus.DOWNLOADING
        onProgressUpdate(task)

        var completed = false
        while (!completed && !isPaused.get() && !isCanceled.get()) {
            delay(1000)
            if (!th.isValid) break
            val status = th.status()

            task.seeders = status.numSeeds()
            val peers = status.numPeers()
            task.leechers = (peers - status.numSeeds()).coerceAtLeast(0)

            val tf = try { th.torrentFile() } catch (_: Exception) { null }
            if (tf != null) {
                if (!prioritiesApplied && selectedSet != null) {
                    val p = Array(tf.numFiles()) { idx -> if (selectedSet.contains(idx)) Priority.DEFAULT else Priority.IGNORE }
                    try { th.prioritizeFiles(p) } catch (_: Exception) {}
                    prioritiesApplied = true
                }
                val wanted = status.totalWanted()
                if (selectedSet != null && wanted > 0) {
                    task.totalBytes = wanted
                } else if (task.totalBytes <= 0) {
                    task.totalBytes = wanted.takeIf { it > 0 } ?: tf.totalSize()
                }
                val realName = tf.name()
                if (realName.isNotEmpty() && destFile.name != realName) {
                    task.destinationPath = File(saveDir, realName).absolutePath
                }
            } else if (task.totalBytes <= 0) {
                val wanted = status.totalWanted()
                if (wanted > 0) task.totalBytes = wanted
            }

            val done = if (selectedSet != null) status.totalWantedDone() else status.totalDone()
            task.downloadedBytes = done
            task.speedBytesPerSec = status.downloadRate().toLong().coerceAtLeast(0L)
            task.uploadSpeedBytesPerSec = status.uploadRate().toLong().coerceAtLeast(0L)

            val state = status.state()
            if (state == TorrentStatus.State.DOWNLOADING || state == TorrentStatus.State.DOWNLOADING_METADATA) {
                task.status = DownloadStatus.DOWNLOADING
            } else if (state == TorrentStatus.State.CHECKING_FILES || state == TorrentStatus.State.CHECKING_RESUME_DATA) {
                task.status = DownloadStatus.CONNECTING
            }

            val isDone = status.isFinished || state == TorrentStatus.State.FINISHED || state == TorrentStatus.State.SEEDING || (task.totalBytes > 0 && done >= task.totalBytes)
            if (isDone) {
                completed = true
                commitActiveElapsed()
                task.status = DownloadStatus.COMPLETED
                task.speedBytesPerSec = 0L
                task.uploadSpeedBytesPerSec = 0L
                if (task.totalBytes > 0) task.downloadedBytes = task.totalBytes
                stopSeeding(th)
            }
            onProgressUpdate(task)
        }
    }

    /**
     * A finished torrent is left in libtorrent's `SEEDING` state by default.
     * Pause and detach it so a completed download stops uploading, stops
     * reading pieces from storage, and does not keep sockets/DHT alive.
     */
    private fun stopSeeding(th: TorrentHandle) {
        try { th.pause() } catch (_: Exception) {}
        try { TorrentSessionManager.session.remove(th) } catch (_: Exception) {}
        handle = null
    }

    fun getFileProgressSnapshot(): List<Map<String, Any>> {
        val th = handle ?: return emptyList()
        return try {
            val ti = th.torrentFile() ?: return emptyList()
            val files = ti.files()
            val progress = th.fileProgress()
            val priorities = try { th.filePriorities() } catch (_: Exception) { null }
            val count = ti.numFiles()
            (0 until count).map { i ->
                val relPath = files.filePath(i)
                val name = files.fileName(i)
                val size = files.fileSize(i)
                val downloaded = if (i < progress.size) progress[i] else 0L
                val selected = priorities == null || i >= priorities.size || priorities[i] != Priority.IGNORE
                mapOf(
                    "index" to i,
                    "name" to name,
                    "path" to relPath,
                    "sizeBytes" to size,
                    "downloadedBytes" to downloaded,
                    "selected" to selected
                )
            }
        } catch (_: Exception) {
            emptyList()
        }
    }

    companion object {
        fun isMagnetOrTorrent(url: String): Boolean {
            val lower = url.lowercase().trim()
            val clean = lower.substringBefore('?').substringBefore('#')
            return clean.startsWith("magnet:") || clean.endsWith(".torrent") || lower.contains(".torrent")
        }

        private fun parseSelectedIndices(raw: String?): Set<Int>? {
            if (raw.isNullOrBlank()) return null
            val cleaned = raw.trim().removePrefix("[").removeSuffix("]")
            if (cleaned.isBlank()) return null
            return cleaned.split(",").mapNotNull { it.trim().toIntOrNull() }.toSet().takeIf { it.isNotEmpty() }
        }

        fun parseMagnet(url: String): MagnetInfo {
            var infoHash = ""
            var dn = "Torrent Download"
            var exactSize = -1L
            val trackers = mutableListOf<String>()

            if (url.startsWith("magnet:?", true)) {
                val query = url.substringAfter("magnet:?")
                query.split("&").forEach { param ->
                    val parts = param.split("=", limit = 2)
                    if (parts.size == 2) {
                        val key = parts[0].lowercase()
                        val value = try { URLDecoder.decode(parts[1], "UTF-8") } catch (_: Exception) { parts[1] }
                        when (key) {
                            "xt" -> if (value.startsWith("urn:btih:", true)) infoHash = value.substring(9)
                            "dn" -> dn = value
                            "tr" -> trackers.add(value)
                            "xl" -> exactSize = value.toLongOrNull() ?: -1L
                        }
                    }
                }
            } else if (url.endsWith(".torrent", true)) {
                dn = File(url).name
            }
            return MagnetInfo(infoHash, dn, trackers, exactSize)
        }
    }
}
