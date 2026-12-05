package com.dab.browser

import android.net.Uri
import java.util.Locale
import java.util.concurrent.ConcurrentHashMap

/**
 * Native mirror of Flutter's SitePermissionsService for instant GeckoSession
 * permission lookups and persistence sync across non-private tabs.
 */
object SitePermissionsStore {
    private val allowedByHost = ConcurrentHashMap<String, MutableSet<String>>()

    fun cleanHost(rawUrl: String?): String {
        if (rawUrl.isNullOrBlank()) return ""
        val normalized = if (rawUrl.startsWith("http", ignoreCase = true)) rawUrl else "https://$rawUrl"
        val host = try {
            Uri.parse(normalized).host
        } catch (_: Exception) {
            null
        }
        return (if (!host.isNullOrBlank()) host else rawUrl).lowercase(Locale.ROOT)
    }

    fun isAllowed(urlOrHost: String?, permissionKey: String): Boolean {
        val host = cleanHost(urlOrHost)
        if (host.isEmpty()) return false
        return allowedByHost[host]?.contains(permissionKey) == true
    }

    fun allow(urlOrHost: String?, permissionKey: String) {
        val host = cleanHost(urlOrHost)
        if (host.isEmpty()) return
        val set = allowedByHost.getOrPut(host) { ConcurrentHashMap.newKeySet() }
        set.add(permissionKey)
    }

    fun replaceAll(rawMap: Map<*, *>?) {
        allowedByHost.clear()
        if (rawMap == null) return
        for ((rawHost, rawPerms) in rawMap) {
            val host = cleanHost(rawHost as? String)
            if (host.isEmpty() || rawPerms !is Map<*, *>) continue
            val set = ConcurrentHashMap.newKeySet<String>()
            for ((k, v) in rawPerms) {
                if (k is String && v == true) set.add(k)
            }
            if (set.isNotEmpty()) allowedByHost[host] = set
        }
    }
}
