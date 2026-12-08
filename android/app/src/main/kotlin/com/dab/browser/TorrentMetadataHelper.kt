package com.dab.browser

import android.content.Context
import android.net.Uri
import android.provider.OpenableColumns
import okhttp3.OkHttpClient
import okhttp3.Request
import org.libtorrent4j.TorrentInfo
import java.io.File
import java.util.concurrent.TimeUnit

/**
 * Inspects local .torrent files, HTTP .torrent URLs, and magnet URIs using
 * libtorrent4j so the user can review files and pick a subset before starting.
 */
object TorrentMetadataHelper {
    private const val MAX_TORRENT_BYTES = 20L * 1024L * 1024L

    private val httpClient by lazy {
        OkHttpClient.Builder()
            .dns(DownloadDns)
            .followRedirects(true)
            .connectTimeout(12, TimeUnit.SECONDS)
            .readTimeout(15, TimeUnit.SECONDS)
            .build()
    }

    private fun torrentsCacheDir(context: Context): File =
        File(context.cacheDir, "torrents").apply { mkdirs() }

    /** Resolves an external content:// URI if it represents a .torrent file. */
    fun extractContentTorrentIfApplicable(context: Context, uri: Uri, intentType: String?): String? {
        val mime = (intentType ?: context.contentResolver.getType(uri) ?: "").lowercase()
        val pathHint = (uri.lastPathSegment ?: uri.toString()).lowercase()
        var displayName = ""
        if (!mime.contains("bittorrent") && !pathHint.endsWith(".torrent")) {
            runCatching {
                context.contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { c ->
                    if (c.moveToFirst()) displayName = (c.getString(0) ?: "").trim()
                }
            }
            if (!displayName.lowercase().endsWith(".torrent")) return null
        }
        return cacheIncomingContentTorrent(context, uri)
    }

    /** Copies an external content:// .torrent stream into private cache. */
    fun cacheIncomingContentTorrent(context: Context, uri: Uri): String? {
        return try {
            var rawName = ""
            context.contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { c ->
                if (c.moveToFirst()) rawName = c.getString(0)?.trim() ?: ""
            }
            if (rawName.isEmpty()) rawName = uri.lastPathSegment?.substringAfterLast('/') ?: ""
            val cleanBase = rawName.replace(Regex("[\\\\/:*?\"<>|]"), "_").trim()
                .ifEmpty { "torrent_${System.currentTimeMillis()}" }
            val finalName = if (cleanBase.lowercase().endsWith(".torrent")) cleanBase else "$cleanBase.torrent"
            val outFile = File(torrentsCacheDir(context), "${System.currentTimeMillis()}_$finalName")

            context.contentResolver.openInputStream(uri)?.use { input ->
                outFile.outputStream().use { output ->
                    val buffer = ByteArray(16 * 1024)
                    var total = 0L
                    while (true) {
                        val read = input.read(buffer)
                        if (read <= 0) break
                        total += read
                        if (total > MAX_TORRENT_BYTES) {
                            outFile.delete()
                            return null
                        }
                        output.write(buffer, 0, read)
                    }
                }
            } ?: return null
            if (outFile.length() <= 0L) {
                outFile.delete()
                return null
            }
            outFile.absolutePath
        } catch (_: Exception) {
            null
        }
    }

    fun cachedMagnetFile(context: Context, magnetUrl: String): File? {
        val hash = TorrentEngine.parseMagnet(magnetUrl).infoHash.lowercase().trim()
        if (hash.length != 40) return null
        val file = File(torrentsCacheDir(context), "magnet_$hash.torrent")
        return if (file.exists() && file.length() > 0L) file else null
    }

    fun resolveTorrentInfo(
        context: Context,
        source: String,
        referer: String? = null,
        extraHeaders: Map<String, String> = emptyMap()
    ): Pair<TorrentInfo, File?>? {
        val trimmed = source.trim()
        if (trimmed.isEmpty()) return null
        val dir = torrentsCacheDir(context)

        // 1. Local path or file:// URI
        val localPath = if (trimmed.startsWith("file://", true)) Uri.parse(trimmed).path else trimmed
        if (localPath != null && !trimmed.startsWith("http://", true) &&
            !trimmed.startsWith("https://", true) && !trimmed.startsWith("magnet:", true)
        ) {
            val file = File(localPath)
            if (file.exists() && file.isFile) {
                return runCatching { TorrentInfo(file) to file }.getOrNull()
            }
            return null
        }

        // 2. Remote HTTP(S) .torrent URL
        if (trimmed.startsWith("http://", true) || trimmed.startsWith("https://", true)) {
            return fetchHttpTorrent(dir, trimmed, referer, extraHeaders)
        }

        // 3. Magnet URI via cached metadata or live libtorrent DHT/peer fetch
        if (trimmed.startsWith("magnet:", true)) {
            val existing = cachedMagnetFile(context, trimmed)
            if (existing != null) {
                val cachedTi = runCatching { TorrentInfo(existing) }.getOrNull()
                if (cachedTi != null) return cachedTi to existing
            }
            TorrentSessionManager.acquire()
            return try {
                val bytes = TorrentSessionManager.session.fetchMagnet(trimmed, 20, dir)
                if (bytes == null || bytes.isEmpty()) return null
                val ti = TorrentInfo.bdecode(bytes)
                val hash = ti.infoHash().toHex().lowercase()
                val out = File(dir, "magnet_$hash.torrent")
                runCatching { out.writeBytes(bytes) }
                ti to out
            } catch (_: Exception) {
                null
            } finally {
                TorrentSessionManager.release()
            }
        }
        return null
    }

    private fun fetchHttpTorrent(
        dir: File,
        url: String,
        referer: String?,
        extraHeaders: Map<String, String>
    ): Pair<TorrentInfo, File?>? {
        return try {
            val req = Request.Builder().url(url).apply {
                extraHeaders.forEach { (k, v) -> if (k.isNotBlank()) header(k, v) }
                if (!extraHeaders.containsKey("User-Agent")) {
                    header("User-Agent", "Mozilla/5.0 (Android; Mobile; rv:144.0) Gecko/144.0 Firefox/144.0")
                }
                if (!referer.isNullOrBlank() && !extraHeaders.containsKey("Referer")) {
                    header("Referer", referer)
                }
            }.build()

            httpClient.newCall(req).execute().use { resp ->
                if (!resp.isSuccessful) return null
                val body = resp.body ?: return null
                if (body.contentLength() > MAX_TORRENT_BYTES) return null
                val bytes = body.bytes()
                if (bytes.isEmpty() || bytes.size > MAX_TORRENT_BYTES) return null
                val ti = TorrentInfo.bdecode(bytes)
                val hash = ti.infoHash().toHex().lowercase()
                val out = File(dir, "http_$hash.torrent")
                runCatching { out.writeBytes(bytes) }
                ti to out
            }
        } catch (_: Exception) {
            null
        }
    }

    fun inspect(
        context: Context,
        source: String,
        referer: String? = null,
        extraHeaders: Map<String, String> = emptyMap()
    ): Map<String, Any?>? {
        val (ti, cachedFile) = resolveTorrentInfo(context, source, referer, extraHeaders) ?: return null
        val fs = ti.files()
        val count = fs.numFiles()
        val files = ArrayList<Map<String, Any?>>(count)
        var wantedTotal = 0L
        for (i in 0 until count) {
            if (fs.padFileAt(i)) continue
            val size = fs.fileSize(i).coerceAtLeast(0L)
            wantedTotal += size
            files.add(
                mapOf(
                    "index" to i,
                    "name" to (fs.fileName(i) ?: "file_$i"),
                    "path" to (fs.filePath(i) ?: fs.fileName(i) ?: "file_$i"),
                    "sizeBytes" to size
                )
            )
        }
        return mapOf(
            "name" to (ti.name().ifBlank { "Torrent Download" }),
            "infoHash" to ti.infoHash().toHex(),
            "totalBytes" to (if (wantedTotal > 0L) wantedTotal else ti.totalSize()),
            "cachedPath" to cachedFile?.absolutePath,
            "files" to files
        )
    }
}
