package com.dab.browser

import android.util.Log
import okhttp3.Headers
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.Response
import java.io.IOException
import java.io.InputStream
import java.net.URL
import java.net.URLDecoder
import java.text.SimpleDateFormat
import java.util.Locale
import java.util.concurrent.TimeUnit
import java.util.regex.Pattern

data class ProbeResult(
    val finalUrl: String,
    val contentLength: Long,
    val supportsRanges: Boolean,
    val contentType: String?,
    val suggestedFileName: String?,
    val errorMessage: String? = null
) {
    fun toMap(): Map<String, Any?> = mapOf(
        "finalUrl" to finalUrl, "contentLength" to contentLength,
        "supportsRanges" to supportsRanges, "contentType" to contentType,
        "suggestedFileName" to suggestedFileName, "errorMessage" to errorMessage
    )
}

class StreamResponse(
    val code: Int,
    val headers: Headers,
    val byteStream: InputStream,
    val finalUrl: String,
    private val rawResponse: Response
) : AutoCloseable {
    fun header(name: String): String? = headers[name]
    override fun close() {
        try { byteStream.close() } catch (_: Exception) {}
        rawResponse.close()
    }
}

object DownloadHttpHelper {
    private const val TAG = "DownloadHttp"
    const val USER_AGENT = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36"
    // Must match the Snaptube ClientConfig that minted the URL — googlevideo 403s mismatches.
    const val ANDROID_YT_USER_AGENT = "com.google.android.youtube/20.10.38 (Linux; U; Android 14) gzip"
    const val ANDROID_VR_USER_AGENT = "com.google.android.apps.youtube.vr.oculus/1.65.10 (Linux; U; Android 12L; eureka-user Build/SQ3A.220605.009.A1) gzip"
    const val TVHTML5_USER_AGENT = "Mozilla/5.0 (ChromiumStylePlatform) Cobalt/Version"
    const val IOS_YT_USER_AGENT = "com.google.ios.youtube/21.26.4 (iPhone16,2; U; CPU iOS 18_3_2 like Mac OS X;)"
    const val VISIONOS_YT_USER_AGENT = "com.google.visionos.youtube/1.02(RealityDevice14,1; U; CPU visionOS 25_6_0 like Mac OS X;)"

    /** Set by GeckoRuntimeProvider: the browser's real UA. Web-session URLs
     *  (sniffed from the page's own player) must be fetched with this. */
    @Volatile var browserUserAgent: String? = null

    /** True when the URL comes from the browser's own player session (sniffed
     *  from the page). These must be sliced with a range= URL param like the
     *  player does; Range headers/open-ended requests get 403. */
    fun isWebSessionUrl(url: String): Boolean =
        url.contains("c=MWEB") || url.contains("c=WEB") || url.contains("pot=")

    val client: OkHttpClient by lazy {
        OkHttpClient.Builder()
            .dns(DownloadDns)
            .connectTimeout(15, TimeUnit.SECONDS)
            .readTimeout(30, TimeUnit.SECONDS)
            .followRedirects(false)
            .followSslRedirects(false)
            .build()
    }

    fun parseHeadersJson(json: String?): Map<String, String> {
        if (json.isNullOrBlank()) return emptyMap()
        return try {
            val obj = org.json.JSONObject(json)
            val out = LinkedHashMap<String, String>()
            obj.keys().forEach { k ->
                val v = obj.optString(k, "").trim()
                if (k.isNotBlank() && v.isNotEmpty()) out[k.trim()] = v
            }
            out
        } catch (_: Exception) { emptyMap() }
    }

    private fun headerIgnoreCase(headers: Map<String, String>, name: String): String? =
        headers.entries.firstOrNull { it.key.equals(name, ignoreCase = true) }?.value

    fun openStream(
        urlStr: String,
        rangeHeader: String? = null,
        referer: String? = null,
        method: String = "GET",
        extraHeaders: Map<String, String> = emptyMap()
    ): StreamResponse {
        var current = urlStr
        val originHost = try { URL(urlStr).host.lowercase(Locale.ROOT) } catch (_: Exception) { "" }
        for (hop in 0 until 8) {
            val host = try { URL(current).host.lowercase(Locale.ROOT) } catch (_: Exception) { "" }
            val isYt = host.contains("googlevideo.com")
            val sameOriginHost = originHost.isEmpty() || host == originHost
            // Pick the UA of the InnerTube client that minted this URL (its c= param).
            // Order matters: c=ANDROID_VR also contains c=ANDROID.
            val capturedUa = if (!isYt) headerIgnoreCase(extraHeaders, "User-Agent") else null
            val ua = when {
                current.contains("c=VISIONOS") -> VISIONOS_YT_USER_AGENT
                current.contains("c=ANDROID_VR") -> ANDROID_VR_USER_AGENT
                isYt && current.contains("c=ANDROID") -> ANDROID_YT_USER_AGENT
                current.contains("c=TVHTML5") -> TVHTML5_USER_AGENT
                current.contains("c=IOS") -> IOS_YT_USER_AGENT
                current.contains("c=WEB") || current.contains("c=MWEB") -> browserUserAgent ?: USER_AGENT
                isYt -> IOS_YT_USER_AGENT
                !capturedUa.isNullOrBlank() -> capturedUa
                else -> USER_AGENT
            }
            val capturedRef = if (!isYt) headerIgnoreCase(extraHeaders, "Referer") else null
            val ref = when {
                isYt || referer?.contains("googlevideo.com") == true -> null
                !referer.isNullOrBlank() -> referer
                !capturedRef.isNullOrBlank() -> capturedRef
                host.isNotEmpty() -> "https://$host/"
                else -> null
            }

            val reqBuilder = Request.Builder()
                .url(current)
                .method(method, null)
                .header("User-Agent", ua)
                .header("Accept", "*/*")
                .header("Accept-Encoding", "identity")
            if (!isYt) {
                for ((k, v) in extraHeaders) {
                    val lk = k.lowercase(Locale.ROOT)
                    if (lk in setOf("user-agent", "referer", "range", "host", "content-length", "connection", "accept-encoding")) continue
                    if (host.contains("youtube.com") && lk == "cookie") continue
                    // Never forward credentials to a redirect target on another host.
                    if (!sameOriginHost && lk in setOf("cookie", "authorization", "proxy-authorization")) continue
                    reqBuilder.header(k, v)
                }
            }
            if (isYt || host.contains("youtube.com")) reqBuilder.header("Cookie", "SOCS=CAE=")
            if (ref != null) reqBuilder.header("Referer", ref)
            if (rangeHeader != null) reqBuilder.header("Range", rangeHeader)

            val response = client.newCall(reqBuilder.build()).execute()
            val code = response.code
            val itag = if (isYt) current.substringAfter("itag=", "").substringBefore("&") else ""
            val itagStr = if (itag.isNotEmpty()) " (itag=$itag)" else ""
            Log.d(TAG, "Hop $hop: $host$itagStr -> HTTP $code (Range: $rangeHeader)")

            if (code in 300..399) {
                val loc = response.header("Location") ?: break
                val next = if (loc.startsWith("http://", ignoreCase = true) ||
                    loc.startsWith("https://", ignoreCase = true)
                ) {
                    loc
                } else {
                    URL(URL(current), loc).toString()
                }
                response.close()
                // Never follow a redirect that downgrades the current HTTPS hop to cleartext.
                if (current.startsWith("https://", ignoreCase = true) &&
                    !next.startsWith("https://", ignoreCase = true)
                ) {
                    throw IOException("Refusing insecure redirect from HTTPS to $next")
                }
                if (!next.startsWith("http://", ignoreCase = true) &&
                    !next.startsWith("https://", ignoreCase = true)
                ) {
                    throw IOException("Unsupported redirect scheme: $next")
                }
                current = next
                continue
            }

            val body = response.body ?: throw IOException("HTTP $code with empty response body from $current")
            return StreamResponse(code, response.headers, body.byteStream(), current, response)
        }
        throw IOException("Too many redirects (>8) while connecting to $urlStr")
    }

    fun probeUrl(urlStr: String, referer: String? = null, extraHeaders: Map<String, String> = emptyMap()): ProbeResult = try {
        val isYt = urlStr.contains("googlevideo.com")
        if (isYt) {
            val clenParam = Regex("[?&]clen=(\\d+)").find(urlStr)?.groupValues?.get(1)?.toLongOrNull() ?: -1L
            if (clenParam > 0) {
                return ProbeResult(urlStr, clenParam, true, "video/mp4", null, null)
            }
        }
        val webSession = isWebSessionUrl(urlStr)
        val range = if (isYt || webSession) null else "bytes=0-255"
        val stream = openStream(urlStr, rangeHeader = range, referer = referer, method = "GET", extraHeaders = extraHeaders)
        stream.use { s ->
            val finalUrl = s.finalUrl
            var cType = s.header("Content-Type")?.lowercase(Locale.ROOT)
            val code = s.code
            val cr = s.header("Content-Range")
            val crTotal = cr?.substringAfterLast("/")?.trim()?.toLongOrNull()?.takeIf { it > 0 }
            val contentLen = s.header("Content-Length")?.toLongOrNull() ?: -1L
            val parsedLen = when {
                crTotal != null -> crTotal
                code == 206 -> if (contentLen > 256) contentLen else -1L
                code in 200..299 -> contentLen
                else -> -1L
            }

            var htmlError: String? = null
            if (!isYt && code in 200..299 && (cType == null || cType.contains("text/plain") || cType.contains("octet-stream"))) {
                try {
                    val buf = ByteArray(256)
                    val read = s.byteStream.read(buf)
                    if (read > 0) {
                        val head = String(buf, 0, read, Charsets.UTF_8).trim().uppercase(Locale.ROOT)
                        when {
                            head.contains("#EXTM3U") -> cType = "application/x-mpegurl"
                            head.startsWith("<?XML") && (head.contains("MEDIAPRESENTATIONDURATION") || head.contains("<ADAPTATIONSET")) -> cType = "application/dash+xml"
                            head.startsWith("<!DOCTYPE HTML") || head.startsWith("<HTML") || head.startsWith("<HEAD") || head.startsWith("<BODY") -> {
                                htmlError = "Server returned a webpage instead of a file."
                                cType = "text/html"
                            }
                        }
                    }
                } catch (_: Exception) {}
            }

            val len = if (parsedLen <= 0 && code in 200..399) {
                try {
                    openStream(finalUrl, referer = referer, method = "HEAD", extraHeaders = extraHeaders).use { h ->
                        h.header("Content-Length")?.toLongOrNull() ?: parsedLen
                    }
                } catch (_: Exception) { parsedLen }
            } else parsedLen

            val supportsRanges = code == 206 || code == 416 || s.header("Accept-Ranges")?.contains("bytes", true) == true
            val cd = s.header("Content-Disposition")
            val fileName = parseContentDisposition(cd)
            ProbeResult(finalUrl, len, supportsRanges, cType, fileName, htmlError ?: if (code >= 400) "HTTP $code" else null)
        }
    } catch (e: Exception) {
        Log.e(TAG, "probeUrl failed for $urlStr: ${e.message}", e)
        ProbeResult(urlStr, -1L, false, null, null, e.message ?: "Probe failed")
    }

    fun validateRangeResponse(resp: StreamResponse, expectedStart: Long, isRangedRequest: Boolean): Boolean {
        val code = resp.code
        if (!isRangedRequest) return code in 200..299
        if (code != 206) return expectedStart == 0L && code in 200..299
        val cr = resp.header("Content-Range") ?: return true
        val matcher = Pattern.compile("bytes\\s+(\\d+)-(\\d+)/").matcher(cr)
        if (matcher.find()) {
            val start = matcher.group(1)?.toLongOrNull() ?: return true
            return start == expectedStart
        }
        return true
    }

    fun parseRetryAfter(header: String?): Long? {
        if (header.isNullOrBlank()) return null
        header.trim().toLongOrNull()?.let { return (it * 1000L).coerceIn(1000L, 120000L) }
        try {
            val format = SimpleDateFormat("EEE, dd MMM yyyy HH:mm:ss zzz", Locale.US)
            val date = format.parse(header.trim())
            if (date != null) return (date.time - System.currentTimeMillis()).coerceIn(1000L, 120000L)
        } catch (_: Exception) {}
        return null
    }

    private fun parseContentDisposition(header: String?): String? {
        if (header.isNullOrBlank()) return null
        val uMatcher = Pattern.compile("filename\\*\\s*=\\s*(?:UTF-8''|utf-8'')([^;]+)", Pattern.CASE_INSENSITIVE).matcher(header)
        if (uMatcher.find()) {
            val raw = uMatcher.group(1)?.trim()?.replace("\"", "") ?: ""
            return try { URLDecoder.decode(raw, "UTF-8") } catch (_: Exception) { raw }
        }
        val sMatcher = Pattern.compile("filename\\s*=\\s*\"([^\"]+)\"|filename\\s*=\\s*([^; ]+)", Pattern.CASE_INSENSITIVE).matcher(header)
        if (sMatcher.find()) {
            val raw = (sMatcher.group(1) ?: sMatcher.group(2) ?: "").trim().replace("\"", "")
            return try { URLDecoder.decode(raw, "UTF-8") } catch (_: Exception) { raw }
        }
        return null
    }
}
