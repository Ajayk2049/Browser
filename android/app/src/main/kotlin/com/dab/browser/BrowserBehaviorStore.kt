package com.dab.browser

/**
 * Native mirror of Flutter's BrowserBehaviorSettingsService for instant
 * access from NavigationDelegate, MediaSession, and MainActivity lifecycle hooks.
 */
object BrowserBehaviorStore {
    @Volatile var appLinksMode: String = "prompt"
    @Volatile var backgroundPlayEnabled: Boolean = false
    @Volatile var mediaControlsEnabled: Boolean = true
    @Volatile var pipEnabled: Boolean = true

    fun updateFromMap(map: Map<*, *>?) {
        if (map == null) return
        (map["appLinksMode"] as? String)?.let { appLinksMode = it }
        (map["backgroundPlayEnabled"] as? Boolean)?.let { backgroundPlayEnabled = it }
        (map["mediaControlsEnabled"] as? Boolean)?.let { mediaControlsEnabled = it }
        (map["pipEnabled"] as? Boolean)?.let { pipEnabled = it }
        BrowserMediaCoordinator.onBehaviorSettingsChanged()
    }
}
