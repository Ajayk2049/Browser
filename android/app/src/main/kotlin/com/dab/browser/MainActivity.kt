package com.dab.browser

import android.Manifest
import android.util.Log
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.*
import android.content.pm.PackageManager
import android.net.Uri
import android.os.*
import android.provider.Settings
import android.view.autofill.AutofillManager
import androidx.core.app.ActivityCompat
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import androidx.core.view.WindowInsetsControllerCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.*
import kotlinx.coroutines.*
import org.mozilla.geckoview.StorageController
import java.io.File
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.atomic.AtomicInteger

class MainActivity : FlutterActivity() {
    companion object {
        const val EXTRA_RESOLVED_EXTERNAL_URL = "com.dab.browser.EXTRA_RESOLVED_EXTERNAL_URL"
        private val nextRequestCode = AtomicInteger(4000)
        private val pendingActivityResults = ConcurrentHashMap<Int, (Int, Intent?) -> Unit>()
        private val pendingPermissionRequests = ConcurrentHashMap<Int, (Boolean) -> Unit>()

        fun extractIncomingIntentUrl(context: Context, intent: Intent?): String? {
            if (intent?.action != Intent.ACTION_VIEW) return null
            val preResolved = intent.getStringExtra(EXTRA_RESOLVED_EXTERNAL_URL)?.trim()
            if (!preResolved.isNullOrEmpty()) return preResolved
            val uri = intent.data ?: return null
            val url = intent.dataString?.trim() ?: uri.toString().trim()
            if (url.startsWith("http://", true) ||
                url.startsWith("https://", true) ||
                url.startsWith("magnet:", true)
            ) {
                return url
            }
            val scheme = uri.scheme?.lowercase()
            if (scheme == "file") {
                val path = uri.path ?: return null
                return if (path.lowercase().endsWith(".torrent")) path else null
            }
            if (scheme == "content") {
                return TorrentMetadataHelper.extractContentTorrentIfApplicable(context, uri, intent.type)
            }
            return null
        }

        fun launchActivityForResult(
            activity: android.app.Activity,
            intent: Intent,
            onResult: (Int, Intent?) -> Unit
        ): Boolean {
            return try {
                val code = nextRequestCode.getAndIncrement()
                pendingActivityResults[code] = onResult
                activity.startActivityForResult(intent, code)
                true
            } catch (_: Exception) {
                false
            }
        }

        fun requestRuntimePermissions(
            activity: android.app.Activity,
            permissions: Array<out String>,
            onResult: (Boolean) -> Unit
        ) {
            val missing = permissions.filter {
                ContextCompat.checkSelfPermission(activity, it) != PackageManager.PERMISSION_GRANTED
            }.toTypedArray()
            if (missing.isEmpty()) {
                onResult(true)
                return
            }
            val code = nextRequestCode.getAndIncrement()
            pendingPermissionRequests[code] = onResult
            ActivityCompat.requestPermissions(activity, missing, code)
        }
    }
    private val methodChannelName = "com.dab/downloader"
    private val eventChannelName = "com.dab/downloads/updates"
    private var downloadService: DownloadService? = null
    private var isBound = false
    private var eventSink: EventChannel.EventSink? = null
    private var downloaderChannel: MethodChannel? = null
    private var extensionManager: ExtensionManager? = null
    private var pendingExternalUrl: String? = null

    private val connection = object : ServiceConnection {
        override fun onServiceConnected(name: ComponentName?, service: IBinder?) {
            downloadService = (service as DownloadService.LocalBinder).getService()
            isBound = true
        }
        override fun onServiceDisconnected(name: ComponentName?) {
            downloadService = null; isBound = false
        }
    }

    private fun ensureDownloadServiceBound() {
        if (!isBound) {
            val intent = Intent(this, DownloadService::class.java)
            startService(intent); bindService(intent, connection, Context.BIND_AUTO_CREATE)
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        extractIncomingIntentUrl(applicationContext, intent)?.let { pendingExternalUrl = it }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        flutterEngine.platformViewsController.registry.registerViewFactory("com.dab/geckoview", GeckoViewFactory(flutterEngine.dartExecutor.binaryMessenger))
        extensionManager = ExtensionManager(this, flutterEngine.dartExecutor.binaryMessenger)

        downloaderChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, methodChannelName)
        downloaderChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "warmupGecko" -> {
                    ensureDownloadServiceBound()
                    CoroutineScope(Dispatchers.Default).launch {
                        try { GeckoRuntimeProvider.get(applicationContext) } catch (_: Exception) {}
                    }
                    result.success(true)
                }
                "startDownload" -> {
                    if (!hasNotificationPermission()) {
                        ActivityCompat.requestPermissions(this, arrayOf(Manifest.permission.POST_NOTIFICATIONS), 101)
                    }
                    ensureDownloadServiceBound()
                    val id = call.argument<String>("taskId") ?: ""
                    val url = call.argument<String>("url") ?: ""
                    val dest = call.argument<String>("destinationPath") ?: ""
                    val segs = call.argument<Int>("segmentsCount") ?: 8
                    val startNow = call.argument<Boolean>("startNow") ?: true
                    val ref = call.argument<String>("referer")
                    val audioUrl = call.argument<String>("audioUrl")
                    val audioBytes = (call.argument<Number>("audioBytes"))?.toLong() ?: 0L
                    val totalBytes = (call.argument<Number>("totalBytes"))?.toLong() ?: -1L
                    val rawHeaders = call.argument<Any?>("requestHeaders")
                    val reqHeadersJson = when (rawHeaders) {
                        is String -> rawHeaders.takeIf { it.isNotBlank() }
                        is Map<*, *> -> org.json.JSONObject(rawHeaders.filterKeys { it != null }.mapKeys { it.key.toString() }.mapValues { it.value?.toString() ?: "" }).toString()
                        else -> null
                    }
                    val rawSelected = call.argument<List<*>>("selectedFileIndices")
                    val selectedFilesStr = rawSelected?.mapNotNull { (it as? Number)?.toInt() }?.joinToString(",")
                    if (id.isNotEmpty() && url.isNotEmpty() && dest.isNotEmpty()) {
                        val bound = downloadService
                        if (bound != null) {
                            bound.startDownload(id, url, dest, segs, startNow, ref, totalBytes, audioUrl, audioBytes, reqHeadersJson, selectedFilesStr)
                            result.success(true)
                        } else {
                            CoroutineScope(Dispatchers.Main).launch {
                                for (i in 0 until 30) {
                                    if (downloadService != null) break
                                    delay(100)
                                }
                                val service = downloadService
                                if (service == null) {
                                    result.success(false)
                                } else {
                                    service.startDownload(id, url, dest, segs, startNow, ref, totalBytes, audioUrl, audioBytes, reqHeadersJson, selectedFilesStr)
                                    result.success(true)
                                }
                            }
                        }
                    } else result.error("INVALID_ARGS", "Missing args", null)
                }
                "getPublicDownloadDirectory" -> {
                    val publicDir = Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS)
                    val dabFolder = File(publicDir, "Dab Browser")
                    if (!dabFolder.exists()) dabFolder.mkdirs()
                    for (sub in listOf("Videos", "Audio", "Documents", "Images", "Torrents", "Others")) {
                        val subDir = File(dabFolder, sub)
                        if (!subDir.exists()) subDir.mkdirs()
                    }
                    result.success(dabFolder.absolutePath)
                }
                "requestStoragePermission" -> {
                    if (Build.VERSION.SDK_INT <= Build.VERSION_CODES.S_V2) {
                        val hasRead = ContextCompat.checkSelfPermission(this, Manifest.permission.READ_EXTERNAL_STORAGE) == PackageManager.PERMISSION_GRANTED
                        val hasWrite = ContextCompat.checkSelfPermission(this, Manifest.permission.WRITE_EXTERNAL_STORAGE) == PackageManager.PERMISSION_GRANTED
                        if (!hasRead || !hasWrite) {
                            ActivityCompat.requestPermissions(this, arrayOf(Manifest.permission.READ_EXTERNAL_STORAGE, Manifest.permission.WRITE_EXTERNAL_STORAGE), 102)
                        }
                    }
                    result.success(true)
                }
                "probeUrl" -> {
                    val url = call.argument<String>("url") ?: ""
                    val ref = call.argument<String>("referer")
                    val rawHeaders = call.argument<Map<*, *>>("headers")
                    val extraHeaders = rawHeaders?.mapNotNull { (k, v) -> if (k is String && v != null) k to v.toString() else null }?.toMap() ?: emptyMap()
                    if (url.isNotEmpty()) {
                        CoroutineScope(Dispatchers.IO).launch {
                            val probe = DownloadHttpHelper.probeUrl(url, ref, extraHeaders)
                            runOnUiThread { result.success(probe.toMap()) }
                        }
                    } else result.error("INVALID_ARGS", "Missing url", null)
                }
                "inspectPlaylist" -> {
                    val url = call.argument<String>("url") ?: ""
                    val ref = call.argument<String>("referer")
                    val rawHeaders = call.argument<Map<*, *>>("headers")
                    val extraHeaders = rawHeaders?.mapNotNull { (k, v) -> if (k is String && v != null) k to v.toString() else null }?.toMap() ?: emptyMap()
                    if (url.isNotEmpty()) {
                        CoroutineScope(Dispatchers.IO).launch {
                            try {
                                val list = PlaylistDownloadHelper.inspectVariants(url, ref, extraHeaders)
                                runOnUiThread { result.success(list) }
                            } catch (e: Exception) {
                                runOnUiThread { result.success(emptyList<Map<String, Any?>>()) }
                            }
                        }
                    } else result.success(emptyList<Map<String, Any?>>())
                }
                "inspectTorrent" -> {
                    val url = call.argument<String>("url") ?: ""
                    val ref = call.argument<String>("referer")
                    val rawHeaders = call.argument<Map<*, *>>("headers")
                    val extraHeaders = rawHeaders?.mapNotNull { (k, v) -> if (k is String && v != null) k to v.toString() else null }?.toMap() ?: emptyMap()
                    if (url.isNotEmpty()) {
                        CoroutineScope(Dispatchers.IO).launch {
                            val meta = TorrentMetadataHelper.inspect(applicationContext, url, ref, extraHeaders)
                            runOnUiThread { result.success(meta) }
                        }
                    } else result.success(null)
                }
                "getTorrentFileProgress" -> {
                    val taskId = call.argument<String>("taskId") ?: ""
                    val list = downloadService?.getTorrentFileProgress(taskId) ?: emptyList()
                    result.success(list)
                }
                "getDiskSpace" -> {
                    val path = call.argument<String>("path") ?: getExternalFilesDir(null)?.path ?: filesDir.path
                    try {
                        val stat = StatFs(path)
                        result.success(mapOf("available" to stat.availableBytes, "total" to stat.totalBytes))
                    } catch (_: Exception) { result.success(mapOf("available" to 0L, "total" to 0L)) }
                }
                "pauseDownload" -> { downloadService?.pauseDownload(call.argument<String>("taskId") ?: ""); result.success(true) }
                "resumeDownload" -> { downloadService?.resumeDownload(call.argument<String>("taskId") ?: ""); result.success(true) }
                "cancelDownload" -> { downloadService?.cancelDownload(call.argument<String>("taskId") ?: ""); result.success(true) }
                "deleteDownload" -> { downloadService?.deleteDownload(call.argument<String>("taskId") ?: "", call.argument<Boolean>("deleteFile") ?: false); result.success(true) }
                "pauseAll" -> { downloadService?.pauseAll(); result.success(true) }
                "resumeAll" -> { downloadService?.resumeAll(); result.success(true) }
                "setMaxConcurrent" -> { downloadService?.setMaxConcurrent(call.argument<Int>("limit") ?: 3); result.success(true) }
                "setDnsConfig" -> {
                    val provider = call.argument<String>("provider") ?: "system"
                    val dohUrl = call.argument<String>("dohUrl") ?: ""
                    DownloadDns.configure(provider, dohUrl)
                    GeckoRuntimeProvider.updateDnsConfig(provider, dohUrl)
                    result.success(true)
                }
                "setSpeedLimit" -> {
                    downloadService?.setSpeedLimit(
                        call.argument<String?>("taskId"),
                        (call.argument<Number>("bytesPerSec") ?: 0L).toLong(),
                        call.argument<Boolean>("isUpload") ?: false
                    )
                    result.success(true)
                }
                "getGlobalSpeedLimits" -> {
                    result.success(mapOf(
                        "downloadBytesPerSec" to DownloadService.globalSpeedLimitBytesPerSec,
                        "uploadBytesPerSec" to DownloadService.globalUploadLimitBytesPerSec
                    ))
                }
                "muxMedia" -> {
                    val v = call.argument<String>("videoPath") ?: ""; val a = call.argument<String>("audioPath") ?: ""; val o = call.argument<String>("outputPath") ?: ""
                    CoroutineScope(Dispatchers.IO).launch { val res = MediaMuxerHelper.mux(File(v), File(a), File(o)); withContext(Dispatchers.Main) { result.success(res.success) } }
                }
                "updateDownloadNotification" -> {
                    val t = call.argument<String>("title") ?: "Downloading"; val tx = call.argument<String>("text") ?: ""
                    downloadService?.showCustomNotification(t, tx, call.argument<Int>("max") ?: 100, call.argument<Int>("progress") ?: 0)
                    result.success(true)
                }
                "startForegroundDownload" -> { ensureDownloadServiceBound(); downloadService?.showCustomNotification("Downloading", "Starting download...", 100, 0); result.success(true) }
                "stopForegroundDownload" -> { downloadService?.stopForegroundCustom(); result.success(true) }
                "updateTaskUrls" -> {
                    val id = call.argument<String>("taskId") ?: ""; val newUrl = call.argument<String>("newUrl") ?: ""; val newAudio = call.argument<String>("newAudioUrl")
                    val ds = downloadService
                    if (id.isEmpty() || newUrl.isEmpty()) result.error("INVALID_ARGS", "Missing args", null)
                    else if (ds == null) { Log.e("DLREFRESH", "updateTaskUrls: downloadService null"); result.error("SERVICE_UNAVAILABLE", "DownloadService not bound", null) }
                    else {
                        CoroutineScope(Dispatchers.IO).launch {
                            val ok = ds.updateTaskUrls(id, newUrl, newAudio)
                            Log.d("DLREFRESH", "MainActivity updateTaskUrls id=$id res=$ok")
                            withContext(Dispatchers.Main) { result.success(ok) }
                        }
                    }
                }
                "deleteFileIfExists" -> {
                    val path = call.argument<String>("path") ?: ""
                    result.success(
                        if (path.isEmpty()) true
                        else runCatching {
                            val f = java.io.File(path)
                            !f.exists() || f.deleteRecursively()
                        }.getOrDefault(false)
                    )
                }
                "mintPoToken" -> {
                    val identifier = call.argument<String>("identifier") ?: ""
                    if (identifier.isEmpty()) {
                        result.success(null)
                    } else {
                        CoroutineScope(Dispatchers.IO).launch {
                            val pot = PoTokenProvider.mint(applicationContext, identifier)
                            withContext(Dispatchers.Main) { result.success(pot) }
                        }
                    }
                }
                "solveNChallenge" -> {
                    val modules = call.argument<String>("modules") ?: ""
                    val jsCall = call.argument<String>("call") ?: ""
                    if (modules.isBlank() || jsCall.isBlank()) {
                        result.success(null)
                    } else {
                        CoroutineScope(Dispatchers.IO).launch {
                            val solved = NChallengeSolver.solve(applicationContext, modules, jsCall)
                            withContext(Dispatchers.Main) { result.success(solved) }
                        }
                    }
                }
                "failDownload" -> {                    val id = call.argument<String>("taskId") ?: ""; val reason = call.argument<String>("reason") ?: "Download failed"
                    DownloadService.allTasks[id]?.let { it.status = DownloadStatus.FAILED; it.errorMessage = reason; downloadService?.db?.upsertTask(it); DownloadService.dispatchProgress(it, isStateChange = true) }
                    result.success(true)
                }
                "getTasks" -> result.success(DownloadService.allTasks.values.map { it.toMap() })
                "getTaskStatus" -> {
                    val id = call.argument<String>("taskId") ?: ""
                    result.success(DownloadService.allTasks[id]?.status?.name?.lowercase())
                }
                "getQueueState" -> {
                    result.success(
                        mapOf(
                            "activeCount" to DownloadService.activeDownloadCount(),
                            "maxConcurrent" to DownloadService.maxConcurrentDownloads,
                            "queuedCount" to DownloadService.taskQueue.size,
                        )
                    )
                }
                "shareUrl" -> {
                    val url = call.argument<String>("url") ?: ""
                    if (url.isNotEmpty()) {
                        val send = Intent(Intent.ACTION_SEND).apply { type = "text/plain"; putExtra(Intent.EXTRA_TEXT, url) }
                        startActivity(Intent.createChooser(send, "Share via").addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)); result.success(true)
                    } else result.error("INVALID_URL", "URL is empty", null)
                }
                "listDownloadedFiles" -> {
                    val path = call.argument<String>("path") ?: ""
                    CoroutineScope(Dispatchers.IO).launch {
                        val files = DownloadShareHelper.listDownloadFiles(path)
                        runOnUiThread { result.success(files) }
                    }
                }
                "shareFiles" -> {
                    val paths = call.argument<List<*>>("paths")?.mapNotNull { it as? String } ?: emptyList()
                    val title = call.argument<String>("title")
                    result.success(DownloadShareHelper.shareFiles(this, paths, title))
                }
                "getCacheSize" -> {
                    val cSize = getFolderSize(cacheDir) + getFolderSize(externalCacheDir)
                    result.success(cSize)
                }
                "clearBrowsingData" -> {
                    val cookies = call.argument<Boolean>("clearCookies") ?: false
                    val cache = call.argument<Boolean>("clearCache") ?: false
                    var flags = 0L
                    if (cookies) flags = flags or StorageController.ClearFlags.COOKIES or StorageController.ClearFlags.DOM_STORAGES
                    if (cache) flags = flags or StorageController.ClearFlags.NETWORK_CACHE or StorageController.ClearFlags.IMAGE_CACHE
                    if (flags != 0L) {
                        try { GeckoRuntimeProvider.get(this).storageController.clearData(flags) } catch (_: Exception) {}
                    }
                    if (cache) {
                        try {
                            cacheDir.deleteRecursively(); cacheDir.mkdirs()
                            externalCacheDir?.deleteRecursively(); externalCacheDir?.mkdirs()
                        } catch (_: Exception) {}
                    }
                    result.success(true)
                }
                "updatePrivateNotification" -> {
                    updatePrivateNotification(call.argument<Int>("count") ?: 0)
                    result.success(true)
                }
                "setImmersiveSystemUi" -> {
                    applyImmersiveSystemUi(call.argument<Boolean>("enabled") ?: false)
                    result.success(true)
                }
                "getAutofillStatus" -> {
                    result.success(getAutofillStatus())
                }
                "getAppVersionInfo" -> {
                    result.success(getAppVersionInfo())
                }
                "canInstallUpdates" -> {
                    result.success(AppUpdateInstaller.canRequestPackageInstalls(this))
                }
                "openInstallUnknownAppsSettings" -> {
                    result.success(AppUpdateInstaller.openUnknownAppSourcesSettings(this))
                }
                "installUpdateApk" -> {
                    val path = call.argument<String>("filePath") ?: ""
                    val expectedSha256 = call.argument<String?>("sha256")
                    val file = java.io.File(path)
                    if (!file.exists() || file.length() <= 0L) {
                        result.success("FILE_NOT_FOUND")
                    } else if (!AppUpdateInstaller.canRequestPackageInstalls(this)) {
                        result.success("NEEDS_PERMISSION")
                    } else {
                        CoroutineScope(Dispatchers.IO).launch {
                            val ok = AppUpdateInstaller.verifySha256(file, expectedSha256)
                            withContext(Dispatchers.Main) {
                                if (!ok) {
                                    runCatching { file.delete() }
                                    result.success("SHA256_MISMATCH")
                                } else {
                                    result.success(AppUpdateInstaller.launchInstaller(this@MainActivity, file))
                                }
                            }
                        }
                    }
                }
                "openAutofillSettings" -> {
                    result.success(openAutofillSettings())
                }
                "syncSitePermissions" -> {
                    val map = call.arguments as? Map<*, *>
                    SitePermissionsStore.replaceAll(map)
                    result.success(true)
                }
                "syncBrowserBehavior" -> {
                    BrowserBehaviorStore.updateFromMap(call.arguments as? Map<*, *>)
                    result.success(true)
                }
                "consumePendingExternalUrl" -> {
                    val url = pendingExternalUrl
                    pendingExternalUrl = null
                    result.success(url)
                }
                "copyImageToClipboard" -> {
                    val url = call.argument<String>("url") ?: ""
                    CoroutineScope(Dispatchers.Main).launch {
                        val ok = BrowserPageActionHelper.copyImageToClipboard(this@MainActivity, url)
                        result.success(ok)
                    }
                }
                "addToHomeScreen" -> {
                    val url = call.argument<String>("url") ?: ""
                    val title = call.argument<String>("title") ?: ""
                    CoroutineScope(Dispatchers.Main).launch {
                        val status = BrowserPageActionHelper.addToHomeScreen(this@MainActivity, url, title)
                        result.success(status)
                    }
                }
                "getMediaPermissionsStatus" -> {
                    result.success(
                        mapOf(
                            "notifications" to hasNotificationPermission()
                        )
                    )
                }
                "requestNotificationPermission" -> {
                    if (hasNotificationPermission()) {
                        result.success(true)
                    } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                        requestRuntimePermissions(this, arrayOf(Manifest.permission.POST_NOTIFICATIONS)) { granted ->
                            result.success(granted)
                        }
                    } else {
                        result.success(true)
                    }
                }
                "openNotificationSettings" -> {
                    result.success(openNotificationSettings())
                }
                else -> result.notImplemented()
            }
        }

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, eventChannelName).setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    eventSink = events
                    DownloadService.onProgressCallback = { task -> runOnUiThread { eventSink?.success(task.toMap()) } }
                }
                override fun onCancel(arguments: Any?) { eventSink = null; DownloadService.onProgressCallback = null }
            }
        )
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        val cb = pendingActivityResults.remove(requestCode)
        if (cb != null) {
            cb(resultCode, data)
            return
        }
        super.onActivityResult(requestCode, resultCode, data)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        val cb = pendingPermissionRequests.remove(requestCode)
        if (cb != null) {
            val granted = grantResults.isNotEmpty() && grantResults.all { it == PackageManager.PERMISSION_GRANTED }
            cb(granted)
            return
        }
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
    }

    override fun onResume() {
        super.onResume()
        Log.d("NavPerf", "MainActivity.onResume")
        BrowserMediaCoordinator.onActivityResumed()
    }

    override fun onPause() {
        super.onPause()
        Log.d("NavPerf", "MainActivity.onPause")
        BrowserMediaCoordinator.onActivityPaused()
    }

    override fun onStop() {
        super.onStop()
        Log.d("NavPerf", "MainActivity.onStop changingCfg=$isChangingConfigurations")
        if (!isChangingConfigurations) {
            BrowserMediaCoordinator.onActivityStopped()
        }
    }

    override fun onDestroy() {
        if (isBound) { unbindService(connection); isBound = false }
        downloaderChannel = null
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
        nm?.cancel(9002)
        super.onDestroy()
    }

    override fun onConfigurationChanged(newConfig: android.content.res.Configuration) {
        super.onConfigurationChanged(newConfig)
        runCatching { GeckoRuntimeProvider.get(this).configurationChanged(newConfig) }
    }

    private fun hasNotificationPermission(): Boolean =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU ||
            ContextCompat.checkSelfPermission(this, Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED

    private fun openNotificationSettings(): Boolean {
        return try {
            val intent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).apply {
                    putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                }
            } else {
                Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                    data = Uri.parse("package:$packageName")
                }
            }
            startActivity(intent)
            true
        } catch (_: Exception) {
            false
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        if (intent.action == "com.dab.browser.CLOSE_PRIVATE_TABS") {
            downloaderChannel?.invokeMethod("closeAllPrivateTabs", null)
            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
            nm?.cancel(9002)
            return
        }
        val incomingUrl = extractIncomingIntentUrl(applicationContext, intent)
        if (incomingUrl != null) {
            val ch = downloaderChannel
            if (ch == null) {
                pendingExternalUrl = incomingUrl
                return
            }
            // Keep the URL pending until a Dart receiver confirms it handled it.
            // If BrowserScreen is not mounted (for example while onboarding is on
            // screen), the invoke is not implemented and the URL is consumed when
            // BrowserScreen mounts and calls consumePendingExternalUrl.
            pendingExternalUrl = incomingUrl
            ch.invokeMethod("openExternalUrl", incomingUrl, object : MethodChannel.Result {
                override fun success(result: Any?) {
                    pendingExternalUrl = null
                }

                override fun error(errorCode: String, errorMessage: String?, errorDetails: Any?) {
                    // Leave the URL pending for the next BrowserScreen mount.
                }

                override fun notImplemented() {
                    // Leave the URL pending for the next BrowserScreen mount.
                }
            })
        }
    }

    /**
     * Flutter's SystemUiMode.edgeToEdge does not always clear a previous
     * immersiveSticky state on newer Android versions. Use the platform insets
     * controller as the authoritative show/hide, and keep the window laid out
     * edge-to-edge so Flutter's SafeArea stays correct.
     */
    private fun applyImmersiveSystemUi(enabled: Boolean) {
        window.decorView.post {
            WindowCompat.setDecorFitsSystemWindows(window, false)
            val controller = WindowCompat.getInsetsController(window, window.decorView)
            if (enabled) {
                controller.hide(WindowInsetsCompat.Type.systemBars())
                controller.systemBarsBehavior =
                    WindowInsetsControllerCompat.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
            } else {
                controller.show(WindowInsetsCompat.Type.systemBars())
                controller.systemBarsBehavior = WindowInsetsControllerCompat.BEHAVIOR_DEFAULT
            }
        }
    }

    private fun updatePrivateNotification(count: Int) {
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager ?: return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) nm.createNotificationChannel(NotificationChannel("dab_private", "Private Browsing", NotificationManager.IMPORTANCE_LOW))
        if (count > 0) {
            val pi = PendingIntent.getActivity(this, 9002, Intent(this, MainActivity::class.java).apply { action = "com.dab.browser.CLOSE_PRIVATE_TABS"; flags = Intent.FLAG_ACTIVITY_SINGLE_TOP }, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
            val notif = NotificationCompat.Builder(this, "dab_private")
                .setSmallIcon(android.R.drawable.ic_menu_close_clear_cancel).setContentTitle("Close all private tabs")
                .setContentText("$count open • Touch to close and erase data").setOngoing(true).setContentIntent(pi).build()
            nm.notify(9002, notif)
        } else nm.cancel(9002)
    }

    @Suppress("DEPRECATION")
    private fun getAppVersionInfo(): Map<String, Any> {
        return try {
            val info = packageManager.getPackageInfo(packageName, 0)
            val code = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                info.longVersionCode
            } else {
                info.versionCode.toLong()
            }
            mapOf(
                "versionName" to (info.versionName ?: ""),
                "versionCode" to code,
                "packageName" to packageName,
                "supportedAbis" to Build.SUPPORTED_ABIS.toList()
            )
        } catch (_: Exception) {
            mapOf(
                "versionName" to "",
                "versionCode" to 0L,
                "packageName" to packageName,
                "supportedAbis" to Build.SUPPORTED_ABIS.toList()
            )
        }
    }

    private fun getAutofillStatus(): Map<String, Any> {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            return mapOf("supported" to false, "enabled" to false, "serviceName" to "")
        }
        val am = getSystemService(AutofillManager::class.java)
            ?: return mapOf("supported" to false, "enabled" to false, "serviceName" to "")
        val supported = am.isAutofillSupported
        val enabled = am.hasEnabledAutofillServices()
        var serviceName = ""
        if (enabled && Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            try {
                val comp = am.autofillServiceComponentName
                if (comp != null) {
                    val info = packageManager.getServiceInfo(comp, 0)
                    serviceName = info.loadLabel(packageManager).toString().trim()
                    if (serviceName.isEmpty()) {
                        val appInfo = packageManager.getApplicationInfo(comp.packageName, 0)
                        serviceName = packageManager.getApplicationLabel(appInfo).toString().trim()
                    }
                }
            } catch (_: Exception) {}
        }
        return mapOf("supported" to supported, "enabled" to enabled, "serviceName" to serviceName)
    }

    private fun openAutofillSettings(): Boolean {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            try {
                val intent = Intent(Settings.ACTION_REQUEST_SET_AUTOFILL_SERVICE).apply {
                    data = Uri.parse("package:$packageName")
                }
                if (intent.resolveActivity(packageManager) != null) {
                    startActivity(intent)
                    return true
                }
            } catch (_: Exception) {}
        }
        return try {
            startActivity(Intent(Settings.ACTION_SETTINGS))
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun getFolderSize(d: File?): Long = if (d == null || !d.exists()) 0L else (d.listFiles()?.sumOf { if (it.isDirectory) getFolderSize(it) else it.length() } ?: 0L)
}
