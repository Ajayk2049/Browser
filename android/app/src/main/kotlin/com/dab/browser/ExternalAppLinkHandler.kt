package com.dab.browser

import android.app.Activity
import android.app.AlertDialog
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ResolveInfo
import android.net.Uri
import android.os.Build
import java.util.Collections
import java.util.Locale
import java.util.concurrent.ConcurrentHashMap

/**
 * Handles external app links (intent://, custom schemes, and cross-host
 * https:// App Links targeting dedicated non-browser apps) according to
 * BrowserBehaviorStore.appLinksMode ("prompt", "always", or "browser").
 */
object ExternalAppLinkHandler {
    private val internalSchemes = setOf("about", "blob", "data", "moz-extension", "javascript", "file")
    private val bypassedUrls: MutableSet<String> = Collections.newSetFromMap(ConcurrentHashMap())

    private fun extractScheme(uri: String): String =
        uri.substringBefore(':', "").lowercase(Locale.ROOT).trim()

    private fun isHttpScheme(uri: String): Boolean {
        val scheme = extractScheme(uri)
        return scheme == "http" || scheme == "https"
    }

    private fun isInternalScheme(uri: String): Boolean {
        val scheme = extractScheme(uri)
        return scheme.isEmpty() || internalSchemes.contains(scheme)
    }

    /**
     * Returns true if the URL was handled/blocked as an external app link (caller
     * should deny GeckoView loading), or false to let GeckoView handle it normally.
     */
    fun handleExternalUrl(
        activity: Activity?,
        rawUri: String,
        currentPageUrl: String = "",
        isDirectLoad: Boolean = false,
        onFallbackLoad: (String) -> Unit
    ): Boolean {
        if (isInternalScheme(rawUri)) return false
        if (bypassedUrls.remove(rawUri)) return false

        val mode = BrowserBehaviorStore.appLinksMode
        if (isHttpScheme(rawUri)) {
            return handleWebAppLink(activity, rawUri, currentPageUrl, isDirectLoad, mode, onFallbackLoad)
        }

        val isIntentScheme = rawUri.startsWith("intent:", ignoreCase = true)
        val parsedIntent: Intent? = try {
            if (isIntentScheme) {
                Intent.parseUri(rawUri, Intent.URI_INTENT_SCHEME).apply {
                    addCategory(Intent.CATEGORY_BROWSABLE)
                    component = null
                    selector = null
                }
            } else {
                Intent(Intent.ACTION_VIEW, Uri.parse(rawUri)).addCategory(Intent.CATEGORY_BROWSABLE)
            }
        } catch (_: Exception) {
            null
        }

        val fallbackUrl = parsedIntent?.getStringExtra("browser_fallback_url")?.takeIf {
            isHttpScheme(it)
        }

        if (mode == "browser") {
            if (fallbackUrl != null) {
                bypassedUrls.add(fallbackUrl)
                onFallbackLoad(fallbackUrl)
            }
            return true
        }

        if (activity == null || activity.isFinishing || activity.isDestroyed || parsedIntent == null) {
            if (fallbackUrl != null) {
                bypassedUrls.add(fallbackUrl)
                onFallbackLoad(fallbackUrl)
            }
            return true
        }

        val pm = activity.packageManager
        val resolved = resolveExternalTarget(pm, activity.packageName, parsedIntent)
        if (resolved == null) {
            if (fallbackUrl != null) {
                bypassedUrls.add(fallbackUrl)
                onFallbackLoad(fallbackUrl)
            } else {
                val targetPkg = parsedIntent.`package`
                if (!targetPkg.isNullOrBlank()) {
                    val marketIntent = Intent(Intent.ACTION_VIEW, Uri.parse("market://details?id=$targetPkg"))
                    if (resolveExternalTarget(pm, activity.packageName, marketIntent) != null) {
                        launchOrPrompt(activity, mode, "Google Play", marketIntent, null, onFallbackLoad)
                    }
                }
            }
            return true
        }

        val appLabel = loadAppLabel(pm, resolved)
        launchOrPrompt(activity, mode, appLabel, parsedIntent, fallbackUrl, onFallbackLoad)
        return true
    }

    private fun handleWebAppLink(
        activity: Activity?,
        rawUri: String,
        currentPageUrl: String,
        isDirectLoad: Boolean,
        mode: String,
        onFallbackLoad: (String) -> Unit
    ): Boolean {
        if (mode == "browser" || isDirectLoad) return false
        if (activity == null || activity.isFinishing || activity.isDestroyed) return false

        val targetUri = runCatching { Uri.parse(rawUri) }.getOrNull() ?: return false
        val targetHost = targetUri.host?.lowercase(Locale.ROOT).orEmpty()
        if (targetHost.isEmpty()) return false

        val currentHost = runCatching { Uri.parse(currentPageUrl).host?.lowercase(Locale.ROOT) }.getOrNull().orEmpty()
        val normTarget = targetHost.removePrefix("www.").removePrefix("m.")
        val normCurrent = currentHost.removePrefix("www.").removePrefix("m.")
        // Stay in-browser when navigating within the same site (e.g. clicking videos on m.youtube.com).
        if (normCurrent.isEmpty() || normCurrent == normTarget) return false

        val pm = activity.packageManager
        val resolved = resolveNonBrowserApp(pm, activity.packageName, targetUri) ?: return false
        val targetPkg = resolved.activityInfo?.packageName ?: return false
        val appLabel = loadAppLabel(pm, resolved)
        val launchIntent = Intent(Intent.ACTION_VIEW, targetUri).apply {
            addCategory(Intent.CATEGORY_BROWSABLE)
            `package` = targetPkg
        }
        launchOrPrompt(activity, mode, appLabel, launchIntent, rawUri, onFallbackLoad)
        return true
    }

    private fun loadAppLabel(pm: PackageManager, info: ResolveInfo): String = try {
        info.loadLabel(pm).toString().ifBlank { "external app" }
    } catch (_: Exception) {
        "external app"
    }

    private fun launchOrPrompt(
        activity: Activity,
        mode: String,
        appLabel: String,
        intent: Intent,
        fallbackUrl: String?,
        onFallbackLoad: (String) -> Unit
    ) {
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        if (mode == "always") {
            try {
                activity.startActivity(intent)
            } catch (_: Exception) {
                if (fallbackUrl != null) {
                    bypassedUrls.add(fallbackUrl)
                    onFallbackLoad(fallbackUrl)
                }
            }
            return
        }
        activity.runOnUiThread {
            if (activity.isFinishing || activity.isDestroyed) return@runOnUiThread
            AlertDialog.Builder(activity)
                .setTitle("Open in $appLabel?")
                .setMessage("This link wants to open in $appLabel outside Dab Browser.")
                .setPositiveButton("Open") { _, _ ->
                    try { activity.startActivity(intent) } catch (_: Exception) {}
                }
                .setNegativeButton("Cancel") { _, _ ->
                    if (fallbackUrl != null) {
                        bypassedUrls.add(fallbackUrl)
                        onFallbackLoad(fallbackUrl)
                    }
                }
                .show()
        }
    }

    private fun resolveNonBrowserApp(pm: PackageManager, selfPkg: String, uri: Uri): ResolveInfo? {
        val browserProbe = Intent(Intent.ACTION_VIEW, Uri.parse("http://example.com"))
            .addCategory(Intent.CATEGORY_BROWSABLE)
        val browserFlags = PackageManager.MATCH_DEFAULT_ONLY or PackageManager.MATCH_ALL
        val browserPkgs = queryActivitiesCompat(pm, browserProbe, browserFlags)
            .mapNotNull { it.activityInfo?.packageName }
            .toMutableSet()
            .apply { add(selfPkg) }

        val targetIntent = Intent(Intent.ACTION_VIEW, uri).addCategory(Intent.CATEGORY_BROWSABLE)
        return queryActivitiesCompat(pm, targetIntent, PackageManager.MATCH_DEFAULT_ONLY).firstOrNull { info ->
            val pkg = info.activityInfo?.packageName ?: return@firstOrNull false
            pkg !in browserPkgs && info.activityInfo?.exported != false
        }
    }

    private fun resolveExternalTarget(pm: PackageManager, selfPkg: String, intent: Intent): ResolveInfo? = try {
        val info = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            pm.resolveActivity(intent, PackageManager.ResolveInfoFlags.of(PackageManager.MATCH_DEFAULT_ONLY.toLong()))
        } else {
            @Suppress("DEPRECATION")
            pm.resolveActivity(intent, PackageManager.MATCH_DEFAULT_ONLY)
        }
        if (info?.activityInfo?.packageName == selfPkg) null else info
    } catch (_: Exception) {
        null
    }

    private fun queryActivitiesCompat(pm: PackageManager, intent: Intent, flags: Int): List<ResolveInfo> = try {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            pm.queryIntentActivities(intent, PackageManager.ResolveInfoFlags.of(flags.toLong()))
        } else {
            @Suppress("DEPRECATION")
            pm.queryIntentActivities(intent, flags)
        }
    } catch (_: Exception) {
        emptyList()
    }
}
