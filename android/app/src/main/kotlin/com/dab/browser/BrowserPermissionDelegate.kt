package com.dab.browser

import android.app.Activity
import android.app.AlertDialog
import org.mozilla.geckoview.GeckoResult
import org.mozilla.geckoview.GeckoSession

/**
 * Bridges GeckoSession Android runtime permission requests, content permissions
 * (geolocation, notifications, autoplay, DRM, storage), and WebRTC camera/mic
 * prompts with Android permissions and SitePermissionsStore.
 */
class BrowserPermissionDelegate(
    private val activity: Activity,
    private val isPrivateMode: Boolean,
    private val onSitePermissionGranted: (host: String, permissionKey: String) -> Unit
) : GeckoSession.PermissionDelegate {

    private fun isActivityUsable(): Boolean = !activity.isFinishing && !activity.isDestroyed

    override fun onAndroidPermissionsRequest(
        session: GeckoSession,
        permissions: Array<out String>?,
        callback: GeckoSession.PermissionDelegate.Callback
    ) {
        if (permissions.isNullOrEmpty()) {
            callback.grant()
            return
        }
        MainActivity.requestRuntimePermissions(activity, permissions) { granted ->
            if (granted) callback.grant() else callback.reject()
        }
    }

    override fun onContentPermissionRequest(
        session: GeckoSession,
        perm: GeckoSession.PermissionDelegate.ContentPermission
    ): GeckoResult<Int> {
        when (perm.permission) {
            GeckoSession.PermissionDelegate.PERMISSION_AUTOPLAY_INAUDIBLE,
            GeckoSession.PermissionDelegate.PERMISSION_MEDIA_KEY_SYSTEM_ACCESS ->
                return GeckoResult.fromValue(GeckoSession.PermissionDelegate.ContentPermission.VALUE_ALLOW)
            GeckoSession.PermissionDelegate.PERMISSION_AUTOPLAY_AUDIBLE,
            GeckoSession.PermissionDelegate.PERMISSION_TRACKING ->
                return GeckoResult.fromValue(GeckoSession.PermissionDelegate.ContentPermission.VALUE_DENY)
        }

        val host = SitePermissionsStore.cleanHost(perm.uri)
        val siteKey = contentPermKey(perm.permission)
        if (!isPrivateMode && !perm.privateMode && siteKey != null && SitePermissionsStore.isAllowed(host, siteKey)) {
            return GeckoResult.fromValue(GeckoSession.PermissionDelegate.ContentPermission.VALUE_ALLOW)
        }
        if (!isActivityUsable()) {
            return GeckoResult.fromValue(GeckoSession.PermissionDelegate.ContentPermission.VALUE_DENY)
        }

        val label = contentPermLabel(perm.permission)
        val result = GeckoResult<Int>()
        AlertDialog.Builder(activity)
            .setTitle("${host.ifEmpty { "This site" }} wants permission")
            .setMessage("Allow ${host.ifEmpty { "this site" }} to access $label?")
            .setPositiveButton("Allow") { _, _ ->
                if (!isPrivateMode && !perm.privateMode && siteKey != null && host.isNotEmpty()) {
                    SitePermissionsStore.allow(host, siteKey)
                    onSitePermissionGranted(host, siteKey)
                }
                result.complete(GeckoSession.PermissionDelegate.ContentPermission.VALUE_ALLOW)
            }
            .setNegativeButton("Block") { _, _ ->
                result.complete(GeckoSession.PermissionDelegate.ContentPermission.VALUE_DENY)
            }
            .setOnCancelListener {
                result.complete(GeckoSession.PermissionDelegate.ContentPermission.VALUE_DENY)
            }
            .show()
        return result
    }

    override fun onMediaPermissionRequest(
        session: GeckoSession,
        uri: String,
        video: Array<out GeckoSession.PermissionDelegate.MediaSource>?,
        audio: Array<out GeckoSession.PermissionDelegate.MediaSource>?,
        callback: GeckoSession.PermissionDelegate.MediaCallback
    ) {
        val videoSource = video?.firstOrNull()
        val audioSource = audio?.firstOrNull()
        if (videoSource == null && audioSource == null) {
            callback.reject()
            return
        }

        val host = SitePermissionsStore.cleanHost(uri)
        val neededKeys = buildList {
            if (videoSource != null) add("camera")
            if (audioSource != null) add("microphone")
        }

        if (!isPrivateMode && neededKeys.all { SitePermissionsStore.isAllowed(host, it) }) {
            callback.grant(videoSource, audioSource)
            return
        }
        if (!isActivityUsable()) {
            callback.reject()
            return
        }

        val label = when {
            videoSource != null && audioSource != null -> "your camera and microphone"
            videoSource != null -> "your camera"
            else -> "your microphone"
        }

        AlertDialog.Builder(activity)
            .setTitle("${host.ifEmpty { "This site" }} wants permission")
            .setMessage("Allow ${host.ifEmpty { "this site" }} to use $label?")
            .setPositiveButton("Allow") { _, _ ->
                if (!isPrivateMode && host.isNotEmpty()) {
                    for (k in neededKeys) {
                        SitePermissionsStore.allow(host, k)
                        onSitePermissionGranted(host, k)
                    }
                }
                callback.grant(videoSource, audioSource)
            }
            .setNegativeButton("Block") { _, _ -> callback.reject() }
            .setOnCancelListener { callback.reject() }
            .show()
    }

    private fun contentPermKey(permission: Int): String? = when (permission) {
        GeckoSession.PermissionDelegate.PERMISSION_GEOLOCATION -> "location"
        GeckoSession.PermissionDelegate.PERMISSION_DESKTOP_NOTIFICATION -> "notifications"
        else -> null
    }

    private fun contentPermLabel(permission: Int): String = when (permission) {
        GeckoSession.PermissionDelegate.PERMISSION_GEOLOCATION -> "your location"
        GeckoSession.PermissionDelegate.PERMISSION_DESKTOP_NOTIFICATION -> "notifications"
        GeckoSession.PermissionDelegate.PERMISSION_PERSISTENT_STORAGE -> "persistent device storage"
        GeckoSession.PermissionDelegate.PERMISSION_STORAGE_ACCESS -> "site storage and cookies"
        GeckoSession.PermissionDelegate.PERMISSION_LOCAL_DEVICE_ACCESS -> "local devices"
        GeckoSession.PermissionDelegate.PERMISSION_LOCAL_NETWORK_ACCESS -> "local network devices"
        GeckoSession.PermissionDelegate.PERMISSION_XR -> "virtual/augmented reality devices"
        else -> "requested capabilities"
    }
}
