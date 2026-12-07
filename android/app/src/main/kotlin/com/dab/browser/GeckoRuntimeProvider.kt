package com.dab.browser

import android.content.Context
import android.os.Handler
import android.os.Looper
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.LifecycleObserver
import androidx.lifecycle.LifecycleOwner
import androidx.lifecycle.LifecycleRegistry
import androidx.lifecycle.ProcessLifecycleOwner
import org.mozilla.geckoview.ContentBlocking
import org.mozilla.geckoview.GeckoRuntime
import org.mozilla.geckoview.GeckoRuntimeSettings
import java.lang.reflect.Method

object GeckoRuntimeProvider {
    @Volatile
    private var instance: GeckoRuntime? = null
    private var deferredPauseAction: (() -> Unit)? = null
    private var resumeAction: (() -> Unit)? = null
    @Volatile
    private var hasDeferredPause: Boolean = false
    private var lifecycleGuardInstalled: Boolean = false

    /** Gecko default (or overridden) user agent, for download requests that must
     *  impersonate the browser session (e.g. page-sniffed googlevideo URLs). */
    @Volatile
    var defaultUserAgent: String? = null
        private set

    fun get(context: Context): GeckoRuntime {
        return instance ?: synchronized(this) {
            instance ?: createRuntime(context.applicationContext).also { instance = it }
        }
    }

    private fun createRuntime(context: Context): GeckoRuntime {
        // Fix 7 & What-Not-To-Do: Use DEFAULT anti-tracking to prevent duplicate rule evaluation with uBlock Origin
        val cbSettings = ContentBlocking.Settings.Builder()
            .antiTracking(ContentBlocking.AntiTracking.DEFAULT)
            .enhancedTrackingProtectionLevel(ContentBlocking.EtpLevel.DEFAULT)
            .safeBrowsing(ContentBlocking.SafeBrowsing.DEFAULT)
            .cookieBehavior(ContentBlocking.CookieBehavior.ACCEPT_NON_TRACKERS)
            .build()

        val debuggable = (context.applicationInfo.flags and android.content.pm.ApplicationInfo.FLAG_DEBUGGABLE) != 0
        val settings = GeckoRuntimeSettings.Builder()
            .contentBlocking(cbSettings)
            .extensionsProcessEnabled(true)
            .loginAutofillEnabled(true)
            // Debug builds: surface page/extension console output in logcat so
            // the media sniffer and page scripting are diagnosable.
            .consoleOutput(debuggable)
            .build()

        android.util.Log.i("GeckoPerf", "GeckoRuntime initialized at startup")

        val runtime = GeckoRuntime.create(context, settings)
        // Gecko's default mobile UA (no override is configured in this app).
        defaultUserAgent = "Mozilla/5.0 (Android ${android.os.Build.VERSION.RELEASE}; Mobile; rv:144.0) Gecko/144.0 Firefox/144.0"
        DownloadHttpHelper.browserUserAgent = defaultUserAgent
        Handler(Looper.getMainLooper()).post { installPipSafeLifecycleGuard() }
        return runtime
    }

    /**
     * Wraps GeckoRuntime's internal ProcessLifecycleOwner observer so active
     * background media does not trigger GeckoThread.onPause().
     */
    private fun installPipSafeLifecycleGuard(attempt: Int = 0) {
        if (lifecycleGuardInstalled) return
        var found = false
        runCatching {
            val lifecycle = ProcessLifecycleOwner.get().lifecycle as? LifecycleRegistry ?: return
            val mapField = LifecycleRegistry::class.java.getDeclaredField("observerMap").apply {
                isAccessible = true
            }
            val map = mapField.get(lifecycle) as? Iterable<*> ?: return
            var targetObserver: LifecycleObserver? = null
            for (item in map) {
                val entry = item as? Map.Entry<*, *> ?: continue
                val obs = entry.key as? LifecycleObserver ?: continue
                if (obs.javaClass.name.contains("GeckoRuntime")) {
                    targetObserver = obs
                    break
                }
            }
            val original = targetObserver ?: return
            found = true
            lifecycleGuardInstalled = true

            fun findMethod(name: String): Method? = runCatching {
                original.javaClass.getDeclaredMethod(name).apply { isAccessible = true }
            }.getOrNull()

            val onCreateM = findMethod("onCreate")
            val onStartM = findMethod("onStart")
            val onResumeM = findMethod("onResume")
            val onPauseM = findMethod("onPause")

            deferredPauseAction = {
                runCatching { onPauseM?.invoke(original) }
            }
            resumeAction = {
                runCatching { onResumeM?.invoke(original) }
            }

            lifecycle.removeObserver(original)
            val skipCreate = lifecycle.currentState.isAtLeast(Lifecycle.State.CREATED)
            val skipStart = lifecycle.currentState.isAtLeast(Lifecycle.State.STARTED)
            val skipResume = lifecycle.currentState.isAtLeast(Lifecycle.State.RESUMED)
            var skippedCreate = false
            var skippedStart = false
            var skippedResume = false

            lifecycle.addObserver(object : LifecycleEventObserver {
                override fun onStateChanged(source: LifecycleOwner, event: Lifecycle.Event) {
                    when (event) {
                        Lifecycle.Event.ON_CREATE -> {
                            if (skipCreate && !skippedCreate) {
                                skippedCreate = true
                                return
                            }
                            runCatching { onCreateM?.invoke(original) }
                        }
                        Lifecycle.Event.ON_START -> {
                            if (skipStart && !skippedStart) {
                                skippedStart = true
                                return
                            }
                            runCatching { onStartM?.invoke(original) }
                        }
                        Lifecycle.Event.ON_RESUME -> {
                            if (skipResume && !skippedResume) {
                                skippedResume = true
                                return
                            }
                            hasDeferredPause = false
                            runCatching { onResumeM?.invoke(original) }
                        }
                        Lifecycle.Event.ON_PAUSE -> {
                            if (BrowserMediaCoordinator.shouldSuppressRuntimePause()) {
                                hasDeferredPause = true
                                android.util.Log.d("NavPerf", "Suppressed GeckoRuntime.onPause for PiP")
                                return
                            }
                            hasDeferredPause = false
                            runCatching { onPauseM?.invoke(original) }
                        }
                        else -> {}
                    }
                }
            })
        }
        if (!found && attempt < 5) {
            Handler(Looper.getMainLooper()).postDelayed({ installPipSafeLifecycleGuard(attempt + 1) }, 300L)
        }
    }

    fun resumeForBackgroundMedia() {
        hasDeferredPause = false
        Handler(Looper.getMainLooper()).post {
            resumeAction?.invoke()
        }
    }

    fun flushDeferredPauseIfNeeded() {
        if (!hasDeferredPause || BrowserMediaCoordinator.shouldSuppressRuntimePause()) return
        hasDeferredPause = false
        Handler(Looper.getMainLooper()).post {
            if (!BrowserMediaCoordinator.shouldSuppressRuntimePause()) {
                deferredPauseAction?.invoke()
            }
        }
    }
}
