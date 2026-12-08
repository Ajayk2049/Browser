package com.dab.browser

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import java.io.File
import java.io.FileInputStream
import java.security.MessageDigest

/**
 * Verifies downloaded update APKs and launches Android's package installer via FileProvider.
 */
object AppUpdateInstaller {
    fun canRequestPackageInstalls(context: Context): Boolean {
        return Build.VERSION.SDK_INT < Build.VERSION_CODES.O ||
            context.packageManager.canRequestPackageInstalls()
    }

    fun openUnknownAppSourcesSettings(activity: Activity): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return true
        return try {
            val intent = Intent(
                Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                Uri.parse("package:${activity.packageName}")
            ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            activity.startActivity(intent)
            true
        } catch (_: Exception) {
            false
        }
    }

    fun verifySha256(file: File, expectedHex: String?): Boolean {
        val clean = expectedHex?.trim()?.removePrefix("sha256:")?.lowercase().orEmpty()
        if (clean.isEmpty()) return true
        return try {
            val digest = MessageDigest.getInstance("SHA-256")
            val buf = ByteArray(8192)
            FileInputStream(file).use { input ->
                var read = input.read(buf)
                while (read != -1) {
                    digest.update(buf, 0, read)
                    read = input.read(buf)
                }
            }
            val actual = digest.digest().joinToString("") { "%02x".format(it) }
            actual.equals(clean, ignoreCase = true)
        } catch (_: Exception) {
            false
        }
    }

    fun launchInstaller(activity: Activity, file: File): String {
        if (!canRequestPackageInstalls(activity)) return "NEEDS_PERMISSION"
        if (!file.exists() || file.length() <= 0L) return "FILE_NOT_FOUND"
        return try {
            val uri = FileProvider.getUriForFile(
                activity,
                "${activity.packageName}.fileprovider",
                file
            )
            val intent = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(uri, "application/vnd.android.package-archive")
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            activity.startActivity(intent)
            "LAUNCHED"
        } catch (_: Exception) {
            "INSTALL_ERROR"
        }
    }
}
