package com.dab.browser

import android.content.ClipData
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.webkit.MimeTypeMap
import androidx.core.content.FileProvider
import java.io.File
import java.util.Locale

/**
 * Inspects completed download files/folders and launches Android's share sheet
 * with FileProvider content:// URIs for single or multiple files.
 */
object DownloadShareHelper {
    private val extraMimeTypes = mapOf(
        "mp4" to "video/mp4",
        "m4v" to "video/mp4",
        "mkv" to "video/x-matroska",
        "webm" to "video/webm",
        "mov" to "video/quicktime",
        "avi" to "video/x-msvideo",
        "ts" to "video/mp2t",
        "3gp" to "video/3gpp",
        "mp3" to "audio/mpeg",
        "m4a" to "audio/mp4",
        "aac" to "audio/mp4",
        "opus" to "audio/opus",
        "ogg" to "audio/ogg",
        "flac" to "audio/flac",
        "wav" to "audio/wav",
        "jpg" to "image/jpeg",
        "jpeg" to "image/jpeg",
        "png" to "image/png",
        "webp" to "image/webp",
        "gif" to "image/gif",
        "pdf" to "application/pdf",
        "apk" to "application/vnd.android.package-archive",
        "zip" to "application/zip",
        "torrent" to "application/x-bittorrent"
    )

    fun listDownloadFiles(destinationPath: String): List<Map<String, Any>> {
        if (destinationPath.isBlank()) return emptyList()
        val target = File(destinationPath)
        if (!target.exists()) return emptyList()

        if (target.isFile) {
            if (isTempPartFile(target.name)) return emptyList()
            return listOf(
                mapOf(
                    "path" to target.absolutePath,
                    "name" to target.name,
                    "relativePath" to target.name,
                    "sizeBytes" to target.length()
                )
            )
        }

        val rootPath = target.absolutePath.trimEnd(File.separatorChar) + File.separatorChar
        return target.walkTopDown()
            .filter { it.isFile && !isTempPartFile(it.name) && it.length() > 0L }
            .sortedBy { it.absolutePath.lowercase(Locale.ROOT) }
            .map { file ->
                val rel = file.absolutePath.removePrefix(rootPath)
                mapOf(
                    "path" to file.absolutePath,
                    "name" to file.name,
                    "relativePath" to rel,
                    "sizeBytes" to file.length()
                )
            }
            .toList()
    }

    fun shareFiles(context: Context, paths: List<String>, title: String?): Boolean {
        val existingFiles = paths
            .mapNotNull { it.trim().takeIf(String::isNotEmpty)?.let(::File) }
            .filter { it.exists() && it.isFile }
        if (existingFiles.isEmpty()) return false

        val authority = "${context.packageName}.fileprovider"
        val uris = ArrayList<Uri>(existingFiles.size)
        for (file in existingFiles) {
            val uri = runCatching { FileProvider.getUriForFile(context, authority, file) }.getOrNull()
                ?: continue
            uris.add(uri)
        }
        if (uris.isEmpty()) return false

        val shareIntent = if (uris.size == 1) {
            val mime = resolveMimeType(existingFiles.first().name)
            Intent(Intent.ACTION_SEND).apply {
                type = mime
                putExtra(Intent.EXTRA_STREAM, uris.first())
                clipData = ClipData.newRawUri(existingFiles.first().name, uris.first())
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
        } else {
            val mime = resolveCommonMimeType(existingFiles)
            val clip = ClipData.newRawUri(existingFiles.first().name, uris.first())
            for (i in 1 until uris.size) {
                clip.addItem(ClipData.Item(uris[i]))
            }
            Intent(Intent.ACTION_SEND_MULTIPLE).apply {
                type = mime
                putParcelableArrayListExtra(Intent.EXTRA_STREAM, uris)
                clipData = clip
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
        }

        val chooserTitle = title?.takeIf { it.isNotBlank() } ?: "Share"
        val chooser = Intent.createChooser(shareIntent, chooserTitle).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        return runCatching {
            context.startActivity(chooser)
            true
        }.getOrDefault(false)
    }

    private fun isTempPartFile(name: String): Boolean {
        val lower = name.lowercase(Locale.ROOT)
        return lower.endsWith(".part") || lower.endsWith(".tmp")
    }

    private fun resolveMimeType(fileName: String): String {
        val ext = fileName.substringAfterLast('.', "").lowercase(Locale.ROOT)
        if (ext.isEmpty()) return "*/*"
        return extraMimeTypes[ext]
            ?: MimeTypeMap.getSingleton().getMimeTypeFromExtension(ext)
            ?: "*/*"
    }

    private fun resolveCommonMimeType(files: List<File>): String {
        val mimes = files.map { resolveMimeType(it.name) }.distinct()
        if (mimes.size == 1) return mimes.first()
        val prefixes = mimes.map { it.substringBefore('/') }.distinct()
        return if (prefixes.size == 1 && prefixes.first() != "*") "${prefixes.first()}/*" else "*/*"
    }
}
