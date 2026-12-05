package com.dab.browser

import android.app.Activity
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import android.os.Bundle
import android.os.CancellationSignal
import android.os.Environment
import android.os.ParcelFileDescriptor
import android.print.PageRange
import android.print.PrintAttributes
import android.print.PrintDocumentAdapter
import android.print.PrintDocumentInfo
import android.print.PrintManager
import android.util.Base64
import androidx.core.content.FileProvider
import androidx.core.content.pm.ShortcutInfoCompat
import androidx.core.content.pm.ShortcutManagerCompat
import androidx.core.graphics.drawable.IconCompat
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import okhttp3.OkHttpClient
import okhttp3.Request
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream
import java.io.InputStream
import java.util.concurrent.TimeUnit

/**
 * Native helpers for page actions: copying image content to clipboard,
 * saving PDF exports, invoking Android Print, and pinning website shortcuts.
 */
object BrowserPageActionHelper {

    private val httpClient: OkHttpClient by lazy {
        OkHttpClient.Builder()
            .connectTimeout(10, TimeUnit.SECONDS)
            .readTimeout(15, TimeUnit.SECONDS)
            .followRedirects(true)
            .build()
    }

    suspend fun copyImageToClipboard(context: Context, imageUrl: String): Boolean =
        withContext(Dispatchers.IO) {
            val trimmed = imageUrl.trim()
            if (trimmed.isEmpty()) return@withContext false

            val cacheFolder = File(context.cacheDir, "copied_images").apply {
                if (!exists()) mkdirs()
            }
            // Keep cache tidy by pruning older temporary copied images.
            cacheFolder.listFiles()?.sortedByDescending { it.lastModified() }?.drop(5)?.forEach {
                runCatching { it.delete() }
            }

            val bytesAndExt = fetchImageBytes(trimmed) ?: return@withContext false
            val (bytes, ext) = bytesAndExt
            if (bytes.isEmpty()) return@withContext false

            val outFile = File(cacheFolder, "img_${System.currentTimeMillis()}.$ext")
            FileOutputStream(outFile).use { it.write(bytes) }

            val contentUri = FileProvider.getUriForFile(
                context,
                "${context.packageName}.fileprovider",
                outFile
            )

            withContext(Dispatchers.Main) {
                val cm = context.getSystemService(Context.CLIPBOARD_SERVICE) as? ClipboardManager
                    ?: return@withContext false
                val clip = ClipData.newUri(context.contentResolver, "Copied image", contentUri)
                cm.setPrimaryClip(clip)
                true
            }
        }

    private fun fetchImageBytes(url: String): Pair<ByteArray, String>? {
        if (url.startsWith("data:", ignoreCase = true)) {
            val comma = url.indexOf(',')
            if (comma <= 0) return null
            val header = url.substring(5, comma)
            if (!header.contains(";base64", ignoreCase = true)) return null
            val mime = header.substringBefore(';').lowercase()
            val ext = extensionFromMime(mime)
            val decoded = runCatching { Base64.decode(url.substring(comma + 1), Base64.DEFAULT) }.getOrNull()
                ?: return null
            return decoded to ext
        }

        val req = Request.Builder()
            .url(url)
            .header("User-Agent", "Mozilla/5.0 (Android 14; Mobile) Gecko/144.0 Firefox/144.0")
            .build()
        return runCatching {
            httpClient.newCall(req).execute().use { resp ->
                if (!resp.isSuccessful) return@use null
                val bodyBytes = resp.body?.bytes() ?: return@use null
                val mime = resp.header("Content-Type")?.substringBefore(';')?.trim()?.lowercase().orEmpty()
                val ext = if (mime.startsWith("image/")) extensionFromMime(mime) else extensionFromUrl(url)
                bodyBytes to ext
            }
        }.getOrNull()
    }

    private fun extensionFromMime(mime: String): String = when {
        mime.contains("png") -> "png"
        mime.contains("webp") -> "webp"
        mime.contains("gif") -> "gif"
        mime.contains("bmp") -> "bmp"
        else -> "jpg"
    }

    private fun extensionFromUrl(url: String): String {
        val clean = url.substringBefore('?').substringBefore('#').lowercase()
        return when {
            clean.endsWith(".png") -> "png"
            clean.endsWith(".webp") -> "webp"
            clean.endsWith(".gif") -> "gif"
            else -> "jpg"
        }
    }

    suspend fun savePdfToDownloads(context: Context, pdfStream: InputStream, rawTitle: String): String? =
        withContext(Dispatchers.IO) {
            runCatching {
                val base = sanitizeFileName(rawTitle.ifBlank { "webpage" })
                val fileName = if (base.endsWith(".pdf", ignoreCase = true)) base else "$base.pdf"
                val publicDir = Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS)
                val dabFolder = File(publicDir, "Dab Browser").apply { if (!exists()) mkdirs() }
                val dest = uniqueFile(dabFolder, fileName)

                pdfStream.use { input ->
                    FileOutputStream(dest).use { out ->
                        input.copyTo(out)
                        out.flush()
                    }
                }
                MediaStoreScanner.scan(context.applicationContext, dest.absolutePath)
                dest.name
            }.getOrNull()
        }

    suspend fun printPdfStream(activity: Activity, pdfStream: InputStream, rawTitle: String): Boolean =
        withContext(Dispatchers.IO) {
            val tempFile = runCatching {
                val printDir = File(activity.cacheDir, "print_jobs").apply { if (!exists()) mkdirs() }
                val out = File(printDir, "print_${System.currentTimeMillis()}.pdf")
                pdfStream.use { input ->
                    FileOutputStream(out).use { fos ->
                        input.copyTo(fos)
                        fos.flush()
                    }
                }
                out
            }.getOrNull() ?: return@withContext false

            withContext(Dispatchers.Main) {
                val printManager = activity.getSystemService(Context.PRINT_SERVICE) as? PrintManager
                    ?: return@withContext false
                val jobName = rawTitle.trim().ifEmpty { "Dab Browser Page" }
                printManager.print(jobName, PdfFilePrintAdapter(tempFile, jobName), null)
                true
            }
        }

    suspend fun addToHomeScreen(context: Context, url: String, rawTitle: String): String {
        val cleanUrl = url.trim()
        if (cleanUrl.isEmpty()) return "invalid"
        if (!ShortcutManagerCompat.isRequestPinShortcutSupported(context)) return "unsupported"

        val label = rawTitle.trim().ifEmpty {
            runCatching { Uri.parse(cleanUrl).host.orEmpty() }.getOrDefault("").ifEmpty { cleanUrl }
        }
        val favicon = fetchFaviconBitmap(cleanUrl)
        val icon = if (favicon != null) {
            IconCompat.createWithBitmap(favicon)
        } else {
            IconCompat.createWithResource(context, R.mipmap.ic_launcher)
        }

        val launchIntent = Intent(Intent.ACTION_VIEW, Uri.parse(cleanUrl), context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val shortcutId = "site_${cleanUrl.hashCode()}"
        val shortcut = ShortcutInfoCompat.Builder(context, shortcutId)
            .setShortLabel(label.take(30))
            .setLongLabel(label.take(64))
            .setIcon(icon)
            .setIntent(launchIntent)
            .build()

        val requested = withContext(Dispatchers.Main) {
            ShortcutManagerCompat.requestPinShortcut(context, shortcut, null)
        }
        return if (requested) "requested" else "unsupported"
    }

    private suspend fun fetchFaviconBitmap(pageUrl: String): Bitmap? = withContext(Dispatchers.IO) {
        val uri = runCatching { Uri.parse(pageUrl) }.getOrNull() ?: return@withContext null
        val host = uri.host ?: return@withContext null
        val scheme = uri.scheme ?: "https"
        val candidates = listOf(
            "$scheme://$host/apple-touch-icon.png",
            "$scheme://$host/favicon.ico",
        )
        for (candidate in candidates) {
            val bmp = runCatching {
                val req = Request.Builder().url(candidate).build()
                httpClient.newCall(req).execute().use { resp ->
                    if (!resp.isSuccessful) return@use null
                    val bytes = resp.body?.bytes() ?: return@use null
                    BitmapFactory.decodeByteArray(bytes, 0, bytes.size)
                }
            }.getOrNull()
            if (bmp != null) return@withContext bmp
        }
        null
    }

    private fun sanitizeFileName(raw: String): String {
        val cleaned = raw.replace(Regex("[\\\\/:*?\"<>|\\r\\n\\t]+"), "_").trim('_', ' ')
        return if (cleaned.isEmpty()) "webpage" else cleaned.take(80)
    }

    private fun uniqueFile(dir: File, name: String): File {
        val dot = name.lastIndexOf('.')
        val stem = if (dot > 0) name.substring(0, dot) else name
        val ext = if (dot > 0) name.substring(dot) else ""
        var candidate = File(dir, name)
        var n = 1
        while (candidate.exists()) {
            candidate = File(dir, "$stem ($n)$ext")
            n++
        }
        return candidate
    }

    private class PdfFilePrintAdapter(
        private val file: File,
        private val docName: String
    ) : PrintDocumentAdapter() {
        override fun onLayout(
            oldAttributes: PrintAttributes?,
            newAttributes: PrintAttributes,
            cancellationSignal: CancellationSignal?,
            callback: LayoutResultCallback,
            extras: Bundle?
        ) {
            if (cancellationSignal?.isCanceled == true) {
                callback.onLayoutCancelled()
                return
            }
            val info = PrintDocumentInfo.Builder(
                if (docName.endsWith(".pdf", true)) docName else "$docName.pdf"
            )
                .setContentType(PrintDocumentInfo.CONTENT_TYPE_DOCUMENT)
                .setPageCount(PrintDocumentInfo.PAGE_COUNT_UNKNOWN)
                .build()
            callback.onLayoutFinished(info, true)
        }

        override fun onWrite(
            pages: Array<out PageRange>?,
            destination: ParcelFileDescriptor?,
            cancellationSignal: CancellationSignal?,
            callback: WriteResultCallback
        ) {
            if (cancellationSignal?.isCanceled == true) {
                callback.onWriteCancelled()
                return
            }
            if (destination == null) {
                callback.onWriteFailed("Missing print destination")
                return
            }
            runCatching {
                FileInputStream(file).use { input ->
                    FileOutputStream(destination.fileDescriptor).use { output ->
                        input.copyTo(output)
                    }
                }
            }.onSuccess {
                callback.onWriteFinished(arrayOf(PageRange.ALL_PAGES))
            }.onFailure { err ->
                callback.onWriteFailed(err.message ?: "Print write error")
            }
        }

        override fun onFinish() {
            runCatching { file.delete() }
        }
    }
}
