package com.dab.browser

import android.app.Activity
import android.app.AlertDialog
import android.content.Context
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import android.content.pm.ResolveInfo
import android.graphics.Bitmap
import android.graphics.Canvas
import android.net.Uri
import android.os.Build
import android.os.SystemClock
import android.util.Log
import java.io.ByteArrayOutputStream
import java.util.Collections
import java.util.Locale
import java.util.concurrent.ConcurrentHashMap

/**
 * Handles external app links (intent://, custom schemes, and https:// App Links
 * targeting dedicated non-browser apps) according to
 * BrowserBehaviorStore.appLinksMode ("prompt", "always", or "browser").
 */
object ExternalAppLinkHandler {
    private const val TAG = "ExternalAppLink"
    private val internalSchemes = setOf("about", "blob", "data", "moz-extension", "javascript", "file")
    private val bypassedUrls: MutableSet<String> = Collections.newSetFromMap(ConcurrentHashMap())
    private val bypassedHostUntilMs = ConcurrentHashMap<String, Long>()
    @Volatile private var isPromptShowing: Boolean = false
    @Volatile private var debugLoggingEnabled: Boolean? = null

    private fun isDebugBuild(context: Context): Boolean = debugLoggingEnabled ?: (
        (context.applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE) != 0
    ).also { debugLoggingEnabled = it }

    private inline fun debugLog(context: Context?, msg: () -> String) {
        if (context != null && isDebugBuild(context)) Log.d(TAG, msg())
    }

    private fun extractScheme(uri: String): String = uri.substringBefore(':', "").lowercase(Locale.ROOT).trim()
    private fun isHttpScheme(uri: String): Boolean = extractScheme(uri).let { it == "http" || it == "https" }
    private fun isInternalScheme(uri: String): Boolean = extractScheme(uri).let { it.isEmpty() || it in internalSchemes }

    private fun normalizeHost(url: String?): String {
        val host = runCatching { Uri.parse(url.orEmpty()).host?.lowercase(Locale.ROOT) }.getOrNull().orEmpty()
        return host.removePrefix("www.").removePrefix("m.")
    }

    private fun isHostTemporarilyBypassed(normHost: String): Boolean {
        if (normHost.isEmpty()) return false
        val expiresAt = bypassedHostUntilMs[normHost] ?: return false
        if (SystemClock.uptimeMillis() <= expiresAt) return true
        bypassedHostUntilMs.remove(normHost, expiresAt)
        return false
    }

    /** Returns true if handled as an external app link (deny Gecko load), false otherwise. */
    fun handleExternalUrl(
        activity: Activity?,
        rawUri: String,
        currentPageUrl: String = "",
        onPromptUi: ((Map<String, Any?>, (Boolean) -> Unit) -> Unit)? = null,
        onFallbackLoad: (String) -> Unit
    ): Boolean {
        if (isInternalScheme(rawUri)) return false
        if (bypassedUrls.remove(rawUri)) return false

        val mode = BrowserBehaviorStore.appLinksMode
        debugLog(activity) { "handleExternalUrl mode=$mode uri=$rawUri origin=$currentPageUrl" }

        if (isHttpScheme(rawUri)) {
            return handleWebAppLink(activity, rawUri, currentPageUrl, mode, onPromptUi, onFallbackLoad)
        }

        val parsedIntent: Intent? = try {
            if (rawUri.startsWith("intent:", ignoreCase = true)) {
                Intent.parseUri(rawUri, Intent.URI_INTENT_SCHEME).apply {
                    addCategory(Intent.CATEGORY_BROWSABLE); component = null; selector = null
                }
            } else {
                Intent(Intent.ACTION_VIEW, Uri.parse(rawUri)).addCategory(Intent.CATEGORY_BROWSABLE)
            }
        } catch (e: Exception) {
            debugLog(activity) { "Failed to parse external URI=$rawUri error=${e.message}" }; null
        }

        val fallbackUrl = parsedIntent?.getStringExtra("browser_fallback_url")?.takeIf { isHttpScheme(it) }
        if (mode == "browser" || activity == null || activity.isFinishing || activity.isDestroyed || parsedIntent == null) {
            fallbackUrl?.let { bypassUrlAndHost(it); onFallbackLoad(it) }
            return true
        }

        val pm = activity.packageManager
        val resolved = resolveExternalTarget(pm, activity.packageName, parsedIntent)
        if (resolved == null) {
            debugLog(activity) { "No custom-scheme handler resolved for $rawUri fallback=$fallbackUrl" }
            if (fallbackUrl != null) {
                bypassUrlAndHost(fallbackUrl); onFallbackLoad(fallbackUrl)
            } else {
                val targetPkg = parsedIntent.`package`
                if (!targetPkg.isNullOrBlank()) {
                    val marketIntent = Intent(Intent.ACTION_VIEW, Uri.parse("market://details?id=$targetPkg"))
                    resolveExternalTarget(pm, activity.packageName, marketIntent)?.let { marketInfo ->
                        launchOrPrompt(activity, mode, "Google Play", marketInfo, rawUri, marketIntent, null, onPromptUi, onFallbackLoad)
                    }
                }
            }
            return true
        }

        val appLabel = loadAppLabel(pm, resolved)
        launchOrPrompt(activity, mode, appLabel, resolved, rawUri, parsedIntent, fallbackUrl, onPromptUi, onFallbackLoad)
        return true
    }

    private fun handleWebAppLink(
        activity: Activity?,
        rawUri: String,
        currentPageUrl: String,
        mode: String,
        onPromptUi: ((Map<String, Any?>, (Boolean) -> Unit) -> Unit)?,
        onFallbackLoad: (String) -> Unit
    ): Boolean {
        if (mode == "browser" || activity == null || activity.isFinishing || activity.isDestroyed) return false
        val targetUri = runCatching { Uri.parse(rawUri) }.getOrNull() ?: return false
        val normTarget = normalizeHost(rawUri)
        if (normTarget.isEmpty() || isHostTemporarilyBypassed(normTarget)) return false

        val normCurrent = normalizeHost(currentPageUrl)
        if (normCurrent.isNotEmpty() && normCurrent == normTarget) return false

        val pm = activity.packageManager
        val resolved = resolveNonBrowserApp(activity, pm, activity.packageName, targetUri) ?: return false
        val targetPkg = resolved.activityInfo?.packageName ?: return false
        val appLabel = loadAppLabel(pm, resolved)
        debugLog(activity) { "Resolved non-browser app=$targetPkg ($appLabel) for $rawUri" }
        val launchIntent = Intent(Intent.ACTION_VIEW, targetUri).apply {
            addCategory(Intent.CATEGORY_BROWSABLE); `package` = targetPkg
        }
        launchOrPrompt(activity, mode, appLabel, resolved, rawUri, launchIntent, rawUri, onPromptUi, onFallbackLoad)
        return true
    }

    private fun bypassUrlAndHost(url: String) {
        bypassedUrls.add(url)
        val normHost = normalizeHost(url)
        if (normHost.isNotEmpty()) bypassedHostUntilMs[normHost] = SystemClock.uptimeMillis() + 10_000L
    }

    private fun loadAppLabel(pm: PackageManager, info: ResolveInfo): String = try {
        info.loadLabel(pm).toString().ifBlank { "external app" }
    } catch (_: Exception) { "external app" }

    private fun loadAppIconBytes(pm: PackageManager, info: ResolveInfo, pkgName: String?): ByteArray? = try {
        val drawable = runCatching { info.loadIcon(pm) }.getOrNull()
            ?: pkgName?.let { runCatching { pm.getApplicationIcon(it) }.getOrNull() }
        if (drawable == null) null else {
            val size = 96
            val bitmap = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
            val canvas = Canvas(bitmap)
            drawable.setBounds(0, 0, size, size)
            drawable.draw(canvas)
            ByteArrayOutputStream().use { stream ->
                bitmap.compress(Bitmap.CompressFormat.PNG, 100, stream)
                bitmap.recycle()
                stream.toByteArray()
            }
        }
    } catch (_: Exception) { null }

    private fun launchOrPrompt(
        activity: Activity, mode: String, appLabel: String, resolved: ResolveInfo, displayUrl: String,
        intent: Intent, fallbackUrl: String?, onPromptUi: ((Map<String, Any?>, (Boolean) -> Unit) -> Unit)?, onFallbackLoad: (String) -> Unit
    ) {
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        activity.runOnUiThread {
            if (activity.isFinishing || activity.isDestroyed) return@runOnUiThread
            if (mode == "always") {
                try {
                    debugLog(activity) { "Launching $appLabel directly for ${intent.dataString}" }
                    activity.startActivity(intent)
                } catch (e: Exception) {
                    debugLog(activity) { "Failed direct launch for $appLabel: ${e.message}" }
                    fallbackUrl?.let { bypassUrlAndHost(it); onFallbackLoad(it) }
                }
                return@runOnUiThread
            }
            if (isPromptShowing) {
                fallbackUrl?.let { bypassUrlAndHost(it); onFallbackLoad(it) }
                return@runOnUiThread
            }
            isPromptShowing = true
            val onUserChoice: (Boolean) -> Unit = { openInApp ->
                isPromptShowing = false
                if (openInApp) {
                    try { activity.startActivity(intent) } catch (e: Exception) {
                        debugLog(activity) { "Failed prompt launch for $appLabel: ${e.message}" }
                        fallbackUrl?.let { bypassUrlAndHost(it); onFallbackLoad(it) }
                    }
                } else {
                    fallbackUrl?.let { bypassUrlAndHost(it); onFallbackLoad(it) }
                }
            }
            if (onPromptUi != null) {
                val pkg = resolved.activityInfo?.packageName.orEmpty()
                onPromptUi(mapOf(
                    "url" to (fallbackUrl ?: displayUrl), "appLabel" to appLabel,
                    "packageName" to pkg, "iconBytes" to loadAppIconBytes(activity.packageManager, resolved, pkg.ifEmpty { null })
                ), onUserChoice)
                return@runOnUiThread
            }
            AlertDialog.Builder(activity).setTitle("Open in $appLabel?").setMessage("This link wants to open in $appLabel outside Dab Browser.")
                .setPositiveButton("Open") { _, _ -> onUserChoice(true) }
                .setNegativeButton("Cancel") { _, _ -> onUserChoice(false) }
                .setOnCancelListener { onUserChoice(false) }.show()
        }
    }

    private fun resolveNonBrowserApp(context: Context, pm: PackageManager, selfPkg: String, uri: Uri): ResolveInfo? {
        val flags = PackageManager.MATCH_DEFAULT_ONLY or PackageManager.MATCH_ALL
        val browserPkgs = mutableSetOf(selfPkg, "android")
        for (probeUrl in listOf("http://example.com", "https://example.com")) {
            val probe = Intent(Intent.ACTION_VIEW, Uri.parse(probeUrl)).addCategory(Intent.CATEGORY_BROWSABLE)
            queryActivitiesCompat(pm, probe, flags).mapNotNullTo(browserPkgs) { it.activityInfo?.packageName }
        }
        val candidates = queryActivitiesCompat(pm, Intent(Intent.ACTION_VIEW, uri).addCategory(Intent.CATEGORY_BROWSABLE), flags)
        debugLog(context) { "Query uri=$uri candidates=${candidates.mapNotNull { it.activityInfo?.packageName }} browsers=${browserPkgs.size}" }
        return candidates.firstOrNull { info ->
            val ai = info.activityInfo ?: return@firstOrNull false
            val pkg = ai.packageName ?: return@firstOrNull false
            pkg !in browserPkgs && ai.exported != false && !ai.name.contains("ResolverActivity", ignoreCase = true)
        }
    }

    private fun resolveExternalTarget(pm: PackageManager, selfPkg: String, intent: Intent): ResolveInfo? = try {
        val info = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            pm.resolveActivity(intent, PackageManager.ResolveInfoFlags.of(PackageManager.MATCH_DEFAULT_ONLY.toLong()))
        } else {
            @Suppress("DEPRECATION") pm.resolveActivity(intent, PackageManager.MATCH_DEFAULT_ONLY)
        }
        val pkg = info?.activityInfo?.packageName
        if (pkg == null || pkg == selfPkg || pkg == "android") null else info
    } catch (_: Exception) { null }

    private fun queryActivitiesCompat(pm: PackageManager, intent: Intent, flags: Int): List<ResolveInfo> = try {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            pm.queryIntentActivities(intent, PackageManager.ResolveInfoFlags.of(flags.toLong()))
        } else {
            @Suppress("DEPRECATION") pm.queryIntentActivities(intent, flags)
        }
    } catch (_: Exception) { emptyList() }
}
