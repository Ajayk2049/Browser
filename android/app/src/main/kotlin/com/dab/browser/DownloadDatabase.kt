package com.dab.browser

import android.content.ContentValues
import android.content.Context
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper

class DownloadDatabase(context: Context) : SQLiteOpenHelper(context, "downloads.db", null, 8) {

    override fun onCreate(db: SQLiteDatabase) {
        db.execSQL("""
            CREATE TABLE tasks (
                id TEXT PRIMARY KEY,
                url TEXT NOT NULL,
                destination_path TEXT NOT NULL,
                segments_count INTEGER NOT NULL,
                total_bytes INTEGER NOT NULL,
                downloaded_bytes INTEGER NOT NULL,
                speed_limit INTEGER NOT NULL,
                upload_limit INTEGER NOT NULL DEFAULT 0,
                elapsed_ms INTEGER NOT NULL DEFAULT 0,
                status TEXT NOT NULL,
                error_message TEXT,
                final_url TEXT,
                content_type TEXT,
                referer TEXT,
                audio_url TEXT,
                audio_bytes INTEGER NOT NULL DEFAULT 0,
                request_headers TEXT,
                supports_ranges INTEGER,
                selected_files TEXT,
                created_at INTEGER NOT NULL DEFAULT 0
            )
        """.trimIndent())

        db.execSQL("""
            CREATE TABLE segments (
                task_id TEXT NOT NULL,
                segment_index INTEGER NOT NULL,
                start_byte INTEGER NOT NULL,
                end_byte INTEGER NOT NULL,
                downloaded_bytes INTEGER NOT NULL,
                PRIMARY KEY (task_id, segment_index)
            )
        """.trimIndent())
    }

    override fun onUpgrade(db: SQLiteDatabase, oldVersion: Int, newVersion: Int) {
        if (oldVersion < 2) {
            try { db.execSQL("ALTER TABLE tasks ADD COLUMN final_url TEXT") } catch (_: Exception) {}
            try { db.execSQL("ALTER TABLE tasks ADD COLUMN content_type TEXT") } catch (_: Exception) {}
            try { db.execSQL("ALTER TABLE tasks ADD COLUMN referer TEXT") } catch (_: Exception) {}
        }
        if (oldVersion < 3) {
            try { db.execSQL("ALTER TABLE tasks ADD COLUMN audio_url TEXT") } catch (_: Exception) {}
            try { db.execSQL("ALTER TABLE tasks ADD COLUMN audio_bytes INTEGER NOT NULL DEFAULT 0") } catch (_: Exception) {}
        }
        if (oldVersion < 4) {
            try { db.execSQL("ALTER TABLE tasks ADD COLUMN request_headers TEXT") } catch (_: Exception) {}
        }
        if (oldVersion < 5) {
            try { db.execSQL("ALTER TABLE tasks ADD COLUMN upload_limit INTEGER NOT NULL DEFAULT 0") } catch (_: Exception) {}
            try { db.execSQL("ALTER TABLE tasks ADD COLUMN elapsed_ms INTEGER NOT NULL DEFAULT 0") } catch (_: Exception) {}
        }
        if (oldVersion < 6) {
            try { db.execSQL("ALTER TABLE tasks ADD COLUMN supports_ranges INTEGER") } catch (_: Exception) {}
        }
        if (oldVersion < 7) {
            try { db.execSQL("ALTER TABLE tasks ADD COLUMN created_at INTEGER NOT NULL DEFAULT 0") } catch (_: Exception) {}
        }
        if (oldVersion < 8) {
            try { db.execSQL("ALTER TABLE tasks ADD COLUMN selected_files TEXT") } catch (_: Exception) {}
        }
    }

    @Synchronized
    fun upsertTask(task: DownloadTask) {
        val liveElapsed = if (task.activeStartMs > 0L) (System.currentTimeMillis() - task.activeStartMs).coerceAtLeast(0L) else 0L
        val db = writableDatabase
        val cv = ContentValues().apply {
            put("id", task.id)
            put("url", task.url)
            put("destination_path", task.destinationPath)
            put("segments_count", task.segmentsCount)
            put("total_bytes", task.totalBytes)
            put("downloaded_bytes", task.downloadedBytes)
            put("speed_limit", task.speedLimitBytesPerSec)
            put("upload_limit", task.uploadLimitBytesPerSec)
            put("elapsed_ms", task.elapsedMs + liveElapsed)
            put("status", task.status.name)
            put("error_message", task.errorMessage)
            put("final_url", task.finalUrl)
            put("content_type", task.resolvedContentType)
            put("referer", task.referer)
            put("audio_url", task.audioUrl)
            put("audio_bytes", task.audioBytes)
            put("request_headers", task.requestHeaders)
            if (task.supportsRanges == null) putNull("supports_ranges") else put("supports_ranges", if (task.supportsRanges == true) 1 else 0)
            put("selected_files", task.selectedFileIndicesJson)
            put("created_at", task.createdAtMs)
        }
        db.insertWithOnConflict("tasks", null, cv, SQLiteDatabase.CONFLICT_REPLACE)
    }

    @Synchronized
    fun saveSegments(taskId: String, segments: List<DownloadSegment>) {
        val db = writableDatabase
        db.beginTransaction()
        try {
            db.delete("segments", "task_id = ?", arrayOf(taskId))
            for (seg in segments) {
                val cv = ContentValues().apply {
                    put("task_id", taskId)
                    put("segment_index", seg.index)
                    put("start_byte", seg.startByte)
                    put("end_byte", seg.endByte)
                    put("downloaded_bytes", seg.downloadedBytes)
                }
                db.insertWithOnConflict("segments", null, cv, SQLiteDatabase.CONFLICT_REPLACE)
            }
            db.setTransactionSuccessful()
        } finally {
            db.endTransaction()
        }
    }

    @Synchronized
    fun loadAllTasks(): List<DownloadTask> {
        val tasks = mutableListOf<DownloadTask>()
        val db = readableDatabase
        val cursor = db.query("tasks", null, null, null, null, null, null)
        cursor.use { c ->
            while (c.moveToNext()) {
                val id = c.getString(c.getColumnIndexOrThrow("id"))
                val url = c.getString(c.getColumnIndexOrThrow("url"))
                val dest = c.getString(c.getColumnIndexOrThrow("destination_path"))
                val segCount = c.getInt(c.getColumnIndexOrThrow("segments_count"))
                val totalBytes = c.getLong(c.getColumnIndexOrThrow("total_bytes"))
                val downloadedBytes = c.getLong(c.getColumnIndexOrThrow("downloaded_bytes"))
                val speedLimit = c.getLong(c.getColumnIndexOrThrow("speed_limit"))
                val uploadLimit = c.getColumnIndex("upload_limit").takeIf { it >= 0 }?.let { c.getLong(it) } ?: 0L
                val elapsedMs = c.getColumnIndex("elapsed_ms").takeIf { it >= 0 }?.let { c.getLong(it) } ?: 0L
                val statusStr = c.getString(c.getColumnIndexOrThrow("status"))
                val errorMsg = c.getString(c.getColumnIndexOrThrow("error_message"))
                val finalUrl = c.getColumnIndex("final_url").takeIf { it >= 0 }?.let { c.getString(it) }
                val contentType = c.getColumnIndex("content_type").takeIf { it >= 0 }?.let { c.getString(it) }
                val referer = c.getColumnIndex("referer").takeIf { it >= 0 }?.let { c.getString(it) }
                val audioUrl = c.getColumnIndex("audio_url").takeIf { it >= 0 }?.let { c.getString(it) }
                val audioBytes = c.getColumnIndex("audio_bytes").takeIf { it >= 0 }?.let { c.getLong(it) } ?: 0L
                val requestHeaders = c.getColumnIndex("request_headers").takeIf { it >= 0 }?.let { c.getString(it) }
                val supportsRanges = c.getColumnIndex("supports_ranges").takeIf { it >= 0 && !c.isNull(it) }?.let { c.getInt(it) != 0 }
                val selectedFiles = c.getColumnIndex("selected_files").takeIf { it >= 0 }?.let { c.getString(it) }
                val rawCreatedAt = c.getColumnIndex("created_at").takeIf { it >= 0 }?.let { c.getLong(it) } ?: 0L
                val createdAtMs = inferCreatedAtMs(rawCreatedAt, id, dest)

                val status = try {
                    DownloadStatus.valueOf(statusStr)
                } catch (_: Exception) {
                    DownloadStatus.PENDING
                }

                val isTor = TorrentEngine.isMagnetOrTorrent(url)
                val task = DownloadTask(
                    id = id,
                    url = url,
                    destinationPath = dest,
                    segmentsCount = segCount,
                    totalBytes = totalBytes,
                    downloadedBytes = downloadedBytes,
                    speedLimitBytesPerSec = speedLimit,
                    uploadLimitBytesPerSec = uploadLimit,
                    elapsedMs = elapsedMs,
                    status = status,
                    errorMessage = errorMsg,
                    isTorrent = isTor,
                    finalUrl = finalUrl,
                    resolvedContentType = contentType,
                    referer = referer,
                    audioUrl = audioUrl,
                    audioBytes = audioBytes,
                    requestHeaders = requestHeaders,
                    supportsRanges = supportsRanges,
                    selectedFileIndicesJson = selectedFiles,
                    createdAtMs = createdAtMs
                )

                // Load segments for this task
                loadSegments(id).forEach { seg -> task.segments.add(seg) }
                tasks.add(task)
            }
        }
        return tasks
    }

    @Synchronized
    fun loadSegments(taskId: String): List<DownloadSegment> {
        val segments = mutableListOf<DownloadSegment>()
        val db = readableDatabase
        val cursor = db.query(
            "segments", null, "task_id = ?", arrayOf(taskId),
            null, null, "segment_index ASC"
        )
        cursor.use { c ->
            while (c.moveToNext()) {
                val index = c.getInt(c.getColumnIndexOrThrow("segment_index"))
                val start = c.getLong(c.getColumnIndexOrThrow("start_byte"))
                val end = c.getLong(c.getColumnIndexOrThrow("end_byte"))
                val downloaded = c.getLong(c.getColumnIndexOrThrow("downloaded_bytes"))
                segments.add(DownloadSegment(index, start, end, downloaded))
            }
        }
        return segments
    }

    @Synchronized
    fun deleteTask(taskId: String) {
        val db = writableDatabase
        db.delete("segments", "task_id = ?", arrayOf(taskId))
        db.delete("tasks", "id = ?", arrayOf(taskId))
    }

    private fun inferCreatedAtMs(stored: Long, id: String, destPath: String): Long {
        if (stored > 0L) return stored
        val fromId = id.substringBefore('_').toLongOrNull()
        if (fromId != null && fromId >= 1_500_000_000_000L) return fromId
        if (destPath.isNotEmpty()) {
            val modified = runCatching { java.io.File(destPath).lastModified() }.getOrDefault(0L)
            if (modified > 0L) return modified
        }
        return 0L
    }
}

