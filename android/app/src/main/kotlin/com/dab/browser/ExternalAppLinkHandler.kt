package com.dab.browser

import android.app.Activity
import android.app.AlertDialog
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import java.util.Locale

/**
 * Handles non-web schemes (tel:, mailto:, upi://, intent://, etc.) according to
 * BrowserBehaviorStore.appLinksMode ("prompt", "always", or "browser").
 */
object ExternalAppLinkHandler {
    private val webSchemes = setOf("http", "https", "about", "blob", "data", "moz-extension", "javascript", "file")

    fun isWebScheme(uri: String): Boolean {
        val scheme = uri.substringBefore(':', "").lowercase(Locale.ROOT).trim()
        return scheme.isEmpty() || webSchemes.contains(scheme)
    }

    /**
     * Returns true if the URL was handled/blocked as an external app link (caller
     * should deny GeckoView loading), or false to let GeckoView handle it normally.
     */
    fun handleExternalUrl(
        activity: Activity?,
        rawUri: String,
        onFallbackLoad: (String) -> Unit
    ): Boolean {
        if (isWebScheme(rawUri)) return false
        val mode = BrowserBehaviorStore.appLinksMode

        val isIntentScheme = rawUri.startsWith("intent:", ignoreCase = true)
        val parsedIntent: Intent? = try {
            if (isIntentScheme) {
                Intent.parseUri(rawUri, Intent.URI_INTENT_SCHEME).apply {
                    addCategory(Intent.CATEGORY_BROWSABLE)
                    component = null
                    selector = null
                }
            } else {
                Intent(Intent.ACTION_VIEW, Uri.parse(rawUri))
            }
        } catch (_: Exception) {
            null
        }

        val fallbackUrl = parsedIntent?.getStringExtra("browser_fallback_url")?.takeIf {
            it.startsWith("http://", true) || it.startsWith("https://", true)
        }

        if (mode == "browser") {
            if (fallbackUrl != null) onFallbackLoad(fallbackUrl)
            return true
        }

        if (activity == null || activity.isFinishing || activity.isDestroyed || parsedIntent == null) {
            if (fallbackUrl != null) onFallbackLoad(fallbackUrl)
            return true
        }

        val pm = activity.packageManager
        val resolved = resolveExternalTarget(pm, activity.packageName, parsedIntent)
        if (resolved == null) {
            if (fallbackUrl != null) {
                onFallbackLoad(fallbackUrl)
            } else {
                val targetPkg = parsedIntent.`package`
                if (!targetPkg.isNullOrBlank()) {
                    val marketIntent = Intent(Intent.ACTION_VIEW, Uri.parse("market://details?id=$targetPkg"))
                    if (resolveExternalTarget(pm, activity.packageName, marketIntent) != null) {
                        launchOrPrompt(activity, mode, "Google Play", marketIntent)
                    }
                }
            }
            return true
        }

        val appLabel = try {
            resolved.loadLabel(pm).toString().ifBlank { "external app" }
        } catch (_: Exception) {
            "external app"
        }
        launchOrPrompt(activity, mode, appLabel, parsedIntent)
        return true
    }

    private fun launchOrPrompt(activity: Activity, mode: String, appLabel: String, intent: Intent) {
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        if (mode == "always") {
            try { activity.startActivity(intent) } catch (_: Exception) {}
            return
        }
        AlertDialog.Builder(activity)
            .setTitle("Open in $appLabel?")
            .setMessage("This link wants to open in $appLabel outside Dab Browser.")
            .setPositiveButton("Open") { _, _ ->
                try { activity.startActivity(intent) } catch (_: Exception) {}
            }
            .setNegativeButton("Cancel", null)
            .show()
    }

    private fun resolveExternalTarget(pm: PackageManager, selfPkg: String, intent: Intent) = try {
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
}
