package com.dab.browser

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.os.Bundle

/**
 * Dedicated non-browser entry activity for external magnet: links and .torrent
 * files. Keeping torrent intent-filters separate from MainActivity's generic
 * http/https browser filter lets Chrome and Android file managers recognize Dab
 * Browser as a specialized downloader handler (same pattern as 1DM+).
 */
class TorrentHandlerActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        forwardIntent(intent)
        finish()
    }

    override fun onNewIntent(intent: Intent?) {
        super.onNewIntent(intent)
        if (intent != null) forwardIntent(intent)
        finish()
    }

    private fun forwardIntent(incoming: Intent?) {
        if (incoming == null || incoming.action != Intent.ACTION_VIEW) return
        val resolved = MainActivity.extractIncomingIntentUrl(applicationContext, incoming)
        val forward = Intent(this, MainActivity::class.java).apply {
            action = Intent.ACTION_VIEW
            if (!resolved.isNullOrBlank()) {
                putExtra(MainActivity.EXTRA_RESOLVED_EXTERNAL_URL, resolved)
                data = if (resolved.startsWith("/")) Uri.fromFile(java.io.File(resolved)) else Uri.parse(resolved)
            } else {
                data = incoming.data
                type = incoming.type
                clipData = incoming.clipData
            }
            addFlags(
                Intent.FLAG_ACTIVITY_NEW_TASK or
                    Intent.FLAG_ACTIVITY_SINGLE_TOP or
                    Intent.FLAG_ACTIVITY_CLEAR_TOP or
                    Intent.FLAG_GRANT_READ_URI_PERMISSION
            )
        }
        startActivity(forward)
    }
}
