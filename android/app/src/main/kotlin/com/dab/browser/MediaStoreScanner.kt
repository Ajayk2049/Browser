package com.dab.browser

import android.content.Context
import android.media.MediaScannerConnection
import android.util.Log
import android.webkit.MimeTypeMap
import java.io.File
import java.util.Locale

/**
 * Indexes newly completed downloads into Android's MediaStore so gallery,
 * Telegram, WhatsApp, and media pickers show them immediately.
 */
object MediaStoreScanner {
    private const val TAG = "MediaScan"

    private val fallbackMimeTypes = mapOf(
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
        "heic" to "image/heif",
        "heif" to "image/heif",
        "pdf" to "application/pdf",
    )

    fun scan(context: Context, destinationPath: String) {
        if (destinationPath.isBlank()) return
        val target = File(destinationPath)
        if (!target.exists()) return

        val files = if (target.isDirectory) {
            target.walkTopDown()
                .filter {
                    it.isFile &&
                        !it.name.endsWith(".part", ignoreCase = true) &&
                        !it.name.endsWith(".tmp", ignoreCase = true)
                }
                .toList()
        } else {
            listOf(target)
        }
        if (files.isEmpty()) return

        val paths = Array(files.size) { i -> files[i].absolutePath }
        val mimeTypes = Array(files.size) { i -> resolveMimeType(files[i].name) }

        try {
            MediaScannerConnection.scanFile(
                context.applicationContext,
                paths,
                mimeTypes
            ) { path, uri ->
                Log.d(TAG, "Indexed $path -> $uri")
            }
        } catch (e: Exception) {
            Log.w(TAG, "Failed to scan completed download: ${e.message}")
        }
    }

    private fun resolveMimeType(fileName: String): String? {
        val ext = fileName.substringAfterLast('.', "").lowercase(Locale.ROOT)
        if (ext.isEmpty()) return null
        return fallbackMimeTypes[ext]
            ?: MimeTypeMap.getSingleton().getMimeTypeFromExtension(ext)
    }
}
