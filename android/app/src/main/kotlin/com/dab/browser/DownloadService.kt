package com.dab.browser

import android.app.*
import android.util.Log
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Binder
import android.os.Build
import android.os.IBinder
import android.os.PowerManager
import androidx.core.app.NotificationCompat
import kotlinx.coroutines.*
import java.io.File
import java.util.Locale
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.ConcurrentLinkedQueue

class DownloadService : Service() {

    companion object {
        const val CHANNEL_ID = "downloads_channel"; const val NOTIFICATION_ID = 1001
        const val ACTION_ENSURE_FOREGROUND = "com.dab.browser.ENSURE_FOREGROUND"
        val allTasks = ConcurrentHashMap<String, DownloadTask>(); val activeEngines = ConcurrentHashMap<String, DownloadEngine>()
        val activeTorrentEngines = ConcurrentHashMap<String, TorrentEngine>(); val taskQueue = ConcurrentLinkedQueue<String>()
        val activeDirectStreamTasks = ConcurrentHashMap.newKeySet<String>()
        val pausedDirectStreamTasks = ConcurrentHashMap.newKeySet<String>()
        val canceledDirectStreamTasks = ConcurrentHashMap.newKeySet<String>()
        val lastEmitTimes = ConcurrentHashMap<String, Long>(); val lastDbSaveTimes = ConcurrentHashMap<String, Long>()
        val lastNotifyTimes = ConcurrentHashMap<String, Long>()
        const val THROTTLE_INTERVAL_MS = 1000L; const val DB_SAVE_INTERVAL_MS = 5000L
        const val NOTIFICATION_INTERVAL_MS = 2000L
        var onProgressCallback: ((DownloadTask) -> Unit)? = null
        @Volatile var maxConcurrentDownloads = 3
        @Volatile var globalSpeedLimitBytesPerSec = 0L
        @Volatile var globalUploadLimitBytesPerSec = 0L
        @Volatile var serviceInstance: DownloadService? = null

        /** Counts every download type (HTTP, torrent, direct stream) against the limit. */
        fun activeDownloadCount(): Int =
            activeEngines.values.count { it.task.status in listOf(DownloadStatus.DOWNLOADING, DownloadStatus.CONNECTING) } +
                activeTorrentEngines.values.count { it.task.status in listOf(DownloadStatus.DOWNLOADING, DownloadStatus.CONNECTING) } +
                activeDirectStreamTasks.size

        fun publishDirectTask(task: DownloadTask) {
            serviceInstance?.publishTaskNotification(task)
        }

        fun finishDirectTask(taskId: String) {
            activeDirectStreamTasks.remove(taskId)
            pausedDirectStreamTasks.remove(taskId)
            canceledDirectStreamTasks.remove(taskId)
            serviceInstance?.onDirectTaskFinished()
        }

        fun isDirectTaskPaused(taskId: String): Boolean = pausedDirectStreamTasks.contains(taskId)
        fun isDirectTaskCanceled(taskId: String): Boolean = canceledDirectStreamTasks.contains(taskId)

        fun dispatchProgress(task: DownloadTask, isStateChange: Boolean = false, db: DownloadDatabase? = null, onUpdateNotification: ((DownloadTask) -> Unit)? = null) {
            val now = System.currentTimeMillis(); val lastTime = lastEmitTimes[task.id] ?: 0L
            val isCritical = isStateChange || task.status in listOf(DownloadStatus.COMPLETED, DownloadStatus.FAILED, DownloadStatus.PAUSED, DownloadStatus.CANCELED, DownloadStatus.QUEUED, DownloadStatus.LINK_EXPIRED, DownloadStatus.CONNECTING)
            if (isCritical || (now - lastTime) >= THROTTLE_INTERVAL_MS) {
                lastEmitTimes[task.id] = now
                // Foreground notifications are expensive on older devices;
                // 2 s is plenty for a progress bar, while the in-app UI updates
                // at a 1 s cadence to avoid excessive rebuilds.
                val lastNotify = lastNotifyTimes[task.id] ?: 0L
                if (isCritical || (now - lastNotify) >= NOTIFICATION_INTERVAL_MS) {
                    lastNotifyTimes[task.id] = now
                    onUpdateNotification?.invoke(task)
                }
                onProgressCallback?.invoke(task)
            }
            if (db != null) {
                val lastDb = lastDbSaveTimes[task.id] ?: 0L
                if (isCritical || (now - lastDb) >= DB_SAVE_INTERVAL_MS) {
                    lastDbSaveTimes[task.id] = now
                    db.upsertTask(task)
                    try {
                        db.saveSegments(task.id, task.snapshotSegments())
                    } catch (_: Exception) {}
                }
            }
        }
    }

    private val binder = LocalBinder()
    private lateinit var notificationManager: NotificationManager
    @Volatile private var _db: DownloadDatabase? = null
    val db: DownloadDatabase get() = _db ?: synchronized(this) { _db ?: DownloadDatabase(applicationContext).also { _db = it } }

    inner class LocalBinder : Binder() { fun getService(): DownloadService = this@DownloadService }
    override fun onBind(intent: Intent?): IBinder = binder

    override fun onCreate() {
        super.onCreate()
        notificationManager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        createNotificationChannel(); serviceInstance = this
        CoroutineScope(Dispatchers.IO).launch { loadSavedTasks(db) }
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_ENSURE_FOREGROUND) {
            ensureForegroundStarted()
        }
        return START_NOT_STICKY
    }

    // Android 15/16 dataSync Foreground Service Timeout Handler
    override fun onTimeout(startId: Int, fgsType: Int) {
        pauseAll(); allTasks.values.forEach { db.upsertTask(it) }
        notificationManager.notify(NOTIFICATION_ID, buildNotification("Downloads Paused", "System time limit reached. Tap in app to resume.", 0, 0))
        releaseWakeLock(); stopForeground(STOP_FOREGROUND_DETACH); stopSelf(startId)
    }

    override fun onDestroy() {
        if (serviceInstance === this) serviceInstance = null
        releaseWakeLock()
        super.onDestroy()
    }

    private fun loadSavedTasks(database: DownloadDatabase) {
        for (t in database.loadAllTasks()) {
            if (t.status in listOf(DownloadStatus.DOWNLOADING, DownloadStatus.CONNECTING, DownloadStatus.QUEUED)) { t.status = DownloadStatus.PAUSED; database.upsertTask(t) }
            allTasks[t.id] = t
        }
    }

    @Synchronized
    fun startDownload(taskId: String, url: String, destinationPath: String, segmentsCount: Int = 8, startNow: Boolean = true, referer: String? = null, totalBytes: Long = -1L, audioUrl: String? = null, audioBytes: Long = 0L, requestHeaders: String? = null, selectedFileIndices: String? = null) {
        val isTor = TorrentEngine.isMagnetOrTorrent(url); val isYt = url.contains("googlevideo.com") || audioUrl != null
        val finalSegs = if (isYt) 1 else segmentsCount.coerceIn(1, 16)
        val task = allTasks.getOrPut(taskId) { DownloadTask(taskId, url, destinationPath, finalSegs, isTorrent = isTor, referer = referer, totalBytes = totalBytes, audioUrl = audioUrl, audioBytes = audioBytes, requestHeaders = requestHeaders, selectedFileIndicesJson = selectedFileIndices, createdAtMs = System.currentTimeMillis()) }
        if (totalBytes > 0 && task.totalBytes <= 0) task.totalBytes = totalBytes
        if (referer != null) task.referer = referer; if (audioUrl != null) task.audioUrl = audioUrl
        if (audioBytes > 0 && task.audioBytes <= 0) task.audioBytes = audioBytes
        if (!requestHeaders.isNullOrBlank()) task.requestHeaders = requestHeaders
        if (!selectedFileIndices.isNullOrBlank()) task.selectedFileIndicesJson = selectedFileIndices
        db.upsertTask(task)
        if (startNow) {
            enqueueTask(task)
        } else {
            task.status = DownloadStatus.QUEUED
            task.speedBytesPerSec = 0L
            if (!taskQueue.contains(task.id)) taskQueue.add(task.id)
            db.upsertTask(task)
            dispatchProgress(task, isStateChange = true)
        }
    }

    private fun getHost(url: String): String = try { java.net.URL(url).host } catch (_: Exception) { "" }
    @Synchronized
    private fun enqueueTask(task: DownloadTask, forceRestart: Boolean = false) {
        val running = activeDownloadCount()
        if (running < maxConcurrentDownloads) {
            launchEngine(task, forceRestart = forceRestart)
        } else {
            task.status = DownloadStatus.QUEUED; task.speedBytesPerSec = 0L; if (!taskQueue.contains(task.id)) taskQueue.add(task.id); db.upsertTask(task); dispatchProgress(task, isStateChange = true)
        }
    }

    @Volatile private var isForegroundActive = false
    private var wakeLock: PowerManager.WakeLock? = null

    private fun acquireWakeLock() {
        try {
            if (wakeLock == null) {
                val pm = getSystemService(Context.POWER_SERVICE) as? PowerManager
                wakeLock = pm?.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "DabBrowser::DownloadWakeLock")?.apply {
                    setReferenceCounted(false)
                }
            }
            if (wakeLock?.isHeld == false) wakeLock?.acquire(6 * 60 * 60 * 1000L)
        } catch (_: Exception) {}
    }

    private fun releaseWakeLock() {
        try {
            if (wakeLock?.isHeld == true) wakeLock?.release()
        } catch (_: Exception) {}
    }

    private fun launchEngine(task: DownloadTask, forceRestart: Boolean = false) {
        taskQueue.remove(task.id); ensureForegroundStarted()
        if (task.isTorrent) {
            val tEngine = activeTorrentEngines.getOrPut(task.id) {
                TorrentEngine(applicationContext, task) { updated ->
                    dispatchProgress(updated, db = db) { updateNotification(it) }
                    if (updated.status in listOf(DownloadStatus.COMPLETED, DownloadStatus.FAILED, DownloadStatus.CANCELED, DownloadStatus.PAUSED)) {
                        val removed = activeTorrentEngines.remove(task.id)
                        if (removed != null && updated.status == DownloadStatus.COMPLETED) {
                            MediaStoreScanner.scan(applicationContext, updated.destinationPath)
                        }
                        processQueue(); checkAutoStop()
                    }
                }
            }
            val effectiveDl = if (task.speedLimitBytesPerSec > 0) task.speedLimitBytesPerSec else globalSpeedLimitBytesPerSec
            val effectiveUl = if (task.uploadLimitBytesPerSec > 0) task.uploadLimitBytesPerSec else globalUploadLimitBytesPerSec
            if (effectiveDl > 0) tEngine.setSpeedLimit(effectiveDl)
            if (effectiveUl > 0) tEngine.setUploadLimit(effectiveUl)
            tEngine.start(); return
        }
        if (forceRestart) activeEngines.remove(task.id)?.shutdown()
        val engine = activeEngines.getOrPut(task.id) {
            DownloadEngine(task, onSaveSegments = { segs -> db.saveSegments(task.id, segs) }) { updated ->
                dispatchProgress(updated, db = db) { updateNotification(it) }
                if (updated.status in listOf(DownloadStatus.COMPLETED, DownloadStatus.FAILED, DownloadStatus.CANCELED, DownloadStatus.PAUSED, DownloadStatus.LINK_EXPIRED)) {
                    db.saveSegments(updated.id, updated.snapshotSegments())
                    val removed = activeEngines.remove(task.id)
                    if (removed != null && updated.status == DownloadStatus.COMPLETED) {
                        MediaStoreScanner.scan(applicationContext, updated.destinationPath)
                    }
                    processQueue(); checkAutoStop()
                }
            }
        }
        val effectiveDl = if (task.speedLimitBytesPerSec > 0) task.speedLimitBytesPerSec else globalSpeedLimitBytesPerSec
        if (effectiveDl > 0) engine.setSpeedLimit(effectiveDl)
        engine.start(forceRestart = forceRestart)
    }

    suspend fun updateTaskUrls(taskId: String, newUrl: String, newAudioUrl: String?): Boolean = withContext(Dispatchers.IO) {
        val task = allTasks[taskId] ?: run { Log.e("DLREFRESH", "updateTaskUrls: task $taskId not found"); return@withContext false }
        Log.d("DLREFRESH", "updateTaskUrls: entered id=$taskId oldStatus=${task.status}")
        activeEngines.remove(taskId)?.shutdown()
        val isYt = newUrl.contains("googlevideo.com") || task.url.contains("googlevideo.com") || task.audioUrl != null
        if (!isYt) {
            val probe = DownloadHttpHelper.probeUrl(newUrl, task.referer)
            Log.d("DLREFRESH", "updateTaskUrls probe id=$taskId len=${probe.contentLength} ranges=${probe.supportsRanges} err=${probe.errorMessage}")
            val newStreamLen = probe.contentLength
            if (newStreamLen <= 0 || probe.errorMessage != null) { Log.e("DLREFRESH", "updateTaskUrls: probe rejected link for $taskId (len=$newStreamLen err=${probe.errorMessage})"); return@withContext false }
            task.supportsRanges = probe.supportsRanges
            val oldStreamLen = if (task.audioBytes > 0 && task.totalBytes > task.audioBytes) task.totalBytes - task.audioBytes else task.totalBytes
            if (!probe.supportsRanges) {
                task.forceSingleThread = true
                try { File("${task.destinationPath}.part").delete(); File("${task.destinationPath}.audio.part").delete() } catch (_: Exception) {}
                task.downloadedBytes = 0L; task.totalBytes = newStreamLen + task.audioBytes; task.replaceSegments(listOf(DownloadSegment(0, 0, newStreamLen - 1)))
            } else if (oldStreamLen > 0 && newStreamLen != oldStreamLen) {
                task.forceSingleThread = false
                Log.w("DLREFRESH", "updateTaskUrls: length mismatch ($oldStreamLen vs $newStreamLen), resetting part")
                try { File("${task.destinationPath}.part").delete(); File("${task.destinationPath}.audio.part").delete() } catch (_: Exception) {}
                task.downloadedBytes = 0L; task.totalBytes = newStreamLen + task.audioBytes
                val cnt = if (newStreamLen < 5 * 1024 * 1024) 1 else task.segmentsCount.coerceIn(1, 16); val chunk = newStreamLen / cnt
                task.replaceSegments(List(cnt) { i -> DownloadSegment(i, i * chunk, if (i == cnt - 1) newStreamLen - 1 else (i + 1) * chunk - 1) })
            }
        } else {
            task.clearSegments()
            val streamLen = if (task.audioBytes > 0 && task.totalBytes > task.audioBytes) task.totalBytes - task.audioBytes else task.totalBytes
            val partLen = File("${task.destinationPath}.part").length().coerceAtLeast(0L)
            val audioLen = File("${task.destinationPath}.audio.part").length().coerceAtLeast(0L)
            val videoResume = if (streamLen > 0) partLen.coerceAtMost(streamLen) else partLen
            task.addSegment(DownloadSegment(0, 0, if (streamLen > 0) streamLen - 1 else Long.MAX_VALUE, videoResume))
            task.downloadedBytes = videoResume + audioLen
        }
        task.url = newUrl; task.finalUrl = newUrl; if (newAudioUrl != null) task.audioUrl = newAudioUrl
        task.status = DownloadStatus.CONNECTING; db.upsertTask(task); dispatchProgress(task, isStateChange = true)
        enqueueTask(task, forceRestart = true); Log.d("DLREFRESH", "updateTaskUrls: finished id=$taskId"); true
    }

    @Synchronized
    private fun processQueue() {
        var slots = maxConcurrentDownloads - activeDownloadCount()
        while (slots > 0) {
            var next: DownloadTask? = null
            while (taskQueue.isNotEmpty()) {
                val nextId = taskQueue.poll() ?: break
                val cand = allTasks[nextId]
                if (cand != null && cand.status == DownloadStatus.QUEUED) {
                    next = cand
                    break
                }
            }
            if (next == null) {
                next = allTasks.values
                    .filter { it.status == DownloadStatus.QUEUED }
                    .minByOrNull { it.createdAtMs }
            }
            if (next == null) break
            launchEngine(next); slots--
        }
    }

    @Synchronized
    fun getTorrentFileProgress(taskId: String): List<Map<String, Any>> {
        return activeTorrentEngines[taskId]?.getFileProgressSnapshot() ?: emptyList()
    }

    fun pauseDownload(taskId: String) {
        if (activeDirectStreamTasks.contains(taskId) || pausedDirectStreamTasks.contains(taskId)) {
            pausedDirectStreamTasks.add(taskId)
            activeDirectStreamTasks.remove(taskId)
            allTasks[taskId]?.let {
                it.status = DownloadStatus.PAUSED
                it.speedBytesPerSec = 0L
                db.upsertTask(it)
                dispatchProgress(it, isStateChange = true)
            }
            processQueue(); checkAutoStop()
            return
        }
        taskQueue.remove(taskId); activeEngines[taskId]?.pause(); activeTorrentEngines[taskId]?.pause()
        allTasks[taskId]?.let { if (it.status == DownloadStatus.QUEUED) { it.status = DownloadStatus.PAUSED; db.upsertTask(it); dispatchProgress(it, isStateChange = true) } }
        processQueue(); checkAutoStop()
    }

    @Synchronized
    fun resumeDownload(taskId: String) {
        if (pausedDirectStreamTasks.remove(taskId)) {
            activeDirectStreamTasks.add(taskId)
            allTasks[taskId]?.let {
                it.status = DownloadStatus.DOWNLOADING
                dispatchProgress(it, isStateChange = true)
            }
            return
        }
        allTasks[taskId]?.let { enqueueTask(it) }
    }
    fun cancelDownload(taskId: String) = deleteDownload(taskId, deleteFile = false)
    @Synchronized
    fun deleteDownload(taskId: String, deleteFile: Boolean = false) {
        taskQueue.remove(taskId); lastEmitTimes.remove(taskId); lastDbSaveTimes.remove(taskId); lastNotifyTimes.remove(taskId); val task = allTasks.remove(taskId)
        if (activeDirectStreamTasks.contains(taskId) || pausedDirectStreamTasks.contains(taskId)) {
            canceledDirectStreamTasks.add(taskId)
            pausedDirectStreamTasks.remove(taskId)
        }
        activeEngines.remove(taskId)?.cancel(); activeTorrentEngines.remove(taskId)?.cancel()
        task?.let {
            it.status = DownloadStatus.CANCELED; dispatchProgress(it, isStateChange = true)
            if (deleteFile && it.destinationPath.isNotEmpty()) {
                try {
                    val f = File(it.destinationPath); if (f.exists()) f.deleteRecursively()
                    val p = File("${it.destinationPath}.part"); if (p.exists()) p.delete()
                    val ap = File("${it.destinationPath}.audio.part"); if (ap.exists()) ap.delete()
                    val segs = File("${it.destinationPath}.segs"); if (segs.exists()) segs.deleteRecursively()
                } catch (_: Exception) {}
            }
        }
        db.deleteTask(taskId); processQueue(); checkAutoStop()
    }

    @Synchronized
    fun pauseAll() {
        taskQueue.clear()
        allTasks.values.forEach { if (it.status == DownloadStatus.QUEUED) { it.status = DownloadStatus.PAUSED; db.upsertTask(it); dispatchProgress(it, isStateChange = true) } }
        activeEngines.values.forEach { it.pause() }; activeTorrentEngines.values.forEach { it.pause() }
        activeDirectStreamTasks.toList().forEach { pauseDownload(it) }
        checkAutoStop()
    }

    @Synchronized
    fun resumeAll() {
        allTasks.values
            .filter { it.status == DownloadStatus.PAUSED && !pausedDirectStreamTasks.contains(it.id) }
            .forEach { enqueueTask(it) }
        pausedDirectStreamTasks.toList().forEach { resumeDownload(it) }
    }
    @Synchronized
    fun setMaxConcurrent(limit: Int) { maxConcurrentDownloads = limit.coerceAtLeast(1); processQueue() }
    fun setSpeedLimit(taskId: String?, bytesPerSec: Long, isUpload: Boolean = false) {
        val limit = bytesPerSec.coerceAtLeast(0L)
        if (taskId != null) {
            val task = allTasks[taskId]
            if (isUpload) {
                task?.let { it.uploadLimitBytesPerSec = limit; db.upsertTask(it); dispatchProgress(it, isStateChange = true) }
                val effectiveUl = if (limit > 0) limit else globalUploadLimitBytesPerSec
                activeTorrentEngines[taskId]?.setUploadLimit(effectiveUl)
            } else {
                task?.let { it.speedLimitBytesPerSec = limit; db.upsertTask(it); dispatchProgress(it, isStateChange = true) }
                val effectiveDl = if (limit > 0) limit else globalSpeedLimitBytesPerSec
                activeEngines[taskId]?.setSpeedLimit(effectiveDl)
                activeTorrentEngines[taskId]?.setSpeedLimit(effectiveDl)
            }
        } else {
            if (isUpload) {
                globalUploadLimitBytesPerSec = limit
                activeTorrentEngines.forEach { (id, engine) ->
                    val taskOverride = allTasks[id]?.uploadLimitBytesPerSec ?: 0L
                    engine.setUploadLimit(if (taskOverride > 0) taskOverride else limit)
                }
            } else {
                globalSpeedLimitBytesPerSec = limit
                activeEngines.forEach { (id, engine) ->
                    val taskOverride = allTasks[id]?.speedLimitBytesPerSec ?: 0L
                    engine.setSpeedLimit(if (taskOverride > 0) taskOverride else limit)
                }
                activeTorrentEngines.forEach { (id, engine) ->
                    val taskOverride = allTasks[id]?.speedLimitBytesPerSec ?: 0L
                    engine.setSpeedLimit(if (taskOverride > 0) taskOverride else limit)
                }
            }
        }
    }

    private fun checkAutoStop() {
        val hasActive = activeEngines.values.any { it.task.status in listOf(DownloadStatus.DOWNLOADING, DownloadStatus.CONNECTING) } ||
            activeTorrentEngines.values.any { it.task.status in listOf(DownloadStatus.DOWNLOADING, DownloadStatus.CONNECTING) } ||
            activeDirectStreamTasks.isNotEmpty()
        if (!hasActive && taskQueue.isEmpty() && isForegroundActive) {
            releaseWakeLock(); stopForeground(STOP_FOREGROUND_REMOVE); notificationManager.cancel(NOTIFICATION_ID); isForegroundActive = false
        }
    }

    /** Called by direct stream tasks (blob/data/MEGA) to keep the foreground notification fresh. */
    fun publishTaskNotification(task: DownloadTask) {
        try {
            ensureForegroundStarted()
            updateNotification(task)
        } catch (_: Exception) {}
    }

    @Synchronized
    fun onDirectTaskFinished() {
        processQueue()
        checkAutoStop()
    }

    fun showCustomNotification(title: String, text: String, max: Int, progress: Int) {
        try { ensureForegroundStarted(); notificationManager.notify(NOTIFICATION_ID, buildNotification(title, text, max, progress)) } catch (_: Exception) {}
    }
    fun stopForegroundCustom() {
        try { releaseWakeLock(); stopForeground(STOP_FOREGROUND_REMOVE); notificationManager.cancel(NOTIFICATION_ID); isForegroundActive = false } catch (_: Exception) {}
    }

    private fun ensureForegroundStarted() {
        acquireWakeLock()
        if (!isForegroundActive) {
            try {
                createNotificationChannel(); val n = buildNotification("Downloading", "Preparing download...", 0, 0)
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) startForeground(NOTIFICATION_ID, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC) else startForeground(NOTIFICATION_ID, n)
                isForegroundActive = true
            } catch (_: Exception) {}
        }
    }

    private fun updateNotification(task: DownloadTask) {
        try {
            if (!isForegroundActive) ensureForegroundStarted()
            val pct = (task.progress * 100).toInt()
            val mb = String.format(Locale.US, "%.2f", task.speedBytesPerSec / 1048576.0)
            val statusText = if (task.status == DownloadStatus.DOWNLOADING) "$pct% • $mb MB/s" else task.status.name
            notificationManager.notify(NOTIFICATION_ID, buildNotification(File(task.destinationPath).name, statusText, 100, pct))
        } catch (_: Exception) {}
    }

    private fun buildNotification(title: String, text: String, max: Int, progress: Int): Notification =
        NotificationCompat.Builder(this, CHANNEL_ID)
            .setContentTitle(title).setContentText(text).setSmallIcon(applicationInfo.icon.takeIf { it != 0 } ?: android.R.drawable.ic_menu_save)
            .setOngoing(max > 0 && progress < max).setProgress(max, progress, max == 0).setOnlyAlertOnce(true).setPriority(NotificationCompat.PRIORITY_LOW).build()

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) notificationManager.createNotificationChannel(NotificationChannel(CHANNEL_ID, "File Downloads", NotificationManager.IMPORTANCE_LOW))
    }
}
