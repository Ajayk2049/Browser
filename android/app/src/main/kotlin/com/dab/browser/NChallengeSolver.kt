package com.dab.browser

import android.annotation.SuppressLint
import android.content.Context
import android.os.Handler
import android.os.Looper
import android.util.Log
import android.webkit.WebView
import android.webkit.WebViewClient
import org.json.JSONTokener
import java.util.ArrayDeque
import java.util.concurrent.CompletableFuture
import java.util.concurrent.TimeUnit

/**
 * Solves YouTube's `n` playback challenge in an isolated offscreen WebView.
 *
 * The EJS solver modules and the player JS are supplied by Dart, so this class
 * performs no network access. The player JS is untrusted; the WebView has no
 * JavaScript bridge and network loads are blocked. If solving fails the caller
 * keeps the original URL and the download still works, only paced.
 */
object NChallengeSolver {
    private const val TAG = "NChallenge"
    private const val IDLE_CLOSE_MS = 60_000L
    private const val CHROME_UA =
        "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 " +
            "(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"

    private data class Request(val call: String, val future: CompletableFuture<String> = CompletableFuture())

    private val main = Handler(Looper.getMainLooper())
    private val lock = Any()
    private val queue = ArrayDeque<Request>()
    private var webView: WebView? = null
    private var modulesHash = 0
    private var modulesLoaded = false
    private var busy = false

    private val idleClose = Runnable { close("idle") }

    /** Returns the raw EJS JSON result, or null on timeout/failure. */
    fun solve(context: Context, modules: String, call: String, timeoutMs: Long = 30_000L): String? {
        if (modules.isBlank() || call.isBlank()) return null
        main.removeCallbacks(idleClose)
        val request = Request(call)
        synchronized(lock) { queue.addLast(request) }
        main.post { pump(context.applicationContext, modules) }
        return try {
            val result = request.future.get(timeoutMs, TimeUnit.MILLISECONDS)
            main.removeCallbacks(idleClose)
            main.postDelayed(idleClose, IDLE_CLOSE_MS)
            result
        } catch (e: Exception) {
            Log.w(TAG, "solve failed: ${e.message}")
            null
        }
    }

    /** Main-thread pump: creates the WebView, then evaluates one queued call at a time. */
    private fun pump(context: Context, modules: String) {
        val web = ensureWebView(context, modules) ?: return
        if (!modulesLoaded || busy) return
        val request = synchronized(lock) { queue.pollFirst() } ?: return
        busy = true
        val js = "(function(){try{return ${request.call};}catch(e){" +
            "return JSON.stringify({type:'error',message:String(e)});}})()"
        web.evaluateJavascript(js) { value ->
            busy = false
            request.future.complete(decode(value))
            pump(context, modules)
        }
    }

    @SuppressLint("SetJavaScriptEnabled")
    private fun ensureWebView(context: Context, modules: String): WebView? {
        val hash = modules.hashCode()
        val current = webView
        if (current != null && modulesHash == hash) return current
        current?.let { destroy(it) }
        return try {
            val web = WebView(context)
            web.settings.apply {
                javaScriptEnabled = true
                blockNetworkLoads = true
                domStorageEnabled = false
                userAgentString = CHROME_UA
            }
            web.webViewClient = object : WebViewClient() {
                override fun onPageFinished(view: WebView, url: String) {
                    if (modulesLoaded) return
                    view.evaluateJavascript(modules) {
                        modulesLoaded = true
                        pump(context, modules)
                    }
                }
            }
            webView = web
            modulesHash = hash
            modulesLoaded = false
            web.loadDataWithBaseURL(
                "https://www.youtube.com",
                "<!DOCTYPE html><html><head><meta charset=\"utf-8\"></head><body></body></html>",
                "text/html",
                "utf-8",
                null
            )
            web
        } catch (t: Throwable) {
            Log.w(TAG, "WebView create failed: ${t.message}")
            null
        }
    }

    /** evaluateJavascript returns a JSON string literal; unwrap it to the inner JSON. */
    private fun decode(value: String?): String {
        if (value.isNullOrBlank() || value == "null") {
            return """{"type":"error","message":"empty JS result"}"""
        }
        return try {
            when (val inner = JSONTokener(value).nextValue()) {
                is String -> inner
                else -> value
            }
        } catch (_: Exception) {
            value
        }
    }

    private fun close(reason: String) {
        val pending: List<Request>
        val web: WebView?
        synchronized(lock) {
            pending = queue.toList()
            queue.clear()
            web = webView
            webView = null
            modulesLoaded = false
            busy = false
        }
        pending.forEach {
            it.future.completeExceptionally(IllegalStateException("WebView $reason"))
        }
        web?.let { destroy(it) }
    }

    private fun destroy(web: WebView) {
        try {
            web.loadUrl("about:blank")
            web.onPause()
            web.removeAllViews()
            web.destroy()
        } catch (_: Exception) {
        }
    }
}
