package com.dab.browser

enum class DownloadStatus {
    PENDING,
    QUEUED,
    CONNECTING,
    DOWNLOADING,
    PAUSED,
    COMPLETED,
    FAILED,
    CANCELED,
    LINK_EXPIRED
}

class LinkExpiredException(msg: String = "LINK_EXPIRED") : Exception(msg)

/** Server ignored/rejected a byte-range request; the engine should restart as one stream. */
class RangeUnsupportedException(msg: String = "Server lacks range support") : Exception(msg)

/** Server returned HTTP 429; reduce concurrent segment streams while preserving progress. */
class RateLimitedException(msg: String = "HTTP 429", val retryAfterMs: Long? = null) : Exception(msg)

data class DownloadSegment(
    val index: Int,
    val startByte: Long,
    val endByte: Long,
    @Volatile var downloadedBytes: Long = 0L,
    @Volatile var ended: Boolean = false
) {
    val totalBytes: Long get() = if (endByte != Long.MAX_VALUE && endByte >= startByte) (endByte - startByte + 1) else 0L
    val isFinished: Boolean get() = ended || (endByte != Long.MAX_VALUE && downloadedBytes >= totalBytes)
}

data class DownloadTask(
    val id: String,
    @Volatile var url: String,
    @Volatile var destinationPath: String,
    val segmentsCount: Int = 8,
    @Volatile var totalBytes: Long = -1L,
    @Volatile var downloadedBytes: Long = 0L,
    @Volatile var speedBytesPerSec: Long = 0L,
    @Volatile var speedLimitBytesPerSec: Long = 0L,
    @Volatile var uploadSpeedBytesPerSec: Long = 0L,
    @Volatile var uploadLimitBytesPerSec: Long = 0L,
    @Volatile var elapsedMs: Long = 0L,
    @Volatile var activeStartMs: Long = 0L,
    @Volatile var status: DownloadStatus = DownloadStatus.PENDING,
    @Volatile var errorMessage: String? = null,
    val isTorrent: Boolean = false,
    @Volatile var seeders: Int = 0,
    @Volatile var leechers: Int = 0,
    @Volatile var finalUrl: String? = null,
    @Volatile var resolvedContentType: String? = null,
    @Volatile var referer: String? = null,
    @Volatile var audioUrl: String? = null,
    @Volatile var audioBytes: Long = 0L,
    @Volatile var requestHeaders: String? = null,
    @Volatile var supportsRanges: Boolean? = null,
    @Volatile var forceSingleThread: Boolean = false,
    @Volatile var selectedFileIndicesJson: String? = null,
    @Volatile var createdAtMs: Long = System.currentTimeMillis(),
    val segments: MutableList<DownloadSegment> = mutableListOf()
) {
    val progress: Double
        get() = if (totalBytes > 0) (downloadedBytes.toDouble() / totalBytes.toDouble()).coerceIn(0.0, 1.0) else 0.0

    val etaSeconds: Long
        get() = if (speedBytesPerSec > 0 && totalBytes > downloadedBytes) {
            (totalBytes - downloadedBytes) / speedBytesPerSec
        } else 0L

    val currentElapsedSeconds: Long
        get() {
            val live = if (activeStartMs > 0L) (System.currentTimeMillis() - activeStartMs).coerceAtLeast(0L) else 0L
            return ((elapsedMs + live) / 1000L).coerceAtLeast(0L)
        }

    fun snapshotSegments(): List<DownloadSegment> = synchronized(segments) { segments.toList() }

    fun replaceSegments(newSegments: List<DownloadSegment>) = synchronized(segments) {
        segments.clear()
        segments.addAll(newSegments)
    }

    fun clearSegments() = synchronized(segments) { segments.clear() }

    fun addSegment(segment: DownloadSegment) = synchronized(segments) { segments.add(segment) }

    fun allSegmentsFinished(): Boolean =
        synchronized(segments) { segments.isNotEmpty() && segments.all { it.isFinished } }

    fun toMap(): Map<String, Any?> {
        val segmentList = synchronized(segments) {
            segments.map { seg ->
                if (seg.totalBytes > 0) {
                    (seg.downloadedBytes.toDouble() / seg.totalBytes.toDouble()).coerceIn(0.0, 1.0)
                } else 0.0
            }
        }
        val liveSegmentCount = synchronized(segments) { segments.size }
        return mapOf(
            "id" to id,
            "url" to url,
            "destinationPath" to destinationPath,
            "segmentsCount" to (if (liveSegmentCount > 0) liveSegmentCount else segmentsCount),
            "totalBytes" to totalBytes,
            "downloadedBytes" to downloadedBytes,
            "speedBytesPerSec" to speedBytesPerSec,
            "speedLimitBytesPerSec" to speedLimitBytesPerSec,
            "uploadSpeedBytesPerSec" to uploadSpeedBytesPerSec,
            "uploadLimitBytesPerSec" to uploadLimitBytesPerSec,
            "elapsedSeconds" to currentElapsedSeconds,
            "progress" to progress,
            "etaSeconds" to etaSeconds,
            "status" to status.name.lowercase(),
            "errorMessage" to errorMessage,
            "isTorrent" to isTorrent,
            "seeders" to seeders,
            "leechers" to leechers,
            "finalUrl" to finalUrl,
            "resolvedContentType" to resolvedContentType,
            "referer" to referer,
            "audioUrl" to audioUrl,
            "audioBytes" to audioBytes,
            "requestHeaders" to requestHeaders,
            "supportsRanges" to supportsRanges,
            "selectedFileIndices" to selectedFileIndicesJson,
            "createdAtMs" to createdAtMs,
            "segmentProgresses" to segmentList
        )
    }
}

data class MuxResult(
    val success: Boolean,
    val reason: String? = null,
    val videoTracks: Int = 0,
    val audioTracks: Int = 0
)

